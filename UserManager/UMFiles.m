#import "UMFiles.h"
#import "UMModel.h"
#import "UMPrivilege.h"
#include <arpa/inet.h>
#include <ifaddrs.h>
#include <netdb.h>
#include <net/if.h>
#include <sys/stat.h>
#include <sys/utsname.h>
#include <time.h>
#include <unistd.h>
#include <utmpx.h>

@implementation UMSpecialFile
- (void) dealloc
{
  RELEASE(path); RELEASE(title); RELEASE(section); RELEASE(manPage);
  RELEASE(summary); RELEASE(header); RELEASE(mode);
  [super dealloc];
}
@end

static UMSpecialFile *sf(NSString *path, NSString *title, NSString *section,
                         UMFileKind kind, NSString *man, NSString *header,
                         NSString *summary)
{
  UMSpecialFile *f = [[UMSpecialFile new] autorelease];
  f->path = [path copy];
  f->title = [title copy];
  f->section = [section copy];
  f->kind = kind;
  f->manPage = [man copy];
  f->header = [header copy];
  f->summary = [summary copy];
  f->mode = @"644";
  return f;
}

NSArray *UMSpecialFiles(void)
{
  static NSArray *files = nil;
  if (files)
    return files;
  files = [[NSArray alloc] initWithObjects:
    sf(@"/etc/nologin", @"No Login", @"Login", UMKindNologin, @"nologin(5)", nil,
       @"While /etc/nologin exists, login(1), sshd and every other PAM service "
       @"using pam_nologin refuse logins of all users except root. The users "
       @"see the contents of the file instead. Use it to keep users out during "
       @"maintenance and remove it afterwards. (systemd creates /run/nologin "
       @"shortly before a shutdown.)"),
    sf(@"/etc/issue", @"Issue (console)", @"Login", UMKindIssue, @"issue(5), agetty(8)", nil,
       @"Text that agetty shows on the console before the login prompt. "
       @"Backslash escapes are replaced when it is shown: \\n host name, "
       @"\\l terminal, \\d date, \\S{PRETTY_NAME} distribution, \\4 IPv4 address ..."),
    sf(@"/etc/issue.net", @"Issue (network)", @"Login", UMKindIssueNet, @"issue(5), in.telnetd(8), sshd_config(5)", nil,
       @"Shown before the login prompt of network logins: in.telnetd replaces "
       @"%h (host), %t (terminal), %d (date) and similar; sshd shows the file "
       @"verbatim when sshd_config has \"Banner /etc/issue.net\"."),
    sf(@"/etc/motd", @"Message of the Day", @"Login", UMKindMotd, @"motd(5), pam_motd(8)", nil,
       @"Shown by pam_motd after a successful login, before the shell starts. "
       @"On Debian, pam_motd first runs the executable scripts in "
       @"/etc/update-motd.d and shows their output (/run/motd.dynamic). "
       @"A user who has a ~/.hushlogin file sees neither."),
    sf(@"/etc/login.defs", @"Login Definitions", @"Login", UMKindLoginDefs, @"login.defs(5), login(1)", nil,
       @"Configuration of the shadow password suite: UID/GID ranges for new "
       @"accounts, password aging defaults, the hash method, the umask and "
       @"home directory mode, login retries and timeout, the PATH set by "
       @"login and su, and more. login(1) also reads HUSHLOGIN_FILE, "
       @"LOGIN_TIMEOUT, LOG_OK_LOGINS, TTYGROUP and TTYPERM from here."),
    sf(@"/etc/shells", @"Login Shells", @"Login", UMKindShells, @"shells(5), chsh(1)",
       @"# /etc/shells: valid login shells\n",
       @"The valid login shells. chsh(1) lets users choose only one of these, "
       @"and FTP daemons refuse users whose shell is not listed here."),
    sf(@"/etc/securetty", @"Secure TTYs", @"Login", UMKindTtyList, @"securetty(5), pam_securetty(8)",
       @"# /etc/securetty: terminals on which root may log in\n",
       @"Terminals on which root may log in, when pam_securetty is enabled in "
       @"/etc/pam.d/login. Debian no longer enables it by default; without "
       @"the module this file has no effect."),
    sf(@"/etc/ftpusers", @"FTP Users", @"Access", UMKindUserList, @"ftpusers(5)",
       @"# /etc/ftpusers: list of users disallowed FTP access. See ftpusers(5).\n",
       @"Users listed here may NOT log in by FTP (one name per line, # starts "
       @"a comment). ProFTPD (UseFtpUsers on), vsftpd, pure-ftpd and others "
       @"honour it. root and the system accounts belong in this list."),
    sf(@"/etc/cron.allow", @"Cron Allow", @"Access", UMKindUserList, @"crontab(1)",
       @"# /etc/cron.allow: users allowed to use crontab(1)\n",
       @"If cron.allow exists, only the users listed in it may use crontab(1); "
       @"cron.deny is then ignored. If only cron.deny exists, every user "
       @"except those listed in it may. If neither exists, all users may use "
       @"crontab on Debian. Existing crontabs keep running either way."),
    sf(@"/etc/cron.deny", @"Cron Deny", @"Access", UMKindUserList, @"crontab(1)",
       @"# /etc/cron.deny: users not allowed to use crontab(1)\n",
       @"Used only when /etc/cron.allow does not exist: the users listed here "
       @"may not use crontab(1)."),
    sf(@"/etc/at.allow", @"At Allow", @"Access", UMKindUserList, @"at(1), at.allow(5)",
       @"# /etc/at.allow: users allowed to use at(1)\n",
       @"Like cron.allow, for at(1) and batch(1): if it exists, only the users "
       @"listed may queue jobs."),
    sf(@"/etc/at.deny", @"At Deny", @"Access", UMKindUserList, @"at(1), at.allow(5)",
       @"# /etc/at.deny: users not allowed to use at(1)\n",
       @"Used when at.allow does not exist: the users listed here may not use "
       @"at(1). An empty at.deny allows everybody."),
    sf(@"/etc/services", @"Network Services", @"Network", UMKindServices, @"services(5)", nil,
       @"Maps service names to port numbers and protocols "
       @"(\"name port/protocol aliases # comment\"). Programs look names up "
       @"with getservbyname(3), and tools like netstat or ss show them."),
    nil];
  return files;
}

