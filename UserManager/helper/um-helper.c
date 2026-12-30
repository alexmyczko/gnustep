/* um-helper - privileged back end of UserManager.app
 *
 *   um-helper [-P PREFIX] BATCHFILE
 *
 * Runs one batch of operations as root (started by sudo, pkexec, directly
 * by root, or inside "unshare -r" for a --prefix sandbox).  Batch and
 * reply use netstrings ("LEN:BYTES,").  A batch record is
 *
 *   op  nargs  arg1 .. argN  data
 *
 * Each executed record answers with  index status output.  Execution
 * stops at the first failing record.  Ops:
 *
 *   exec PROG ARGS..        whitelisted shadow tool; data = stdin
 *   write PATH MODE         whitelisted file; data = new contents (atomic)
 *   remove PATH             whitelisted file
 *   cat PATH                whitelisted file or /etc/shadow, /etc/gshadow
 *   chmod PATH MODE         /etc/update-motd.d/<script> only
 *   userfile USER NAME ACT  ~USER/NAME (.plan .project ...) as the user;
 *                           ACT = write | remove | read (read answers
 *                           "+CONTENTS", or nothing if there is no file)
 *   crontab USER ACT        ACT = write (data) | remove | read
 *   du USER                 size of the home directory (kB)
 *   quota USER              quota -v -w -u USER
 *
 * With -P every path is taken below PREFIX, and the shadow tools get
 * --prefix PREFIX (gpasswd: --root).
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <grp.h>
#include <limits.h>
#include <poll.h>
#include <pwd.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

static const char *prefix = NULL;

typedef struct { char *p; size_t len; } buf_t;

static void die(const char *fmt, ...)
{
  va_list ap;
  va_start(ap, fmt);
  fputs("um-helper: ", stderr);
  vfprintf(stderr, fmt, ap);
  fputc('\n', stderr);
  va_end(ap);
  exit(2);
}

static void buf_add(buf_t *b, const char *s, size_t n)
{
  b->p = realloc(b->p, b->len + n + 1);
  if (!b->p)
    die("out of memory");
  memcpy(b->p + b->len, s, n);
  b->len += n;
  b->p[b->len] = 0;
}

static void buf_printf(buf_t *b, const char *fmt, ...)
{
  char tmp[4096];
  va_list ap;
  int n;
  va_start(ap, fmt);
  n = vsnprintf(tmp, sizeof tmp, fmt, ap);
  va_end(ap);
  if (n > 0)
    buf_add(b, tmp, n < (int)sizeof tmp ? (size_t)n : sizeof tmp - 1);
}

/* ---------- netstrings ---------- */

static const char *in, *inEnd;

static int next_token(char **s, size_t *len)
{
  size_t n = 0;
  const char *p = in;
  if (p >= inEnd)
    return 0;
  while (p < inEnd && *p >= '0' && *p <= '9')
    {
      n = n * 10 + (*p - '0');
      if (n > (1u << 30))
        die("token too long");
      p++;
    }
  if (p >= inEnd || *p != ':' || p == in)
    die("bad batch (length)");
  p++;
  if ((size_t)(inEnd - p) < n + 1 || p[n] != ',')
    die("bad batch (data)");
  *s = malloc(n + 1);
  memcpy(*s, p, n);
  (*s)[n] = 0;
  *len = n;
  in = p + n + 1;
  return 1;
}

static void put_token(const char *s, size_t n)
{
  printf("%zu:", n);
  fwrite(s, 1, n, stdout);
  putchar(',');
}

/* ---------- whitelists ---------- */

static const char *writable[] = {
  "/etc/nologin", "/etc/issue", "/etc/issue.net", "/etc/motd",
  "/etc/ftpusers", "/etc/cron.allow", "/etc/cron.deny",
  "/etc/at.allow", "/etc/at.deny", "/etc/shells", "/etc/securetty",
  "/etc/login.defs", "/etc/services", "/etc/default/useradd", NULL
};
static const char *readonly[] = { "/etc/shadow", "/etc/gshadow", NULL };

static int in_list(const char **l, const char *s)
{
  for (; *l; l++)
    if (strcmp(*l, s) == 0)
      return 1;
  return 0;
}

static int safe_component(const char *s)
{
  return s[0] && strcmp(s, ".") && strcmp(s, "..") && !strchr(s, '/');
}

static int motd_script(const char *path)
{
  const char *d = "/etc/update-motd.d/";
  return strncmp(path, d, strlen(d)) == 0 && safe_component(path + strlen(d));
}

