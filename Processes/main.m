#import <AppKit/AppKit.h>
#import "PRController.h"
#include <unistd.h>

/* -PRDump YES: print what the app samples, for checking against
   free -m / swapon / top, then exit (no window). */
static int dump(void)
{
  PRSystem *s = [PRSystem new];
  NSArray *ps;
  NSEnumerator *en;
  PRProcess *p;
  double sum = 0;
  [s sample];
  usleep(1000000);
  [s sample];
  printf("CPUs %d  total %.1f%%  kernel %.1f%%\n", s->ncpu, s->cpuTotal * 100,
         s->cpuKernel * 100);
  printf("%s\n%s\n", [[s freeText] UTF8String], [[s swaponText] UTF8String]);
  printf("processes %d threads %d handles %llu commit %llu/%llu MB\n",
         s->procCount, s->threadsTotal, s->handles, s->mem.committed / 1024,
         s->mem.commitLimit / 1024);
  ps = [s processes];
  en = [ps objectEnumerator];
  while ((p = [en nextObject]))
    {
      sum += p->cpu;
      if (p->cpu >= 0.5)
        printf("  %6d %-20s %5.1f%%  %llu K\n", p->pid, [p->name UTF8String],
               p->cpu, p->rssK);
    }
  printf("sum of process CPU %.1f%% (+ idle %.1f%%)\n", sum, 100 * (1 - s->cpuTotal));
  return 0;
}

int main(int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSUserDefaults *ud;
  PRController *ctl;

  ud = [NSUserDefaults standardUserDefaults];
  if ([ud boolForKey: @"PRDump"])
    {
      int r = dump();
      [pool release];
      return r;
    }
  if ([ud stringForKey: @"PRWriteIcon"])
    {
      [NSApplication sharedApplication];
      [[PRAppIcon() TIFFRepresentation] writeToFile:
         [ud stringForKey: @"PRWriteIcon"] atomically: YES];
      _exit(0);
    }
  [NSApplication sharedApplication];
  ctl = [PRController new];
  [NSApp setDelegate: ctl];
  [NSApp run];
  [ctl release];
  [pool release];
  return 0;
}
