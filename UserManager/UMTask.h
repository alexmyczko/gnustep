/* UMTask - run a program synchronously, feed stdin, capture output. */
#import <Foundation/Foundation.h>

NSString *UMFindProgram(NSString *name);
/* Returns stdout.  If errText is NULL, stderr is merged into stdout.
 * *status: exit status, -1 = could not start, -2 = killed after timeout.
 * env may be nil (inherit). */
NSString *UMRun(NSString *path, NSArray *args, NSData *input,
                NSDictionary *env, int *status, NSString **errText,
                NSTimeInterval timeout);
NSString *UMShellQuote(NSString *s);
NSString *UMCommandLine(NSArray *argv);