UMSpecialFile *UMSpecialFileForPath(NSString *path)
{
  NSEnumerator *e = [UMSpecialFiles() objectEnumerator];
  UMSpecialFile *f;
  while ((f = [e nextObject]) != nil)
    if ([f->path isEqualToString: path])
      return f;
  return nil;
}

/* ------------------------------------------------------------------ */

static NSString *entryOfLine(NSString *l)
{
  NSRange r;
  l = [l stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
  if ([l length] == 0 || [l hasPrefix: @"#"])
    return nil;
  r = [l rangeOfCharacterFromSet: [NSCharacterSet characterSetWithCharactersInString: @" \t#"]];
  return r.location == NSNotFound ? l : [l substringToIndex: r.location];
}

static NSArray *splitLines(NSString *text)
{
  NSMutableArray *a = [[[text componentsSeparatedByString: @"\n"] mutableCopy] autorelease];
  if ([a count] && [[a lastObject] length] == 0)
    [a removeLastObject];
  return a;
}

NSArray *UMListEntries(NSString *text)
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [splitLines(text) objectEnumerator];
  NSString *l;
  while ((l = [e nextObject]) != nil)
    {
      NSString *x = entryOfLine(l);
      if (x && ![a containsObject: x])
        [a addObject: x];
    }
  return a;
}

