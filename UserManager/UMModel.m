#import "UMModel.h"
#include <errno.h>
#include <time.h>

static NSString *root = @"/";

NSString *UMRoot(void) { return root; }

void UMSetRoot(NSString *r)
{
  if ([r length] == 0)
    r = @"/";
  while ([r length] > 1 && [r hasSuffix: @"/"])
    r = [r substringToIndex: [r length] - 1];
  ASSIGN(root, r);
}

BOOL UMIsPrefixed(void) { return ![root isEqualToString: @"/"]; }

NSString *UMPath(NSString *path)
{
  if (!UMIsPrefixed())
    return path;
  return [root stringByAppendingString: path];
}

NSString *UMReadFile(NSString *path, BOOL *denied)
{
  NSString *p = UMPath(path);
  NSData *d;
  NSString *s;
  if (denied)
    *denied = NO;
  if (![[NSFileManager defaultManager] fileExistsAtPath: p])
    return nil;
  d = [NSData dataWithContentsOfFile: p];
  if (d == nil)
    {
      if (denied)
        *denied = YES;
      return nil;
    }
  s = [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease];
  if (s == nil)
    s = [[[NSString alloc] initWithData: d encoding: NSISOLatin1StringEncoding] autorelease];
  return s;
}

BOOL UMFileExists(NSString *path)
{
  return [[NSFileManager defaultManager] fileExistsAtPath: UMPath(path)];
}

long UMToday(void)
{
  return (long)(time(NULL) / 86400);
}

NSString *UMDayString(long day)
{
  time_t t;
  struct tm tm;
  char buf[32];
  if (day < 0)
    return @"";
  t = (time_t)day * 86400;
  gmtime_r(&t, &tm);
  strftime(buf, sizeof buf, "%Y-%m-%d", &tm);
  return [NSString stringWithUTF8String: buf];
}

long UMDayFromString(NSString *s)
{
  int y, m, d;
  struct tm tm;
  s = [s stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
  if ([s length] == 0 || sscanf([s UTF8String], "%d-%d-%d", &y, &m, &d) != 3
      || m < 1 || m > 12 || d < 1 || d > 31 || y < 1970)
    return -1;
  memset(&tm, 0, sizeof tm);
  tm.tm_year = y - 1900;
  tm.tm_mon = m - 1;
  tm.tm_mday = d;
  return (long)(timegm(&tm) / 86400);
}

static long numField(NSArray *f, NSUInteger i)
{
  NSString *s;
  if (i >= [f count])
    return -1;
  s = [f objectAtIndex: i];
  if ([s length] == 0)
    return -1;
  return [s longLongValue];
}

static NSArray *lines(NSString *text)
{
  return [text componentsSeparatedByCharactersInSet:
                 [NSCharacterSet newlineCharacterSet]];
}

static NSMutableArray *commaList(NSString *s)
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [[s componentsSeparatedByString: @","] objectEnumerator];
  NSString *x;
  while ((x = [e nextObject]) != nil)
    {
      x = [x stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
      if ([x length])
        [a addObject: x];
    }
  return a;
}

/* ------------------------------------------------------------------ */

@implementation UMUser

+ (UMUser *) userWithPasswdLine: (NSString *)line
{
  NSArray *f = [line componentsSeparatedByString: @":"];
  UMUser *u;
  if ([f count] < 7 || [[f objectAtIndex: 0] length] == 0
      || [line hasPrefix: @"+"] || [line hasPrefix: @"-"])
    return nil;
  u = [[UMUser new] autorelease];
  u->name = [[f objectAtIndex: 0] copy];
  u->passwd = [[f objectAtIndex: 1] copy];
  u->uid = [[f objectAtIndex: 2] longLongValue];
  u->gid = [[f objectAtIndex: 3] longLongValue];
  u->gecos = [[f objectAtIndex: 4] copy];
  u->home = [[f objectAtIndex: 5] copy];
  u->shell = [[[f subarrayWithRange: NSMakeRange(6, [f count] - 6)]
                componentsJoinedByString: @":"] copy];
  return u;
}

- (id) init
{
  if ((self = [super init]) != nil)
    {
      name = @""; passwd = @"x"; gecos = @""; home = @""; shell = @"";
      hash = @"";
      lastChange = minDays = maxDays = warnDays = inactiveDays = expireDate = -1;
    }
  return self;
}

- (void) dealloc
{
  RELEASE(name); RELEASE(passwd); RELEASE(gecos); RELEASE(home);
  RELEASE(shell); RELEASE(hash);
  [super dealloc];
}

- (id) copyWithZone: (NSZone *)z
{
  UMUser *u = [[UMUser allocWithZone: z] init];
  ASSIGN(u->name, name); ASSIGN(u->passwd, passwd); ASSIGN(u->gecos, gecos);
  ASSIGN(u->home, home); ASSIGN(u->shell, shell); ASSIGN(u->hash, hash);
  u->uid = uid; u->gid = gid; u->hasShadow = hasShadow;
  u->lastChange = lastChange; u->minDays = minDays; u->maxDays = maxDays;
  u->warnDays = warnDays; u->inactiveDays = inactiveDays;
  u->expireDate = expireDate;
  return u;
}

- (NSString *) name { return name; }

- (NSArray *) gecosFields
{
  NSMutableArray *a = [[[gecos componentsSeparatedByString: @","] mutableCopy] autorelease];
  while ([a count] < 5)
    [a addObject: @""];
  if ([a count] > 5)
    {
      /* everything after the fourth comma is "other" */
      NSString *other = [[a subarrayWithRange: NSMakeRange(4, [a count] - 4)]
                          componentsJoinedByString: @","];
      [a removeObjectsInRange: NSMakeRange(4, [a count] - 4)];
      [a addObject: other];
    }
  return a;
}

+ (NSString *) gecosFromFields: (NSArray *)fields
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [fields objectEnumerator];
  NSString *s;
  NSUInteger i = 0;
  while ((s = [e nextObject]) != nil)
    {
      s = [s stringByReplacingOccurrencesOfString: @":" withString: @" "];
      s = [s stringByReplacingOccurrencesOfString: @"\n" withString: @" "];
      if (i++ < 4)
        s = [s stringByReplacingOccurrencesOfString: @"," withString: @" "];
      [a addObject: [s stringByTrimmingCharactersInSet:
                         [NSCharacterSet whitespaceCharacterSet]]];
    }
  while ([a count] && [[a lastObject] length] == 0)
    [a removeLastObject];
  return [a componentsJoinedByString: @","];
}

