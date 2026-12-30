#import "UMTask.h"
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <string.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

NSString *UMFindProgram(NSString *name)
{
  NSString *path = [[[NSProcessInfo processInfo] environment]
                     objectForKey: @"PATH"];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSEnumerator *e;
  NSString *dir;
  if ([name isAbsolutePath])
    return [fm isExecutableFileAtPath: name] ? name : nil;
  if ([path length] == 0)
    path = @"/usr/local/bin:/usr/bin:/bin";
  path = [path stringByAppendingString: @":/usr/sbin:/sbin:/usr/bin:/bin"];
  e = [[path componentsSeparatedByString: @":"] objectEnumerator];
  while ((dir = [e nextObject]) != nil)
    {
      NSString *p;
      if ([dir length] == 0)
        continue;
      p = [dir stringByAppendingPathComponent: name];
      if ([fm isExecutableFileAtPath: p])
        return p;
    }
  return nil;
}

static double now(void)
{
  struct timeval tv;
  gettimeofday(&tv, NULL);
  return tv.tv_sec + tv.tv_usec / 1e6;
}

static NSString *decode(NSData *d)
{
  NSString *s = [[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding];
  if (s == nil)
    s = [[NSString alloc] initWithData: d encoding: NSISOLatin1StringEncoding];
  return [s autorelease];
}

NSString *UMRun(NSString *path, NSArray *args, NSData *input,
                NSDictionary *env, int *status, NSString **errText,
                NSTimeInterval timeout)
{
  int ip[2], op[2], ep[2], i, n = [args count], st = 0, killed = 0;
  char **argv, **envp = NULL;
  pid_t pid;
  posix_spawn_file_actions_t fa;
  NSMutableData *obuf = [NSMutableData data], *ebuf = [NSMutableData data];
  const char *in = [input bytes];
  size_t inLen = [input length], done = 0;
  double end = now() + (timeout > 0 ? timeout : 3600);
  BOOL split = (errText != NULL);

  if (status) *status = -1;
  if (errText) *errText = @"";
  if (path == nil)
    return @"";
  if (pipe(ip) < 0)
    return @"";
  if (pipe(op) < 0)
    {
      close(ip[0]); close(ip[1]);
      return @"";
    }
  if (split && pipe(ep) < 0)
    {
      close(ip[0]); close(ip[1]); close(op[0]); close(op[1]);
      return @"";
    }
  fcntl(ip[1], F_SETFD, FD_CLOEXEC);
  fcntl(op[0], F_SETFD, FD_CLOEXEC);
  if (split)
    fcntl(ep[0], F_SETFD, FD_CLOEXEC);
  argv = calloc(n + 2, sizeof(char *));
  argv[0] = strdup([path fileSystemRepresentation]);
  for (i = 0; i < n; i++)
    argv[i + 1] = strdup([[[args objectAtIndex: i] description] UTF8String]);
  if (env)
    {
      NSEnumerator *e = [env keyEnumerator];
      NSString *k;
      int j = 0;
      envp = calloc([env count] + 1, sizeof(char *));
      while ((k = [e nextObject]) != nil)
        envp[j++] = strdup([[NSString stringWithFormat: @"%@=%@", k,
                                      [env objectForKey: k]] UTF8String]);
    }
  posix_spawn_file_actions_init(&fa);
  posix_spawn_file_actions_adddup2(&fa, ip[0], 0);
  posix_spawn_file_actions_adddup2(&fa, op[1], 1);
  posix_spawn_file_actions_adddup2(&fa, split ? ep[1] : op[1], 2);
  posix_spawn_file_actions_addclose(&fa, ip[0]);
  posix_spawn_file_actions_addclose(&fa, op[1]);
  if (split)
    posix_spawn_file_actions_addclose(&fa, ep[1]);
  if (posix_spawn(&pid, argv[0], &fa, NULL, argv, envp ? envp : environ) != 0)
    pid = -1;
  posix_spawn_file_actions_destroy(&fa);
  close(ip[0]);
  close(op[1]);
  if (split)
    close(ep[1]);
  for (i = 0; argv[i]; i++)
    free(argv[i]);
  free(argv);
  if (envp)
    {
      for (i = 0; envp[i]; i++)
        free(envp[i]);
      free(envp);
    }
  if (pid < 0)
    {
      close(ip[1]); close(op[0]);
      if (split) close(ep[0]);
      return @"";
    }
  if (inLen == 0)
    {
      close(ip[1]);
      ip[1] = -1;
    }
  else
    fcntl(ip[1], F_SETFL, O_NONBLOCK);
  {
    int ofd = op[0], efd = split ? ep[0] : -1;
    while (ofd >= 0 || efd >= 0)
      {
        struct pollfd p[3];
        int np = 0, ms = (int)((end - now()) * 1000), r, k;
        char tmp[8192];
        if (ms <= 0)
          {
            kill(pid, SIGKILL);
            killed = 1;
            break;
          }
        if (ofd >= 0) { p[np].fd = ofd; p[np].events = POLLIN; p[np++].revents = 0; }
        if (efd >= 0) { p[np].fd = efd; p[np].events = POLLIN; p[np++].revents = 0; }
        if (ip[1] >= 0) { p[np].fd = ip[1]; p[np].events = POLLOUT; p[np++].revents = 0; }
        r = poll(p, np, ms);
        if (r < 0 && errno == EINTR)
          continue;
        if (r <= 0)
          continue;
        for (k = 0; k < np; k++)
          {
            if (!p[k].revents)
              continue;
            if (p[k].fd == ip[1])
              {
                ssize_t w = write(ip[1], in + done, inLen - done);
                if (w > 0)
                  done += w;
                if ((w < 0 && errno != EAGAIN) || done >= inLen)
                  {
                    close(ip[1]);
                    ip[1] = -1;
                  }
                continue;
              }
            r = read(p[k].fd, tmp, sizeof tmp);
            if (r < 0 && errno == EINTR)
              continue;
            if (r <= 0)
              {
                close(p[k].fd);
                if (p[k].fd == ofd) ofd = -1; else efd = -1;
                continue;
              }
            [(p[k].fd == ofd ? obuf : ebuf) appendBytes: tmp length: r];
          }
      }
    if (ofd >= 0) close(ofd);
    if (efd >= 0) close(efd);
  }
  if (ip[1] >= 0)
    close(ip[1]);
  while (waitpid(pid, &st, 0) < 0 && errno == EINTR)
    ;
  if (status)
    *status = killed ? -2 : (WIFEXITED(st) ? WEXITSTATUS(st) : 128 + WTERMSIG(st));
  if (errText)
    *errText = decode(ebuf);
  return decode(obuf);
}

NSString *UMShellQuote(NSString *s)
{
  NSCharacterSet *safe = [NSCharacterSet characterSetWithCharactersInString:
    @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.,:/@=+%"];
  if ([s length] && [[s stringByTrimmingCharactersInSet: safe] length] == 0)
    return s;
  return [NSString stringWithFormat: @"'%@'",
            [s stringByReplacingOccurrencesOfString: @"'" withString: @"'\\''"]];
}

NSString *UMCommandLine(NSArray *argv)
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [argv objectEnumerator];
  id x;
  while ((x = [e nextObject]) != nil)
    [a addObject: UMShellQuote([x description])];
  return [a componentsJoinedByString: @" "];
}