static const char *userfiles[] = {
  ".plan", ".project", ".pgpkey", ".nofinger", ".hushlogin", ".forward", NULL
};

static const struct { const char *name; const char *pfx; } progs[] = {
  { "useradd", "-P" }, { "usermod", "-P" }, { "userdel", "-P" },
  { "groupadd", "-P" }, { "groupmod", "-P" }, { "groupdel", "-P" },
  { "chage", "-P" }, { "chpasswd", "-P" }, { "gpasswd", "-Q" },
  { "chgpasswd", NULL }, { "pwck", NULL }, { "grpck", NULL },
  { NULL, NULL }
};

static char *full(const char *path)
{
  static char tmp[2][PATH_MAX];
  static int k;
  char *r = tmp[k ^= 1];
  if (path[0] != '/')
    die("relative path %s", path);
  snprintf(r, PATH_MAX, "%s%s", prefix ? prefix : "", path);
  return r;
}

static const char *find_prog(const char *name)
{
  static char p[PATH_MAX];
  const char *dirs[] = { "/usr/sbin", "/usr/bin", "/sbin", "/bin", NULL };
  int i;
  for (i = 0; dirs[i]; i++)
    {
      snprintf(p, sizeof p, "%s/%s", dirs[i], name);
      if (access(p, X_OK) == 0)
        return p;
    }
  return NULL;
}

/* ---------- running a program ---------- */

static int run(char *const argv[], const char *data, size_t dlen, buf_t *outb)
{
  int ip[2], op[2], st;
  pid_t pid;
  size_t done = 0;
  char tmp[8192];
  static char *env[] = {
    "PATH=/usr/sbin:/usr/bin:/sbin:/bin", "LC_ALL=C.UTF-8", NULL
  };

  if (pipe(ip) < 0 || pipe(op) < 0)
    die("pipe: %s", strerror(errno));
  pid = fork();
  if (pid < 0)
    die("fork: %s", strerror(errno));
  if (pid == 0)
    {
      dup2(ip[0], 0);
      dup2(op[1], 1);
      dup2(op[1], 2);
      close(ip[0]); close(ip[1]); close(op[0]); close(op[1]);
      execve(argv[0], argv, env);
      fprintf(stderr, "cannot run %s: %s\n", argv[0], strerror(errno));
      _exit(127);
    }
  close(ip[0]);
  close(op[1]);
  if (dlen == 0)
    {
      close(ip[1]);
      ip[1] = -1;
    }
  for (;;)
    {
      struct pollfd p[2] = { { op[0], POLLIN, 0 }, { ip[1], POLLOUT, 0 } };
      int n = poll(p, ip[1] >= 0 ? 2 : 1, -1);
      if (n < 0 && errno == EINTR)
        continue;
      if (n < 0)
        break;
      if (ip[1] >= 0 && (p[1].revents & (POLLOUT | POLLERR | POLLHUP)))
        {
          ssize_t w = write(ip[1], data + done, dlen - done);
          if (w > 0)
            done += w;
          if (w < 0 || done >= dlen)
            {
              close(ip[1]);
              ip[1] = -1;
            }
        }
      if (p[0].revents & (POLLIN | POLLHUP | POLLERR))
        {
          ssize_t r = read(op[0], tmp, sizeof tmp);
          if (r < 0 && errno == EINTR)
            continue;
          if (r <= 0)
            break;
          buf_add(outb, tmp, r);
        }
    }
  if (ip[1] >= 0)
    close(ip[1]);
  close(op[0]);
  while (waitpid(pid, &st, 0) < 0 && errno == EINTR)
    ;
  return WIFEXITED(st) ? WEXITSTATUS(st) : 128 + WTERMSIG(st);
}

/* ---------- files ---------- */