- (NSString *) fullName
{
  return [[self gecosFields] objectAtIndex: 0];
}

- (void) applyShadowLine: (NSArray *)f
{
  hasShadow = YES;
  ASSIGN(hash, [f count] > 1 ? [f objectAtIndex: 1] : @"");
  lastChange = numField(f, 2);
  minDays = numField(f, 3);
  maxDays = numField(f, 4);
  warnDays = numField(f, 5);
  inactiveDays = numField(f, 6);
  expireDate = numField(f, 7);
}

- (BOOL) isLocked
{
  return hasShadow && [hash hasPrefix: @"!"];
}

- (BOOL) hasEmptyPassword
{
  return hasShadow ? [hash length] == 0 : [passwd length] == 0;
}

- (BOOL) hasNoLoginPassword
{
  NSString *h = hash;
  if (!hasShadow)
    return NO;
  while ([h hasPrefix: @"!"])
    h = [h substringFromIndex: 1];
  return [h length] == 0 ? [hash length] > 0 : ([h isEqualToString: @"*"]
                                                || [h hasPrefix: @"*"]);
}

- (BOOL) isAccountExpired
{
  return expireDate >= 0 && UMToday() >= expireDate;
}

- (BOOL) isPasswordExpired
{
  return lastChange > 0 && maxDays >= 0 && maxDays < 99999
    && UMToday() > lastChange + maxDays;
}

- (BOOL) mustChangePassword
{
  return hasShadow && lastChange == 0;
}

- (BOOL) hasLoginShell
{
  NSString *b = [shell lastPathComponent];
  return [shell length] == 0 || !([b isEqualToString: @"nologin"]
                                  || [b isEqualToString: @"false"]);
}

- (NSString *) hashMethodName
{
  NSString *h = hash;
  if (!hasShadow)
    return @"";
  while ([h hasPrefix: @"!"])
    h = [h substringFromIndex: 1];
  if ([h length] == 0 || [h hasPrefix: @"*"])
    return @"none";
  if ([h hasPrefix: @"$y$"]) return @"yescrypt";
  if ([h hasPrefix: @"$gy$"]) return @"gost-yescrypt";
  if ([h hasPrefix: @"$7$"]) return @"scrypt";
  if ([h hasPrefix: @"$2"]) return @"bcrypt";
  if ([h hasPrefix: @"$6$"]) return @"SHA-512";
  if ([h hasPrefix: @"$5$"]) return @"SHA-256";
  if ([h hasPrefix: @"$1$"]) return @"MD5";
  if ([h length] == 13) return @"DES";
  return @"unknown";
}

