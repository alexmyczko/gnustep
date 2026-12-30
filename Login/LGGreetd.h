/* LGGreetd - client for the greetd IPC protocol (see greetd-ipc(7)).
 *
 * Each request is sent and answered on a background thread, so a slow
 * PAM stack (pam_faildelay, network auth, fingerprint readers) never
 * freezes the UI. Requests are strictly sequential; the delegate gets
 * exactly one -greetd:didReceive: per request, on the main thread.
 */
#import <Foundation/Foundation.h>

@class LGGreetd;

@protocol LGGreetdDelegate
/* reply is the decoded JSON object, or nil on a transport error
   (then error describes what went wrong). */
- (void) greetd: (LGGreetd *)g didReceive: (NSDictionary *)reply
          error: (NSString *)error;
@end

@interface LGGreetd : NSObject
{
  int fd;
  NSString *path;
  id delegate;
  BOOL busy;
}
- (id) initWithSocketPath: (NSString *)p delegate: (id)d;
- (BOOL) connect: (NSString **)err;
- (BOOL) busy;

- (void) createSession: (NSString *)user;
/* Pass the answer as a C buffer so the caller can wipe it afterwards;
   NULL means "no response" (for info / error messages). */
- (void) postResponse: (const char *)utf8 length: (size_t)len;
- (void) startSession: (NSArray *)cmd env: (NSArray *)env;
- (void) cancelSession;
- (void) close;
@end

/* Escape `len` bytes of UTF-8 as a JSON string body into out (which must
   hold 6*len+1 bytes). Returns the number of bytes written. Exposed for
   the self-test. */
size_t LGJSONEscape(const char *in, size_t len, char *out);
