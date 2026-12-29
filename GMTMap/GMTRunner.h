/* GMTRunner - runs generated GMT scripts asynchronously with /bin/sh,
   one job at a time.  Starting a job cancels the previous one; results of
   cancelled jobs are never reported. */
#import <Foundation/Foundation.h>

@class GMTRunner;

@protocol GMTRunnerDelegate
- (void) runner: (GMTRunner *)r output: (NSString *)text;
- (void) runner: (GMTRunner *)r finishedJob: (id)context
         status: (int)status directory: (NSString *)dir;
@end

@interface GMTRunner : NSObject
{
  id delegate;
  id currentJob;
  NSString *baseDir;
  unsigned counter;
}
+ (NSString *) gmtPath;          /* nil if gmt is not installed */
+ (NSString *) gmtVersion;
- (id) initWithDelegate: (id)d;
/* runs `script' in a fresh scratch directory; returns that directory */
- (NSString *) runScript: (NSString *)script context: (id)context;
- (void) cancel;
- (BOOL) isRunning;
- (id) currentContext;
- (void) cleanup;                /* remove all scratch directories */
@end
