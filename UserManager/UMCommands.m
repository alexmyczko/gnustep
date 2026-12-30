#import "UMCommands.h"
#import "UMCrypt.h"
#import "UMFiles.h"
#import "UMPrivilege.h"

@implementation UMUserSpec
+ (UMUserSpec *) specForUser: (UMUser *)u db: (UMDatabase *)db
{
  UMUserSpec *s = [[UMUserSpec new] autorelease];
  s->user = [u copy];
  s->groups = [[db groupNamesOfUser: u->name] retain];
  s->lockState = -1;
  s->hashPrefix = @"";
  s->fingerFiles = [NSMutableDictionary new];
  return s;
}
- (void) dealloc
{
  RELEASE(user); RELEASE(groups); RELEASE(password); RELEASE(hashPrefix);
  RELEASE(presetHash); RELEASE(skel); RELEASE(ftpDenied); RELEASE(cronAllowed);
  RELEASE(atAllowed); RELEASE(hushLogin); RELEASE(noFinger);
  RELEASE(fingerFiles); RELEASE(crontab);
  [super dealloc];
}
@end

@implementation UMAccessFiles
+ (UMAccessFiles *) current
{
  UMAccessFiles *a = [[UMAccessFiles new] autorelease];
  a->ftpusers = [UMReadFile(@"/etc/ftpusers", NULL) retain];
  a->cronAllow = [UMReadFile(@"/etc/cron.allow", NULL) retain];
  a->cronDeny = [UMReadFile(@"/etc/cron.deny", NULL) retain];
  a->atAllow = [UMReadFile(@"/etc/at.allow", NULL) retain];
  a->atDeny = [UMReadFile(@"/etc/at.deny", NULL) retain];
  return a;
}
- (void) dealloc
{
  RELEASE(ftpusers); RELEASE(cronAllow); RELEASE(cronDeny);
  RELEASE(atAllow); RELEASE(atDeny);
  [super dealloc];
}
@end

@implementation UMGroupSpec
- (id) init
{
  if ((self = [super init]) != nil)
    {
      gid = -1;
      members = [NSArray new];
      admins = [NSArray new];
      hashPrefix = @"";
    }
  return self;
}
- (void) dealloc
{
  RELEASE(name); RELEASE(members); RELEASE(admins); RELEASE(password);
  RELEASE(hashPrefix); RELEASE(presetHash);
  [super dealloc];
}
@end

static NSString *num(long n)
{
  return [NSString stringWithFormat: @"%ld", n];
}

static NSString *joined(NSArray *a)
{
  return [a componentsJoinedByString: @","];
}

static BOOL sameSet(NSArray *a, NSArray *b)
{
  return [[NSSet setWithArray: a] isEqualToSet: [NSSet setWithArray: b]];
}

/* ---- the edited text of the access lists, written once at the end ---- */

@interface UMListEdit : NSObject
{
@public
  NSMutableDictionary *texts, *orig;
}
- (id) initWith: (UMAccessFiles *)af;
- (NSString *) text: (NSString *)path;
- (void) set: (NSString *)path text: (NSString *)t;
- (void) rename: (NSString *)old to: (NSString *)new;
- (void) setAccess: (NSString *)base user: (NSString *)u allowed: (BOOL)allowed;
- (void) forget: (NSString *)u;
- (void) addOpsTo: (NSMutableArray *)ops;
@end