- (NSString *) statusString
{
  NSMutableArray *a = [NSMutableArray array];
  if (!hasShadow)
    return [self hasLoginShell] ? @"" : @"no login shell";
  if ([self isAccountExpired])
    [a addObject: @"expired"];
  if ([self isLocked])
    [a addObject: @"locked"];
  else if ([self hasEmptyPassword])
    [a addObject: @"NO PASSWORD"];
  else if ([self hasNoLoginPassword])
    [a addObject: @"no password"];
  if ([self isPasswordExpired])
    [a addObject: @"password expired"];
  else if ([self mustChangePassword])
    [a addObject: @"must change"];
  if (![self hasLoginShell])
    [a addObject: @"nologin"];
  return [a count] ? [a componentsJoinedByString: @", "] : @"active";
}

- (NSString *) passwdLine
{
  return [NSString stringWithFormat: @"%@:%@:%ld:%ld:%@:%@:%@",
                   name, passwd, uid, gid, gecos, home, shell];
}

- (NSString *) description
{
  return [self passwdLine];
}

- (NSComparisonResult) compareByName: (UMUser *)o
{
  return [name compare: o->name];
}

- (NSComparisonResult) compareByUID: (UMUser *)o
{
  return uid < o->uid ? NSOrderedAscending : (uid > o->uid ? NSOrderedDescending : NSOrderedSame);
}
@end

/* ------------------------------------------------------------------ */

@implementation UMGroup

+ (UMGroup *) groupWithLine: (NSString *)line
{
  NSArray *f = [line componentsSeparatedByString: @":"];
  UMGroup *g;
  if ([f count] < 4 || [[f objectAtIndex: 0] length] == 0
      || [line hasPrefix: @"+"] || [line hasPrefix: @"-"])
    return nil;
  g = [[UMGroup new] autorelease];
  g->name = [[f objectAtIndex: 0] copy];
  g->passwd = [[f objectAtIndex: 1] copy];
  g->gid = [[f objectAtIndex: 2] longLongValue];
  g->members = [commaList([f objectAtIndex: 3]) retain];
  return g;
}

- (id) init
{
  if ((self = [super init]) != nil)
    {
      name = @""; passwd = @"x"; hash = @"";
      members = [NSMutableArray new];
      admins = [NSMutableArray new];
      shadowMembers = [NSMutableArray new];
    }
  return self;
}

- (void) dealloc
{
  RELEASE(name); RELEASE(passwd); RELEASE(hash);
  RELEASE(members); RELEASE(admins); RELEASE(shadowMembers);
  [super dealloc];
}

- (id) copyWithZone: (NSZone *)z
{
  UMGroup *g = [[UMGroup allocWithZone: z] init];
  ASSIGN(g->name, name); ASSIGN(g->passwd, passwd); ASSIGN(g->hash, hash);
  g->gid = gid; g->hasShadow = hasShadow;
  [g->members setArray: members];
  [g->admins setArray: admins];
  [g->shadowMembers setArray: shadowMembers];
  return g;
}

- (NSString *) name { return name; }

- (void) applyShadowLine: (NSArray *)f
{
  hasShadow = YES;
  ASSIGN(hash, [f count] > 1 ? [f objectAtIndex: 1] : @"");
  [admins setArray: commaList([f count] > 2 ? [f objectAtIndex: 2] : @"")];
  [shadowMembers setArray: commaList([f count] > 3 ? [f objectAtIndex: 3] : @"")];
}

- (BOOL) hasPassword
{
  NSString *h = hasShadow ? hash : passwd;
  return [h length] > 0 && ![h hasPrefix: @"!"] && ![h hasPrefix: @"*"]
    && ![h isEqualToString: @"x"];
}

- (NSString *) description
{
  return [NSString stringWithFormat: @"%@:%@:%ld:%@", name, passwd, gid,
                   [members componentsJoinedByString: @","]];
}

- (NSComparisonResult) compareByName: (UMGroup *)o
{
  return [name compare: o->name];
}

- (NSComparisonResult) compareByGID: (UMGroup *)o
{
  return gid < o->gid ? NSOrderedAscending : (gid > o->gid ? NSOrderedDescending : NSOrderedSame);
}
@end

/* ------------------------------------------------------------------ */

@implementation UMDatabase

- (id) init
{
  if ((self = [super init]) != nil)
    {
      users = [NSMutableArray new];
      groups = [NSMutableArray new];
      loginDefs = [NSMutableDictionary new];
      shells = [NSMutableArray new];
      unreadable = [NSMutableArray new];
    }
  return self;
}

