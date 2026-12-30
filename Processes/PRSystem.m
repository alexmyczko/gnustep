#import "PRSystem.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <dirent.h>
#include <pwd.h>
#include <sched.h>

static ssize_t readFile(const char *path, char *buf, size_t size)
{
  int fd = open(path, O_RDONLY);
  ssize_t n, total = 0;
  if (fd < 0)
    return -1;
  while (total < (ssize_t)size - 1
         && (n = read(fd, buf + total, size - 1 - total)) > 0)
    total += n;
  close(fd);
  buf[total] = 0;
  return total;
}

@implementation PRProcess
- (void) dealloc
{
  [name release];
  [user release];
  [cmdline release];
  [super dealloc];
}

- (NSString *) priorityName
{
  if (policy == SCHED_FIFO || policy == SCHED_RR)
    return @"Realtime";
  if (nice <= -10) return @"High";
  if (nice < 0) return @"AboveNormal";
  if (nice == 0) return @"Normal";
  if (nice < 10) return @"BelowNormal";
  return @"Low";
}

- (NSString *) stateName
{
  switch (state)
    {
    case 'R': return @"Running";
    case 'S': return @"Sleeping";
    case 'D': return @"Waiting (I/O)";
    case 'T': return @"Stopped";
    case 't': return @"Traced";
    case 'Z': return @"Zombie";
    case 'I': return @"Idle";
    case 'X': return @"Dead";
    default: return [NSString stringWithFormat: @"%c", state];
    }
}
@end

@implementation PRSystem

- (id) init
{
  if ((self = [super init]))
    {
      ncpu = (int)sysconf(_SC_NPROCESSORS_CONF);
      if (ncpu < 1)
        ncpu = 1;
      cpuPer = calloc(ncpu, sizeof(double));
      cpuPerKernel = calloc(ncpu, sizeof(double));
      prevBusy = calloc(ncpu + 1, sizeof(unsigned long long));
      prevKern = calloc(ncpu + 1, sizeof(unsigned long long));
      prevAll = calloc(ncpu + 1, sizeof(unsigned long long));
      procs = [NSMutableDictionary new];
      userCache = [NSMutableDictionary new];
      swaps = [NSArray new];
      pageK = sysconf(_SC_PAGESIZE) / 1024;
    }
  return self;
}

- (void) dealloc
{
  free(cpuPer); free(cpuPerKernel);
  free(prevBusy); free(prevKern); free(prevAll);
  [procs release];
  [userCache release];
  [swaps release];
  [super dealloc];
}

- (NSString *) userName: (int)u
{
  NSNumber *k = [NSNumber numberWithInt: u];
  NSString *n = [userCache objectForKey: k];
  if (n == nil)
    {
      struct passwd *pw = getpwuid(u);
      n = pw ? [NSString stringWithUTF8String: pw->pw_name]
             : [NSString stringWithFormat: @"%d", u];
      [userCache setObject: n forKey: k];
    }
  return n;
}

- (void) sampleCPU
{
  static char buf[65536];
  char *line, *save = NULL;
  if (readFile("/proc/stat", buf, sizeof buf) <= 0)
    return;
  for (line = strtok_r(buf, "\n", &save); line; line = strtok_r(NULL, "\n", &save))
    {
      unsigned long long v[10] = {0}, all = 0, busy, kern;
      int idx, i;
      char *p;
      if (strncmp(line, "cpu", 3) != 0)
        break;              /* the cpu lines come first */
      p = line + 3;
      if (*p == ' ')
        idx = 0;
      else
        {
          idx = atoi(p) + 1;
          if (idx > ncpu)
            continue;
        }
      while (*p && *p != ' ')
        p++;
      /* user nice system idle iowait irq softirq steal guest guest_nice */
      for (i = 0; i < 8; i++)
        {
          v[i] = strtoull(p, &p, 10);
          all += v[i];
        }
      busy = all - v[3] - v[4];
      kern = v[2] + v[5] + v[6];
      if (prevAll[idx] && all > prevAll[idx])
        {
          double d = (double)(all - prevAll[idx]);
          double b = (busy - prevBusy[idx]) / d, k = (kern - prevKern[idx]) / d;
          if (b < 0) b = 0; if (b > 1) b = 1;
          if (k < 0) k = 0; if (k > 1) k = 1;
          if (idx == 0)
            {
              cpuTotal = b;
              cpuKernel = k;
              deltaTotal = all - prevAll[0];
            }
          else
            {
              cpuPer[idx - 1] = b;
              cpuPerKernel[idx - 1] = k;
            }
        }
      prevAll[idx] = all;
      prevBusy[idx] = busy;
      prevKern[idx] = kern;
    }
}

