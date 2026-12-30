#import "LGGreetd.h"
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/mman.h>
#include <unistd.h>
#include <string.h>
#include <errno.h>
#include <stdlib.h>
#include <stdint.h>

size_t LGJSONEscape(const char *in, size_t len, char *out)
{
  static const char hex[] = "0123456789abcdef";
  size_t o = 0, i;
  for (i = 0; i < len; i++)
    {
      unsigned char c = (unsigned char)in[i];
      if (c == '"' || c == '\\')
        { out[o++] = '\\'; out[o++] = c; }
      else if (c < 0x20 || c == 0x7f)
        {
          out[o++] = '\\'; out[o++] = 'u'; out[o++] = '0'; out[o++] = '0';
          out[o++] = hex[c >> 4]; out[o++] = hex[c & 15];
        }
      else
        out[o++] = c;
    }
  out[o] = 0;
  return o;
}

static BOOL writeAll(int fd, const void *buf, size_t n)
{
  const char *p = buf;
  while (n > 0)
    {
      ssize_t w = write(fd, p, n);
      if (w < 0) { if (errno == EINTR) continue; return NO; }
      p += w; n -= w;
    }
  return YES;
}

static BOOL readAll(int fd, void *buf, size_t n)
{
  char *p = buf;
  while (n > 0)
    {
      ssize_t r = read(fd, p, n);
      if (r < 0) { if (errno == EINTR) continue; return NO; }
      if (r == 0) return NO;
      p += r; n -= r;
    }
  return YES;
}

/* One request in flight: the bytes to send (wiped after sending). */
@interface LGRequest : NSObject
{
@public
  char *bytes;
  size_t len;   /* bytes to send */
  size_t cap;   /* bytes allocated (wiped on dealloc) */
  BOOL locked;
}
@end
@implementation LGRequest
- (void) dealloc
{
  if (bytes)
    {
      explicit_bzero(bytes, cap);
      if (locked) munlock(bytes, cap);
      free(bytes);
    }
  [super dealloc];
}
@end

@implementation LGGreetd

- (id) initWithSocketPath: (NSString *)p delegate: (id)d
{
  if ((self = [super init]) != nil)
    {
      path = [p copy];
      delegate = d;
      fd = -1;
    }
  return self;
}

- (void) dealloc
{
  [self close];
  [path release];
  [super dealloc];
}

- (BOOL) busy { return busy; }

- (BOOL) connect: (NSString **)err
{
  struct sockaddr_un sa;
  const char *p = [path fileSystemRepresentation];

  if (fd >= 0) return YES;
  if (p == NULL || strlen(p) >= sizeof(sa.sun_path))
    {
      if (err) *err = @"greetd socket path is missing or too long";
      return NO;
    }
  fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
  if (fd < 0)
    {
      if (err) *err = [NSString stringWithFormat: @"socket: %s", strerror(errno)];
      return NO;
    }
  memset(&sa, 0, sizeof(sa));
  sa.sun_family = AF_UNIX;
  strcpy(sa.sun_path, p);
  if (connect(fd, (struct sockaddr *)&sa, sizeof(sa)) < 0)
    {
      if (err) *err = [NSString stringWithFormat: @"cannot connect to greetd (%@): %s",
                              path, strerror(errno)];
      close(fd);
      fd = -1;
      return NO;
    }
  return YES;
}

- (void) close
{
  if (fd >= 0) close(fd);
  fd = -1;
}

