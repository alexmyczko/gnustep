#import "MPNet.h"
#include <curl/curl.h>
#include <unistd.h>
#include <sys/stat.h>

@implementation MPRequest
- (void)dealloc
{
  [url release]; [body release]; [contentType release]; [target release];
  [userInfo release]; [cachePath release]; [data release]; [error release];
  [super dealloc];
}
- (NSData *)data { return data; }
- (long)status { return status; }
- (NSString *)error { return error; }
- (id)userInfo { return userInfo; }
- (BOOL)ok { return data != nil && status >= 200 && status < 300; }
- (id)JSON
{
  if (![self ok]) return nil;
  NSError *e = nil;
  id j = [NSJSONSerialization JSONObjectWithData:data options:0 error:&e];
  return j;
}
- (void)cancel { cancelled = YES; }
- (void)_deliver
{
  if (!cancelled && target && action)
    [target performSelector:action withObject:self];
  [target release]; target = nil;
}
@end

static void mkdirs(const char *path)
{
  char tmp[4096];
  size_t i, n = strlen(path);
  if (n >= sizeof tmp) return;
  memcpy(tmp, path, n + 1);
  for (i = 1; i <= n; i++)
    if (tmp[i] == '/' || tmp[i] == 0)
      {
        char c = tmp[i];
        tmp[i] = 0;
        mkdir(tmp, 0755);   /* EEXIST is fine, also when another thread won the race */
        tmp[i] = c;
      }
}

static size_t writeCB(char *ptr, size_t size, size_t n, void *ud)
{
  [(NSMutableData *)ud appendBytes:ptr length:size * n];
  return size * n;
}

@interface MPNet (Private)
- (void)worker:(NSNumber *)poolNum;
@end

@implementation MPNet

+ (NSString *)userAgent
{
  return @"Maps.app/1.0 (GNUstep; +https://www.gnustep.org) libcurl";
}

+ (MPNet *)shared
{
  static MPNet *s = nil;
  if (!s) s = [MPNet new];
  return s;
}

- (id)init
{
  if ((self = [super init]))
    {
      int i;
      curl_global_init(CURL_GLOBAL_DEFAULT);
      queues[0] = [NSMutableArray new];
      queues[1] = [NSMutableArray new];
      cond = [NSCondition new];
      rateLock = [NSLock new];
      for (i = 0; i < 4; i++)
        [NSThread detachNewThreadSelector:@selector(worker:) toTarget:self
                               withObject:[NSNumber numberWithInt:MPPoolAPI]];
      for (i = 0; i < 6; i++)
        [NSThread detachNewThreadSelector:@selector(worker:) toTarget:self
                               withObject:[NSNumber numberWithInt:MPPoolTiles]];
    }
  return self;
}

- (void)enqueue:(MPRequest *)r
{
  [cond lock];
  [queues[r->pool] addObject:r];
  [cond broadcast];
  [cond unlock];
}

- (NSUInteger)pendingTiles
{
  NSUInteger n;
  [cond lock]; n = [queues[1] count]; [cond unlock];
  return n;
}

- (MPRequest *)get:(NSString *)u target:(id)t action:(SEL)a userInfo:(id)ui
{
  MPRequest *r = [[MPRequest new] autorelease];
  r->url = [u copy]; r->target = [t retain]; r->action = a;
  r->userInfo = [ui retain]; r->pool = MPPoolAPI;
  [self enqueue:r];
  return r;
}

- (MPRequest *)post:(NSString *)u body:(NSString *)b contentType:(NSString *)ct
             target:(id)t action:(SEL)a userInfo:(id)ui
{
  MPRequest *r = [[MPRequest new] autorelease];
  r->url = [u copy]; r->target = [t retain]; r->action = a;
  r->body = [[b dataUsingEncoding:NSUTF8StringEncoding] retain];
  r->contentType = [ct copy];
  r->userInfo = [ui retain]; r->pool = MPPoolAPI;
  [self enqueue:r];
  return r;
}

- (MPRequest *)tile:(NSString *)u cachePath:(NSString *)path
             target:(id)t action:(SEL)a userInfo:(id)ui
{
  MPRequest *r = [[MPRequest new] autorelease];
  r->url = [u copy]; r->target = [t retain]; r->action = a;
  r->userInfo = [ui retain]; r->pool = MPPoolTiles;
  r->cachePath = [path copy]; r->maxAge = 7 * 86400;
  [self enqueue:r];
  return r;
}