@implementation UMListEdit
static NSArray *listPaths(void)
{
  return [NSArray arrayWithObjects: @"/etc/ftpusers", @"/etc/cron.allow",
                  @"/etc/cron.deny", @"/etc/at.allow", @"/etc/at.deny", nil];
}
- (id) initWith: (UMAccessFiles *)af
{
  if ((self = [super init]) != nil)
    {
      id n = [NSNull null];
      texts = [[NSMutableDictionary alloc] initWithObjectsAndKeys:
        af->ftpusers ? (id)af->ftpusers : n, @"/etc/ftpusers",
        af->cronAllow ? (id)af->cronAllow : n, @"/etc/cron.allow",
        af->cronDeny ? (id)af->cronDeny : n, @"/etc/cron.deny",
        af->atAllow ? (id)af->atAllow : n, @"/etc/at.allow",
        af->atDeny ? (id)af->atDeny : n, @"/etc/at.deny", nil];
      orig = [texts mutableCopy];
    }
  return self;
}
- (void) dealloc
{
  RELEASE(texts); RELEASE(orig);
  [super dealloc];
}
- (NSString *) text: (NSString *)path
{
  id t = [texts objectForKey: path];
  return t == [NSNull null] ? nil : t;
}
- (void) set: (NSString *)path text: (NSString *)t
{
  [texts setObject: t forKey: path];
}
- (void) rename: (NSString *)old to: (NSString *)new
{
  NSEnumerator *e = [listPaths() objectEnumerator];
  NSString *p;
  while ((p = [e nextObject]) != nil)
    {
      NSString *t = [self text: p];
      NSMutableArray *a;
      NSUInteger i;
      if (t == nil || (i = [(a = [[UMListEntries(t) mutableCopy] autorelease])
                               indexOfObject: old]) == NSNotFound)
        continue;
      [a replaceObjectAtIndex: i withObject: new];
      /* replace in place: drop old, append new would reorder; rebuild */
      t = [t stringByReplacingOccurrencesOfString:
               [NSString stringWithFormat: @"\n%@\n", old]
                                       withString: [NSString stringWithFormat: @"\n%@\n", new]];
      if ([t hasPrefix: [old stringByAppendingString: @"\n"]])
        t = [new stringByAppendingString: [t substringFromIndex: [old length]]];
      [self set: p text: UMListText(t, a, nil)];
    }
}
- (void) setAccess: (NSString *)base user: (NSString *)u allowed: (BOOL)allowed
{
  NSString *ap = [NSString stringWithFormat: @"/etc/%@.allow", base];
  NSString *dp = [NSString stringWithFormat: @"/etc/%@.deny", base];
  NSString *at = [self text: ap], *dt = [self text: dp];
  if (UMUserMayUse(u, at, dt) == allowed)
    return;
  if (at)
    [self set: ap text: UMListTextSetting(at, u, allowed, UMSpecialFileForPath(ap)->header)];
  else
    [self set: dp text: UMListTextSetting(dt, u, !allowed, UMSpecialFileForPath(dp)->header)];
}
- (void) forget: (NSString *)u
{
  NSEnumerator *e = [listPaths() objectEnumerator];
  NSString *p;
  while ((p = [e nextObject]) != nil)
    {
      NSString *t = [self text: p];
      if (t && [UMListEntries(t) containsObject: u])
        [self set: p text: UMListTextSetting(t, u, NO, nil)];
    }
}
- (void) addOpsTo: (NSMutableArray *)ops
{
  NSEnumerator *e = [listPaths() objectEnumerator];
  NSString *p;
  while ((p = [e nextObject]) != nil)
    {
      id now = [texts objectForKey: p], was = [orig objectForKey: p];
      if (![now isEqual: was] && now != [NSNull null])
        [ops addObject: [UMOp write: p text: now mode: @"644"]];
    }
}
@end

/* ------------------------------------------------------------------ */

static void addPasswordOps(NSMutableArray *ops, UMUserSpec *s, NSString *n)
{
  NSString *hash = s->presetHash;
  if (s->emptyPassword)
    {
      [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"usermod", @"-p", @"", n, nil]]];
      return;
    }
  if (hash == nil && s->password)
    hash = UMHashPassword(s->password, s->hashPrefix);
  if (hash)
    [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"chpasswd", @"-e", nil]
                         input: [NSString stringWithFormat: @"%@:%@\n", n, hash]
                        secret: YES]];
}

