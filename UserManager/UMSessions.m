#import "UMSessions.h"
#import "UMTask.h"
#include <sys/stat.h>
#include <time.h>
#include <utmpx.h>
#include <errno.h>

NSArray *UMParseWho(NSString *text);

@implementation UMSession
- (id) init
{
  if ((self = [super init]) != nil)
    {
      user = @""; tty = @""; host = @""; login = @""; logout = @""; length = @"";
      idleSeconds = -1;
    }
  return self;
}
- (void) dealloc
{
  RELEASE(user); RELEASE(tty); RELEASE(host); RELEASE(login);
  RELEASE(logout); RELEASE(length); RELEASE(loginDate);
  [super dealloc];
}
@end

static NSString *str(const char *s, size_t max)
{
  char buf[512];
  size_t n = strnlen(s, max);
  if (n >= sizeof buf)
    n = sizeof buf - 1;
  memcpy(buf, s, n);
  buf[n] = 0;
  return [NSString stringWithUTF8String: buf] ?: @"";
}

static NSString *fmtTime(time_t t, const char *fmt)
{
  char buf[64];
  struct tm tm;
  localtime_r(&t, &tm);
  strftime(buf, sizeof buf, fmt, &tm);
  return [NSString stringWithUTF8String: buf];
}

NSArray *UMCurrentSessions(void)
{
  NSMutableArray *a = [NSMutableArray array];
  struct utmpx *u;
  time_t now = time(NULL);
  setutxent();
  while ((u = getutxent()) != NULL)
    {
      UMSession *s;
      struct stat st;
      char dev[64];
      if (u->ut_type != USER_PROCESS)
        continue;
      s = [[UMSession new] autorelease];
      ASSIGN(s->user, str(u->ut_user, sizeof u->ut_user));
      ASSIGN(s->tty, str(u->ut_line, sizeof u->ut_line));
      ASSIGN(s->host, str(u->ut_host, sizeof u->ut_host));
      ASSIGN(s->login, fmtTime(u->ut_tv.tv_sec, "%Y-%m-%d %H:%M"));
      ASSIGN(s->loginDate, [NSDate dateWithTimeIntervalSince1970: u->ut_tv.tv_sec]);
      s->pid = u->ut_pid;
      snprintf(dev, sizeof dev, "/dev/%s", [s->tty UTF8String]);
      if ([s->tty length] && stat(dev, &st) == 0)
        s->idleSeconds = now > st.st_atime ? now - st.st_atime : 0;
      [a addObject: s];
    }
  endutxent();
  if ([a count] == 0)
    {
      /* Debian 13 has no /var/run/utmp; who(1) asks systemd-logind */
      NSString *who = UMFindProgram(@"who");
      int st;
      if (who)
        [a addObjectsFromArray: UMParseWho(UMRun(who, [NSArray arrayWithObject: @"-u"],
                                                 nil, nil, &st, NULL, 10))];
    }
  return a;
}

/* "who -u":  NAME LINE YYYY-MM-DD HH:MM IDLE PID [(HOST)] */
NSArray *UMParseWho(NSString *text)
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [[text componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *l;
  NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];
  while ((l = [e nextObject]) != nil)
    {
      NSMutableArray *f = [NSMutableArray arrayWithArray: [l componentsSeparatedByCharactersInSet: ws]];
      UMSession *s;
      NSString *idle;
      [f removeObject: @""];
      if ([f count] < 6)
        continue;
      s = [[UMSession new] autorelease];
      ASSIGN(s->user, [f objectAtIndex: 0]);
      ASSIGN(s->tty, [f objectAtIndex: 1]);
      ASSIGN(s->login, ([NSString stringWithFormat: @"%@ %@", [f objectAtIndex: 2], [f objectAtIndex: 3]]));
      idle = [f objectAtIndex: 4];
      if ([idle isEqualToString: @"."])
        s->idleSeconds = 0;
      else if ([idle isEqualToString: @"old"])
        s->idleSeconds = 86400;
      else if ([idle rangeOfString: @":"].location != NSNotFound)
        s->idleSeconds = [[[idle componentsSeparatedByString: @":"] objectAtIndex: 0] intValue] * 3600
          + [[[idle componentsSeparatedByString: @":"] objectAtIndex: 1] intValue] * 60;
      s->pid = [[f objectAtIndex: 5] intValue];
      if ([f count] > 6)
        {
          NSString *h = [[f subarrayWithRange: NSMakeRange(6, [f count] - 6)] componentsJoinedByString: @" "];
          if ([h hasPrefix: @"("] && [h hasSuffix: @")"])
            h = [h substringWithRange: NSMakeRange(1, [h length] - 2)];
          ASSIGN(s->host, h);
        }
      [a addObject: s];
    }
  return a;
}