- (void) sampleMemory
{
  static char buf[16384];
  char *line, *save = NULL;
  NSMutableArray *list = [NSMutableArray array];

  memset(&mem, 0, sizeof mem);
  if (readFile("/proc/meminfo", buf, sizeof buf) > 0)
    for (line = strtok_r(buf, "\n", &save); line; line = strtok_r(NULL, "\n", &save))
      {
        char *colon = strchr(line, ':');
        unsigned long long v;
        if (!colon)
          continue;
        *colon = 0;
        v = strtoull(colon + 1, NULL, 10);
#define M(key, field) else if (!strcmp(line, key)) mem.field = v;
        if (0) ;
        M("MemTotal", memTotal) M("MemFree", memFree) M("MemAvailable", memAvail)
        M("Buffers", buffers) M("Cached", cached) M("SReclaimable", sreclaim)
        M("SUnreclaim", sunreclaim) M("Shmem", shmem) M("SwapTotal", swapTotal)
        M("SwapFree", swapFree) M("Committed_AS", committed)
        M("CommitLimit", commitLimit) M("KernelStack", kstack)
        M("PageTables", pageTables) M("Dirty", dirty)
#undef M
      }
  if (mem.committed > commitPeak)
    commitPeak = mem.committed;

  /* swapon --show reads /proc/swaps: Filename Type Size Used Priority (KiB) */
  save = NULL;
  if (readFile("/proc/swaps", buf, sizeof buf) > 0)
    {
      int first = 1;
      for (line = strtok_r(buf, "\n", &save); line; line = strtok_r(NULL, "\n", &save))
        {
          char name[4096], type[64];
          unsigned long long size, used;
          int prio;
          if (first) { first = 0; continue; }
          if (sscanf(line, "%4095s %63s %llu %llu %d", name, type, &size, &used, &prio) == 5)
            {
              /* /proc/swaps escapes spaces as \040 */
              NSString *n = [[NSString stringWithUTF8String: name]
                stringByReplacingOccurrencesOfString: @"\\040" withString: @" "];
              [list addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                n, @"name",
                [NSString stringWithUTF8String: type], @"type",
                [NSNumber numberWithUnsignedLongLong: size], @"sizeK",
                [NSNumber numberWithUnsignedLongLong: used], @"usedK",
                [NSNumber numberWithInt: prio], @"prio", nil]];
            }
        }
    }
  [swaps release];
  swaps = [list copy];

  if (readFile("/proc/sys/fs/file-nr", buf, sizeof buf) > 0)
    handles = strtoull(buf, NULL, 10);
  if (readFile("/proc/uptime", buf, sizeof buf) > 0)
    uptime = strtod(buf, NULL);
}

- (void) sampleProcesses
{
  static char buf[16384];
  char path[64];
  DIR *d = opendir("/proc");
  struct dirent *e;
  NSEnumerator *en;
  PRProcess *p;
  NSMutableArray *gone = [NSMutableArray array];
  NSNumber *key;

  threadsTotal = 0;
  procCount = 0;
  en = [procs objectEnumerator];
  while ((p = [en nextObject]))
    p->seen = NO;
  if (!d)
    return;

  while ((e = readdir(d)))
    {
      char *tok[64], *s, *lp, *rp;
      int pid, nt = 0;
      unsigned long long start, ticks, faults;

      if (e->d_name[0] < '1' || e->d_name[0] > '9')
        continue;
      pid = atoi(e->d_name);
      snprintf(path, sizeof path, "/proc/%d/stat", pid);
      if (readFile(path, buf, sizeof buf) <= 0)
        continue;
      lp = strchr(buf, '(');
      rp = strrchr(buf, ')');
      if (!lp || !rp)
        continue;
      *rp = 0;
      for (s = strtok(rp + 2, " "); s && nt < 64; s = strtok(NULL, " "))
        tok[nt++] = s;     /* tok[i] is field i+3 of proc(5) */
      if (nt < 39)
        continue;
      start = strtoull(tok[19], NULL, 10);
      ticks = strtoull(tok[11], NULL, 10) + strtoull(tok[12], NULL, 10);
      faults = strtoull(tok[7], NULL, 10) + strtoull(tok[9], NULL, 10);

      key = [NSNumber numberWithInt: pid];
      p = [procs objectForKey: key];
      if (p && p->startTime != start)
        p = nil;            /* pid was reused */
      if (p == nil)
        {
          char cmd[4096];
          ssize_t n;
          NSString *comm = [NSString stringWithUTF8String: lp + 1];
          p = [[PRProcess new] autorelease];
          p->pid = pid;
          p->startTime = start;
          p->prevTicks = ticks;
          p->prevFaults = faults;
          p->fresh = YES;
          snprintf(path, sizeof path, "/proc/%d/cmdline", pid);
          n = readFile(path, cmd, sizeof cmd);
          if (n > 0)
            {
              ssize_t i;
              NSString *argv0 = [NSString stringWithUTF8String: cmd];
              NSString *base = [argv0 lastPathComponent];
              for (i = 0; i < n - 1; i++)
                if (cmd[i] == 0)
                  cmd[i] = ' ';
              p->cmdline = [[NSString alloc] initWithUTF8String: cmd];
              /* comm is cut at 15 chars; prefer the full executable name */
              if ([comm length] >= 15 && [base hasPrefix: comm])
                comm = base;
            }
          else
            p->cmdline = [[NSString alloc] initWithFormat: @"[%@]", comm];
          if (comm == nil)
            comm = @"?";
          p->name = [comm retain];
          [procs setObject: p forKey: key];
        }
      else
        p->fresh = NO;

      p->seen = YES;
      p->state = tok[0][0];
      p->ppid = atoi(tok[1]);
      p->prio = strtol(tok[15], NULL, 10);
      p->nice = strtol(tok[16], NULL, 10);
      p->threads = atoi(tok[17]);
      p->vmK = strtoull(tok[20], NULL, 10) / 1024;
      p->rssK = strtoull(tok[21], NULL, 10) * pageK;
      p->lastCpu = atoi(tok[36]);
      p->policy = nt > 38 ? atoi(tok[38]) : 0;
      if (deltaTotal && ticks >= p->prevTicks && !p->fresh)
        p->cpu = 100.0 * (ticks - p->prevTicks) / (double)deltaTotal;
      else
        p->cpu = 0;
      if (p->cpu > 100)
        p->cpu = 100;
      p->faultDelta = faults >= p->prevFaults ? faults - p->prevFaults : 0;
      p->ticks = p->prevTicks = ticks;
      p->faults = p->prevFaults = faults;

      snprintf(path, sizeof path, "/proc/%d/status", pid);
      p->peakK = p->swapK = 0;
      if (readFile(path, buf, sizeof buf) > 0)
        {
          char *l;
          if ((l = strstr(buf, "\nUid:")))
            p->uid = atoi(l + 5);
          if ((l = strstr(buf, "\nVmHWM:")))
            p->peakK = strtoull(l + 7, NULL, 10);
          if ((l = strstr(buf, "\nVmSwap:")))
            p->swapK = strtoull(l + 8, NULL, 10);
        }
      if (p->user == nil)
        p->user = [[self userName: p->uid] retain];
      threadsTotal += p->threads;
      procCount++;
    }
  closedir(d);

  en = [procs keyEnumerator];
  while ((key = [en nextObject]))
    if (!((PRProcess *)[procs objectForKey: key])->seen)
      [gone addObject: key];
  [procs removeObjectsForKeys: gone];
}