NSString *UMListText(NSString *old, NSArray *entries, NSString *header)
{
  NSMutableString *s = [NSMutableString string];
  NSMutableArray *todo = [NSMutableArray arrayWithArray: entries];
  NSEnumerator *e;
  NSString *l;
  if (old == nil && header)
    [s appendString: header];
  e = [splitLines(old) objectEnumerator];
  while ((l = [e nextObject]) != nil)
    {
      NSString *x = entryOfLine(l);
      if (x && ![todo containsObject: x])
        continue;           /* entry removed (or a duplicate) */
      if (x)
        [todo removeObject: x];
      [s appendString: l];
      [s appendString: @"\n"];
    }
  e = [todo objectEnumerator];
  while ((l = [e nextObject]) != nil)
    [s appendFormat: @"%@\n", l];
  return s;
}

NSString *UMListTextSetting(NSString *old, NSString *entry, BOOL present,
                            NSString *header)
{
  NSMutableArray *a = [NSMutableArray arrayWithArray: UMListEntries(old)];
  if (present && ![a containsObject: entry])
    [a addObject: entry];
  if (!present)
    [a removeObject: entry];
  return UMListText(old, a, header);
}

/* ------------------------------------------------------------------ */

UMAccessPolicy UMAccessPolicyFor(NSString *allowText, NSString *denyText)
{
  if (allowText)
    return UMAccessAllowList;
  if (denyText)
    return UMAccessDenyList;
  return UMAccessEveryone;
}

BOOL UMUserMayUse(NSString *user, NSString *allowText, NSString *denyText)
{
  switch (UMAccessPolicyFor(allowText, denyText))
    {
    case UMAccessAllowList:
      return [UMListEntries(allowText) containsObject: user];
    case UMAccessDenyList:
      return ![UMListEntries(denyText) containsObject: user];
    default:
      return YES;
    }
}

static NSString *headerFor(NSString *path)
{
  return UMSpecialFileForPath(path)->header;
}

NSArray *UMOpsSetAccess(NSString *base, NSString *user, BOOL allowed,
                        NSString *allowText, NSString *denyText)
{
  NSString *allow = [NSString stringWithFormat: @"/etc/%@.allow", base];
  NSString *deny = [NSString stringWithFormat: @"/etc/%@.deny", base];
  if (UMUserMayUse(user, allowText, denyText) == allowed)
    return [NSArray array];
  if (allowText)
    return [NSArray arrayWithObject:
      [UMOp write: allow text: UMListTextSetting(allowText, user, allowed, headerFor(allow))
             mode: @"644"]];
  /* deny list, or no file yet: deny by creating/adjusting cron.deny */
  return [NSArray arrayWithObject:
    [UMOp write: deny text: UMListTextSetting(denyText, user, !allowed, headerFor(deny))
           mode: @"644"]];
}

NSArray *UMOpsForgetUser(NSString *base, NSString *user,
                         NSString *allowText, NSString *denyText)
{
  NSMutableArray *ops = [NSMutableArray array];
  NSString *allow = [NSString stringWithFormat: @"/etc/%@.allow", base];
  NSString *deny = [NSString stringWithFormat: @"/etc/%@.deny", base];
  if (allowText && [UMListEntries(allowText) containsObject: user])
    [ops addObject: [UMOp write: allow text: UMListTextSetting(allowText, user, NO, nil)
                           mode: @"644"]];
  if (denyText && [UMListEntries(denyText) containsObject: user])
    [ops addObject: [UMOp write: deny text: UMListTextSetting(denyText, user, NO, nil)
                           mode: @"644"]];
  return ops;
}

/* ------------------------------------------------------------------ */