static void addFileOps(NSMutableArray *ops, UMUserSpec *s, NSString *n,
                       UMListEdit *le, UMAccessFiles *af)
{
  NSEnumerator *e;
  NSString *k;
  if (s->ftpDenied)
    {
      NSString *t = [le text: @"/etc/ftpusers"];
      BOOL listed = [UMListEntries(t) containsObject: n];
      if (listed != [s->ftpDenied boolValue])
        [le set: @"/etc/ftpusers"
           text: UMListTextSetting(t, n, [s->ftpDenied boolValue],
                                   UMSpecialFileForPath(@"/etc/ftpusers")->header)];
    }
  if (s->cronAllowed)
    [le setAccess: @"cron" user: n allowed: [s->cronAllowed boolValue]];
  if (s->atAllowed)
    [le setAccess: @"at" user: n allowed: [s->atAllowed boolValue]];
  [le addOpsTo: ops];
  if (s->hushLogin)
    [ops addObject: [UMOp userFile: n name: @".hushlogin"
                              text: [s->hushLogin boolValue] ? @"" : nil]];
  if (s->noFinger)
    [ops addObject: [UMOp userFile: n name: @".nofinger"
                              text: [s->noFinger boolValue] ? @"" : nil]];
  e = [[[s->fingerFiles allKeys] sortedArrayUsingSelector: @selector(compare:)]
        objectEnumerator];
  while ((k = [e nextObject]) != nil)
    {
      NSString *t = [s->fingerFiles objectForKey: k];
      if ([t length] && ![t hasSuffix: @"\n"])
        t = [t stringByAppendingString: @"\n"];
      [ops addObject: [UMOp userFile: n name: k text: [t length] ? t : nil]];
    }
  if (s->crontab)
    {
      NSString *t = s->crontab;
      if ([t length] && ![t hasSuffix: @"\n"])
        t = [t stringByAppendingString: @"\n"];
      [ops addObject: [UMOp crontab: n text: [t length] ? t : nil]];
    }
}

static void addChage(NSMutableArray *ops, NSString *n, NSArray *flags)
{
  NSMutableArray *a;
  if ([flags count] == 0)
    return;
  a = [NSMutableArray arrayWithObject: @"chage"];
  [a addObjectsFromArray: flags];
  [a addObject: n];
  [ops addObject: [UMOp exec: a]];
}

NSArray *UMOpsCreateUser(UMUserSpec *s, UMDatabase *db, UMAccessFiles *af)
{
  NSMutableArray *ops = [NSMutableArray array], *a, *ch = [NSMutableArray array];
  UMUser *u = s->user;
  NSString *n = u->name;
  UMListEdit *le = [[[UMListEdit alloc] initWith: af] autorelease];

  a = [NSMutableArray arrayWithObject: @"useradd"];
  if (s->systemAccount)
    [a addObject: @"-r"];
  if (u->uid >= 0)
    [a addObject: @"-u"], [a addObject: num(u->uid)];
  if (s->userGroup)
    [a addObject: @"-U"];
  else
    [a addObject: @"-N"], [a addObject: @"-g"], [a addObject: [db groupNameForGID: u->gid]];
  if ([s->groups count])
    [a addObject: @"-G"], [a addObject: joined(s->groups)];
  if ([u->gecos length])
    [a addObject: @"-c"], [a addObject: u->gecos];
  if ([u->home length])
    [a addObject: @"-d"], [a addObject: u->home];
  if (s->createHome)
    {
      [a addObject: @"-m"];
      if ([s->skel length] && ![s->skel isEqualToString: @"/etc/skel"])
        [a addObject: @"-k"], [a addObject: s->skel];
    }
  else
    [a addObject: @"-M"];
  if ([u->shell length])
    [a addObject: @"-s"], [a addObject: u->shell];
  if (u->expireDate >= 0)
    [a addObject: @"-e"], [a addObject: UMDayString(u->expireDate)];
  if (u->inactiveDays >= 0)
    [a addObject: @"-f"], [a addObject: num(u->inactiveDays)];
  [a addObject: n];
  [ops addObject: [UMOp exec: a]];

  addPasswordOps(ops, s, n);
  if (u->minDays >= 0 && u->minDays != [db loginDefsLong: @"PASS_MIN_DAYS" default: 0])
    [ch addObject: @"-m"], [ch addObject: num(u->minDays)];
  if (u->maxDays >= 0 && u->maxDays != [db loginDefsLong: @"PASS_MAX_DAYS" default: 99999])
    [ch addObject: @"-M"], [ch addObject: num(u->maxDays)];
  if (u->warnDays >= 0 && u->warnDays != [db loginDefsLong: @"PASS_WARN_AGE" default: 7])
    [ch addObject: @"-W"], [ch addObject: num(u->warnDays)];
  if (s->forceChange)
    [ch addObject: @"-d"], [ch addObject: @"0"];
  addChage(ops, n, ch);
  if (s->lockState == 1 && (s->password || s->presetHash))
    [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"usermod", @"-L", n, nil]]];
  addFileOps(ops, s, n, le, af);
  return ops;
}