NSString *UMIdleString(long t)
{
  if (t < 0)
    return @"";
  if (t < 60)
    return @"";
  if (t < 3600)
    return [NSString stringWithFormat: @"%ld min", t / 60];
  if (t < 86400)
    return [NSString stringWithFormat: @"%ld:%02ld", t / 3600, (t % 3600) / 60];
  return t >= 172800 ? [NSString stringWithFormat: @"%ld days", t / 86400] : @"1 day";
}

static NSString *isoToDisplay(NSString *iso)
{
  /* 2026-12-18T19:52:37+0100 -> 2026-12-18 19:52 */
  if ([iso length] >= 16 && [iso characterAtIndex: 10] == 'T')
    return [NSString stringWithFormat: @"%@ %@", [iso substringToIndex: 10],
                     [iso substringWithRange: NSMakeRange(11, 5)]];
  return iso;
}

NSArray *UMParseLastJSON(NSString *json)
{
  NSMutableArray *a = [NSMutableArray array];
  NSData *d = [json dataUsingEncoding: NSUTF8StringEncoding];
  id root = d ? [NSJSONSerialization JSONObjectWithData: d options: 0 error: NULL] : nil;
  NSEnumerator *e;
  NSDictionary *x;
  if (![root isKindOfClass: [NSDictionary class]])
    return nil;
  e = [[root objectForKey: @"entries"] objectEnumerator];
  while ((x = [e nextObject]) != nil)
    {
      UMSession *s;
      id v;
      if (![x isKindOfClass: [NSDictionary class]])
        continue;
      s = [[UMSession new] autorelease];
#define F(field, key) v = [x objectForKey: key]; \
      if ([v isKindOfClass: [NSString class]]) ASSIGN(s->field, v);
      F(user, @"user");
      F(tty, @"tty");
      F(host, @"hostname");
      F(login, @"login");
      F(logout, @"logout");
      F(length, @"length");
#undef F
      ASSIGN(s->login, isoToDisplay(s->login));
      ASSIGN(s->logout, isoToDisplay(s->logout));
      if ([s->user isEqualToString: @"reboot"] || [s->user isEqualToString: @"shutdown"])
        ASSIGN(s->tty, @"system");
      [a addObject: s];
    }
  return a;
}

/* util-linux/wtmpdb "last --time-format iso" text:
 * user tty [host] START - END|still logged in|crash|down|gone ... (LEN) */
