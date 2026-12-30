#import "UMPrivilege.h"
#import "UMModel.h"
#import "UMTask.h"
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>

@interface NSObject (UMPasswordProvider)
- (NSString *) askPassword: (NSString *)why;
@end

static void addToken(NSMutableData *d, NSData *t)
{
  NSString *len = [NSString stringWithFormat: @"%lu:", (unsigned long)[t length]];
  [d appendData: [len dataUsingEncoding: NSASCIIStringEncoding]];
  [d appendData: t];
  [d appendBytes: "," length: 1];
}

static NSData *utf8(NSString *s)
{
  return [s dataUsingEncoding: NSUTF8StringEncoding];
}

@implementation UMOp

+ (UMOp *) op: (NSString *)o args: (NSArray *)a data: (NSString *)text
{
  UMOp *x = [[UMOp new] autorelease];
  x->op = [o copy];
  x->args = [a copy];
  x->data = [(text ? utf8(text) : [NSData data]) retain];
  return x;
}

+ (UMOp *) exec: (NSArray *)argv
{
  return [self op: @"exec" args: argv data: nil];
}

+ (UMOp *) exec: (NSArray *)argv input: (NSString *)text secret: (BOOL)s
{
  UMOp *x = [self op: @"exec" args: argv data: text];
  x->secret = s;
  return x;
}

+ (UMOp *) write: (NSString *)path text: (NSString *)text mode: (NSString *)octal
{
  return [self op: @"write" args: [NSArray arrayWithObjects: path,
                                           octal ? octal : @"644", nil]
             data: text];
}

+ (UMOp *) remove: (NSString *)path
{
  return [self op: @"remove" args: [NSArray arrayWithObject: path] data: nil];
}

+ (UMOp *) cat: (NSString *)path
{
  return [self op: @"cat" args: [NSArray arrayWithObject: path] data: nil];
}

+ (UMOp *) chmod: (NSString *)path mode: (NSString *)octal
{
  return [self op: @"chmod" args: [NSArray arrayWithObjects: path, octal, nil]
             data: nil];
}

+ (UMOp *) userFile: (NSString *)user name: (NSString *)n text: (NSString *)text
{
  return [self op: @"userfile"
             args: [NSArray arrayWithObjects: user, n,
                            text ? @"write" : @"remove", nil]
             data: text];
}

+ (UMOp *) readUserFile: (NSString *)user name: (NSString *)n
{
  return [self op: @"userfile" args: [NSArray arrayWithObjects: user, n, @"read", nil]
             data: nil];
}

+ (UMOp *) crontab: (NSString *)user text: (NSString *)text
{
  return [self op: @"crontab"
             args: [NSArray arrayWithObjects: user, text ? @"write" : @"remove", nil]
             data: text];
}

+ (UMOp *) readCrontab: (NSString *)user
{
  return [self op: @"crontab" args: [NSArray arrayWithObjects: user, @"read", nil]
             data: nil];
}

+ (UMOp *) du: (NSString *)user
{
  return [self op: @"du" args: [NSArray arrayWithObject: user] data: nil];
}

+ (UMOp *) quota: (NSString *)user
{
  return [self op: @"quota" args: [NSArray arrayWithObject: user] data: nil];
}

- (void) dealloc
{
  RELEASE(op); RELEASE(args); RELEASE(data);
  [super dealloc];
}

- (NSArray *) argv
{
  return [op isEqualToString: @"exec"] ? args : nil;
}