NSArray *UMOpsModifyUser(UMUser *old, UMUserSpec *s, UMDatabase *db,
                         UMAccessFiles *af)
{
  NSMutableArray *ops = [NSMutableArray array], *a, *ch = [NSMutableArray array];
  UMUser *u = s->user;
  NSString *n = u->name;
  UMListEdit *le = [[[UMListEdit alloc] initWith: af] autorelease];
  BOOL renamed = ![old->name isEqualToString: n];
  BOOL newPassword = s->password || s->presetHash || s->emptyPassword;

  /* the old crontab must go while the old name still exists */
  if (renamed && s->crontab)
    [ops addObject: [UMOp crontab: old->name text: nil]];
  a = [NSMutableArray arrayWithObject: @"usermod"];
  if (renamed)
    [a addObject: @"-l"], [a addObject: n];
  if (u->uid != old->uid)
    [a addObject: @"-u"], [a addObject: num(u->uid)];
  if (u->gid != old->gid)
    [a addObject: @"-g"], [a addObject: num(u->gid)];
  if (s->groups && !sameSet(s->groups, [db groupNamesOfUser: old->name]))
    [a addObject: @"-G"], [a addObject: joined(s->groups)];
  if (![u->gecos isEqualToString: old->gecos])
    [a addObject: @"-c"], [a addObject: u->gecos];
  if (![u->home isEqualToString: old->home])
    {
      [a addObject: @"-d"], [a addObject: u->home];
      if (s->moveHome)
        [a addObject: @"-m"];
    }
  if (![u->shell isEqualToString: old->shell])
    [a addObject: @"-s"], [a addObject: u->shell];
  if ([a count] > 1)
    {
      [a addObject: old->name];
      [ops addObject: [UMOp exec: a]];
    }
  if (renamed && s->renameGroup)
    {
      UMGroup *g = [db groupWithGID: old->gid];
      if (g && [g->name isEqualToString: old->name] && ![db groupNamed: n])
        [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"groupmod", @"-n",
                                             n, old->name, nil]]];
    }

  addPasswordOps(ops, s, n);

  if (u->minDays != old->minDays)
    [ch addObject: @"-m"], [ch addObject: num(u->minDays)];
  if (u->maxDays != old->maxDays)
    [ch addObject: @"-M"], [ch addObject: num(u->maxDays)];
  if (u->warnDays != old->warnDays)
    [ch addObject: @"-W"], [ch addObject: num(u->warnDays)];
  if (u->inactiveDays != old->inactiveDays)
    [ch addObject: @"-I"], [ch addObject: num(u->inactiveDays)];
  if (u->expireDate != old->expireDate)
    [ch addObject: @"-E"], [ch addObject: u->expireDate >= 0 ? UMDayString(u->expireDate) : @"-1"];
  if (s->forceChange && old->lastChange != 0)
    [ch addObject: @"-d"], [ch addObject: @"0"];
  else if (!s->forceChange && old->hasShadow && old->lastChange == 0 && !newPassword)
    [ch addObject: @"-d"], [ch addObject: UMDayString(UMToday())];
  else if (s->forceChange && newPassword)
    [ch addObject: @"-d"], [ch addObject: @"0"];
  addChage(ops, n, ch);

  if (s->lockState == 1 && (newPassword || ![old isLocked]) && !s->emptyPassword)
    [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"usermod", @"-L", n, nil]]];
  else if (s->lockState == 0 && [old isLocked] && !newPassword)
    [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"usermod", @"-U", n, nil]]];

  if (renamed)
    [le rename: old->name to: n];
  addFileOps(ops, s, n, le, af);
  return ops;
}