NSArray *UMParseLastText(NSString *text)
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [[text componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *l;
  NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];
  while ((l = [e nextObject]) != nil)
    {
      NSMutableArray *f;
      NSUInteger i, start = NSNotFound;
      UMSession *s;
      if ([l length] == 0 || [l hasPrefix: @"wtmp"])
        continue;
      f = [NSMutableArray arrayWithArray: [l componentsSeparatedByCharactersInSet: ws]];
      [f removeObject: @""];
      for (i = 1; i < [f count]; i++)
        {
          NSString *t = [f objectAtIndex: i];
          if ([t length] >= 19 && [t characterAtIndex: 4] == '-' && [t characterAtIndex: 10] == 'T')
            {
              start = i;
              break;
            }
        }
      if (start == NSNotFound || start < 2)
        continue;
      s = [[UMSession new] autorelease];
      ASSIGN(s->user, [f objectAtIndex: 0]);
      if ([s->user isEqualToString: @"reboot"])
        {
          ASSIGN(s->tty, @"system");
          ASSIGN(s->host, start > 3 ? [f objectAtIndex: 3] : @"");
        }
      else
        {
          ASSIGN(s->tty, [f objectAtIndex: 1]);
          ASSIGN(s->host, start > 2 ? [[f subarrayWithRange: NSMakeRange(2, start - 2)]
                                        componentsJoinedByString: @" "] : @"");
        }
      ASSIGN(s->login, isoToDisplay([f objectAtIndex: start]));
      if ([f count] > start + 2)
        {
          NSArray *rest = [f subarrayWithRange: NSMakeRange(start + 2, [f count] - start - 2)];
          NSString *last = [rest lastObject];
          if ([last hasPrefix: @"("] && [last hasSuffix: @")"])
            {
              ASSIGN(s->length, [last substringWithRange: NSMakeRange(1, [last length] - 2)]);
              rest = [rest subarrayWithRange: NSMakeRange(0, [rest count] - 1)];
            }
          ASSIGN(s->logout, isoToDisplay([rest componentsJoinedByString: @" "]));
        }
      [a addObject: s];
    }
  return a;
}

NSArray *UMLoginHistory(NSString *user, int limit)
{
  NSString *last = UMFindProgram(@"last"), *outText;
  NSMutableArray *args = [NSMutableArray array];
  NSArray *r = nil;
  int st;
  if (last == nil || UMIsPrefixed())
    return [NSArray array];
  if (limit > 0)
    [args addObject: @"-n"], [args addObject: [NSString stringWithFormat: @"%d", limit]];
  [args addObjectsFromArray: [NSArray arrayWithObjects: @"-w", @"-x", @"--time-format", @"iso", nil]];
  /* wtmpdb's last has JSON output */
  outText = UMRun(last, [[NSArray arrayWithObject: @"-j"] arrayByAddingObjectsFromArray:
                                     user ? [args arrayByAddingObject: user] : args],
                  nil, nil, &st, NULL, 20);
  if (st == 0)
    r = UMParseLastJSON(outText);
  if (r == nil)
    {
      outText = UMRun(last, user ? [args arrayByAddingObject: user] : args,
                      nil, nil, &st, NULL, 20);
      r = UMParseLastText(outText);
    }
  return r ? r : [NSArray array];
}

NSDictionary *UMLastLogins(void)
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  NSEnumerator *e = [UMLoginHistory(nil, 0) reverseObjectEnumerator];
  UMSession *s;
  /* oldest first, so newer entries overwrite */
  while ((s = [e nextObject]) != nil)
    if (![s->tty isEqualToString: @"system"])
      [d setObject: s->login forKey: s->user];
  return d;
}

/* ------------------------------------------------------------------ */

NSArray *UMFingerFileNames(void)
{
  return [NSArray arrayWithObjects: @".plan", @".project", @".pgpkey",
                  @".forward", @".nofinger", @".hushlogin", nil];
}

NSDictionary *UMReadFingerFiles(UMUser *u)
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  NSEnumerator *e = [UMFingerFileNames() objectEnumerator];
  NSString *n;
  NSFileManager *fm = [NSFileManager defaultManager];
  while ((n = [e nextObject]) != nil)
    {
      NSString *p = UMPath([u->home stringByAppendingPathComponent: n]);
      NSString *t;
      struct stat st;
      if (stat([p fileSystemRepresentation], &st) < 0)
        {
          if (errno == EACCES)
            [d setObject: [NSNull null] forKey: n];
          continue;
        }
      if (!S_ISREG(st.st_mode))
        continue;
      t = [NSString stringWithContentsOfFile: p];
      if (t == nil && st.st_size > 0)
        [d setObject: [fm isReadableFileAtPath: p] ? (id)@"" : (id)[NSNull null]
              forKey: n];
      else
        [d setObject: t ? t : @"" forKey: n];
    }
  return d;
}