NSString *UMLoginDefsSet(NSString *text, NSString *key, NSString *value)
{
  NSMutableArray *ls = [NSMutableArray arrayWithArray: splitLines(text)];
  NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];
  NSUInteger i, commented = NSNotFound;
  BOOL done = NO;
  for (i = 0; i < [ls count]; i++)
    {
      NSString *l = [[ls objectAtIndex: i] stringByTrimmingCharactersInSet: ws];
      NSString *k;
      BOOL isComment = [l hasPrefix: @"#"];
      NSRange r;
      if (isComment)
        l = [[l substringFromIndex: 1] stringByTrimmingCharactersInSet: ws];
      r = [l rangeOfCharacterFromSet: ws];
      k = r.location == NSNotFound ? l : [l substringToIndex: r.location];
      if (![k isEqualToString: key])
        continue;
      if (isComment)
        {
          /* "#KEY value" example lines: remember the last one */
          if (r.location != NSNotFound || [l isEqualToString: key])
            commented = i;
          continue;
        }
      if (done || value == nil)
        [ls replaceObjectAtIndex: i withObject:
              [@"#" stringByAppendingString: [ls objectAtIndex: i]]];
      else
        {
          /* keep the original spacing between key and value */
          NSString *orig = [ls objectAtIndex: i];
          NSRange kr = [orig rangeOfString: key];
          NSString *after = [orig substringFromIndex: NSMaxRange(kr)];
          NSRange vr = [after rangeOfCharacterFromSet: [ws invertedSet]];
          NSString *gap = vr.location == NSNotFound ? @"\t" : [after substringToIndex: vr.location];
          if ([gap length] == 0)
            gap = @"\t";
          [ls replaceObjectAtIndex: i withObject:
                [NSString stringWithFormat: @"%@%@%@%@",
                          [orig substringToIndex: kr.location], key, gap, value]];
        }
      done = YES;
    }
  if (!done && value)
    {
      NSString *line = [NSString stringWithFormat: @"%@\t\t%@", key, value];
      if (commented != NSNotFound)
        [ls insertObject: line atIndex: commented + 1];
      else
        [ls addObject: line];
    }
  return [[ls componentsJoinedByString: @"\n"] stringByAppendingString: @"\n"];
}

NSArray *UMLoginDefsKnownKeys(void)
{
  static NSArray *k = nil;
  if (k)
    return k;
#define K(a, b) [NSArray arrayWithObjects: a, b, nil]
  k = [[NSArray alloc] initWithObjects:
    K(@"UID_MIN", @"Lowest UID for normal users (useradd)"),
    K(@"UID_MAX", @"Highest UID for normal users"),
    K(@"SYS_UID_MIN", @"Lowest UID for system users (useradd -r)"),
    K(@"SYS_UID_MAX", @"Highest UID for system users"),
    K(@"GID_MIN", @"Lowest GID for normal groups"),
    K(@"GID_MAX", @"Highest GID for normal groups"),
    K(@"SYS_GID_MIN", @"Lowest GID for system groups"),
    K(@"SYS_GID_MAX", @"Highest GID for system groups"),
    K(@"SUB_UID_MIN", @"Subordinate UID range start (podman, lxc)"),
    K(@"SUB_UID_MAX", @"Subordinate UID range end"),
    K(@"SUB_UID_COUNT", @"Subordinate UIDs per user"),
    K(@"SUB_GID_MIN", @"Subordinate GID range start"),
    K(@"SUB_GID_MAX", @"Subordinate GID range end"),
    K(@"SUB_GID_COUNT", @"Subordinate GIDs per user"),
    K(@"PASS_MAX_DAYS", @"Days a password may be used (99999 = forever)"),
    K(@"PASS_MIN_DAYS", @"Days before a password may be changed again"),
    K(@"PASS_WARN_AGE", @"Days of warning before a password expires"),
    K(@"ENCRYPT_METHOD", @"Password hash: YESCRYPT, SHA512, SHA256, MD5, DES"),
    K(@"YESCRYPT_COST_FACTOR", @"yescrypt cost (1-11, default 5)"),
    K(@"SHA_CRYPT_MIN_ROUNDS", @"Minimum SHA crypt rounds"),
    K(@"SHA_CRYPT_MAX_ROUNDS", @"Maximum SHA crypt rounds"),
    K(@"UMASK", @"File mode creation mask; also for new home directories"),
    K(@"HOME_MODE", @"Mode of new home directories (overrides UMASK)"),
    K(@"USERGROUPS_ENAB", @"yes: give each new user a group of the same name"),
    K(@"CREATE_HOME", @"yes: useradd creates the home directory by default"),
    K(@"DEFAULT_HOME", @"yes: log in to / if the home directory is missing"),
    K(@"NONEXISTENT", @"Home path that marks \"no home directory\""),
    K(@"LOGIN_RETRIES", @"Login attempts before login(1) exits"),
    K(@"LOGIN_TIMEOUT", @"Seconds login(1) waits for a password"),
    K(@"FAIL_DELAY", @"Seconds of delay after a failed login"),
    K(@"LOG_OK_LOGINS", @"yes: log successful logins"),
    K(@"LOG_UNKFAIL_ENAB", @"yes: log unknown user names on failure"),
    K(@"SYSLOG_SU_ENAB", @"yes: log su(1) use to syslog"),
    K(@"SYSLOG_SG_ENAB", @"yes: log sg(1) use to syslog"),
    K(@"HUSHLOGIN_FILE", @"File (in the home directory) that silences login"),
    K(@"MAIL_DIR", @"Mail spool directory (userdel -r removes the spool)"),
    K(@"ENV_PATH", @"PATH that login(1) sets for users"),
    K(@"ENV_SUPATH", @"PATH that login(1) sets for root"),
    K(@"TTYGROUP", @"Group of the login terminal"),
    K(@"TTYPERM", @"Mode of the login terminal"),
    K(@"ERASECHAR", @"Terminal erase character"),
    K(@"KILLCHAR", @"Terminal kill character"),
    K(@"CHFN_RESTRICT", @"GECOS fields users may change: f r w h"),
    K(@"USERDEL_CMD", @"Script run by userdel before the user is removed"),
    K(@"MAX_MEMBERS_PER_GROUP", @"Split long group lines (NIS)"),
    K(@"FORCE_SHADOW", @"yes: always use shadow files"),
    nil];
#undef K
  return k;
}