- (NSString *) commandLine
{
  NSUInteger lines = 0, len = [data length], i;
  const char *b = [data bytes];
  for (i = 0; i < len; i++)
    if (b[i] == '\n')
      lines++;
  if (len && b[len - 1] != '\n')
    lines++;
  if ([op isEqualToString: @"exec"])
    {
      NSString *s = UMCommandLine(args);
      if (len)
        s = [s stringByAppendingFormat: secret ? @"  < (password data)"
                                               : @"  < (%lu lines)",
               (unsigned long)lines];
      return s;
    }
  if ([op isEqualToString: @"write"])
    return [NSString stringWithFormat: @"write %@ (%lu line%s)",
                     [args objectAtIndex: 0], (unsigned long)lines,
                     lines == 1 ? "" : "s"];
  if ([op isEqualToString: @"remove"])
    return [NSString stringWithFormat: @"rm -f %@", [args objectAtIndex: 0]];
  if ([op isEqualToString: @"cat"])
    return [NSString stringWithFormat: @"cat %@", [args objectAtIndex: 0]];
  if ([op isEqualToString: @"chmod"])
    return [NSString stringWithFormat: @"chmod %@ %@", [args objectAtIndex: 1],
                     [args objectAtIndex: 0]];
  if ([op isEqualToString: @"userfile"])
    {
      NSString *act = [args objectAtIndex: 2];
      NSString *f = [NSString stringWithFormat: @"~%@/%@", [args objectAtIndex: 0],
                              [args objectAtIndex: 1]];
      if ([act isEqualToString: @"remove"])
        return [@"rm -f " stringByAppendingString: f];
      if ([act isEqualToString: @"read"])
        return [@"cat " stringByAppendingString: f];
      return [NSString stringWithFormat: @"write %@ (%lu line%s, as %@)", f,
                       (unsigned long)lines, lines == 1 ? "" : "s",
                       [args objectAtIndex: 0]];
    }
  if ([op isEqualToString: @"crontab"])
    {
      NSString *act = [args objectAtIndex: 1];
      NSString *u = [args objectAtIndex: 0];
      if ([act isEqualToString: @"remove"])
        return [NSString stringWithFormat: @"crontab -u %@ -r", u];
      if ([act isEqualToString: @"read"])
        return [NSString stringWithFormat: @"crontab -u %@ -l", u];
      return [NSString stringWithFormat: @"crontab -u %@ -  < (%lu lines)", u,
                       (unsigned long)lines];
    }
  if ([op isEqualToString: @"du"])
    return [NSString stringWithFormat: @"du -sk -x ~%@", [args objectAtIndex: 0]];
  if ([op isEqualToString: @"quota"])
    return [NSString stringWithFormat: @"quota -v -w -u %@", [args objectAtIndex: 0]];
  return op;
}

- (NSData *) encoded
{
  NSMutableData *d = [NSMutableData data];
  NSEnumerator *e = [args objectEnumerator];
  NSString *a;
  addToken(d, utf8(op));
  addToken(d, utf8([NSString stringWithFormat: @"%lu", (unsigned long)[args count]]));
  while ((a = [e nextObject]) != nil)
    addToken(d, utf8([a description]));
  addToken(d, data);
  return d;
}

- (NSString *) description
{
  return [self commandLine];
}
@end

@implementation UMResult
- (void) dealloc
{
  RELEASE(op); RELEASE(output);
  [super dealloc];
}
- (NSString *) description
{
  return [NSString stringWithFormat: @"[%d] %@: %@", status, op, output];
}
@end

/* ------------------------------------------------------------------ */

static UMPrivilege *sharedPriv = nil;

@implementation UMPrivilege

+ (UMPrivilege *) shared
{
  if (sharedPriv == nil)
    sharedPriv = [UMPrivilege new];
  return sharedPriv;
}

- (id) init
{
  if ((self = [super init]) != nil)
    {
      rememberPassword = YES;
      helper = [[[NSBundle mainBundle] pathForResource: @"um-helper" ofType: nil] copy];
    }
  return self;
}

- (void) setHelperPath: (NSString *)p { ASSIGN(helper, p); }
- (NSString *) helperPath { return helper; }
- (void) setMode: (UMMode)m { mode = m; }
- (UMMode) mode { return mode; }
- (void) setRememberPassword: (BOOL)f { rememberPassword = f; if (!f) [self forgetPassword]; }
- (void) setPasswordProvider: (id)p { passwordProvider = p; }

- (void) forgetPassword
{
  if (password)
    {
      /* best effort: GNUstep strings are immutable, drop our reference */
      DESTROY(password);
    }
}

