/* GVRenderer - runs Graphviz command line tools via NSTask.
   Input and output go through temporary files, so there is no pipe
   deadlock with large graphs, and a running job can be cancelled. */

#import <Foundation/Foundation.h>

@interface GVRenderJob : NSObject
{
  NSTask *task;
  NSString *inPath, *errPath;
  NSMutableArray *outPaths;
  NSArray *formats;
  id target;
  SEL action;
  NSDate *started;
@public
  int status;
  BOOL cancelled;
  NSMutableDictionary *outputs;  /* format -> NSData */
  NSString *errors;
  NSTimeInterval elapsed;
}
/* Runs "<engine> -K<engine> -T<fmt> -o <tmp> ... <args> <input>".
   When finished, sends [target action: job] on the main thread. */
- (id) initWithSource: (NSString *)src
               engine: (NSString *)engine
              formats: (NSArray *)fmts
            extraArgs: (NSArray *)args
            directory: (NSString *)dir
               target: (id)t
               action: (SEL)a;
- (BOOL) start;
- (void) cancel;
- (NSData *) outputForFormat: (NSString *)fmt;
@end

@interface GVTools : NSObject
+ (NSString *) pathForTool: (NSString *)tool;
/* Synchronous: run tool with args, feeding "input" (may be nil) as a
   file argument when inputAsFile is YES or on stdin otherwise. */
+ (int) runTool: (NSString *)tool
           args: (NSArray *)args
          input: (NSString *)input
         output: (NSData **)output
         errors: (NSString **)errors;
+ (NSArray *) outputFormats;  /* from "dot -T?" */
+ (NSArray *) layoutEngines;  /* from "dot -K?" */
+ (NSString *) version;
+ (NSArray *) splitArguments: (NSString *)s;
+ (NSString *) temporaryPathWithExtension: (NSString *)ext;
@end