NSString *UMLoginDefsDescription(NSString *key)
{
  NSEnumerator *e = [UMLoginDefsKnownKeys() objectEnumerator];
  NSArray *a;
  while ((a = [e nextObject]) != nil)
    if ([[a objectAtIndex: 0] isEqualToString: key])
      return [a objectAtIndex: 1];
  return @"";
}

/* ------------------------------------------------------------------ */

@implementation UMService
- (id) init
{
  if ((self = [super init]) != nil)
    {
      name = @""; port = @""; proto = @"tcp"; comment = @"";
      aliases = [NSMutableArray new];
    }
  return self;
}
- (void) dealloc
{
  RELEASE(name); RELEASE(port); RELEASE(proto); RELEASE(comment);
  RELEASE(aliases); RELEASE(raw);
  [super dealloc];
}
- (NSString *) aliasString
{
  return [aliases componentsJoinedByString: @" "];
}
- (NSString *) line
{
  NSString *pp;
  NSMutableString *s;
  if (raw)
    return raw;
  /* Debian layout: tab stops, port/proto at column 16, aliases at 32 */
  pp = [NSString stringWithFormat: @"%@/%@", port, proto];
  s = [NSMutableString stringWithFormat: @"%@%@%@", name,
                       [name length] < 8 ? @"\t\t" : @"\t", pp];
  if ([aliases count] || [comment length])
    [s appendString: [pp length] < 8 ? @"\t\t" : @"\t"];
  if ([aliases count])
    [s appendString: [self aliasString]];
  if ([comment length])
    [s appendFormat: @"%@# %@", [aliases count] ? @"\t" : @"\t\t", comment];
  return s;
}
@end