- (UMMode) effectiveMode
{
  if (mode != UMModeAuto)
    return mode;
  if (geteuid() == 0)
    return UMModeDirect;
  if (UMIsPrefixed())
    return UMModeUnshare;
  if (UMFindProgram(@"sudo"))
    return UMModeSudo;
  return UMModePkexec;
}

- (NSString *) modeDescription
{
  switch ([self effectiveMode])
    {
    case UMModeDirect: return @"running as root";
    case UMModeSudo: return @"via sudo";
    case UMModePkexec: return @"via pkexec (polkit)";
    case UMModeUnshare: return @"user namespace (unshare -r)";
    default: return @"";
    }
}

- (NSArray *) helperArgs: (NSString *)batch
{
  NSMutableArray *a = [NSMutableArray arrayWithObject: helper];
  if (UMIsPrefixed())
    [a addObject: @"-P"], [a addObject: UMRoot()];
  [a addObject: batch];
  return a;
}

- (BOOL) sudoWorksWithoutPassword
{
  int st;
  UMRun(UMFindProgram(@"sudo"), [NSArray arrayWithObjects: @"-n", @"--",
                                         helper, @"--version", nil],
        nil, nil, &st, NULL, 10);
  return st == 0;
}

- (BOOL) canRunSilently
{
  switch ([self effectiveMode])
    {
    case UMModeDirect:
    case UMModeUnshare:
      return YES;
    case UMModeSudo:
      return password != nil || [self sudoWorksWithoutPassword];
    default:
      return NO;
    }
}

+ (NSArray *) parseReply: (NSData *)d ops: (NSArray *)ops
{
  NSMutableArray *res = [NSMutableArray array];
  const char *p = [d bytes], *end = p + [d length];
  NSString *tok[3];
  int k = 0;
  while (p < end)
    {
      unsigned long n = 0;
      const char *q = p;
      while (q < end && *q >= '0' && *q <= '9')
        n = n * 10 + (*q++ - '0');
      if (q >= end || *q != ':' || (unsigned long)(end - q - 1) < n + 1 || q[n + 1] != ',')
        break;
      tok[k] = [[[NSString alloc] initWithBytes: q + 1 length: n
                                       encoding: NSUTF8StringEncoding] autorelease];
      if (tok[k] == nil)
        tok[k] = [[[NSString alloc] initWithBytes: q + 1 length: n
                                         encoding: NSISOLatin1StringEncoding] autorelease];
      p = q + n + 2;
      if (++k == 3)
        {
          UMResult *r = [[UMResult new] autorelease];
          NSUInteger idx = [tok[0] intValue];
          r->status = [tok[1] intValue];
          r->output = [tok[2] copy];
          if (idx < [ops count])
            r->op = [[ops objectAtIndex: idx] retain];
          [res addObject: r];
          k = 0;
        }
    }
  return res;
}