static int write_atomic(const char *path, const char *data, size_t len,
                        mode_t mode, uid_t uid, gid_t gid, buf_t *outb)
{
  char tmp[PATH_MAX];
  struct stat st;
  int fd;
  size_t done = 0;

  if (lstat(path, &st) == 0)
    {
      if (!S_ISREG(st.st_mode))
        {
          buf_printf(outb, "%s is not a regular file\n", path);
          return 1;
        }
      mode = st.st_mode & 07777;
      uid = st.st_uid;
      gid = st.st_gid;
    }
  snprintf(tmp, sizeof tmp, "%s.um-new", path);
  unlink(tmp);
  fd = open(tmp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600);
  if (fd < 0)
    {
      buf_printf(outb, "%s: %s\n", tmp, strerror(errno));
      return 1;
    }
  while (done < len)
    {
      ssize_t w = write(fd, data + done, len - done);
      if (w < 0 && errno == EINTR)
        continue;
      if (w < 0)
        {
          buf_printf(outb, "%s: %s\n", tmp, strerror(errno));
          close(fd);
          unlink(tmp);
          return 1;
        }
      done += w;
    }
  if (fchown(fd, uid, gid) < 0 && !prefix)
    buf_printf(outb, "warning: chown %s: %s\n", path, strerror(errno));
  fchmod(fd, mode);
  if (fsync(fd) < 0 || close(fd) < 0 || rename(tmp, path) < 0)
    {
      buf_printf(outb, "%s: %s\n", path, strerror(errno));
      unlink(tmp);
      return 1;
    }
  return 0;
}

static int cat_file(const char *path, buf_t *outb, int missing_ok)
{
  char tmp[8192];
  int fd = open(path, O_RDONLY | O_NOFOLLOW);
  ssize_t r;
  if (fd < 0)
    {
      if (missing_ok && errno == ENOENT)
        return 0;
      buf_printf(outb, "%s: %s\n", path, strerror(errno));
      return 1;
    }
  while ((r = read(fd, tmp, sizeof tmp)) > 0)
    buf_add(outb, tmp, r);
  close(fd);
  return 0;
}

/* passwd entry from the (prefixed) passwd file */
static struct passwd *lookup_user(const char *name)
{
  FILE *f = fopen(full("/etc/passwd"), "r");
  struct passwd *pw;
  if (!f)
    return NULL;
  while ((pw = fgetpwent(f)) != NULL)
    if (strcmp(pw->pw_name, name) == 0)
      break;
  fclose(f);
  return pw;
}

/* write / remove / read ~user/name with the user's own rights */
static int user_file(const char *user, const char *name, const char *act,
                     const char *data, size_t len, buf_t *outb)
{
  struct passwd *pw = lookup_user(user);
  char path[PATH_MAX];
  int fp[2], st, rc = 0;
  pid_t pid;
  uid_t uid;
  gid_t gid;

  if (!pw)
    {
      buf_printf(outb, "no such user: %s\n", user);
      return 1;
    }
  if (!in_list(userfiles, name))
    die("not an allowed user file: %s", name);
  uid = pw->pw_uid;
  gid = pw->pw_gid;
  snprintf(path, sizeof path, "%s%s/%s", prefix ? prefix : "", pw->pw_dir, name);
  if (pipe(fp) < 0)
    die("pipe");
  pid = fork();
  if (pid == 0)
    {
      int fd;
      close(fp[0]);
      dup2(fp[1], 1);
      dup2(fp[1], 2);
      if (!prefix && geteuid() == 0 && uid != 0)
        {
          if (setgroups(0, NULL) < 0 || setgid(gid) < 0 || setuid(uid) < 0)
            {
              fprintf(stderr, "cannot switch to %s: %s\n", user, strerror(errno));
              _exit(1);
            }
        }
      if (strcmp(act, "remove") == 0)
        {
          if (unlink(path) < 0 && errno != ENOENT)
            {
              fprintf(stderr, "%s: %s\n", path, strerror(errno));
              _exit(1);
            }
          _exit(0);
        }
      if (strcmp(act, "read") == 0)
        {
          char tmp[8192];
          ssize_t r;
          fd = open(path, O_RDONLY | O_NOFOLLOW);
          if (fd < 0)
            _exit(errno == ENOENT ? 0 : 1);
          /* "+" marks an existing (possibly empty) file */
          fputc('+', stdout);
          while ((r = read(fd, tmp, sizeof tmp)) > 0)
            fwrite(tmp, 1, r, stdout);
          fflush(stdout);
          _exit(0);
        }
      fd = open(path, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0644);
      if (fd < 0 || (len && write(fd, data, len) != (ssize_t)len) || close(fd) < 0)
        {
          fprintf(stderr, "%s: %s\n", path, strerror(errno));
          _exit(1);
        }
      _exit(0);
    }
  close(fp[1]);
  {
    char tmp[8192];
    ssize_t r;
    while ((r = read(fp[0], tmp, sizeof tmp)) > 0)
      buf_add(outb, tmp, r);
  }
  close(fp[0]);
  while (waitpid(pid, &st, 0) < 0 && errno == EINTR)
    ;
  rc = WIFEXITED(st) ? WEXITSTATUS(st) : 1;
  return rc;
}