NSMutableArray *UMParseServices(NSString *text)
{
  NSMutableArray *items = [NSMutableArray array];
  NSEnumerator *e = [splitLines(text) objectEnumerator];
  NSString *l;
  NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];
  while ((l = [e nextObject]) != nil)
    {
      NSString *body = l, *cmt = @"";
      NSRange h = [l rangeOfString: @"#"];
      NSMutableArray *f;
      NSArray *pp;
      UMService *s;
      if (h.location != NSNotFound)
        {
          body = [l substringToIndex: h.location];
          cmt = [[l substringFromIndex: h.location + 1] stringByTrimmingCharactersInSet: ws];
        }
      f = [NSMutableArray arrayWithArray:
             [[body stringByTrimmingCharactersInSet: ws]
               componentsSeparatedByCharactersInSet: ws]];
      [f removeObject: @""];
      if ([f count] < 2 || [(pp = [[f objectAtIndex: 1] componentsSeparatedByString: @"/"]) count] != 2)
        {
          [items addObject: l];
          continue;
        }
      s = [[UMService new] autorelease];
      ASSIGN(s->name, [f objectAtIndex: 0]);
      ASSIGN(s->port, [pp objectAtIndex: 0]);
      ASSIGN(s->proto, [pp objectAtIndex: 1]);
      [s->aliases addObjectsFromArray: [f subarrayWithRange: NSMakeRange(2, [f count] - 2)]];
      ASSIGN(s->comment, cmt);
      ASSIGN(s->raw, l);
      [items addObject: s];
    }
  return items;
}

NSString *UMServicesText(NSArray *items)
{
  NSMutableString *s = [NSMutableString string];
  NSEnumerator *e = [items objectEnumerator];
  id x;
  while ((x = [e nextObject]) != nil)
    {
      [s appendString: [x isKindOfClass: [UMService class]] ? [x line] : x];
      [s appendString: @"\n"];
    }
  return s;
}

NSString *UMServiceProblem(UMService *s, NSArray *items)
{
  NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString: @" \t#/"];
  NSEnumerator *e;
  id x;
  int port = [s->port intValue];
  if ([s->name length] == 0 || [s->name rangeOfCharacterFromSet: bad].location != NSNotFound)
    return @"The name must be one word without '#' or '/'.";
  if ([[s->port stringByTrimmingCharactersInSet: [NSCharacterSet decimalDigitCharacterSet]] length]
      || port < 0 || port > 65535 || [s->port length] == 0)
    return @"The port must be a number from 0 to 65535.";
  if ([s->proto length] == 0 || [s->proto rangeOfCharacterFromSet: bad].location != NSNotFound)
    return @"The protocol must be one word (tcp, udp, sctp, ddp ...).";
  e = [items objectEnumerator];
  while ((x = [e nextObject]) != nil)
    {
      UMService *o = x;
      if (o == s || ![o isKindOfClass: [UMService class]])
        continue;
      if ([o->proto isEqualToString: s->proto] && [o->name isEqualToString: s->name]
          && ![o->port isEqualToString: s->port])
        return [NSString stringWithFormat: @"%@/%@ is already defined with port %@.",
                         s->name, s->proto, o->port];
    }
  return nil;
}

/* ------------------------------------------------------------------ */

NSArray *UMIssueEscapes(void)
{
#define E(a, b) [NSArray arrayWithObjects: a, b, nil]
  return [NSArray arrayWithObjects:
    E(@"\\n", @"host name (node name)"), E(@"\\l", @"terminal name"),
    E(@"\\S", @"distribution (os-release PRETTY_NAME)"),
    E(@"\\S{VERSION}", @"an os-release variable"),
    E(@"\\s", @"system name (Linux)"), E(@"\\r", @"kernel release"),
    E(@"\\v", @"kernel version"), E(@"\\m", @"architecture"),
    E(@"\\d", @"current date"), E(@"\\t", @"current time"),
    E(@"\\u", @"number of logged-in users"), E(@"\\U", @"\"N users\""),
    E(@"\\4", @"IPv4 address"), E(@"\\6", @"IPv6 address"),
    E(@"\\O", @"DNS domain name"), E(@"\\o", @"NIS domain name"),
    E(@"\\b", @"line speed (baud)"), E(@"\\e{bold}", @"colour/attribute (bold, red, reset ...)"),
    E(@"\\\\", @"a backslash"), nil];
}

NSArray *UMIssueNetEscapes(void)
{
  return [NSArray arrayWithObjects:
    E(@"%h", @"host name"), E(@"%t", @"terminal"), E(@"%D", @"domain name"),
    E(@"%d", @"date and time"), E(@"%s", @"system name"), E(@"%m", @"architecture"),
    E(@"%r", @"kernel release"), E(@"%v", @"kernel version"),
    E(@"%u", @"user name (telnetd -a)"), E(@"%U", @"user name, if known"),
    E(@"%%", @"a percent sign"), nil];
#undef E
}