static NSString *trimmed(NSString *s)
{
  return [s stringByTrimmingCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSArray *) run: (NSArray *)ops error: (NSString **)error
{
  NSMutableData *batch = [NSMutableData data];
  NSEnumerator *e = [ops objectEnumerator];
  UMOp *o;
  char tmpl[] = "/tmp/usermanager-XXXXXX";
  NSString *dir, *file, *out, *err = nil, *prog = nil;
  NSMutableArray *argv = nil;
  NSData *input = nil;
  NSArray *results;
  UMMode m = [self effectiveMode];
  int st = -1, attempt;

  if (error)
    *error = nil;
  if ([ops count] == 0)
    return [NSArray array];
  if (helper == nil || ![[NSFileManager defaultManager] isExecutableFileAtPath: helper])
    {
      if (error)
        *error = @"um-helper is missing from the application bundle.";
      return [NSArray array];
    }
  while ((o = [e nextObject]) != nil)
    [batch appendData: [o encoded]];
  if (mkdtemp(tmpl) == NULL)
    {
      if (error)
        *error = @"Cannot create a temporary directory.";
      return [NSArray array];
    }
  dir = [NSString stringWithUTF8String: tmpl];
  file = [dir stringByAppendingPathComponent: @"batch"];
  [batch writeToFile: file atomically: NO];
  chmod([file fileSystemRepresentation], 0600);

  for (attempt = 0; attempt < 3; attempt++)
    {
      argv = [NSMutableArray array];
      input = nil;
      switch (m)
        {
        case UMModeDirect:
          prog = helper;
          [argv addObjectsFromArray: [self helperArgs: file]];
          [argv removeObjectAtIndex: 0];
          break;
        case UMModeUnshare:
          prog = UMFindProgram(@"unshare");
          [argv addObject: @"-r"];
          [argv addObjectsFromArray: [self helperArgs: file]];
          break;
        case UMModePkexec:
          prog = UMFindProgram(@"pkexec");
          [argv addObjectsFromArray: [self helperArgs: file]];
          break;
        default:
          prog = UMFindProgram(@"sudo");
          if (password == nil && ![self sudoWorksWithoutPassword])
            {
              NSString *pw = [passwordProvider askPassword:
                @"UserManager needs your password (sudo) to change the system."];
              if (pw == nil)
                {
                  [[NSFileManager defaultManager] removeFileAtPath: dir handler: nil];
                  if (error)
                    *error = @"Cancelled.";
                  return [NSArray array];
                }
              ASSIGN(password, pw);
            }
          [argv addObjectsFromArray: [NSArray arrayWithObjects: @"-S", @"-p",
                                              @"[um-sudo-prompt]", @"--", nil]];
          [argv addObjectsFromArray: [self helperArgs: file]];
          if (password)
            input = utf8([password stringByAppendingString: @"\n"]);
          break;
        }
      if (prog == nil)
        {
          [[NSFileManager defaultManager] removeFileAtPath: dir handler: nil];
          if (error)
            *error = @"Neither sudo nor pkexec is available; run UserManager as root.";
          return [NSArray array];
        }
      out = UMRun(prog, argv, input, nil, &st, &err, 600);
      if (m == UMModeSudo && st != 0 && [out length] == 0
          && ([err rangeOfString: @"incorrect password"].location != NSNotFound
              || [err rangeOfString: @"Sorry, try again"].location != NSNotFound
              || [err rangeOfString: @"password is required"].location != NSNotFound))
        {
          [self forgetPassword];
          if (passwordProvider == nil)
            break;
          continue;   /* wrong password: ask again */
        }
      break;
    }
  [[NSFileManager defaultManager] removeFileAtPath: dir handler: nil];
  if (!rememberPassword)
    [self forgetPassword];

  results = [UMPrivilege parseReply: utf8(out) ops: ops];
  if (error && (st != 0 || [results count] < [ops count]))
    {
      UMResult *last = [results lastObject];
      NSString *msg;
      err = trimmed([err stringByReplacingOccurrencesOfString: @"[um-sudo-prompt]"
                                                   withString: @""]);
      if (last && last->status != 0)
        msg = [NSString stringWithFormat: @"%@\nfailed (status %d):\n%@",
                        [last->op commandLine], last->status,
                        trimmed(last->output)];
      else if (m == UMModePkexec && (st == 126 || st == 127))
        msg = [NSString stringWithFormat: @"pkexec: not authorized (%@).%@", err,
                        [err rangeOfString: @"agent"].location != NSNotFound
                        ? @"\nNo polkit authentication agent is running; "
                          @"choose sudo in Preferences." : @""];
      else
        msg = [err length] ? err : [NSString stringWithFormat:
                @"The helper failed (status %d).", st];
      *error = msg;
    }
  return results;
}

- (NSString *) outputOf: (UMOp *)op error: (NSString **)error
{
  NSArray *r = [self run: [NSArray arrayWithObject: op] error: error];
  UMResult *x = [r lastObject];
  if (x == nil || x->status != 0)
    return nil;
  return x->output;
}

- (void) dealloc
{
  RELEASE(helper);
  [self forgetPassword];
  [super dealloc];
}
@end
