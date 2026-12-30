/* UMSelfTest - scripted test.  Build with  make selftest=yes  and run from
 * the source directory (fixtures in tests/):
 *
 *   ./UserManager.app/UserManager -UMSelfTest YES
 *
 * The live part never touches the real system: it builds a sandbox with
 * tests/make-sandbox.sh below /tmp and changes it through um-helper in
 * "unshare -r" mode with the shadow tools' --prefix option.
 */
#import <AppKit/AppKit.h>
#import "UMAppController.h"
#import "UMCommands.h"
#import "UMCrypt.h"
#import "UMFiles.h"
#import "UMFilesView.h"
#import "UMGroupPanel.h"
#import "UMModel.h"
#import "UMPrivilege.h"
#import "UMSessions.h"
#import "UMTask.h"
#import "UMUI.h"
#import "UMUserPanel.h"
#include <sys/stat.h>
#include <unistd.h>

static int failures = 0, passes = 0;
static NSString *sandbox = nil;

static void check(BOOL ok, NSString *name)
{
  if (ok) passes++; else failures++;
  NSLog(@"SELFTEST %@ %@", ok ? @"ok  " : @"FAIL", name);
}

static NSString *fixture(NSString *n)
{
  NSString *p = [[[NSFileManager defaultManager] currentDirectoryPath]
                  stringByAppendingPathComponent: [@"tests" stringByAppendingPathComponent: n]];
  NSString *s = [NSString stringWithContentsOfFile: p];
  return s ? s : @"";
}

static NSString *sb(NSString *path)
{
  return [NSString stringWithContentsOfFile: [sandbox stringByAppendingString: path]];
}

static BOOL sbExists(NSString *path)
{
  return [[NSFileManager defaultManager] fileExistsAtPath: [sandbox stringByAppendingString: path]];
}

static BOOL contains(NSString *hay, NSString *needle)
{
  return hay && [hay rangeOfString: needle].location != NSNotFound;
}