static int crontab_op(const char *user, const char *act, const char *data,
                      size_t len, buf_t *outb)
{
  struct passwd *pw = lookup_user(user);
  char spool[PATH_MAX];
  const char *crontab = find_prog("crontab");

  if (!pw)
    {
      buf_printf(outb, "no such user: %s\n", user);
      return 1;
    }
  if (prefix || !crontab)
    {
      /* sandbox / offline system: edit the spool file directly */
      snprintf(spool, sizeof spool, "%s", full("/var/spool/cron/crontabs/"));
      strncat(spool, user, sizeof spool - strlen(spool) - 1);
      if (strcmp(act, "read") == 0)
        return cat_file(spool, outb, 1);
      if (strcmp(act, "remove") == 0)
        return (unlink(spool) < 0 && errno != ENOENT) ? 1 : 0;
      {
        struct group *g = getgrnam("crontab");
        return write_atomic(spool, data, len, 0600, pw->pw_uid,
                            g ? g->gr_gid : 0, outb);
      }
    }
  if (strcmp(act, "read") == 0)
    {
      char *argv[] = { (char *)crontab, "-u", (char *)user, "-l", NULL };
      buf_t tmp = { NULL, 0 };
      int rc = run(argv, NULL, 0, &tmp);
      if (rc == 0 && tmp.p)
        buf_add(outb, tmp.p, tmp.len);
      free(tmp.p);
      return 0;  /* "no crontab for user" is fine */
    }
  if (strcmp(act, "remove") == 0)
    {
      char *argv[] = { (char *)crontab, "-u", (char *)user, "-r", NULL };
      buf_t tmp = { NULL, 0 };
      int rc = run(argv, NULL, 0, &tmp);
      if (rc && tmp.p && !strstr(tmp.p, "no crontab"))
        {
          buf_add(outb, tmp.p, tmp.len);
          free(tmp.p);
          return rc;
        }
      free(tmp.p);
      return 0;
    }
  {
    char *argv[] = { (char *)crontab, "-u", (char *)user, "-", NULL };
    return run(argv, data, len, outb);
  }
}

static int do_exec(int argc, char **args, const char *data, size_t len, buf_t *outb)
{
  const char *pfx = NULL, *path;
  char **argv;
  int i, k = 0, found = 0, rc;

  for (i = 0; progs[i].name; i++)
    if (strcmp(progs[i].name, args[0]) == 0)
      {
        found = 1;
        pfx = progs[i].pfx;
      }
  if (!found)
    die("program not allowed: %s", args[0]);
  if (prefix && !pfx)
    {
      buf_printf(outb, "%s cannot work on a --prefix tree\n", args[0]);
      return 1;
    }
  path = find_prog(args[0]);
  if (!path)
    {
      buf_printf(outb, "%s is not installed\n", args[0]);
      return 127;
    }
  argv = calloc(argc + 4, sizeof(char *));
  argv[k++] = (char *)path;
  if (prefix)
    {
      argv[k++] = (char *)pfx;
      argv[k++] = (char *)prefix;
    }
  for (i = 1; i < argc; i++)
    argv[k++] = args[i];
  rc = run(argv, data, len, outb);
  free(argv);
  /* userdel: 12 = the account is gone, only removing the home directory
     or mail spool failed.  Report success; the message stays visible. */
  if (strcmp(args[0], "userdel") == 0 && rc == 12)
    {
      buf_printf(outb, "(userdel exit status 12: account removed, home directory kept)\n");
      rc = 0;
    }
  return rc;
}

