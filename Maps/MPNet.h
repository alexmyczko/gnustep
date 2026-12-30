/* MPNet — small libcurl based HTTP client with worker threads.
   Callbacks are delivered on the main thread as
   [target performSelector:action withObject:request]. */
#import <Foundation/Foundation.h>

typedef enum { MPPoolAPI = 0, MPPoolTiles = 1 } MPPool;

@interface MPRequest : NSObject
{
@public
  NSString *url;
  NSData *body;              /* POST body (nil = GET) */
  NSString *contentType;
  id target;
  SEL action;
  id userInfo;
  NSString *cachePath;       /* optional disk cache file */
  NSTimeInterval maxAge;     /* cache freshness */
  MPPool pool;
  volatile BOOL cancelled;
  /* results */
  NSData *data;
  long status;
  NSString *error;
  BOOL fromCache;
}
- (NSData *)data;
- (long)status;
- (NSString *)error;
- (id)userInfo;
- (BOOL)ok;
- (id)JSON;                  /* parsed JSON or nil */
- (void)cancel;
@end

@interface MPNet : NSObject
{
  NSMutableArray *queues[2];
  NSCondition *cond;
  NSLock *rateLock;
  double lastNominatim;
}
+ (MPNet *)shared;
+ (NSString *)userAgent;
- (MPRequest *)get:(NSString *)url target:(id)t action:(SEL)a userInfo:(id)u;
- (MPRequest *)post:(NSString *)url body:(NSString *)b contentType:(NSString *)ct
             target:(id)t action:(SEL)a userInfo:(id)u;
- (MPRequest *)tile:(NSString *)url cachePath:(NSString *)path
             target:(id)t action:(SEL)a userInfo:(id)u;
- (void)enqueue:(MPRequest *)r;
- (NSUInteger)pendingTiles;
/* synchronous fetch, for the self-test */
- (NSData *)syncGet:(NSString *)url status:(long *)status;
@end
