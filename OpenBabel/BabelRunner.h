/* BabelRunner - runs obabel(1) asynchronously and reports the result. */
#import <Foundation/Foundation.h>

extern NSString * const OBStdoutKey;   /* NSData */
extern NSString * const OBStderrKey;   /* NSString */
extern NSString * const OBStatusKey;   /* NSNumber */
extern NSString * const OBContextKey;  /* caller supplied */

@interface BabelRunner : NSObject
/* Absolute path of obabel, or nil if it cannot be found. */
+ (NSString *) obabelPath;

/* Synchronous run, for quick queries (format lists, help). */
+ (NSString *) runSync: (NSArray *)args;

/* Asynchronous run.  When done, [target performSelector: sel
   withObject: resultDictionary] is called on the main thread.
   Returns the running job (which can be passed to +cancel:). */
+ (id) run: (NSArray *)args
    target: (id)target
  selector: (SEL)sel
   context: (id)context;

+ (void) cancel: (id)job;
@end