- (void) sample
{
  [self sampleCPU];
  [self sampleMemory];
  [self sampleProcesses];
}

- (NSArray *) processes
{
  return [procs allValues];
}

- (unsigned long long) memUsedK
{
  /* procps-ng free: used = total - available */
  return mem.memTotal > mem.memAvail ? mem.memTotal - mem.memAvail : 0;
}

- (unsigned long long) buffCacheK
{
  return mem.buffers + mem.cached + mem.sreclaim;
}

- (unsigned long long) swapUsedK
{
  return mem.swapTotal - mem.swapFree;
}

- (NSString *) freeText
{
  return [NSString stringWithFormat:
    @"%-7s%12s%12s%12s%12s%12s%12s\n"
    @"%-7s%12llu%12llu%12llu%12llu%12llu%12llu\n"
    @"%-7s%12llu%12llu%12llu",
    "", "total", "used", "free", "shared", "buff/cache", "available",
    "Mem:", mem.memTotal / 1024, [self memUsedK] / 1024, mem.memFree / 1024,
    mem.shmem / 1024, [self buffCacheK] / 1024, mem.memAvail / 1024,
    "Swap:", mem.swapTotal / 1024, [self swapUsedK] / 1024, mem.swapFree / 1024];
}

static NSString *human(unsigned long long k)
{
  /* swapon prints sizes like 47.1G / 1.4G / 512M / 0B */
  double v = k * 1024.0;
  const char *u = "BKMGTP";
  int i = 0;
  if (k == 0)
    return @"0B";
  while (v >= 1024 && i < 5)
    {
      v /= 1024;
      i++;
    }
  if (i > 0 && (long)(v * 10 + 0.5) % 10 != 0)
    return [NSString stringWithFormat: @"%.1f%c", v, u[i]];
  return [NSString stringWithFormat: @"%.0f%c", v, u[i]];
}

- (NSString *) swaponText
{
  NSMutableString *s = [NSMutableString string];
  NSEnumerator *en = [swaps objectEnumerator];
  NSDictionary *d;
  [s appendFormat: @"%-20s %-10s %7s %7s %5s", "NAME", "TYPE", "SIZE", "USED", "PRIO"];
  while ((d = [en nextObject]))
    [s appendFormat: @"\n%-20s %-10s %7s %7s %5d",
       [[d objectForKey: @"name"] UTF8String],
       [[d objectForKey: @"type"] UTF8String],
       [human([[d objectForKey: @"sizeK"] unsignedLongLongValue]) UTF8String],
       [human([[d objectForKey: @"usedK"] unsignedLongLongValue]) UTF8String],
       [[d objectForKey: @"prio"] intValue]];
  if ([swaps count] == 0)
    [s appendString: @"\n(no swap devices active)"];
  return s;
}
@end