static NSString *osRelease(NSString *var)
{
  NSString *t = UMReadFile(@"/etc/os-release", NULL);
  NSEnumerator *e;
  NSString *l;
  if (t == nil)
    t = UMReadFile(@"/usr/lib/os-release", NULL);
  e = [[t componentsSeparatedByString: @"\n"] objectEnumerator];
  while ((l = [e nextObject]) != nil)
    if ([l hasPrefix: [var stringByAppendingString: @"="]])
      {
        NSString *v = [l substringFromIndex: [var length] + 1];
        if ([v length] >= 2 && ([v hasPrefix: @"\""] || [v hasPrefix: @"'"]))
          v = [v substringWithRange: NSMakeRange(1, [v length] - 2)];
        return v;
      }
  return @"";
}

static NSString *address(int family)
{
  struct ifaddrs *ifa, *i;
  char buf[INET6_ADDRSTRLEN] = "";
  if (getifaddrs(&ifa) < 0)
    return @"";
  for (i = ifa; i; i = i->ifa_next)
    {
      if (!i->ifa_addr || i->ifa_addr->sa_family != family
          || (i->ifa_flags & IFF_LOOPBACK) || !(i->ifa_flags & IFF_UP))
        continue;
      if (family == AF_INET)
        inet_ntop(family, &((struct sockaddr_in *)i->ifa_addr)->sin_addr, buf, sizeof buf);
      else
        {
          struct in6_addr *a = &((struct sockaddr_in6 *)i->ifa_addr)->sin6_addr;
          if (IN6_IS_ADDR_LINKLOCAL(a))
            continue;
          inet_ntop(family, a, buf, sizeof buf);
        }
      break;
    }
  freeifaddrs(ifa);
  return [NSString stringWithUTF8String: buf];
}

static int userCount(void)
{
  struct utmpx *u;
  int n = 0;
  setutxent();
  while ((u = getutxent()) != NULL)
    if (u->ut_type == USER_PROCESS)
      n++;
  endutxent();
  return n;
}

static NSString *timeString(const char *fmt)
{
  char buf[128];
  time_t t = time(NULL);
  struct tm tm;
  localtime_r(&t, &tm);
  strftime(buf, sizeof buf, fmt, &tm);
  return [NSString stringWithUTF8String: buf];
}

static NSString *domainName(void)
{
  char host[256];
  NSString *h;
  NSRange r;
  struct addrinfo hints, *res = NULL;
  if (gethostname(host, sizeof host) < 0)
    return @"";
  memset(&hints, 0, sizeof hints);
  hints.ai_flags = AI_CANONNAME;
  h = [NSString stringWithUTF8String: host];
  if (getaddrinfo(host, NULL, &hints, &res) == 0 && res && res->ai_canonname)
    h = [NSString stringWithUTF8String: res->ai_canonname];
  if (res)
    freeaddrinfo(res);
  r = [h rangeOfString: @"."];
  return r.location == NSNotFound ? @"(none)" : [h substringFromIndex: r.location + 1];
}

