#import "DCTask.h"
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

NSString *DCFindProgram(NSString *name)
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
  path = [path stringByAppendingString: @":/usr/sbin:/sbin"];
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

NSString *DCRun(NSString *path, NSArray *args, int *status,
                NSTimeInterval timeout)
{
  NSAutoreleasePool *pool;
  int pfd[2], i, n = [args count], st = 0, killed = 0;
  char **argv;
  pid_t pid;
  posix_spawn_file_actions_t fa;
  NSMutableData *buf = [NSMutableData data];
  NSString *res;
  double end = now() + (timeout > 0 ? timeout : 3600);

  if (status) *status = -1;
  if (path == nil || pipe(pfd) < 0)
    return @"";
  pool = [NSAutoreleasePool new];
  argv = calloc(n + 2, sizeof(char *));
  argv[0] = strdup([path fileSystemRepresentation]);
  for (i = 0; i < n; i++)
    argv[i + 1] = strdup([[[args objectAtIndex: i] description] UTF8String]);
  posix_spawn_file_actions_init(&fa);
  posix_spawn_file_actions_addopen(&fa, 0, "/dev/null", O_RDONLY, 0);
  posix_spawn_file_actions_adddup2(&fa, pfd[1], 1);
  posix_spawn_file_actions_adddup2(&fa, pfd[1], 2);
  posix_spawn_file_actions_addclose(&fa, pfd[0]);
  posix_spawn_file_actions_addclose(&fa, pfd[1]);
  if (posix_spawn(&pid, argv[0], &fa, NULL, argv, environ) != 0)
    pid = -1;
  posix_spawn_file_actions_destroy(&fa);
  close(pfd[1]);
  for (i = 0; argv[i]; i++)
    free(argv[i]);
  free(argv);
  if (pid < 0)
    {
      close(pfd[0]);
      [pool release];
      return @"";
    }
  for (;;)
    {
      struct pollfd p = { pfd[0], POLLIN, 0 };
      int ms = (int)((end - now()) * 1000), r;
      char tmp[4096];
      if (ms <= 0)
        {
          kill(pid, SIGKILL);
          killed = 1;
          break;
        }
      r = poll(&p, 1, ms);
      if (r < 0 && errno == EINTR)
        continue;
      if (r <= 0)
        continue;
      r = read(pfd[0], tmp, sizeof tmp);
      if (r < 0 && errno == EINTR)
        continue;
      if (r <= 0)
        break;
      [buf appendBytes: tmp length: r];
    }
  close(pfd[0]);
  while (waitpid(pid, &st, 0) < 0 && errno == EINTR)
    ;
  if (status)
    *status = killed ? -2 : (WIFEXITED(st) ? WEXITSTATUS(st) : 128 + WTERMSIG(st));
  res = [[NSString alloc] initWithData: buf encoding: NSUTF8StringEncoding];
  if (res == nil)
    res = [[NSString alloc] initWithData: buf encoding: NSISOLatin1StringEncoding];
  [pool release];
  return [res autorelease];
}

NSString *DCShellQuote(NSString *s)
{
  NSCharacterSet *safe = [NSCharacterSet characterSetWithCharactersInString:
    @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.,:/@=+%"];
  if ([s length] && [[s stringByTrimmingCharactersInSet: safe] length] == 0)
    return s;
  return [NSString stringWithFormat: @"'%@'",
            [s stringByReplacingOccurrencesOfString: @"'" withString: @"'\\''"]];
}

NSString *DCCommandLine(NSString *prog, NSArray *args)
{
  NSMutableString *s = [NSMutableString stringWithString: DCShellQuote(prog)];
  NSEnumerator *e = [args objectEnumerator];
  id a;
  while ((a = [e nextObject]) != nil)
    {
      [s appendString: @" "];
      [s appendString: DCShellQuote([a description])];
    }
  return s;
}