/* Worker thread: send, read the reply, bounce it to the main thread. */
- (void) runRequest: (LGRequest *)req
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSDictionary *reply = nil;
  NSString *error = nil;
  uint32_t n = (uint32_t)req->len;

  if (fd < 0)
    error = @"not connected to greetd";
  else if (!writeAll(fd, &n, 4) || !writeAll(fd, req->bytes, req->len))
    error = [NSString stringWithFormat: @"write to greetd failed: %s", strerror(errno)];
  else
    {
      uint32_t rlen;
      if (!readAll(fd, &rlen, 4))
        error = @"greetd closed the connection";
      else if (rlen == 0 || rlen > 1024 * 1024)
        error = @"invalid reply length from greetd";
      else
        {
          NSMutableData *d = [NSMutableData dataWithLength: rlen];
          if (!readAll(fd, [d mutableBytes], rlen))
            error = @"short reply from greetd";
          else
            {
              id obj = [NSJSONSerialization JSONObjectWithData: d options: 0 error: NULL];
              if ([obj isKindOfClass: [NSDictionary class]]
                  && [[obj objectForKey: @"type"] isKindOfClass: [NSString class]])
                reply = obj;
              else
                error = @"malformed reply from greetd";
            }
        }
    }
  /* wipe what we sent as early as possible */
  explicit_bzero(req->bytes, req->cap);

  [self performSelectorOnMainThread: @selector(deliver:)
                         withObject: [NSArray arrayWithObjects:
                                        reply ? (id)reply : (id)[NSNull null],
                                        error ? (id)error : (id)[NSNull null], nil]
                      waitUntilDone: NO];
  [pool release];
}

- (void) deliver: (NSArray *)a
{
  id r = [a objectAtIndex: 0], e = [a objectAtIndex: 1];
  busy = NO;
  [delegate greetd: self
        didReceive: (r == [NSNull null]) ? nil : r
             error: (e == [NSNull null]) ? nil : e];
}

- (void) submit: (LGRequest *)req
{
  if (busy)
    {
      NSLog(@"LGGreetd: request while busy, dropped");
      return;
    }
  busy = YES;
  [NSThread detachNewThreadSelector: @selector(runRequest:)
                           toTarget: self
                         withObject: req];
}

- (void) submitObject: (NSDictionary *)obj
{
  NSData *d = [NSJSONSerialization dataWithJSONObject: obj options: 0 error: NULL];
  LGRequest *req = [[LGRequest new] autorelease];
  req->len = req->cap = [d length];
  req->bytes = malloc(req->len);
  memcpy(req->bytes, [d bytes], req->len);
  [self submit: req];
}

- (void) createSession: (NSString *)user
{
  [self submitObject: [NSDictionary dictionaryWithObjectsAndKeys:
                         @"create_session", @"type", user, @"username", nil]];
}

- (void) postResponse: (const char *)utf8 length: (size_t)len
{
  static const char head[] = "{\"type\":\"post_auth_message_response\",\"response\":\"";
  static const char tail[] = "\"}";
  static const char none[] = "{\"type\":\"post_auth_message_response\"}";
  LGRequest *req = [[LGRequest new] autorelease];

  if (utf8 == NULL)
    {
      req->len = req->cap = sizeof(none) - 1;
      req->bytes = malloc(req->len);
      memcpy(req->bytes, none, req->len);
    }
  else
    {
      /* Build the JSON by hand in a locked buffer: NSJSONSerialization
         would leave copies of the secret in autoreleased objects. */
      size_t cap = sizeof(head) + len * 6 + sizeof(tail) + 1, o;
      req->bytes = malloc(cap);
      req->cap = cap;
      req->locked = (mlock(req->bytes, cap) == 0);
      memcpy(req->bytes, head, sizeof(head) - 1);
      o = sizeof(head) - 1;
      o += LGJSONEscape(utf8, len, req->bytes + o);
      memcpy(req->bytes + o, tail, sizeof(tail) - 1);
      o += sizeof(tail) - 1;
      req->len = o;
    }
  [self submit: req];
}

- (void) startSession: (NSArray *)cmd env: (NSArray *)env
{
  [self submitObject: [NSDictionary dictionaryWithObjectsAndKeys:
                         @"start_session", @"type",
                         cmd, @"cmd",
                         env ? env : [NSArray array], @"env", nil]];
}

- (void) cancelSession
{
  [self submitObject: [NSDictionary dictionaryWithObject: @"cancel_session"
                                                  forKey: @"type"]];
}

@end