NSString *UMExpandIssue(NSString *text, NSString *tty)
{
  NSMutableString *s = [NSMutableString string];
  NSUInteger i, n = [text length];
  struct utsname u;
  uname(&u);
  for (i = 0; i < n; i++)
    {
      unichar c = [text characterAtIndex: i], e;
      NSString *arg = nil;
      if (c != '\\' || i + 1 >= n)
        {
          [s appendFormat: @"%C", c];
          continue;
        }
      e = [text characterAtIndex: ++i];
      if (i + 1 < n && [text characterAtIndex: i + 1] == '{')
        {
          NSRange r = [text rangeOfString: @"}" options: 0
                                    range: NSMakeRange(i + 1, n - i - 1)];
          if (r.location != NSNotFound)
            {
              arg = [text substringWithRange: NSMakeRange(i + 2, r.location - i - 2)];
              i = r.location;
            }
        }
      switch (e)
        {
        case 'n': [s appendString: [NSString stringWithUTF8String: u.nodename]]; break;
        case 's': [s appendString: [NSString stringWithUTF8String: u.sysname]]; break;
        case 'r': [s appendString: [NSString stringWithUTF8String: u.release]]; break;
        case 'v': [s appendString: [NSString stringWithUTF8String: u.version]]; break;
        case 'm': [s appendString: [NSString stringWithUTF8String: u.machine]]; break;
        case 'l': [s appendString: tty ? tty : @"tty1"]; break;
        case 'd': [s appendString: timeString("%a %b %e %Y")]; break;
        case 't': [s appendString: timeString("%H:%M:%S")]; break;
        case 'u': [s appendFormat: @"%d", userCount()]; break;
        case 'U':
          {
            int k = userCount();
            [s appendFormat: @"%d user%s", k, k == 1 ? "" : "s"];
            break;
          }
        case 'S': [s appendString: osRelease(arg ? arg : @"PRETTY_NAME")]; break;
        case '4': [s appendString: address(AF_INET)]; break;
        case '6': [s appendString: address(AF_INET6)]; break;
        case 'O': [s appendString: domainName()]; break;
        case 'o':
          {
            char d[256] = "";
            if (getdomainname(d, sizeof d) < 0 || d[0] == 0)
              strcpy(d, "(none)");
            [s appendString: [NSString stringWithUTF8String: d]];
            break;
          }
        case 'b': [s appendString: @"38400"]; break;
        case 'e': break;   /* colours: not shown in the preview */
        case '\\': [s appendString: @"\\"]; break;
        default: [s appendFormat: @"\\%C", e]; break;
        }
    }
  return s;
}

NSString *UMExpandIssueNet(NSString *text, NSString *tty)
{
  NSMutableString *s = [NSMutableString string];
  NSUInteger i, n = [text length];
  struct utsname u;
  uname(&u);
  for (i = 0; i < n; i++)
    {
      unichar c = [text characterAtIndex: i];
      if (c != '%' || i + 1 >= n)
        {
          [s appendFormat: @"%C", c];
          continue;
        }
      switch ([text characterAtIndex: ++i])
        {
        case 'h': [s appendString: [NSString stringWithUTF8String: u.nodename]]; break;
        case 't': [s appendString: tty ? tty : @"pts/0"]; break;
        case 'D': [s appendString: domainName()]; break;
        case 'd': [s appendString: timeString("%l:%M %p on %A, %d %B %Y")]; break;
        case 's': [s appendString: [NSString stringWithUTF8String: u.sysname]]; break;
        case 'm': [s appendString: [NSString stringWithUTF8String: u.machine]]; break;
        case 'r': [s appendString: [NSString stringWithUTF8String: u.release]]; break;
        case 'v': [s appendString: [NSString stringWithUTF8String: u.version]]; break;
        case 'u': case 'U': break;
        case '%': [s appendString: @"%"]; break;
        default: [s appendFormat: @"%%%C", [text characterAtIndex: i]]; break;
        }
    }
  return s;
}

NSArray *UMMotdScripts(void)
{
  NSString *dir = UMPath(@"/etc/update-motd.d");
  NSArray *names = [[[NSFileManager defaultManager] directoryContentsAtPath: dir]
                     sortedArrayUsingSelector: @selector(compare:)];
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [names objectEnumerator];
  NSString *n;
  while ((n = [e nextObject]) != nil)
    {
      struct stat st;
      NSString *p = [dir stringByAppendingPathComponent: n];
      if ([n hasPrefix: @"."] || stat([p fileSystemRepresentation], &st) < 0
          || !S_ISREG(st.st_mode))
        continue;
      [a addObject: [NSArray arrayWithObjects: n,
                             [NSNumber numberWithBool: (st.st_mode & 0111) != 0], nil]];
    }
  return a;
}
