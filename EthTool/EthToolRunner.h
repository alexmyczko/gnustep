/* EthToolRunner - runs ethtool(8) and parses its text output. */
#import <Foundation/Foundation.h>

/* Keys of the result dictionary passed to async completion selectors. */
extern NSString * const ETOutputKey;   /* NSString, stdout+stderr        */
extern NSString * const ETStatusKey;   /* NSNumber, exit status          */
extern NSString * const ETArgsKey;     /* NSArray, ethtool arguments     */
extern NSString * const ETContextKey;  /* caller supplied context object */

@interface EthToolRunner : NSObject

+ (NSString *) ethtoolPath;
+ (NSString *) privilegeHelperPath;     /* pkexec, or nil when root */
+ (BOOL) isRoot;

/* Synchronous, unprivileged. Returns stdout; stderr goes to *errOut. */
+ (NSString *) run: (NSArray *)args
            status: (int *)status
            stderr: (NSString **)errOut;

/* Asynchronous. When finished, [target performSelector: sel
   withObject: resultDictionary] is called on the main thread. */
+ (void) runAsync: (NSArray *)args
       privileged: (BOOL)privileged
           target: (id)target
         selector: (SEL)sel
          context: (id)context;

/* Generic "Key: value" parser. Returns NSMutableDictionaries with keys
   "section", "key", "value". Continuation lines are joined. */
+ (NSMutableArray *) parseKeyValue: (NSString *)output;

/* Parses `ethtool -k` output: dictionaries with "name", "on" (NSNumber),
   "fixed" (NSNumber), "flags", "level" (NSNumber). */
+ (NSMutableArray *) parseFeatures: (NSString *)output;

/* Maps a display label ("RX Buf Len") to an ethtool keyword ("rx-buf-len"). */
+ (NSString *) parameterNameForLabel: (NSString *)label;

@end