static NSString *line(NSString *text, NSString *prefix)
{
  NSEnumerator *e = [[text componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *l;
  while ((l = [e nextObject]) != nil)
    if ([l hasPrefix: prefix])
      return l;
  return nil;
}

static NSArray *argvOf(NSArray *ops, NSString *prog)
{
  NSEnumerator *e = [ops objectEnumerator];
  UMOp *o;
  while ((o = [e nextObject]) != nil)
    if ([[o argv] count] && [[[o argv] objectAtIndex: 0] isEqualToString: prog])
      return [o argv];
  return nil;
}

static NSString *joined(NSArray *a)
{
  return [a componentsJoinedByString: @" "];
}

/* ------------------------------------------------------------------ */

static void modelTests(void)
{
  UMDatabase *db = [[UMDatabase new] autorelease];
  UMUser *u;
  UMGroup *g;
  NSArray *f;

  [db parsePasswd: @"root:x:0:0:root:/root:/bin/bash\n"
                   @"carol:x:1000:1000:Carol Example,Room 42,555-0100,555-0199,editor,more:/home/carol:/bin/bash\n"
                   @"svc:x:998:998::/var/lib/svc:/usr/sbin/nologin\n+nisuser::::::\n"
            group: @"root:x:0:\nsudo:x:27:carol,dave\ncarol:x:1000:\n"];
  check([db->users count] == 3, @"passwd: 3 users (NIS + line skipped)");
  u = [db userNamed: @"carol"];
  f = [u gecosFields];
  check([[f objectAtIndex: 0] isEqualToString: @"Carol Example"] && [[f objectAtIndex: 4] isEqualToString: @"editor,more"],
        @"gecos: five fields, rest goes to 'other'");
  check([[UMUser gecosFromFields: [NSArray arrayWithObjects: @"A, B", @"R:1", @"", @"", @"", nil]]
          isEqualToString: @"A  B,R 1"], @"gecos: commas and colons cleaned, trailing empties dropped");
  check([[db groupNamesOfUser: @"carol"] isEqual: [NSArray arrayWithObject: @"sudo"]], @"supplementary groups");
  check([db isSystemUser: [db userNamed: @"svc"]] && ![db isSystemUser: u], @"system user by UID_MIN");
  check([db nextFreeUID: NO] == 1001 && [db nextFreeUID: YES] == 999, @"next free UIDs (normal up, system down)");

  [db parseShadow: @"carol:$y$j9T$x$y:20100:0:99999:7:::\n"
                   @"svc:!*:20100::::::\nroot:!$6$abc$def:0:0:99999:7::20000:\n"];
  check(db->shadowLoaded && [u->hash hasPrefix: @"$y$"] && u->maxDays == 99999 && u->expireDate == -1,
        @"shadow: fields and empty values");
  check([[u statusString] isEqualToString: @"active"], @"status: active");
  u = [db userNamed: @"root"];
  check([u isLocked] && [u mustChangePassword] && [u isAccountExpired]
        && [[u hashMethodName] isEqualToString: @"SHA-512"], @"status: locked, must change, expired, SHA-512");
  u = [db userNamed: @"svc"];
  check([u hasNoLoginPassword] && ![u hasLoginShell] && [contains([u statusString], @"nologin") ? @"y" : nil length],
        @"status: service account");
  [db parseGShadow: @"sudo:!:carol:carol,dave\n"];
  g = [db groupNamed: @"sudo"];
  check([g->admins isEqual: [NSArray arrayWithObject: @"carol"]] && ![g hasPassword], @"gshadow: admins, no password");

  check(UMValidName(@"alice") && UMValidName(@"Bob.Smith") && UMValidName(@"host$")
        && !UMValidName(@"-x") && !UMValidName(@"1234") && !UMValidName(@"a:b")
        && !UMValidName(@"a b") && !UMValidName(@"a$b"), @"name validation");
  check(UMDayFromString(@"2026-12-30") == 20817 && [UMDayString(20817) isEqualToString: @"2026-12-30"]
        && UMDayFromString(@"garbage") == -1, @"day numbers");
}

static void filesTests(void)
{
  NSString *t, *defs;
  NSMutableArray *svc;
  NSString *services = fixture(@"services-sample.txt");

  t = UMListText(@"# header\nroot\ndaemon # sys\n\nnobody\n",
                 [NSArray arrayWithObjects: @"root", @"nobody", @"carol", nil], nil);
  check([t isEqualToString: @"# header\nroot\n\nnobody\ncarol\n"], @"list: remove keeps comments, append new");
  check([UMListText(nil, [NSArray arrayWithObject: @"x"], @"# h\n") isEqualToString: @"# h\nx\n"],
        @"list: new file gets the header");
  check([UMListEntries(@"a\n  b  \n#c\nd # x\na\n") isEqual: [NSArray arrayWithObjects: @"a", @"b", @"d", nil]],
        @"list: entries trimmed, comments and duplicates skipped");

  check(UMAccessPolicyFor(nil, nil) == UMAccessEveryone && UMUserMayUse(@"x", nil, nil), @"cron: no files = everyone");
  check(!UMUserMayUse(@"x", @"y\n", @"x\n") && UMUserMayUse(@"y", @"y\n", @"y\n"), @"cron: allow wins over deny");
  check(!UMUserMayUse(@"x", nil, @"x\n") && UMUserMayUse(@"z", nil, @"x\n"), @"cron: deny list");
  {
    NSArray *ops = UMOpsSetAccess(@"cron", @"bob", NO, nil, nil);
    UMOp *o = [ops lastObject];
    check([ops count] == 1 && [[o->args objectAtIndex: 0] isEqualToString: @"/etc/cron.deny"]
          && contains([[[NSString alloc] initWithData: o->data encoding: NSUTF8StringEncoding] autorelease], @"bob"),
          @"cron: denying with no files creates cron.deny");
    ops = UMOpsSetAccess(@"cron", @"bob", YES, @"amy\n", nil);
    o = [ops lastObject];
    check([[o->args objectAtIndex: 0] isEqualToString: @"/etc/cron.allow"], @"cron: allowing adds to cron.allow");
    check([UMOpsSetAccess(@"cron", @"amy", YES, @"amy\n", nil) count] == 0, @"cron: no change, no op");
  }

  defs = @"# comment\nPASS_MAX_DAYS\t99999\n#UMASK\t\t022\nUID_MIN\t\t 1000\n";
  t = UMLoginDefsSet(defs, @"PASS_MAX_DAYS", @"90");
  check(contains(t, @"\nPASS_MAX_DAYS\t90\n"), @"login.defs: value replaced in place");
  t = UMLoginDefsSet(t, @"UMASK", @"027");
  check(contains(t, @"#UMASK\t\t022\nUMASK\t\t027\n"), @"login.defs: new key goes after its commented example");
  t = UMLoginDefsSet(t, @"UID_MIN", nil);
  check(contains(t, @"#UID_MIN") && [[UMDatabase parseLoginDefs: t] objectForKey: @"UID_MIN"] == nil,
        @"login.defs: removing comments the key out");
  check([[[UMDatabase parseLoginDefs: t] objectForKey: @"UMASK"] isEqualToString: @"027"], @"login.defs: parse");

  if ([services length] == 0)
    services = [NSString stringWithContentsOfFile: @"/etc/services"];
  svc = UMParseServices(services);
  check([UMServicesText(svc) isEqualToString: services], @"services: unchanged round trip is byte-identical");
  {
    UMService *s = [[UMService new] autorelease];
    NSMutableArray *items = UMParseServices(@"# x\nssh\t\t22/tcp\t\t\t# SSH\nsmtp\t\t25/tcp\t\tmail\n");
    UMService *ssh = [items objectAtIndex: 1];
    check([ssh->name isEqualToString: @"ssh"] && [ssh->port isEqualToString: @"22"]
          && [ssh->comment isEqualToString: @"SSH"], @"services: parse name/port/comment");
    check([[((UMService *)[items objectAtIndex: 2])->aliases lastObject] isEqualToString: @"mail"],
          @"services: aliases");
    ASSIGN(s->name, @"umtest"); ASSIGN(s->port, @"7777");
    [s->aliases addObject: @"umt"];
    ASSIGN(s->comment, @"test");
    [items addObject: s];
    t = UMServicesText(items);
    check(contains(t, @"umtest\t\t7777/tcp\tumt\t# test"), @"services: new line layout");
    check([((UMService *)[UMParseServices(t) lastObject])->name isEqualToString: @"umtest"],
          @"services: new line parses back");
    ASSIGN(s->port, @"70000");
    check(UMServiceProblem(s, items) != nil, @"services: port range check");
    ASSIGN(s->port, @"25"); ASSIGN(s->name, @"ssh");
    check(UMServiceProblem(s, items) != nil, @"services: duplicate name/proto check");
  }

  t = UMExpandIssue(@"\\S{ID} \\s \\l \\\\ \\n", @"tty3");
  check(contains(t, @"Linux tty3 \\ ") && ![t hasPrefix: @"\\"], @"issue: escapes \\s \\l \\\\ expanded");
  check(contains(UMExpandIssueNet(@"%s on %t 100%%", @"pts/9"), @"Linux on pts/9 100%"), @"issue.net: % escapes");
  check([UMSpecialFiles() count] == 13 && UMSpecialFileForPath(@"/etc/ftpusers")->kind == UMKindUserList,
        @"catalogue of special files");
}

static void cryptTests(void)
{
  NSEnumerator *e = [UMHashMethods() objectEnumerator];
  NSArray *m;
  int ok = 0, n = 0;
  UMPasswordRules r = { 20, YES, YES, YES, YES, YES };
  NSString *pw, *adv;
  double bits;
  while ((m = [e nextObject]) != nil)
    {
      NSString *prefix = [m objectAtIndex: 1], *h;
      if ([prefix length] == 0)
        continue;
      n++;
      h = UMHashPassword(@"Tr0ub4dor&3", prefix);
      if ([h hasPrefix: prefix] && UMCheckPassword(@"Tr0ub4dor&3", h) && !UMCheckPassword(@"wrong", h))
        ok++;
      else
        NSLog(@"hash %@ -> %@", prefix, h);
    }
  check(ok == n, [NSString stringWithFormat: @"crypt: %d/%d hash methods hash and verify", ok, n]);
  check([UMHashPrefixForEncryptMethod(@"SHA512") isEqualToString: @"$6$"]
        && [UMHashPrefixForEncryptMethod(@"YESCRYPT") isEqualToString: @"$y$"], @"crypt: ENCRYPT_METHOD mapping");
  pw = UMGeneratePassword(r);
  check([pw length] == 20 && [pw rangeOfCharacterFromSet: [NSCharacterSet decimalDigitCharacterSet]].location != NSNotFound
        && [pw rangeOfCharacterFromSet: [NSCharacterSet uppercaseLetterCharacterSet]].location != NSNotFound
        && [pw rangeOfCharacterFromSet: [NSCharacterSet characterSetWithCharactersInString: @"Il1O0o|"]].location == NSNotFound,
        @"generator: length, classes, no ambiguous characters");
  check(![UMGeneratePassword(r) isEqualToString: pw], @"generator: random");
  check(UMPasswordStrength(@"password", nil, &bits, &adv) == 0 && contains(adv, @"dictionary"),
        @"strength: dictionary word is very weak");
  check(UMPasswordStrength(@"carol1999", [NSArray arrayWithObject: @"carol"], &bits, &adv) == 0
        && contains(adv, @"carol"), @"strength: contains the user name");
  check(UMPasswordStrength(pw, nil, &bits, &adv) == 4, @"strength: generated password is strong");
  if (UMGeneratePassphrase(5))
    check([[UMGeneratePassphrase(5) componentsSeparatedByString: @"-"] count] == 5, @"passphrase: five words");
}

static void sessionTests(void)
{
  NSArray *a = UMParseLastJSON(fixture(@"last-wtmpdb.json"));
  UMSession *s;
  check([a count] == 4, @"last -j: four entries");
  s = [a objectAtIndex: 0];
  check([s->user isEqualToString: @"root"] && [s->login isEqualToString: @"2026-12-18 19:52"]
        && [s->length isEqualToString: @"00:15"], @"last -j: times and length");
  check([((UMSession *)[a objectAtIndex: 2])->tty isEqualToString: @"system"], @"last -j: reboot entry");
  a = UMParseLastText(fixture(@"last-iso.txt"));
  check([a count] == 5, @"last text: five entries, footer skipped");
  s = [a objectAtIndex: 4];
  check([s->host isEqualToString: @"192.0.2.7"] && [s->logout isEqualToString: @"crash"],
        @"last text: host and logout");
  s = [a objectAtIndex: 1];
  check([s->logout isEqualToString: @"still logged in"] && [s->host length] == 0,
        @"last text: still logged in, no host");
  a = UMParseWho(@"carol    seat0        2026-12-14 11:24   ?          3181\n"
                 @"carol    tty2         2026-12-14 11:24  old         3181\n"
                 @"dave     pts/3        2026-12-30 09:12 00:05        4242 (192.0.2.4)\n");
  check([a count] == 3 && ((UMSession *)[a objectAtIndex: 1])->idleSeconds == 86400
        && ((UMSession *)[a objectAtIndex: 2])->idleSeconds == 300
        && [((UMSession *)[a objectAtIndex: 2])->host isEqualToString: @"192.0.2.4"]
        && ((UMSession *)[a objectAtIndex: 2])->pid == 4242, @"who -u parser (no utmp on Debian 13)");
  {
    UMUser *u = [UMUser userWithPasswdLine: @"carol:x:1000:1000:Carol Example,Room 42,555-0100,555-0199:/home/carol:/bin/bash"];
    UMSession *x = [[UMSession new] autorelease];
    NSString *rep;
    ASSIGN(x->user, @"carol"); ASSIGN(x->tty, @"pts/1"); ASSIGN(x->host, @"192.0.2.9");
    ASSIGN(x->login, @"2026-12-30 10:00"); x->idleSeconds = 600;
    rep = UMFingerReport(u, [NSArray arrayWithObject: x],
                         [NSDictionary dictionaryWithObjectsAndKeys: @"Do things.\n", @".plan",
                                       [NSNull null], @".project", nil]);
    check(contains(rep, @"Login: carol") && contains(rep, @"Name: Carol Example")
          && contains(rep, @"Office: Room 42, 555-0100") && contains(rep, @"Home Phone: 555-0199")
          && contains(rep, @"On since 2026-12-30 10:00 on pts/1 from 192.0.2.9")
          && contains(rep, @"10 min idle") && contains(rep, @"Plan:\nDo things.")
          && contains(rep, @"Project (not readable)"), @"finger report layout");
  }
}

static void opsTests(void)
{
  UMDatabase *db = [[UMDatabase new] autorelease];
  UMUserSpec *s;
  UMUser *old;
  UMAccessFiles *af = [[UMAccessFiles new] autorelease];
  NSArray *ops, *a;
  UMGroupSpec *gs;

  [db parsePasswd: @"carol:x:1000:1000:Carol:/home/carol:/bin/bash\n"
            group: @"users:x:100:\nsudo:x:27:carol\ncarol:x:1000:\n"];
  [db parseShadow: @"carol:$y$a$b:20000:0:99999:7:::\n"];
  [db->loginDefs setObject: @"99999" forKey: @"PASS_MAX_DAYS"];

  s = [[UMUserSpec new] autorelease];
  s->user = [UMUser new];
  ASSIGN(s->user->name, @"erin");
  s->user->uid = -1;
  s->user->gid = 100;
  ASSIGN(s->user->gecos, @"Erin");
  ASSIGN(s->user->home, @"/home/erin");
  ASSIGN(s->user->shell, @"/bin/sh");
  s->user->maxDays = 90;
  s->user->expireDate = UMDayFromString(@"2027-01-31");
  s->groups = [[NSArray arrayWithObject: @"sudo"] retain];
  s->userGroup = YES;
  s->createHome = YES;
  s->presetHash = @"$y$preset";
  s->forceChange = YES;
  s->ftpDenied = [[NSNumber numberWithBool: YES] retain];
  s->fingerFiles = [[NSMutableDictionary dictionaryWithObject: @"plan" forKey: @".plan"] retain];
  ops = UMOpsCreateUser(s, db, af);
  a = argvOf(ops, @"useradd");
  check([joined(a) isEqualToString: @"useradd -U -G sudo -c Erin -d /home/erin -m -s /bin/sh -e 2027-01-31 erin"],
        [NSString stringWithFormat: @"create: useradd argv (%@)", joined(a)]);
  check([joined(argvOf(ops, @"chage")) isEqualToString: @"chage -M 90 -d 0 erin"], @"create: chage argv");
  {
    UMOp *cp = nil;
    NSEnumerator *e = [ops objectEnumerator];
    UMOp *o;
    while ((o = [e nextObject]) != nil)
      if ([[[o argv] objectAtIndex: 0] isEqual: @"chpasswd"])
        cp = o;
    check(cp && cp->secret && [[[[NSString alloc] initWithData: cp->data encoding: NSUTF8StringEncoding] autorelease]
                                isEqualToString: @"erin:$y$preset\n"]
          && !contains([cp commandLine], @"preset"), @"create: chpasswd -e via stdin, hidden in the log");
  }
  check([[[ops lastObject] commandLine] hasPrefix: @"write ~erin/.plan"], @"create: finger file last");

  old = [db userNamed: @"carol"];
  s = [UMUserSpec specForUser: old db: db];
  check([UMOpsModifyUser(old, s, db, af) count] == 0, @"modify: no change, no ops");
  ASSIGN(s->user->name, @"caro");
  ASSIGN(s->user->shell, @"/bin/zsh");
  ASSIGN(s->groups, [NSArray array]);
  s->renameGroup = YES;
  s->lockState = 1;
  s->user->expireDate = -1;
  s->user->inactiveDays = 5;
  ops = UMOpsModifyUser(old, s, db, af);
  check([joined(argvOf(ops, @"usermod")) isEqualToString: @"usermod -l caro -G  -s /bin/zsh carol"],
        [NSString stringWithFormat: @"modify: usermod argv (%@)", joined(argvOf(ops, @"usermod"))]);
  check([joined(argvOf(ops, @"groupmod")) isEqualToString: @"groupmod -n caro carol"], @"modify: private group renamed");
  check([joined(argvOf(ops, @"chage")) isEqualToString: @"chage -I 5 caro"], @"modify: chage only what changed");
  check([[[ops lastObject] commandLine] isEqualToString: @"usermod -L caro"], @"modify: lock last");

  ops = UMOpsDeleteUser(old, YES, YES, db, af);
  check([[[ops objectAtIndex: 0] commandLine] isEqualToString: @"crontab -u carol -r"]
        && [joined([[ops objectAtIndex: 1] argv]) isEqualToString: @"userdel -r carol"], @"delete: crontab, userdel -r");

  gs = [[UMGroupSpec new] autorelease];
  ASSIGN(gs->name, @"qa");
  gs->gid = 2500;
  ASSIGN(gs->members, ([NSArray arrayWithObjects: @"carol", @"dave", nil]));
  ASSIGN(gs->admins, [NSArray arrayWithObject: @"carol"]);
  gs->passwordAction = 1;
  gs->presetHash = @"$y$g";
  ops = UMOpsCreateGroup(gs);
  check([joined([[ops objectAtIndex: 0] argv]) isEqualToString: @"groupadd -g 2500 qa"]
        && [joined([[ops objectAtIndex: 1] argv]) isEqualToString: @"groupmod -U carol,dave qa"]
        && [joined([[ops objectAtIndex: 2] argv]) isEqualToString: @"gpasswd -A carol qa"],
        @"group create: groupadd, members, admins");
  check(UMCheckGroupSpec(gs, nil, db) != nil, @"group check: unknown member refused");
  check(UMCheckUserSpec(s, old, db) == nil, @"user check: rename ok");
  ASSIGN(s->user->name, @"bad name");
  check(UMCheckUserSpec(s, old, db) != nil, @"user check: bad name refused");
}

/* ------------------------------------------------------------------ live */

static UMDatabase *DB(UMAppController *c) { return [c database]; }

static void helperSecurityTests(void)
{
  NSString *err = nil;
  [[UMPrivilege shared] run: [NSArray arrayWithObject:
                               [UMOp write: @"/etc/passwd" text: @"x" mode: @"644"]] error: &err];
  check(contains(err, @"not an allowed file"), @"helper: refuses to write /etc/passwd directly");
  err = nil;
  [[UMPrivilege shared] run: [NSArray arrayWithObject:
                               [UMOp exec: [NSArray arrayWithObjects: @"sh", @"-c", @"id", nil]]] error: &err];
  check(contains(err, @"program not allowed"), @"helper: refuses programs outside the whitelist");
  err = nil;
  [[UMPrivilege shared] run: [NSArray arrayWithObject:
                               [UMOp userFile: @"carol" name: @"../../etc/x" text: @"x"]] error: &err];
  check(contains(err, @"not an allowed user file"), @"helper: refuses arbitrary user files");
  err = nil;
  [[UMPrivilege shared] run: [NSArray arrayWithObject:
                               [UMOp chmod: @"/etc/update-motd.d/../shadow" mode: @"777"]] error: &err];
  check(contains(err, @"update-motd.d"), @"helper: chmod only for update-motd.d scripts");
}

static void liveUserTests(UMAppController *c)
{
  UMUserPanel *p;
  NSString *problem, *sh, *pw;
  NSArray *ops;
  UMUser *u;

  /* no false changes for existing accounts */
  p = [[[UMUserPanel alloc] initWithUser: [DB(c) userNamed: @"carol"] database: DB(c)] autorelease];
  ops = [p operations: &problem];
  check(ops && [ops count] == 0, [NSString stringWithFormat: @"panel: carol unchanged -> no ops (%@)", ops]);
  p = [[[UMUserPanel alloc] initWithUser: [DB(c) userNamed: @"dave"] database: DB(c)] autorelease];
  ops = [p operations: &problem];
  check(ops && [ops count] == 0, [NSString stringWithFormat: @"panel: dave (locked, aged) unchanged -> no ops (%@)", ops]);

  /* create */
  p = [[[UMUserPanel alloc] initWithUser: nil database: DB(c)] autorelease];
  [p setValue: @"erin" forField: @"name"];
  [p setValue: @"Erin Test" forField: @"full"];
  [p setValue: @"R1" forField: @"room"];
  [p setValue: @"555-1" forField: @"work"];
  [p setValue: @"555-2" forField: @"homephone"];
  [p setValue: @"/bin/sh" forField: @"shell"];
  [p setValue: @"1" forField: @"group:sudo"];
  [p setValue: @"1" forField: @"group:users"];
  [p setValue: @"Correct-Horse-9-Battery" forField: @"password"];
  [p setValue: @"Correct-Horse-9-Battery" forField: @"password2"];
  [p setValue: @"90" forField: @"max"];
  [p setValue: @"0" forField: @"never"];
  [p setValue: @"2027-06-30" forField: @"expire"];
  [p setValue: @"0" forField: @"ftp"];
  [p setValue: @"0" forField: @"cron"];
  [p setValue: @"1" forField: @"hush"];
  [p setValue: @"Testing UserManager." forField: @"plan"];
  [p setValue: @"0 4 * * * true" forField: @"crontab"];
  check([[p operations: &problem] count] > 5, [NSString stringWithFormat: @"create erin: ops built (%@)", problem]);
  check([p apply], [NSString stringWithFormat: @"create erin: applied (%@)", UMLastAlert]);
  sh = sb(@"/etc/passwd");
  check(contains(sh, @"erin:x:") && contains(line(sh, @"erin:"), @":Erin Test,R1,555-1,555-2:/home/erin:/bin/sh"),
        [NSString stringWithFormat: @"create erin: passwd line (%@)", line(sh, @"erin:")]);
  u = [DB(c) userNamed: @"erin"];
  check(u && [u->hash hasPrefix: @"$y$"] && UMCheckPassword(@"Correct-Horse-9-Battery", u->hash),
        @"create erin: yescrypt hash verifies");
  check(u && u->maxDays == 90 && u->expireDate == UMDayFromString(@"2027-06-30"), @"create erin: aging and expiry");
  check([[DB(c) groupNamesOfUser: @"erin"] isEqual: ([NSArray arrayWithObjects: @"sudo", @"users", nil])]
        && [DB(c) groupNamed: @"erin"] != nil, @"create erin: groups and private group");
  check(sbExists(@"/home/erin") && [sb(@"/home/erin/.plan") isEqualToString: @"Testing UserManager.\n"]
        && sbExists(@"/home/erin/.hushlogin"), @"create erin: home, .plan, .hushlogin");
  check([UMListEntries(sb(@"/etc/ftpusers")) containsObject: @"erin"]
        && contains(sb(@"/etc/ftpusers"), @"# /etc/ftpusers"), @"create erin: listed in ftpusers, comment kept");
  check([UMListEntries(sb(@"/etc/cron.deny")) containsObject: @"erin"], @"create erin: cron.deny created");
  check(contains(sb(@"/var/spool/cron/crontabs/erin"), @"0 4 * * * true"), @"create erin: crontab written");
  check(contains([c logContents], @"useradd") && !contains([c logContents], @"Correct-Horse"),
        @"log has the commands, never the password");

  /* modify: rename, lock, groups, ftp back, cron back, remove plan, new bcrypt password, force change */
  p = [[[UMUserPanel alloc] initWithUser: [DB(c) userNamed: @"erin"] database: DB(c)] autorelease];
  [p setValue: @"erin2" forField: @"name"];
  [p setValue: @"1" forField: @"renamegroup"];
  [p setValue: @"0" forField: @"group:sudo"];
  [p setValue: @"1" forField: @"ftp"];
  [p setValue: @"1" forField: @"cron"];
  [p setValue: @"" forField: @"plan"];
  [p setValue: @"1" forField: @"pwaction"];
  [p setValue: @"bcrypt (Blowfish)" forField: @"hash"];
  [p setValue: @"An0ther-Secret-Phrase" forField: @"password"];
  [p setValue: @"An0ther-Secret-Phrase" forField: @"password2"];
  [p setValue: @"1" forField: @"lock"];
  [p setValue: @"1" forField: @"force"];
  check([p apply], [NSString stringWithFormat: @"modify erin -> erin2: applied (%@)", UMLastAlert]);
  u = [DB(c) userNamed: @"erin2"];
  check(u && ![DB(c) userNamed: @"erin"] && [DB(c) groupNamed: @"erin2"] && ![DB(c) groupNamed: @"erin"],
        @"modify: user and private group renamed");
  check(u && [u->hash hasPrefix: @"!$2b$"] && UMCheckPassword(@"An0ther-Secret-Phrase", [u->hash substringFromIndex: 1])
        && [u mustChangePassword], @"modify: bcrypt hash, locked, must change");
  check([[DB(c) groupNamesOfUser: @"erin2"] isEqual: [NSArray arrayWithObject: @"users"]], @"modify: left sudo");
  pw = sb(@"/etc/ftpusers");
  check(![UMListEntries(pw) containsObject: @"erin"] && ![UMListEntries(pw) containsObject: @"erin2"],
        @"modify: ftp allowed again (renamed entry removed)");
  check(![UMListEntries(sb(@"/etc/cron.deny")) containsObject: @"erin2"]
        && ![UMListEntries(sb(@"/etc/cron.deny")) containsObject: @"erin"], @"modify: cron allowed again");
  check(!sbExists(@"/home/erin/.plan"), @"modify: empty plan removes ~/.plan");
  check(!sbExists(@"/var/spool/cron/crontabs/erin") && contains(sb(@"/var/spool/cron/crontabs/erin2"), @"0 4"),
        @"modify: crontab follows the rename");

  /* menu actions */
  [[c userTable] reloadData];
  UMExecute([NSArray arrayWithObject: [UMOp exec: [NSArray arrayWithObjects: @"usermod", @"-U", @"erin2", nil]]], @"unlock");
  check(![[DB(c) userNamed: @"erin2"] isLocked], @"unlock via usermod -U");

  /* refused input */
  p = [[[UMUserPanel alloc] initWithUser: nil database: DB(c)] autorelease];
  [p setValue: @"carol" forField: @"name"];
  [p setValue: @"x" forField: @"password"];
  [p setValue: @"y" forField: @"password2"];
  check([p operations: &problem] == nil && contains(problem, @"differ"), @"panel: password mismatch refused");
  [p setValue: @"x" forField: @"password2"];
  check([p operations: &problem] == nil && contains(problem, @"already exists"), @"panel: duplicate user refused");
  /* system account defaults */
  p = [[[UMUserPanel alloc] initWithUser: nil database: DB(c)] autorelease];
  [p setValue: @"svcx" forField: @"name"];
  [p setValue: @"1" forField: @"system"];
  ops = [p operations: &problem];
  check([joined(argvOf(ops, @"useradd")) isEqualToString: @"useradd -r -U -d /var/lib/svcx -M -s /usr/sbin/nologin svcx"],
        [NSString stringWithFormat: @"panel: system account defaults (%@)", joined(argvOf(ops, @"useradd"))]);
  check([p apply] && [DB(c) userNamed: @"svcx"] && [DB(c) userNamed: @"svcx"]->uid < 1000,
        @"panel: system account created below UID_MIN");
}

static void liveGroupTests(UMAppController *c)
{
  UMGroupPanel *p = [[[UMGroupPanel alloc] initWithGroup: nil database: DB(c)] autorelease];
  UMGroup *g;
  NSString *problem;
  [p setValue: @"testers" forField: @"name"];
  [p setValue: @"2500" forField: @"gid"];
  [p setValue: @"1" forField: @"member:carol"];
  [p setValue: @"1" forField: @"member:erin2"];
  [p setValue: @"1" forField: @"admin:carol"];
  [p setValue: @"1" forField: @"pwaction"];
  [p setValue: @"grp-Pass-77" forField: @"password"];
  check([p apply], [NSString stringWithFormat: @"group create: applied (%@)", UMLastAlert]);
  g = [DB(c) groupNamed: @"testers"];
  check(g && g->gid == 2500 && [[NSSet setWithArray: g->members] isEqual:
                                   [NSSet setWithObjects: @"carol", @"erin2", nil]], @"group create: gid and members");
  check(g && [g->admins isEqual: [NSArray arrayWithObject: @"carol"]] && [g hasPassword]
        && UMCheckPassword(@"grp-Pass-77", g->hash), @"group create: admin and password in gshadow");

  p = [[[UMGroupPanel alloc] initWithGroup: g database: DB(c)] autorelease];
  check([p operations: &problem] && [[p operations: &problem] count] == 0, @"group panel: unchanged -> no ops");
  [p setValue: @"qa" forField: @"name"];
  [p setValue: @"0" forField: @"member:carol"];
  [p setValue: @"0" forField: @"admin:carol"];
  [p setValue: @"2" forField: @"pwaction"];
  check([p apply], [NSString stringWithFormat: @"group modify: applied (%@)", UMLastAlert]);
  g = [DB(c) groupNamed: @"qa"];
  check(g && ![DB(c) groupNamed: @"testers"] && [g->members isEqual: [NSArray arrayWithObject: @"erin2"]]
        && [g->admins count] == 0 && ![g hasPassword], @"group modify: renamed, member/admin removed, password removed");
  check(contains(sb(@"/etc/gshadow"), @"\nqa:"), @"group modify: gshadow follows");
}

static void liveFilesTests(UMAppController *c)
{
  UMFilesView *fv = [c filesView];
  NSEnumerator *e = [UMSpecialFiles() objectEnumerator];
  UMSpecialFile *f;
  NSString *t;
  NSMutableArray *svc;
  BOOL clean = YES;
  struct stat st;

  while ((f = [e nextObject]) != nil)
    {
      [fv selectPath: f->path];
      if ([fv isDirty])
        {
          clean = NO;
          NSLog(@"dirty right after opening: %@", f->path);
        }
    }
  check(clean, @"files: no editor reports changes right after opening");

  [fv selectPath: @"/etc/nologin"];
  [fv setExists: YES];
  [[fv textView] setString: @"Maintenance until 18:00.\n"];
  check([fv isDirty] && [fv save] && [sb(@"/etc/nologin") isEqualToString: @"Maintenance until 18:00.\n"],
        @"nologin: created with a message");
  [fv setExists: NO];
  check([fv save] && !sbExists(@"/etc/nologin"), @"nologin: removed again");

  [fv selectPath: @"/etc/issue"];
  [[fv textView] setString: @"Welcome to \\n on \\l (\\s \\m)\n"];
  t = [fv preview];
  check(contains(t, @" on tty1 (Linux ") && !contains(t, @"\\n"), @"issue: preview expands escapes");
  check([fv save] && [sb(@"/etc/issue") isEqualToString: @"Welcome to \\n on \\l (\\s \\m)\n"], @"issue: saved verbatim");

  [fv selectPath: @"/etc/motd"];
  [[fv textView] setString: @"Be nice.\n"];
  [fv setMotdScript: @"10-uname" enabled: NO];
  check([fv save] && [sb(@"/etc/motd") isEqualToString: @"Be nice.\n"]
        && stat([[sandbox stringByAppendingString: @"/etc/update-motd.d/10-uname"] fileSystemRepresentation], &st) == 0
        && (st.st_mode & 0111) == 0, @"motd: text saved, update-motd.d script disabled");

  [fv selectPath: @"/etc/ftpusers"];
  [fv setListed: YES name: @"dave"];
  [fv setListed: NO name: @"nobody"];
  check([fv save] && [UMListEntries(sb(@"/etc/ftpusers")) containsObject: @"dave"]
        && ![UMListEntries(sb(@"/etc/ftpusers")) containsObject: @"nobody"]
        && [sb(@"/etc/ftpusers") hasPrefix: @"# /etc/ftpusers"], @"ftpusers: add and remove, header kept");

  [fv selectPath: @"/etc/cron.allow"];
  [fv setListed: YES name: @"carol"];
  check([fv save] && [sb(@"/etc/cron.allow") hasPrefix: @"# /etc/cron.allow"]
        && [UMListEntries(sb(@"/etc/cron.allow")) isEqual: [NSArray arrayWithObject: @"carol"]],
        @"cron.allow: created with header and carol");
  check(!UMUserMayUse(@"dave", sb(@"/etc/cron.allow"), sb(@"/etc/cron.deny"))
        && UMUserMayUse(@"carol", sb(@"/etc/cron.allow"), sb(@"/etc/cron.deny")), @"cron.allow: policy now allow-list");
  [fv setExists: NO];
  check([fv save] && !sbExists(@"/etc/cron.allow"), @"cron.allow: removed");

  [fv selectPath: @"/etc/shells"];
  [fv setListed: YES name: @"/usr/bin/zsh"];
  check([fv save] && [UMListEntries(sb(@"/etc/shells")) containsObject: @"/usr/bin/zsh"], @"shells: added");

  [fv selectPath: @"/etc/securetty"];
  [fv setExists: YES];
  [fv setListed: YES name: @"tty1"];
  check([fv save] && [UMListEntries(sb(@"/etc/securetty")) isEqual: [NSArray arrayWithObject: @"tty1"]],
        @"securetty: created");

  [fv selectPath: @"/etc/login.defs"];
  [fv setLoginDef: @"PASS_MAX_DAYS" value: @"180"];
  [fv setLoginDef: @"UMASK" value: @"027"];
  [fv setLoginDef: @"LOGIN_RETRIES" value: @""];
  t = nil;
  check([fv save] && contains((t = sb(@"/etc/login.defs")), @"PASS_MAX_DAYS\t180")
        && contains(t, @"UMASK") && contains(t, @"#LOGIN_RETRIES") && contains(t, @"# test login.defs"),
        @"login.defs: set in place, add, comment out");
  check([DB(c) loginDefsLong: @"PASS_MAX_DAYS" default: 0] == 180, @"login.defs: database reloaded");

  [fv selectPath: @"/etc/services"];
  [fv addService: @"umtest" port: @"7777" proto: @"tcp" aliases: @"umt" comment: @"UserManager test"];
  [fv removeServiceNamed: @"echo" proto: @"udp"];
  check([fv save], @"services: saved");
  svc = UMParseServices(sb(@"/etc/services"));
  {
    NSEnumerator *x = [svc objectEnumerator];
    id it;
    BOOL um = NO, echoUdp = NO, echoTcp = NO;
    while ((it = [x nextObject]) != nil)
      if ([it isKindOfClass: [UMService class]])
        {
          UMService *s = it;
          if ([s->name isEqualToString: @"umtest"] && [s->port isEqualToString: @"7777"]) um = YES;
          if ([s->name isEqualToString: @"echo"] && [s->proto isEqualToString: @"udp"]) echoUdp = YES;
          if ([s->name isEqualToString: @"echo"] && [s->proto isEqualToString: @"tcp"]) echoTcp = YES;
        }
    check(um && !echoUdp && echoTcp && [sb(@"/etc/services") hasPrefix: @"# Network services"]
          && contains(sb(@"/etc/services"), @"ssh\t\t22/tcp\t\t\t\t# SSH Remote Login Protocol"),
          @"services: added, removed, other lines byte-identical");
  }
}

static void liveDeleteTests(UMAppController *c)
{
  UMUser *u = [DB(c) userNamed: @"erin2"];
  UMGroup *g = [DB(c) groupNamed: @"qa"];
  /* put erin2 on lists so cleaning can be checked */
  UMExecute([NSArray arrayWithObject: [UMOp write: @"/etc/at.deny" text: @"erin2\nbob\n" mode: @"644"]], @"setup");
  u = [DB(c) userNamed: @"erin2"];
  check(UMExecute(UMOpsDeleteUser(u, YES, YES, DB(c), [UMAccessFiles current]), @"delete erin2"),
        [NSString stringWithFormat: @"delete user: applied (%@)", UMLastAlert]);
  /* in the user namespace erin2's UID is not mapped, so userdel sees a
     home directory "not owned by erin2" and keeps it (exit 12) */
  check(![DB(c) userNamed: @"erin2"] && !sbExists(@"/var/spool/cron/crontabs/erin2")
        && [UMListEntries(sb(@"/etc/at.deny")) isEqual: [NSArray arrayWithObject: @"bob"]],
        @"delete user: account, crontab and list entries gone");
  check(contains(UMLastAlert, @"home directory kept"), @"delete user: userdel status 12 reported as a message");
  g = [DB(c) groupNamed: @"qa"];
  check(g && UMExecute(UMOpsDeleteGroup(g), @"delete qa") && ![DB(c) groupNamed: @"qa"], @"delete group");
  check(!UMExecute(UMOpsDeleteGroup([DB(c) groupNamed: @"carol"]), @"delete carol group")
        && contains(UMLastAlert, @"primary group"), @"delete group: groupdel refuses a primary group");
}

static void uiTests(UMAppController *c)
{
  NSTabView *t = [c tabs];
  [t selectTabViewItemWithIdentifier: @"groups"];
  [c selectGroupNamed: @"sudo"];
  [t selectTabViewItemWithIdentifier: @"logins"];
  [t selectTabViewItemWithIdentifier: @"files"];
  [t selectTabViewItemWithIdentifier: @"users"];
  [c selectUserNamed: @"carol"];
  check([[c userTable] selectedRow] >= 0, @"ui: tabs switch, user selectable");
  [c performSelector: @selector(authenticate:) withObject: nil];
  check([c database]->shadowLoaded, @"ui: authenticate keeps shadow data");
}

void UMRunSelfTest(UMAppController *c)
{
  NSString *script = [[[NSFileManager defaultManager] currentDirectoryPath]
                       stringByAppendingPathComponent: @"tests/make-sandbox.sh"];
  int st;
  NSString *out;
  UMNoDialogs = YES;

  modelTests();
  filesTests();
  cryptTests();
  sessionTests();
  opsTests();

  sandbox = [[NSString stringWithFormat: @"/tmp/um-selftest-%d", getpid()] retain];
  out = UMRun(@"/bin/sh", [NSArray arrayWithObjects: script, sandbox, nil], nil, nil, &st, NULL, 30);
  check(st == 0, [NSString stringWithFormat: @"sandbox created (%@)", out]);
  UMRun(UMFindProgram(@"unshare"), [NSArray arrayWithObjects: @"-r", @"true", nil], nil, nil, &st, NULL, 10);
  if (st != 0)
    NSLog(@"SELFTEST skip: unprivileged user namespaces are not available, no live tests");
  else
    {
      UMSetRoot(sandbox);
      [[UMPrivilege shared] setMode: UMModeAuto];
      check([[UMPrivilege shared] effectiveMode] == UMModeUnshare, @"prefix tree -> unshare mode");
      [c reload];
      check([[c database] userNamed: @"carol"] && [c database]->shadowLoaded
            && [[c userRows] count] == 3, @"sandbox loaded (root, carol, dave shown)");
      helperSecurityTests();
      liveUserTests(c);
      liveGroupTests(c);
      liveFilesTests(c);
      liveDeleteTests(c);
      uiTests(c);
    }

  NSLog(@"SELFTEST done: %d passed, %d failed", passes, failures);
  if (![[NSUserDefaults standardUserDefaults] boolForKey: @"UMSelfTestKeep"])
    [[NSFileManager defaultManager] removeFileAtPath: sandbox handler: nil];
  [[NSUserDefaults standardUserDefaults] synchronize];
  if ([[NSUserDefaults standardUserDefaults] boolForKey: @"UMSelfTestStay"])
    {
      UMNoDialogs = NO;
      return;
    }
  fflush(stderr);
  _exit(failures ? 1 : 0);
}