- (void) dealloc
{
  RELEASE(users); RELEASE(groups); RELEASE(loginDefs); RELEASE(shells);
  RELEASE(unreadable);
  [super dealloc];
}

- (void) parsePasswd: (NSString *)passwdText group: (NSString *)groupText
{
  NSEnumerator *e;
  NSString *l;
  [users removeAllObjects];
  [groups removeAllObjects];
  shadowLoaded = gshadowLoaded = NO;
  e = [lines(passwdText) objectEnumerator];
  while ((l = [e nextObject]) != nil)
    {
      UMUser *u = [UMUser userWithPasswdLine: l];
      if (u)
        [users addObject: u];
    }
  e = [lines(groupText) objectEnumerator];
  while ((l = [e nextObject]) != nil)
    {
      UMGroup *g = [UMGroup groupWithLine: l];
      if (g)
        [groups addObject: g];
    }
}

- (void) parseShadow: (NSString *)text
{
  NSEnumerator *e = [lines(text) objectEnumerator];
  NSString *l;
  while ((l = [e nextObject]) != nil)
    {
      NSArray *f = [l componentsSeparatedByString: @":"];
      UMUser *u;
      if ([f count] < 2)
        continue;
      u = [self userNamed: [f objectAtIndex: 0]];
      [u applyShadowLine: f];
    }
  shadowLoaded = YES;
}

- (void) parseGShadow: (NSString *)text
{
  NSEnumerator *e = [lines(text) objectEnumerator];
  NSString *l;
  while ((l = [e nextObject]) != nil)
    {
      NSArray *f = [l componentsSeparatedByString: @":"];
      UMGroup *g;
      if ([f count] < 2)
        continue;
      g = [self groupNamed: [f objectAtIndex: 0]];
      [g applyShadowLine: f];
    }
  gshadowLoaded = YES;
}

+ (NSMutableDictionary *) parseLoginDefs: (NSString *)text
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  NSEnumerator *e = [lines(text) objectEnumerator];
  NSString *l;
  NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];
  while ((l = [e nextObject]) != nil)
    {
      NSRange r;
      l = [l stringByTrimmingCharactersInSet: ws];
      if ([l length] == 0 || [l hasPrefix: @"#"])
        continue;
      r = [l rangeOfCharacterFromSet: ws];
      if (r.location == NSNotFound)
        [d setObject: @"" forKey: l];
      else
        [d setObject: [[l substringFromIndex: r.location] stringByTrimmingCharactersInSet: ws]
              forKey: [l substringToIndex: r.location]];
    }
  return d;
}

- (void) reload
{
  BOOL denied;
  NSString *s;
  NSEnumerator *e;

  [unreadable removeAllObjects];
  [self parsePasswd: UMReadFile(@"/etc/passwd", NULL)
              group: UMReadFile(@"/etc/group", NULL)];
  s = UMReadFile(@"/etc/shadow", &denied);
  if (s)
    [self parseShadow: s];
  else if (denied)
    [unreadable addObject: @"/etc/shadow"];
  s = UMReadFile(@"/etc/gshadow", &denied);
  if (s)
    [self parseGShadow: s];
  else if (denied)
    [unreadable addObject: @"/etc/gshadow"];
  [loginDefs setDictionary: [UMDatabase parseLoginDefs: UMReadFile(@"/etc/login.defs", NULL)]];
  [shells removeAllObjects];
  e = [lines(UMReadFile(@"/etc/shells", NULL)) objectEnumerator];
  while ((s = [e nextObject]) != nil)
    {
      s = [s stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
      if ([s hasPrefix: @"/"] && ![shells containsObject: s])
        [shells addObject: s];
    }
}

- (UMUser *) userNamed: (NSString *)n
{
  NSEnumerator *e = [users objectEnumerator];
  UMUser *u;
  while ((u = [e nextObject]) != nil)
    if ([u->name isEqualToString: n])
      return u;
  return nil;
}

- (UMUser *) userWithUID: (long)uid
{
  NSEnumerator *e = [users objectEnumerator];
  UMUser *u;
  while ((u = [e nextObject]) != nil)
    if (u->uid == uid)
      return u;
  return nil;
}

- (UMGroup *) groupNamed: (NSString *)n
{
  NSEnumerator *e = [groups objectEnumerator];
  UMGroup *g;
  while ((g = [e nextObject]) != nil)
    if ([g->name isEqualToString: n])
      return g;
  return nil;
}

- (UMGroup *) groupWithGID: (long)gid
{
  NSEnumerator *e = [groups objectEnumerator];
  UMGroup *g;
  while ((g = [e nextObject]) != nil)
    if (g->gid == gid)
      return g;
  return nil;
}

- (NSString *) groupNameForGID: (long)gid
{
  UMGroup *g = [self groupWithGID: gid];
  return g ? g->name : [NSString stringWithFormat: @"%ld", gid];
}

- (NSArray *) groupNamesOfUser: (NSString *)user
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [groups objectEnumerator];
  UMGroup *g;
  while ((g = [e nextObject]) != nil)
    if ([g->members containsObject: user])
      [a addObject: g->name];
  return [a sortedArrayUsingSelector: @selector(compare:)];
}