NSArray *UMOpsDeleteUser(UMUser *u, BOOL removeHome, BOOL cleanLists,
                         UMDatabase *db, UMAccessFiles *af)
{
  NSMutableArray *ops = [NSMutableArray array];
  NSMutableArray *a = [NSMutableArray arrayWithObject: @"userdel"];
  [ops addObject: [UMOp crontab: u->name text: nil]];
  if (removeHome)
    [a addObject: @"-r"];
  [a addObject: u->name];
  [ops addObject: [UMOp exec: a]];
  if (cleanLists)
    {
      UMListEdit *le = [[[UMListEdit alloc] initWith: af] autorelease];
      [le forget: u->name];
      [le addOpsTo: ops];
    }
  return ops;
}

/* ------------------------------------------------------------------ */

static void addGroupPasswordOps(NSMutableArray *ops, UMGroupSpec *s, NSString *n)
{
  NSString *hash;
  switch (s->passwordAction)
    {
    case 1:
      hash = s->presetHash ? s->presetHash : UMHashPassword(s->password, s->hashPrefix);
      if (hash == nil)
        break;
      if (UMIsPrefixed())   /* chgpasswd has no --prefix */
        [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"groupmod", @"-p",
                                             hash, n, nil]]];
      else
        [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"chgpasswd", @"-e", nil]
                             input: [NSString stringWithFormat: @"%@:%@\n", n, hash]
                            secret: YES]];
      break;
    case 2:
      [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"gpasswd", @"-r", n, nil]]];
      break;
    case 3:
      [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"gpasswd", @"-R", n, nil]]];
      break;
    }
}

NSArray *UMOpsCreateGroup(UMGroupSpec *s)
{
  NSMutableArray *ops = [NSMutableArray array];
  NSMutableArray *a = [NSMutableArray arrayWithObject: @"groupadd"];
  if (s->systemGroup)
    [a addObject: @"-r"];
  if (s->gid >= 0)
    [a addObject: @"-g"], [a addObject: num(s->gid)];
  [a addObject: s->name];
  [ops addObject: [UMOp exec: a]];
  if ([s->members count])
    [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"groupmod", @"-U",
                                         joined(s->members), s->name, nil]]];
  if ([s->admins count])
    [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"gpasswd", @"-A",
                                         joined(s->admins), s->name, nil]]];
  addGroupPasswordOps(ops, s, s->name);
  return ops;
}

