/* SSTask - run a program asynchronously (pattern of FNT/FNTRunner).
 * The callback selector gets a dictionary with keys
 *   status (NSNumber), output (NSString, stdout+stderr), context.
 */
#import <Foundation/Foundation.h>

@interface SSTask : NSObject
{
  NSTask *task;
  NSFileHandle *fh;
  NSMutableData *output;
  id target;
  SEL action;
  id context;
}
/* absolute path from $PATH, nil if not found */
+ (NSString *) findProgram: (NSString *)name;
+ (SSTask *) run: (NSString *)path args: (NSArray *)args
             cwd: (NSString *)dir target: (id)t action: (SEL)a context: (id)c;
/* synchronous: returns output, *status gets the exit status */
+ (NSString *) runSync: (NSString *)path args: (NSArray *)args status: (int *)st;
/* same, killed after timeout seconds (status -2) */
+ (NSString *) runSync: (NSString *)path args: (NSArray *)args status: (int *)st
               timeout: (NSTimeInterval)timeout;
- (void) terminate;
@end
