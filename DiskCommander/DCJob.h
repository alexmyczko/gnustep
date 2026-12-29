/* DCJob - one background badblocks run (replaces the DSKRO / DSKRW
 * screen sessions of the original script). */
#import <Foundation/Foundation.h>

@interface DCJob : NSObject
{
  NSTask *task;
  NSPipe *stdinPipe;
  NSFileHandle *outHandle, *errHandle;
  BOOL outEOF, errEOF, ended, stopRequested;
  NSString *device, *mode, *status, *progress, *errors;
  NSMutableString *log, *errLine;
  NSMutableString *outLine;
  unsigned long badCount;
  NSDate *started, *finished;
  id delegate;
}
/* readWrite: NO = badblocks -sv, YES = badblocks -nsv (non-destructive) */
- (id) initWithDevice: (NSString *)dev readWrite: (BOOL)rw
             badblocks: (NSString *)bb delegate: (id)d;
- (BOOL) launch: (NSString **)err;
- (void) stop;
- (BOOL) isRunning;
- (BOOL) isReadWrite;
- (NSString *) device;
- (NSString *) mode;
- (NSString *) status;
- (NSString *) progress;
- (NSString *) errors;
- (NSString *) elapsed;
- (unsigned long) badCount;
- (NSString *) log;
- (NSString *) commandLine;
@end

@interface NSObject (DCJobDelegate)
- (void) jobChanged: (DCJob *)job;
- (void) jobFinished: (DCJob *)job;
@end