NSArray *UMOpsModifyGroup(UMGroup *old, UMGroupSpec *s)
{
  NSMutableArray *ops = [NSMutableArray array];
  NSMutableArray *a = [NSMutableArray arrayWithObject: @"groupmod"];
  if (![s->name isEqualToString: old->name])
    [a addObject: @"-n"], [a addObject: s->name];
  if (s->gid >= 0 && s->gid != old->gid)
    [a addObject: @"-g"], [a addObject: num(s->gid)];
  if ([a count] > 1)
    {
      [a addObject: old->name];
      [ops addObject: [UMOp exec: a]];
    }
  if (!sameSet(s->members, old->members))
    [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"groupmod", @"-U",
                                         joined(s->members), s->name, nil]]];
  if (!sameSet(s->admins, old->admins))
    [ops addObject: [UMOp exec: [NSArray arrayWithObjects: @"gpasswd", @"-A",
                                         joined(s->admins), s->name, nil]]];
  addGroupPasswordOps(ops, s, s->name);
  return ops;
}

NSArray *UMOpsDeleteGroup(UMGroup *g)
{
  return [NSArray arrayWithObject:
    [UMOp exec: [NSArray arrayWithObjects: @"groupdel", g->name, nil]]];
}

/* ------------------------------------------------------------------ */

NSString *UMCheckUserSpec(UMUserSpec *s, UMUser *old, UMDatabase *db)
{
  UMUser *u = s->user, *other;
  NSEnumerator *e;
  NSString *g;
  if (!UMValidName(u->name))
    return [NSString stringWithFormat: @"\"%@\" is not a valid user name. Use letters, "
                     @"digits, '.', '_' and '-'; it must not start with '-' or be a number.",
                     u->name];
  other = [db userNamed: u->name];
  if (other && other != [db userNamed: old ? old->name : @""])
    return [NSString stringWithFormat: @"The user %@ already exists.", u->name];
  if (u->uid >= 0)
    {
      other = [db userWithUID: u->uid];
      if (other && (!old || ![other->name isEqualToString: old->name]))
        return [NSString stringWithFormat: @"UID %ld is already used by %@.",
                         u->uid, other->name];
    }
  if (!old && s->userGroup && [db groupNamed: u->name])
    return [NSString stringWithFormat: @"A group named %@ already exists; untick "
                     @"\"Create a group with the same name\" or pick it as primary group.",
                     u->name];
  if ((old || !s->userGroup) && ![db groupWithGID: u->gid])
    return [NSString stringWithFormat: @"There is no group with GID %ld.", u->gid];
  if ([u->home length] && ![u->home isAbsolutePath])
    return @"The home directory must be an absolute path.";
  if ([u->shell length] && ![u->shell isAbsolutePath])
    return @"The shell must be an absolute path.";
  if ([u->gecos rangeOfString: @":"].location != NSNotFound)
    return @"The personal information must not contain ':'.";
  e = [s->groups objectEnumerator];
  while ((g = [e nextObject]) != nil)
    if (![db groupNamed: g])
      return [NSString stringWithFormat: @"There is no group %@.", g];
  if (u->minDays >= 0 && u->maxDays >= 0 && u->minDays > u->maxDays)
    return @"The minimum password age is larger than the maximum.";
  return nil;
}

NSString *UMCheckGroupSpec(UMGroupSpec *s, UMGroup *old, UMDatabase *db)
{
  UMGroup *other;
  NSEnumerator *e;
  NSString *u;
  if (!UMValidName(s->name))
    return [NSString stringWithFormat: @"\"%@\" is not a valid group name.", s->name];
  other = [db groupNamed: s->name];
  if (other && (!old || ![other->name isEqualToString: old->name]))
    return [NSString stringWithFormat: @"The group %@ already exists.", s->name];
  if (s->gid >= 0)
    {
      other = [db groupWithGID: s->gid];
      if (other && (!old || ![other->name isEqualToString: old->name]))
        return [NSString stringWithFormat: @"GID %ld is already used by %@.",
                         s->gid, other->name];
    }
  e = [[s->members arrayByAddingObjectsFromArray: s->admins] objectEnumerator];
  while ((u = [e nextObject]) != nil)
    if (![db userNamed: u])
      return [NSString stringWithFormat: @"There is no user %@.", u];
  return nil;
}
