/* DCTask - run a program synchronously with a timeout (thread-safe,
 * no run loop needed; used from worker threads for slow DDC/CI calls). */
#import <Foundation/Foundation.h>

/* absolute path from $PATH (or nil) */
NSString *DCFindProgram(NSString *name);
/* stdout+stderr as a string; *status = exit status, -1 = could not run,
 * -2 = killed after timeout seconds.  environment may be nil. */
NSString *DCRun(NSString *path, NSArray *args, int *status,
                NSTimeInterval timeout);
/* "prog 'arg one' two" for display and scripts */
NSString *DCShellQuote(NSString *s);
NSString *DCCommandLine(NSString *prog, NSArray *args);