- (NSArray *) usersWithPrimaryGroup: (UMGroup *)g
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [users objectEnumerator];
  UMUser *u;
  while ((u = [e nextObject]) != nil)
    if (u->gid == g->gid)
      [a addObject: u->name];
  return a;
}

- (NSArray *) userNames
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [users objectEnumerator];
  UMUser *u;
  while ((u = [e nextObject]) != nil)
    [a addObject: u->name];
  return a;
}

- (NSArray *) groupNames
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [groups objectEnumerator];
  UMGroup *g;
  while ((g = [e nextObject]) != nil)
    [a addObject: g->name];
  return a;
}

- (long) loginDefsLong: (NSString *)key default: (long)d
{
  NSString *v = [loginDefs objectForKey: key];
  if ([v length] == 0)
    return d;
  return strtol([v UTF8String], NULL, 0);
}

- (long) uidMin { return [self loginDefsLong: @"UID_MIN" default: 1000]; }
- (long) uidMax { return [self loginDefsLong: @"UID_MAX" default: 60000]; }
- (long) gidMin { return [self loginDefsLong: @"GID_MIN" default: 1000]; }
- (long) gidMax { return [self loginDefsLong: @"GID_MAX" default: 60000]; }

- (BOOL) isSystemUser: (UMUser *)u
{
  return u->uid < [self uidMin] || u->uid > [self uidMax];
}

- (BOOL) isSystemGroup: (UMGroup *)g
{
  return g->gid < [self gidMin] || g->gid > [self gidMax];
}

- (long) nextFreeUID: (BOOL)system
{
  long id;
  if (system)
    {
      long lo = [self loginDefsLong: @"SYS_UID_MIN" default: 100];
      long hi = [self loginDefsLong: @"SYS_UID_MAX" default: [self uidMin] - 1];
      for (id = hi; id >= lo; id--)   /* useradd -r counts down */
        if (![self userWithUID: id])
          return id;
      return -1;
    }
  for (id = [self uidMin]; id <= [self uidMax]; id++)
    if (![self userWithUID: id] && ![self groupWithGID: id])
      return id;
  for (id = [self uidMin]; id <= [self uidMax]; id++)
    if (![self userWithUID: id])
      return id;
  return -1;
}

- (long) nextFreeGID: (BOOL)system
{
  long id;
  if (system)
    {
      long lo = [self loginDefsLong: @"SYS_GID_MIN" default: 100];
      long hi = [self loginDefsLong: @"SYS_GID_MAX" default: [self gidMin] - 1];
      for (id = hi; id >= lo; id--)
        if (![self groupWithGID: id])
          return id;
      return -1;
    }
  for (id = [self gidMin]; id <= [self gidMax]; id++)
    if (![self groupWithGID: id])
      return id;
  return -1;
}

- (NSArray *) shellChoices
{
  NSMutableArray *a = [NSMutableArray arrayWithArray: shells];
  NSEnumerator *e = [[NSArray arrayWithObjects: @"/usr/sbin/nologin",
                              @"/bin/false", nil] objectEnumerator];
  NSString *s;
  while ((s = [e nextObject]) != nil)
    if (![a containsObject: s])
      [a addObject: s];
  return a;
}
@end

BOOL UMValidName(NSString *n)
{
  NSCharacterSet *ok = [NSCharacterSet characterSetWithCharactersInString:
    @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-$"];
  NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
  NSRange dollar;
  if ([n length] == 0 || [n length] > 32 || [n hasPrefix: @"-"]
      || [n isEqualToString: @"."] || [n isEqualToString: @".."])
    return NO;
  if ([[n stringByTrimmingCharactersInSet: ok] length] != 0)
    return NO;
  if ([[n stringByTrimmingCharactersInSet: digits] length] == 0)
    return NO;
  dollar = [n rangeOfString: @"$"];
  if (dollar.location != NSNotFound && dollar.location != [n length] - 1)
    return NO;
  return YES;
}
