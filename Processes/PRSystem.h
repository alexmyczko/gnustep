/* PRSystem: samples /proc for CPU, memory (free -m / swapon) and processes */
#import <Foundation/Foundation.h>

@interface PRProcess : NSObject
{
@public
  int pid, ppid, uid, threads, lastCpu, policy;
  long nice, prio;
  char state;
  unsigned long long startTime, ticks, prevTicks, faults, prevFaults;
  unsigned long long rssK, peakK, swapK, vmK;
  double cpu;               /* % of the whole machine (all CPUs = 100) */
  unsigned long long faultDelta;
  BOOL seen, fresh;
  NSString *name, *user, *cmdline;
}
- (NSString *) priorityName;
- (NSString *) stateName;
@end

typedef struct {
  unsigned long long memTotal, memFree, memAvail, buffers, cached, sreclaim,
    sunreclaim, shmem, swapTotal, swapFree, committed, commitLimit,
    kstack, pageTables, dirty;
} PRMem;                    /* all in KiB, straight from /proc/meminfo */

@interface PRSystem : NSObject
{
@public
  int ncpu;
  double cpuTotal, cpuKernel;   /* 0..1, all CPUs combined */
  double *cpuPer, *cpuPerKernel;/* 0..1, per CPU */
  PRMem mem;
  unsigned long long commitPeak;
  NSArray *swaps;               /* dicts: name type sizeK usedK prio */
  unsigned long long handles;
  int threadsTotal, procCount;
  double uptime;
  unsigned long long deltaTotal; /* jiffies, all CPUs, last interval */
  NSMutableDictionary *procs;    /* NSNumber pid -> PRProcess */
@private
  unsigned long long *prevBusy, *prevKern, *prevAll; /* index 0 = total */
  NSMutableDictionary *userCache;
  long pageK;
}
- (void) sample;
- (NSArray *) processes;
/* free -m style values in MiB */
- (unsigned long long) memUsedK;
- (unsigned long long) buffCacheK;
- (unsigned long long) swapUsedK;
- (NSString *) freeText;        /* text laid out like `free -m` */
- (NSString *) swaponText;      /* text laid out like `swapon --show` */
@end