static NSString *mailStatus(UMUser *u)
{
  NSString *p = UMPath([@"/var/mail" stringByAppendingPathComponent: u->name]);
  struct stat st;
  if (stat([p fileSystemRepresentation], &st) < 0 || st.st_size == 0)
    return @"No mail.";
  if (st.st_mtime > st.st_atime)
    return [NSString stringWithFormat: @"New mail received %@\n     Unread since %@",
                     fmtTime(st.st_mtime, "%a %b %e %H:%M %Y (%Z)"),
                     fmtTime(st.st_atime, "%a %b %e %H:%M %Y (%Z)")];
  return [NSString stringWithFormat: @"Mail last read %@",
                   fmtTime(st.st_atime, "%a %b %e %H:%M %Y (%Z)")];
}

static void fileSection(NSMutableString *s, NSDictionary *files, NSString *key,
                        NSString *title, NSString *none)
{
  id t = [files objectForKey: key];
  if (t == [NSNull null])
    [s appendFormat: @"%@ (not readable)\n", title];
  else if (t)
    {
      [s appendFormat: @"%@:\n%@", title, t];
      if (![t hasSuffix: @"\n"])
        [s appendString: @"\n"];
    }
  else if (none)
    [s appendFormat: @"%@\n", none];
}

NSString *UMFingerReport(UMUser *u, NSArray *sessions, NSDictionary *files)
{
  NSMutableString *s = [NSMutableString string];
  NSArray *g = [u gecosFields];
  NSString *office = [g objectAtIndex: 1], *wphone = [g objectAtIndex: 2];
  NSString *hphone = [g objectAtIndex: 3];
  NSEnumerator *e;
  UMSession *x;
  BOOL on = NO;

  [s appendFormat: @"Login: %-24@ Name: %@\n", u->name, [u fullName]];
  [s appendFormat: @"Directory: %-20@ Shell: %@\n", u->home, u->shell];
  if ([office length] || [wphone length])
    {
      NSString *o = [office length] && [wphone length]
        ? [NSString stringWithFormat: @"%@, %@", office, wphone]
        : ([office length] ? office : wphone);
      if ([hphone length])
        [s appendFormat: @"Office: %-27@ Home Phone: %@\n", o, hphone];
      else
        [s appendFormat: @"Office: %@\n", o];
    }
  else if ([hphone length])
    [s appendFormat: @"Home Phone: %@\n", hphone];
  if ([[g objectAtIndex: 4] length])
    [s appendFormat: @"Other: %@\n", [g objectAtIndex: 4]];
  e = [sessions objectEnumerator];
  while ((x = [e nextObject]) != nil)
    {
      if (![x->user isEqualToString: u->name])
        continue;
      on = YES;
      [s appendFormat: @"On since %@ on %@", x->login, x->tty];
      if ([x->host length])
        [s appendFormat: @" from %@", x->host];
      [s appendString: @"\n"];
      if (x->idleSeconds >= 60)
        [s appendFormat: @"   %@ idle\n", UMIdleString(x->idleSeconds)];
    }
  if (!on)
    [s appendString: @"Not logged in.\n"];
  [s appendFormat: @"%@\n", mailStatus(u)];
  if ([files objectForKey: @".forward"] && [files objectForKey: @".forward"] != [NSNull null])
    [s appendFormat: @"Mail forwarded to %@",
       [[files objectForKey: @".forward"] hasSuffix: @"\n"]
       ? [files objectForKey: @".forward"]
       : [[files objectForKey: @".forward"] stringByAppendingString: @"\n"]];
  fileSection(s, files, @".pgpkey", @"PGP key", nil);
  fileSection(s, files, @".project", @"Project", nil);
  fileSection(s, files, @".plan", @"Plan", @"No Plan.");
  if ([files objectForKey: @".nofinger"])
    [s appendString: @"\n(~/.nofinger exists: finger hides this user from remote queries.)\n"];
  return s;
}