static void perform(CURL *c, MPRequest *r, NSMutableData *buf, long *status, NSString **err)
{
  struct curl_slist *hdrs = NULL;
  char ebuf[CURL_ERROR_SIZE] = "";
  curl_easy_reset(c);
  curl_easy_setopt(c, CURLOPT_URL, [r->url UTF8String]);
  curl_easy_setopt(c, CURLOPT_USERAGENT, [[MPNet userAgent] UTF8String]);
  curl_easy_setopt(c, CURLOPT_FOLLOWLOCATION, 1L);
  curl_easy_setopt(c, CURLOPT_CONNECTTIMEOUT, 10L);
  curl_easy_setopt(c, CURLOPT_TIMEOUT, r->pool == MPPoolTiles ? 25L : 40L);
  curl_easy_setopt(c, CURLOPT_ACCEPT_ENCODING, "");
  curl_easy_setopt(c, CURLOPT_NOSIGNAL, 1L);
  curl_easy_setopt(c, CURLOPT_ERRORBUFFER, ebuf);
  curl_easy_setopt(c, CURLOPT_WRITEFUNCTION, writeCB);
  curl_easy_setopt(c, CURLOPT_WRITEDATA, buf);
  NSString *lang = [[NSUserDefaults standardUserDefaults] stringForKey:@"MPLanguage"];
  if (![lang length]) lang = @"en";
  hdrs = curl_slist_append(hdrs, [[NSString stringWithFormat:@"Accept-Language: %@,en;q=0.5", lang] UTF8String]);
  if (r->body)
    {
      curl_easy_setopt(c, CURLOPT_POST, 1L);
      curl_easy_setopt(c, CURLOPT_POSTFIELDS, [r->body bytes]);
      curl_easy_setopt(c, CURLOPT_POSTFIELDSIZE, (long)[r->body length]);
      if (r->contentType)
        hdrs = curl_slist_append(hdrs, [[@"Content-Type: " stringByAppendingString:r->contentType] UTF8String]);
    }
  curl_easy_setopt(c, CURLOPT_HTTPHEADER, hdrs);
  CURLcode rc = curl_easy_perform(c);
  curl_slist_free_all(hdrs);
  *status = 0;
  if (rc != CURLE_OK)
    *err = [NSString stringWithFormat:@"%s", ebuf[0] ? ebuf : curl_easy_strerror(rc)];
  else
    curl_easy_getinfo(c, CURLINFO_RESPONSE_CODE, status);
}

- (void)worker:(NSNumber *)poolNum
{
  int pool = [poolNum intValue];
  CURL *c = curl_easy_init();
  NSFileManager *fm = [[NSFileManager alloc] init];
  for (;;)
    {
      NSAutoreleasePool *ap = [NSAutoreleasePool new];
      MPRequest *r = nil;
      [cond lock];
      while ([queues[pool] count] == 0)
        [cond wait];
      /* tiles: newest first (most likely still visible); API: FIFO */
      if (pool == MPPoolTiles)
        {
          r = [[queues[pool] lastObject] retain];
          [queues[pool] removeLastObject];
        }
      else
        {
          r = [[queues[pool] objectAtIndex:0] retain];
          [queues[pool] removeObjectAtIndex:0];
        }
      [cond unlock];

      if (r->cancelled)
        {
          [r performSelectorOnMainThread:@selector(_deliver) withObject:nil waitUntilDone:NO];
          [r release]; [ap release];
          continue;
        }

      /* disk cache */
      if (r->cachePath)
        {
          NSDictionary *a = [fm fileAttributesAtPath:r->cachePath traverseLink:YES];
          if (a && -[[a fileModificationDate] timeIntervalSinceNow] < r->maxAge)
            {
              NSData *d = [NSData dataWithContentsOfFile:r->cachePath];
              if ([d length])
                {
                  r->data = [d retain]; r->status = 200; r->fromCache = YES;
                  [r performSelectorOnMainThread:@selector(_deliver) withObject:nil waitUntilDone:NO];
                  [r release]; [ap release];
                  continue;
                }
            }
        }

      /* Nominatim usage policy: at most one request per second */
      if ([r->url rangeOfString:@"nominatim.openstreetmap.org"].location != NSNotFound)
        {
          [rateLock lock];
          double now = [NSDate timeIntervalSinceReferenceDate];
          double wait = lastNominatim + 1.05 - now;
          if (wait > 0) usleep((useconds_t)(wait * 1e6));
          lastNominatim = [NSDate timeIntervalSinceReferenceDate];
          [rateLock unlock];
        }

      NSMutableData *buf = [NSMutableData data];
      long status = 0; NSString *err = nil;
      int attempt;
      for (attempt = 0; attempt < 2 && !r->cancelled; attempt++)
        {
          [buf setLength:0]; err = nil;
          perform(c, r, buf, &status, &err);
          if (status == 429 || status >= 500 || (err && status == 0))
            { usleep(400000); continue; }
          break;
        }
      r->status = status;
      r->error = [err retain];
      if ([buf length]) r->data = [buf copy];
      if (status >= 200 && status < 300)
        {
          if (r->cachePath && [buf length])
            {
              mkdirs([[r->cachePath stringByDeletingLastPathComponent] fileSystemRepresentation]);
              [buf writeToFile:r->cachePath atomically:YES];
            }
        }
      else if (!r->error)
        r->error = [[NSString stringWithFormat:@"HTTP %ld", status] retain];
      [r performSelectorOnMainThread:@selector(_deliver) withObject:nil waitUntilDone:NO];
      [r release];
      [ap release];
    }
}

- (NSData *)syncGet:(NSString *)u status:(long *)st
{
  CURL *c = curl_easy_init();
  MPRequest *r = [[MPRequest new] autorelease];
  r->url = [u copy];
  NSMutableData *buf = [NSMutableData data];
  NSString *err = nil; long s = 0;
  perform(c, r, buf, &s, &err);
  curl_easy_cleanup(c);
  if (st) *st = s;
  return (s >= 200 && s < 300) ? buf : nil;
}
@end