static int do_record(const char *op, int argc, char **args,
                     const char *data, size_t len, buf_t *outb)
{
#define NEED(n) if (argc < (n)) die("%s: needs %d arguments", op, (n))
  if (strcmp(op, "exec") == 0)
    {
      NEED(1);
      return do_exec(argc, args, data, len, outb);
    }
  if (strcmp(op, "write") == 0)
    {
      NEED(2);
      if (!in_list(writable, args[0]))
        die("not an allowed file: %s", args[0]);
      return write_atomic(full(args[0]), data, len,
                          (mode_t)strtol(args[1], NULL, 8), 0, 0, outb);
    }
  if (strcmp(op, "remove") == 0)
    {
      NEED(1);
      if (!in_list(writable, args[0]))
        die("not an allowed file: %s", args[0]);
      if (unlink(full(args[0])) < 0 && errno != ENOENT)
        {
          buf_printf(outb, "%s: %s\n", args[0], strerror(errno));
          return 1;
        }
      return 0;
    }
  if (strcmp(op, "cat") == 0)
    {
      NEED(1);
      if (!in_list(writable, args[0]) && !in_list(readonly, args[0]))
        die("not an allowed file: %s", args[0]);
      return cat_file(full(args[0]), outb, 1);
    }
  if (strcmp(op, "chmod") == 0)
    {
      NEED(2);
      if (!motd_script(args[0]))
        die("chmod only for /etc/update-motd.d scripts");
      if (chmod(full(args[0]), (mode_t)strtol(args[1], NULL, 8)) < 0)
        {
          buf_printf(outb, "%s: %s\n", args[0], strerror(errno));
          return 1;
        }
      return 0;
    }
  if (strcmp(op, "userfile") == 0)
    {
      NEED(3);
      return user_file(args[0], args[1], args[2], data, len, outb);
    }
  if (strcmp(op, "crontab") == 0)
    {
      NEED(2);
      return crontab_op(args[0], args[1], data, len, outb);
    }
  if (strcmp(op, "du") == 0 || strcmp(op, "quota") == 0)
    {
      struct passwd *pw;
      const char *prog;
      NEED(1);
      pw = lookup_user(args[0]);
      if (!pw)
        {
          buf_printf(outb, "no such user: %s\n", args[0]);
          return 1;
        }
      prog = find_prog(op);
      if (!prog)
        {
          buf_printf(outb, "%s is not installed\n", op);
          return 127;
        }
      if (op[0] == 'd')
        {
          char *argv[] = { (char *)prog, "-sk", "-x", full(pw->pw_dir), NULL };
          return run(argv, NULL, 0, outb);
        }
      else
        {
          char *argv[] = { (char *)prog, "-v", "-w", "-u", args[0], NULL };
          return run(argv, NULL, 0, outb);
        }
    }
  die("unknown op %s", op);
  return 2;
}

int main(int argc, char **argv)
{
  int fd, idx = 0;
  buf_t file = { NULL, 0 };
  char tmp[8192];
  ssize_t r;

  signal(SIGPIPE, SIG_IGN);
  umask(022);
  if (argc == 4 && strcmp(argv[1], "-P") == 0)
    {
      prefix = argv[2];
      if (prefix[0] != '/')
        die("prefix must be absolute");
      if (strcmp(prefix, "/") == 0)
        prefix = NULL;
      argv += 2;
      argc -= 2;
    }
  if (argc != 2)
    {
      fprintf(stderr, "usage: um-helper [-P PREFIX] BATCHFILE\n");
      return 2;
    }
  if (strcmp(argv[1], "--version") == 0)
    {
      puts("um-helper 1.0");
      return 0;
    }
  fd = open(argv[1], O_RDONLY | O_NOFOLLOW);
  if (fd < 0)
    die("%s: %s", argv[1], strerror(errno));
  while ((r = read(fd, tmp, sizeof tmp)) > 0)
    buf_add(&file, tmp, r);
  close(fd);
  if (!file.p)
    return 0;
  in = file.p;
  inEnd = file.p + file.len;

  for (;;)
    {
      char *op, *cnt, *data, **args;
      size_t l, dlen;
      int n, i, rc;
      buf_t outb = { NULL, 0 };
      char num[32];

      if (!next_token(&op, &l))
        break;
      if (!next_token(&cnt, &l))
        die("bad batch (count)");
      n = atoi(cnt);
      if (n < 0 || n > 4096)
        die("bad batch (count)");
      args = calloc(n + 1, sizeof(char *));
      for (i = 0; i < n; i++)
        if (!next_token(&args[i], &l))
          die("bad batch (args)");
      if (!next_token(&data, &dlen))
        die("bad batch (no data)");
      rc = do_record(op, n, args, data, dlen, &outb);
      snprintf(num, sizeof num, "%d", idx);
      put_token(num, strlen(num));
      snprintf(num, sizeof num, "%d", rc);
      put_token(num, strlen(num));
      put_token(outb.p ? outb.p : "", outb.len);
      fflush(stdout);
      if (data[0] || dlen)
        memset(data, 0, dlen);   /* may hold password hashes */
      free(outb.p);
      idx++;
      if (rc != 0)
        return 1;
    }
  return 0;
}
