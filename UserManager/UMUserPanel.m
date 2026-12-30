#import "UMUserPanel.h"
#import "UMAppController.h"
#import "UMCrypt.h"
#import "UMFiles.h"
#import "UMPrivilege.h"
#import "UMSessions.h"
#import "UMUI.h"

#define TABW 600
#define TABH 452

static NSString *dayField(long v)
{
  return v < 0 ? @"" : [NSString stringWithFormat: @"%ld", v];
}

static long dayValue(NSTextField *f)
{
  NSString *s = [[f stringValue] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceCharacterSet]];
  return [s length] ? [s intValue] : -1;
}

@interface UMUserPanel (Private)
- (void) pwActionChanged: (id)sender;
- (void) neverChanged: (id)sender;
- (void) reloadGroups: (id)sender;
- (void) loadUserFiles;
- (void) systemChanged: (id)sender;
- (void) updateInfo;
- (void) loadPrivileged: (id)sender;
- (UMUserSpec *) spec;
- (NSDictionary *) currentFiles;
- (void) changed: (id)sender;
@end

@implementation UMUserPanel

+ (BOOL) runForUser: (UMUser *)u database: (UMDatabase *)d
{
  UMUserPanel *p = [[[UMUserPanel alloc] initWithUser: u database: d] autorelease];
  return [p run];
}

- (NSPanel *) panel { return panel; }

/* ------------------------------------------------------------ build */

- (void) buildAccount: (UMFlippedView *)v
{
  NSArray *g = old ? [old gecosFields] : [NSArray arrayWithObjects: @"", @"", @"", @"", @"", nil];
  NSEnumerator *e;
  UMGroup *gr;
  float y = 14;

  UMLabel(v, @"Login name:", NSMakeRect(14, y + 2, 110, 20));
  nameField = UMField(v, old ? old->name : @"", NSMakeRect(130, y, 180, 24));
  [nameField setDelegate: (id)self];
  UMLabel(v, @"UID:", NSMakeRect(330, y + 2, 40, 20));
  uidField = UMField(v, old ? [NSString stringWithFormat: @"%ld", old->uid] : @"",
                     NSMakeRect(370, y, 90, 24));
  if (!old)
    UMSmallLabel(v, @"empty = next free", NSMakeRect(466, y + 6, 110, 14));
  y += 34;

  UMLabel(v, @"Primary group:", NSMakeRect(14, y + 3, 110, 20));
  groupPopup = UMPopup(v, nil, NSMakeRect(130, y, 180, 26), self, @selector(changed:));
  e = [[db->groups sortedArrayUsingSelector: @selector(compareByName:)] objectEnumerator];
  while ((gr = [e nextObject]) != nil)
    {
      [groupPopup addItemWithTitle: [NSString stringWithFormat: @"%@ (%ld)", gr->name, gr->gid]];
      [[groupPopup lastItem] setRepresentedObject: gr];
      if (old && gr->gid == old->gid)
        [groupPopup selectItem: [groupPopup lastItem]];
      else if (!old && [gr->name isEqualToString: @"users"])
        [groupPopup selectItem: [groupPopup lastItem]];
    }
  if (old)
    renameGroupSwitch = UMSwitch(v, @"Rename the group of the same name too",
                                 NSMakeRect(320, y + 3, 260, 20), nil, NULL);
  else
    {
      userGroupSwitch = UMSwitch(v, @"Create a group with the same name",
                                 NSMakeRect(320, y + 3, 260, 20), self, @selector(changed:));
      [userGroupSwitch setState: ![[db->loginDefs objectForKey: @"USERGROUPS_ENAB"]
                                    isEqualToString: @"no"]];
    }
  y += 40;

  UMBoldLabel(v, @"Personal information (GECOS, see chfn(1) and finger(1))",
              NSMakeRect(14, y, 400, 18));
  y += 24;
  UMLabel(v, @"Full name:", NSMakeRect(14, y + 2, 110, 20));
  fullField = UMField(v, [g objectAtIndex: 0], NSMakeRect(130, y, 440, 24));
  y += 30;
  UMLabel(v, @"Room:", NSMakeRect(14, y + 2, 110, 20));
  roomField = UMField(v, [g objectAtIndex: 1], NSMakeRect(130, y, 170, 24));
  UMLabel(v, @"Work phone:", NSMakeRect(310, y + 2, 90, 20));
  workField = UMField(v, [g objectAtIndex: 2], NSMakeRect(400, y, 170, 24));
  y += 30;
  UMLabel(v, @"Home phone:", NSMakeRect(14, y + 2, 110, 20));
  homePhoneField = UMField(v, [g objectAtIndex: 3], NSMakeRect(130, y, 170, 24));
  UMLabel(v, @"Other:", NSMakeRect(310, y + 2, 90, 20));
  otherField = UMField(v, [g objectAtIndex: 4], NSMakeRect(400, y, 170, 24));
  y += 40;

  UMLabel(v, @"Home directory:", NSMakeRect(14, y + 2, 110, 20));
  homeField = UMField(v, old ? old->home : @"", NSMakeRect(130, y, 300, 24));
  if (old)
    moveHomeSwitch = UMSwitch(v, @"Move contents", NSMakeRect(440, y + 2, 130, 20), nil, NULL);
  else
    {
      createHomeSwitch = UMSwitch(v, @"Create it", NSMakeRect(440, y + 2, 130, 20),
                                  self, @selector(changed:));
      [createHomeSwitch setState: NSOnState];
    }
  y += 30;
  if (!old)
    {
      UMLabel(v, @"Copy files from:", NSMakeRect(14, y + 2, 110, 20));
      skelField = UMField(v, @"/etc/skel", NSMakeRect(130, y, 300, 24));
      y += 30;
    }
  UMLabel(v, @"Login shell:", NSMakeRect(14, y + 2, 110, 20));
  shellBox = [[[NSComboBox alloc] initWithFrame: NSMakeRect(130, y, 300, 24)] autorelease];
  [shellBox addItemsWithObjectValues: [db shellChoices]];
  [shellBox setStringValue: old ? old->shell
            : ([db->shells containsObject: @"/bin/bash"] ? @"/bin/bash"
               : ([db->shells count] ? [db->shells objectAtIndex: 0] : @"/bin/sh"))];
  [v addSubview: shellBox];
  y += 34;
  if (!old)
    {
      systemSwitch = UMSwitch(v, @"System account (UID below UID_MIN, no aging, no home by default)",
                              NSMakeRect(14, y, 520, 20), self, @selector(systemChanged:));
      y += 26;
    }
  else
    {
      NSString *s = [NSString stringWithFormat: @"Status: %@%@", [old statusString],
                              [db isSystemUser: old] ? @"   (system account)" : @""];
      UMLabel(v, s, NSMakeRect(14, y, 540, 20));
    }
}

- (void) buildPassword: (UMFlippedView *)v
{
  NSEnumerator *e = [UMHashMethods() objectEnumerator];
  NSArray *m;
  NSBox *box;
  UMFlippedView *b;
  float y = 14;

  UMLabel(v, @"Password:", NSMakeRect(14, y + 3, 110, 20));
  pwAction = UMPopup(v, old ? [NSArray arrayWithObjects: @"Keep the current password",
                                       @"Set a new password",
                                       @"Remove the password (log in without one!)", nil]
                            : [NSArray arrayWithObjects: @"No password yet (account disabled)",
                                       @"Set a password", nil],
                     NSMakeRect(130, y, 300, 26), self, @selector(pwActionChanged:));
  if (!old)
    [pwAction selectItemAtIndex: 1];
  y += 36;
  UMLabel(v, @"New password:", NSMakeRect(14, y + 2, 110, 20));
  pw1 = UMSecureField(v, NSMakeRect(130, y, 220, 24));
  [pw1 setDelegate: (id)self];
  y += 30;
  UMLabel(v, @"Repeat:", NSMakeRect(14, y + 2, 110, 20));
  pw2 = UMSecureField(v, NSMakeRect(130, y, 220, 24));
  [pw2 setDelegate: (id)self];
  y += 32;
  UMLabel(v, @"Strength:", NSMakeRect(14, y + 2, 110, 20));
  strength = [[[NSLevelIndicator alloc] initWithFrame: NSMakeRect(130, y + 2, 220, 18)] autorelease];
  [strength setMinValue: 0];
  [strength setMaxValue: 4];
  [strength setWarningValue: 2];
  [strength setCriticalValue: 1];
  [[strength cell] setLevelIndicatorStyle: NSContinuousCapacityLevelIndicatorStyle];
  [v addSubview: strength];
  strengthText = UMLabel(v, @"", NSMakeRect(360, y + 2, 220, 20));
  y += 30;
  UMLabel(v, @"Hash method:", NSMakeRect(14, y + 3, 110, 20));
  hashPopup = UMPopup(v, nil, NSMakeRect(130, y, 220, 26), nil, NULL);
  while ((m = [e nextObject]) != nil)
    [hashPopup addItemWithTitle: [m objectAtIndex: 0]];
  y += 40;

  box = UMBox(v, @"Generate", NSMakeRect(10, y, 570, 112));
  b = UMBoxContent(box);
  UMLabel(b, @"Length:", NSMakeRect(8, 8, 60, 20));
  genLength = UMField(b, @"16", NSMakeRect(70, 6, 50, 24));
  genLower = UMSwitch(b, @"a-z", NSMakeRect(136, 8, 60, 20), nil, NULL);
  genUpper = UMSwitch(b, @"A-Z", NSMakeRect(196, 8, 60, 20), nil, NULL);
  genDigits = UMSwitch(b, @"0-9", NSMakeRect(256, 8, 60, 20), nil, NULL);
  genSymbols = UMSwitch(b, @"!#%", NSMakeRect(316, 8, 60, 20), nil, NULL);
  genUnambiguous = UMSwitch(b, @"no l/1/O/0", NSMakeRect(380, 8, 120, 20), nil, NULL);
  [genLower setState: 1]; [genUpper setState: 1]; [genDigits setState: 1];
  [genUnambiguous setState: 1];
  UMButton(b, @"Generate", NSMakeRect(8, 40, 100, 26), self, @selector(generate:));
  UMButton(b, @"Passphrase", NSMakeRect(116, 40, 100, 26), self, @selector(passphrase:));
  pwShown = UMField(b, @"", NSMakeRect(226, 41, 330, 24));
  [pwShown setEditable: NO];
  [pwShown setFont: UMMonoFont()];
  UMSmallLabel(b, @"The generated password is filled in above; write it down or pass it on safely.",
               NSMakeRect(8, 72, 540, 14));
  y += 124;

  lockSwitch = UMSwitch(v, @"Account locked (password login disabled: usermod -L)",
                        NSMakeRect(14, y, 520, 20), nil, NULL);
  [lockSwitch setState: old && [old isLocked]];
  y += 26;
  forceSwitch = UMSwitch(v, @"User must change the password at the next login (chage -d 0)",
                         NSMakeRect(14, y, 520, 20), nil, NULL);
  [forceSwitch setState: old && [old mustChangePassword]];
  y += 30;
  pwStatus = UMLabel(v, @"", NSMakeRect(14, y, 560, 20));
  if (old)
    {
      if (old->hasShadow)
        [pwStatus setStringValue:
          [NSString stringWithFormat: @"Current: %@%@, last changed %@",
                    [old hashMethodName], [old isLocked] ? @" (locked)" : @"",
                    old->lastChange == 0 ? @"– must change"
                    : (old->lastChange < 0 ? @"never" : UMDayString(old->lastChange))]];
      else
        [pwStatus setStringValue: @"Shadow data not loaded: authenticate to see the password state."];
    }
  [self pwActionChanged: nil];
}

- (void) buildAging: (UMFlippedView *)v
{
  float y = 14;
  long pmin = [db loginDefsLong: @"PASS_MIN_DAYS" default: 0];
  long pmax = [db loginDefsLong: @"PASS_MAX_DAYS" default: 99999];
  long pwarn = [db loginDefsLong: @"PASS_WARN_AGE" default: 7];

  UMWrapLabel(v, @"Password aging (shadow(5), chage(1)). Leave a field empty for "
              @"\"not set\". 99999 maximum days means the password never expires.",
              NSMakeRect(14, y, 560, 34));
  y += 44;
  lastChangeLabel = UMLabel(v, [NSString stringWithFormat: @"Last password change: %@",
                                         !old ? @"(today, when created)"
                                         : (!old->hasShadow ? @"(not loaded)"
                                            : (old->lastChange == 0 ? @"must change at next login"
                                               : (old->lastChange < 0 ? @"never"
                                                  : UMDayString(old->lastChange))))],
                            NSMakeRect(14, y, 500, 20));
  y += 30;
#define ROW(lbl, var, val, hint) \
  UMLabel(v, lbl, NSMakeRect(14, y + 2, 230, 20)); \
  var = UMField(v, val, NSMakeRect(250, y, 80, 24)); \
  UMSmallLabel(v, hint, NSMakeRect(340, y + 5, 240, 14)); \
  y += 30;
  ROW(@"Minimum days between changes:", minField,
      old ? dayField(old->minDays) : dayField(pmin), @"0 = may change any time");
  ROW(@"Maximum days a password is valid:", maxField,
      old ? dayField(old->maxDays) : dayField(pmax), @"after that it must be changed");
  ROW(@"Warn days before it expires:", warnField,
      old ? dayField(old->warnDays) : dayField(pwarn), @"login shows a warning");
  ROW(@"Inactive days after it expired:", inactField,
      old ? dayField(old->inactiveDays) : @"", @"then the account is disabled");
#undef ROW
  y += 10;
  UMLabel(v, @"Account expires on:", NSMakeRect(14, y + 2, 230, 20));
  expireField = UMField(v, old ? UMDayString(old->expireDate) : @"", NSMakeRect(250, y, 110, 24));
  neverSwitch = UMSwitch(v, @"Never", NSMakeRect(370, y + 2, 100, 20), self, @selector(neverChanged:));
  [neverSwitch setState: !old || old->expireDate < 0];
  [self neverChanged: nil];
  y += 28;
  UMSmallLabel(v, @"YYYY-MM-DD. From that day on the user can no longer log in at all.",
               NSMakeRect(250, y, 330, 14));
  if (old && !old->hasShadow)
    {
      NSEnumerator *e = [[v subviews] objectEnumerator];
      id c;
      while ((c = [e nextObject]) != nil)
        if ([c respondsToSelector: @selector(setEnabled:)])
          [c setEnabled: NO];
    }
}

- (void) buildGroups: (UMFlippedView *)v
{
  groupTable = UMTable(v, NSMakeRect(10, 10, TABW - 20, TABH - 50),
                       [NSArray arrayWithObjects: @"member", @"", @"30",
                                @"name", @"Group", @"160", @"gid", @"GID", @"60",
                                @"members", @"Other members", @"300", nil], self);
  UMMakeCheckColumn(groupTable, @"member");
  sysGroupsSwitch = UMSwitch(v, @"Show system groups", NSMakeRect(10, TABH - 32, 200, 20),
                             self, @selector(reloadGroups:));
  [sysGroupsSwitch setState: NSOnState];
  [self reloadGroups: nil];
}

- (NSString *) policyText: (NSString *)base allow: (NSString *)a deny: (NSString *)d
{
  switch (UMAccessPolicyFor(a, d))
    {
    case UMAccessAllowList:
      return [NSString stringWithFormat: @"/etc/%@.allow exists: only the users listed there.", base];
    case UMAccessDenyList:
      return [NSString stringWithFormat: @"/etc/%@.deny exists: everyone except the users listed there.", base];
    default:
      return [NSString stringWithFormat: @"Neither %@.allow nor %@.deny exists: everyone.", base, base];
    }
}

- (void) buildAccess: (UMFlippedView *)v
{
  float y = 14;
  NSString *n = old ? old->name : nil;
  ftpSwitch = UMSwitch(v, @"May log in by FTP (not listed in /etc/ftpusers)",
                       NSMakeRect(14, y, 520, 20), nil, NULL);
  [ftpSwitch setState: !n || ![UMListEntries(access->ftpusers) containsObject: n]];
  y += 30;
  cronSwitch = UMSwitch(v, @"May use crontab(1)", NSMakeRect(14, y, 300, 20), nil, NULL);
  [cronSwitch setState: UMUserMayUse(n ? n : @"\001", access->cronAllow, access->cronDeny)];
  y += 22;
  cronPolicy = UMSmallLabel(v, [self policyText: @"cron" allow: access->cronAllow deny: access->cronDeny],
                            NSMakeRect(34, y, 520, 14));
  y += 24;
  atSwitch = UMSwitch(v, @"May use at(1) and batch(1)", NSMakeRect(14, y, 300, 20), nil, NULL);
  [atSwitch setState: UMUserMayUse(n ? n : @"\001", access->atAllow, access->atDeny)];
  y += 22;
  atPolicy = UMSmallLabel(v, [self policyText: @"at" allow: access->atAllow deny: access->atDeny],
                          NSMakeRect(34, y, 520, 14));
  y += 24;
  hushSwitch = UMSwitch(v, @"Quiet login: no motd, no last-login line (~/.hushlogin)",
                        NSMakeRect(14, y, 520, 20), nil, NULL);
  y += 26;
  nologinNote = UMSmallLabel(v, UMFileExists(@"/etc/nologin")
                             ? @"Note: /etc/nologin exists, so only root can log in right now."
                             : @"", NSMakeRect(14, y, 540, 14));
  y += 24;
  UMBoldLabel(v, @"Crontab", NSMakeRect(14, y, 200, 18));
  loadButton = UMButton(v, @"Load Files…", NSMakeRect(TABW - 130, y - 4, 116, 24),
                        self, @selector(loadPrivileged:));
  y += 24;
  crontabView = UMTextArea(v, NSMakeRect(14, y, TABW - 28, TABH - y - 12), YES, YES);
}

- (void) buildFinger: (UMFlippedView *)v
{
  float y = 14;
  UMBoldLabel(v, @"Plan (~/.plan)", NSMakeRect(14, y, 200, 18));
  y += 22;
  planView = UMTextArea(v, NSMakeRect(14, y, TABW - 28, 130), YES, YES);
  y += 140;
  UMLabel(v, @"Project (~/.project):", NSMakeRect(14, y + 2, 150, 20));
  projectField = UMField(v, @"", NSMakeRect(170, y, TABW - 184, 24));
  y += 30;
  UMLabel(v, @"Forward (~/.forward):", NSMakeRect(14, y + 2, 150, 20));
  forwardField = UMField(v, @"", NSMakeRect(170, y, TABW - 184, 24));
  y += 32;
  UMBoldLabel(v, @"PGP key (~/.pgpkey)", NSMakeRect(14, y, 200, 18));
  y += 22;
  pgpView = UMTextArea(v, NSMakeRect(14, y, TABW - 28, 100), YES, YES);
  y += 110;
  nofingerSwitch = UMSwitch(v, @"Hide from finger (~/.nofinger)", NSMakeRect(14, y, 300, 20), nil, NULL);
  UMButton(v, @"Preview finger", NSMakeRect(TABW - 150, y - 3, 136, 26), self, @selector(previewFinger:));
}

- (void) buildInfo: (UMFlippedView *)v
{
  float y = 10;
  infoView = UMTextArea(v, NSMakeRect(10, y, TABW - 20, 170), NO, YES);
  y += 180;
  duLabel = UMLabel(v, @"Disk usage: not measured", NSMakeRect(14, y + 4, 380, 20));
  UMButton(v, @"Disk Usage", NSMakeRect(TABW - 230, y, 106, 26), self, @selector(measure:));
  UMButton(v, @"Quota", NSMakeRect(TABW - 116, y, 106, 26), self, @selector(quota:));
  y += 34;
  UMBoldLabel(v, @"Recent logins", NSMakeRect(14, y, 200, 18));
  y += 22;
  historyTable = UMTable(v, NSMakeRect(10, y, TABW - 20, TABH - y - 10),
                         [NSArray arrayWithObjects: @"tty", @"Terminal", @"80",
                                  @"host", @"From", @"140", @"login", @"Login", @"130",
                                  @"logout", @"Logout", @"130", @"length", @"Time", @"60", nil],
                         self);
}

- (id) initWithUser: (UMUser *)u database: (UMDatabase *)d
{
  NSView *content;
  UMFlippedView *v;
  NSImageView *icon;
  NSButton *ok;

  if ((self = [super init]) == nil)
    return nil;
  db = [d retain];
  old = [u retain];
  access = [[UMAccessFiles current] retain];
  memberOf = [[NSMutableSet alloc] initWithArray: old ? [db groupNamesOfUser: old->name]
                                               : [NSArray array]];
  panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, TABW + 20, TABH + 110)
                                     styleMask: NSTitledWindowMask | NSClosableWindowMask
                                       backing: NSBackingStoreBuffered
                                         defer: NO];
  [panel setTitle: old ? [NSString stringWithFormat: @"User %@", old->name] : @"New User"];
  [panel setDelegate: (id)self];
  content = [[[UMFlippedView alloc] initWithFrame: NSMakeRect(0, 0, TABW + 20, TABH + 110)] autorelease];
  [panel setContentView: content];
  icon = [[[NSImageView alloc] initWithFrame: NSMakeRect(14, 8, 32, 32)] autorelease];
  [icon setImage: [NSApp applicationIconImage]];
  [content addSubview: icon];
  UMBoldLabel(content, old ? [NSString stringWithFormat: @"%@ (%@)", old->name,
                                       [[old fullName] length] ? [old fullName] : @"no name"]
                           : @"Create a new user account",
              NSMakeRect(56, 16, 500, 20));

  tabs = [[[NSTabView alloc] initWithFrame: NSMakeRect(10, 46, TABW, TABH + 20)] autorelease];
  [content addSubview: tabs];
  [self buildAccount: UMAddTab(tabs, @"account", @"Account")];
  [self buildPassword: UMAddTab(tabs, @"password", @"Password")];
  [self buildAging: UMAddTab(tabs, @"aging", @"Aging")];
  [self buildGroups: UMAddTab(tabs, @"groups", @"Groups")];
  [self buildAccess: UMAddTab(tabs, @"access", @"Access")];
  [self buildFinger: UMAddTab(tabs, @"finger", @"Finger")];
  if (old)
    [self buildInfo: UMAddTab(tabs, @"info", @"Info")];

  v = (UMFlippedView *)content;
  UMButton(v, @"Show Commands…", NSMakeRect(10, TABH + 76, 150, 26), self, @selector(showCommands:));
  UMButton(v, @"Cancel", NSMakeRect(TABW - 176, TABH + 76, 90, 26), self, @selector(cancel:));
  ok = UMButton(v, old ? @"Apply" : @"Create", NSMakeRect(TABW - 76, TABH + 76, 86, 26),
                self, @selector(ok:));
  [ok setKeyEquivalent: @"\r"];

  [self loadUserFiles];
  if (!old)
    [self systemChanged: nil];
  [self updateInfo];
  return self;
}

- (void) dealloc
{
  RELEASE(db); RELEASE(old); RELEASE(access); RELEASE(memberOf);
  RELEASE(groupRows); RELEASE(origFiles); RELEASE(origCrontab); RELEASE(history);
  [panel release];
  [super dealloc];
}

/* ------------------------------------------------------------ files */

- (void) fillFiles: (NSDictionary *)f crontab: (NSString *)ct
{
  id plan = [f objectForKey: @".plan"], proj = [f objectForKey: @".project"];
  id pgp = [f objectForKey: @".pgpkey"], fwd = [f objectForKey: @".forward"];
  BOOL blocked = NO;
  NSEnumerator *e = [[f allValues] objectEnumerator];
  id x;
  while ((x = [e nextObject]) != nil)
    if (x == [NSNull null])
      blocked = YES;
  ASSIGN(origFiles, f);
  [planView setString: [plan isKindOfClass: [NSString class]] ? plan : @""];
  [projectField setStringValue: [proj isKindOfClass: [NSString class]]
     ? [proj stringByTrimmingCharactersInSet: [NSCharacterSet newlineCharacterSet]] : @""];
  [pgpView setString: [pgp isKindOfClass: [NSString class]] ? pgp : @""];
  [forwardField setStringValue: [fwd isKindOfClass: [NSString class]]
     ? [fwd stringByTrimmingCharactersInSet: [NSCharacterSet newlineCharacterSet]] : @""];
  [hushSwitch setState: [f objectForKey: @".hushlogin"] != nil];
  [nofingerSwitch setState: [f objectForKey: @".nofinger"] != nil];
  filesLoaded = !blocked;
  [planView setEditable: !blocked];
  [pgpView setEditable: !blocked];
  [projectField setEnabled: !blocked];
  [forwardField setEnabled: !blocked];
  [hushSwitch setEnabled: !blocked];
  [nofingerSwitch setEnabled: !blocked];
  if (blocked)
    [planView setString: @"(The home directory is not readable. Press \"Load Files…\" "
              @"on the Access tab to read these files with privileges.)"];
  ASSIGN(origCrontab, ct);
  [crontabView setString: ct ? ct : @"(not loaded: crontabs can only be read with "
               @"privileges. Press \"Load Files…\".)"];
  [crontabView setEditable: ct != nil];
}

- (void) loadUserFiles
{
  NSDictionary *f;
  if (!old)
    {
      [self fillFiles: [NSDictionary dictionary] crontab: @""];
      [loadButton setEnabled: NO];
      return;
    }
  f = UMReadFingerFiles(old);
  [self fillFiles: f crontab: nil];
  if ([[UMPrivilege shared] canRunSilently])
    [self loadPrivileged: nil];
}

- (void) loadPrivileged: (id)sender
{
  NSMutableArray *ops = [NSMutableArray array];
  NSEnumerator *e = [UMFingerFileNames() objectEnumerator];
  NSString *n, *err = nil;
  NSArray *res;
  NSMutableDictionary *f = [NSMutableDictionary dictionary];
  NSString *ct = nil;
  NSUInteger i;
  if (!old)
    return;
  while ((n = [e nextObject]) != nil)
    [ops addObject: [UMOp readUserFile: old->name name: n]];
  [ops addObject: [UMOp readCrontab: old->name]];
  res = [[UMPrivilege shared] run: ops error: &err];
  if (err)
    {
      UMAlert(@"Cannot read the user's files", err);
      return;
    }
  for (i = 0; i < [res count]; i++)
    {
      UMResult *r = [res objectAtIndex: i];
      if (i < [UMFingerFileNames() count])
        {
          /* "+contents" = the file exists */
          if ([r->output hasPrefix: @"+"])
            [f setObject: [r->output substringFromIndex: 1]
                  forKey: [UMFingerFileNames() objectAtIndex: i]];
        }
      else
        ct = r->output;
    }
  [self fillFiles: f crontab: ct ? ct : @""];
  [loadButton setEnabled: NO];
  [self updateInfo];
}

/* ------------------------------------------------------------ actions */

- (void) changed: (id)sender
{
  if (userGroupSwitch)
    [groupPopup setEnabled: ![userGroupSwitch state]];
}

- (void) systemChanged: (id)sender
{
  BOOL sys = [systemSwitch state];
  NSString *n = [nameField stringValue];
  if ([[homeField stringValue] length] == 0
      || [[homeField stringValue] hasPrefix: @"/home/"]
      || [[homeField stringValue] hasPrefix: @"/var/lib/"])
    [homeField setStringValue: [n length] ? [(sys ? @"/var/lib" : @"/home")
                                              stringByAppendingPathComponent: n] : @""];
  [createHomeSwitch setState: !sys];
  if (sys)
    {
      [shellBox setStringValue: @"/usr/sbin/nologin"];
      [maxField setStringValue: @""];
      [minField setStringValue: @""];
      [warnField setStringValue: @""];
      [pwAction selectItemAtIndex: 0];
      [ftpSwitch setState: NSOffState];
    }
  [self changed: nil];
  [self pwActionChanged: nil];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  id o = [n object];
  if (o == nameField && !old)
    {
      NSString *s = [nameField stringValue];
      NSString *h = [homeField stringValue];
      if ([h length] == 0 || [h hasPrefix: @"/home/"] || [h hasPrefix: @"/var/lib/"]
          || [h isEqualToString: @"/home"])
        [homeField setStringValue: [([systemSwitch state] ? @"/var/lib" : @"/home")
                                     stringByAppendingPathComponent: s]];
    }
  if (o == pw1 || o == pw2)
    {
      double bits;
      NSString *adv;
      NSArray *personal = [NSArray arrayWithObjects: [nameField stringValue],
                                   [fullField stringValue], nil];
      int sc = UMPasswordStrength([pw1 stringValue], personal, &bits, &adv);
      [strength setDoubleValue: [[pw1 stringValue] length] ? sc + 0.3 : 0];
      if ([[pw2 stringValue] length] && ![[pw1 stringValue] isEqualToString: [pw2 stringValue]])
        adv = @"The passwords differ.";
      [strengthText setStringValue: [NSString stringWithFormat: @"%@ (%.0f bits)", adv, bits]];
      if (o == pw1 && [[pw1 stringValue] length] && [pwAction indexOfSelectedItem] == 0 && old)
        [pwAction selectItemAtIndex: 1], [self pwActionChanged: nil];
    }
}

- (void) pwActionChanged: (id)sender
{
  BOOL set = [pwAction indexOfSelectedItem] == 1;
  [pw1 setEnabled: set];
  [pw2 setEnabled: set];
  [hashPopup setEnabled: set];
}

- (UMPasswordRules) rules
{
  UMPasswordRules r;
  r.length = [genLength intValue];
  r.lower = [genLower state];
  r.upper = [genUpper state];
  r.digits = [genDigits state];
  r.symbols = [genSymbols state];
  r.unambiguous = [genUnambiguous state];
  return r;
}

- (void) usePassword: (NSString *)p
{
  if (p == nil)
    {
      UMAlert(@"No word list", @"Install a word list (e.g. wamerican) for passphrases.");
      return;
    }
  [pwAction selectItemAtIndex: 1];
  [self pwActionChanged: nil];
  [pw1 setStringValue: p];
  [pw2 setStringValue: p];
  [pwShown setStringValue: p];
  [self controlTextDidChange: [NSNotification notificationWithName: @"x" object: pw1]];
}

- (void) generate: (id)sender { [self usePassword: UMGeneratePassword([self rules])]; }
- (void) passphrase: (id)sender { [self usePassword: UMGeneratePassphrase(5)]; }

- (void) neverChanged: (id)sender
{
  [expireField setEnabled: ![neverSwitch state]];
  if (![neverSwitch state] && [[expireField stringValue] length] == 0)
    [expireField setStringValue: UMDayString(UMToday() + 365)];
}

- (void) reloadGroups: (id)sender
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [[db->groups sortedArrayUsingSelector: @selector(compareByName:)] objectEnumerator];
  UMGroup *g;
  while ((g = [e nextObject]) != nil)
    if ([sysGroupsSwitch state] || ![db isSystemGroup: g] || [memberOf containsObject: g->name])
      [a addObject: g];
  ASSIGN(groupRows, a);
  [groupTable reloadData];
}

- (void) previewFinger: (id)sender
{
  UMUserSpec *s;
  NSString *problem;
  [self operations: &problem];
  s = [self spec];
  UMShowText(@"finger preview", UMFingerReport(s->user, UMCurrentSessions(), [self currentFiles]));
}

- (void) updateInfo
{
  if (!old || infoView == nil)
    return;
  [infoView setString: UMFingerReport(old, UMCurrentSessions(),
                                      origFiles ? origFiles : [NSDictionary dictionary])];
  if (history == nil)
    history = [UMLoginHistory(old->name, 50) retain];
  [historyTable reloadData];
}

- (void) measure: (id)sender
{
  NSString *err = nil, *out;
  [duLabel setStringValue: @"Disk usage: measuring…"];
  [panel display];
  out = [[UMPrivilege shared] outputOf: [UMOp du: old->name] error: &err];
  if (out == nil)
    {
      [duLabel setStringValue: @"Disk usage: failed"];
      if (err)
        UMAlert(@"du failed", err);
      return;
    }
  {
    long kb = [out intValue];
    [duLabel setStringValue: [NSString stringWithFormat: @"Disk usage of %@: %.1f MB",
                                       old->home, kb / 1024.0]];
  }
}

- (void) quota: (id)sender
{
  NSString *err = nil, *out;
  out = [[UMPrivilege shared] outputOf: [UMOp quota: old->name] error: &err];
  UMShowText([NSString stringWithFormat: @"Quota of %@", old->name],
             out ? out : (err ? err : @"quota failed"));
}

/* ------------------------------------------------------------ spec */

- (NSDictionary *) currentFiles
{
  NSMutableDictionary *f = [NSMutableDictionary dictionary];
  if ([[planView string] length]) [f setObject: [planView string] forKey: @".plan"];
  if ([[projectField stringValue] length]) [f setObject: [projectField stringValue] forKey: @".project"];
  if ([[pgpView string] length]) [f setObject: [pgpView string] forKey: @".pgpkey"];
  if ([[forwardField stringValue] length]) [f setObject: [forwardField stringValue] forKey: @".forward"];
  if ([nofingerSwitch state]) [f setObject: @"" forKey: @".nofinger"];
  if ([hushSwitch state]) [f setObject: @"" forKey: @".hushlogin"];
  return f;
}

static NSString *trim(NSString *s)
{
  return [s stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
}

static BOOL sameText(id a, NSString *b)
{
  NSString *x = [a isKindOfClass: [NSString class]] ? a : @"";
  NSCharacterSet *nl = [NSCharacterSet whitespaceAndNewlineCharacterSet];
  return [[x stringByTrimmingCharactersInSet: nl] isEqualToString:
                                    [b stringByTrimmingCharactersInSet: nl]];
}

- (UMUserSpec *) spec
{
  UMUserSpec *s = [[UMUserSpec new] autorelease];
  UMUser *u = old ? [[old copy] autorelease] : [[UMUser new] autorelease];
  UMGroup *g = [[groupPopup selectedItem] representedObject];
  NSString *uidText = trim([uidField stringValue]);
  NSArray *gecos = [NSArray arrayWithObjects: trim([fullField stringValue]),
                            trim([roomField stringValue]), trim([workField stringValue]),
                            trim([homePhoneField stringValue]), trim([otherField stringValue]), nil];
  NSString *hashTitle = [hashPopup titleOfSelectedItem];
  NSEnumerator *e = [UMHashMethods() objectEnumerator];
  NSArray *m;

  ASSIGN(u->name, trim([nameField stringValue]));
  u->uid = [uidText length] ? [uidText intValue] : -1;
  if (!old && [uidText length] == 0)
    u->uid = -1;
  u->gid = g ? g->gid : (old ? old->gid : 100);
  ASSIGN(u->gecos, [UMUser gecosFromFields: gecos]);
  ASSIGN(u->home, trim([homeField stringValue]));
  ASSIGN(u->shell, trim([shellBox stringValue]));
  if (!old || old->hasShadow)
    {
      u->minDays = dayValue(minField);
      u->maxDays = dayValue(maxField);
      u->warnDays = dayValue(warnField);
      u->inactiveDays = dayValue(inactField);
      u->expireDate = [neverSwitch state] ? -1 : UMDayFromString([expireField stringValue]);
    }
  s->user = [u retain];
  s->groups = [[[memberOf allObjects] sortedArrayUsingSelector: @selector(compare:)] retain];
  s->hashPrefix = @"";
  while ((m = [e nextObject]) != nil)
    if ([[m objectAtIndex: 0] isEqualToString: hashTitle])
      s->hashPrefix = [m objectAtIndex: 1];
  if ([s->hashPrefix length] == 0)
    s->hashPrefix = UMHashPrefixForEncryptMethod([db->loginDefs objectForKey: @"ENCRYPT_METHOD"]);
  [s->hashPrefix retain];
  if ([pwAction indexOfSelectedItem] == 1)
    s->password = [[pw1 stringValue] copy];
  s->emptyPassword = old && [pwAction indexOfSelectedItem] == 2;
  if (!old || old->hasShadow)
    {
      s->lockState = [lockSwitch state] ? 1 : 0;
      s->forceChange = [forceSwitch state];
    }
  else
    s->lockState = -1;
  if (!old)
    {
      s->createHome = [createHomeSwitch state];
      s->userGroup = [userGroupSwitch state];
      s->systemAccount = [systemSwitch state];
      s->skel = [trim([skelField stringValue]) copy];
    }
  else
    {
      s->moveHome = [moveHomeSwitch state];
      s->renameGroup = [renameGroupSwitch state];
    }
  /* access lists: only send what differs from the current state */
  {
    NSString *n = old ? old->name : @"\001";
    BOOL ftpDenied = ![ftpSwitch state];
    if (ftpDenied != [UMListEntries(access->ftpusers) containsObject: n] || (old && ![u->name isEqualToString: old->name]))
      s->ftpDenied = [[NSNumber numberWithBool: ftpDenied] retain];
    if ([cronSwitch state] != UMUserMayUse(n, access->cronAllow, access->cronDeny))
      s->cronAllowed = [[NSNumber numberWithBool: [cronSwitch state]] retain];
    if ([atSwitch state] != UMUserMayUse(n, access->atAllow, access->atDeny))
      s->atAllowed = [[NSNumber numberWithBool: [atSwitch state]] retain];
  }
  s->fingerFiles = [NSMutableDictionary new];
  if (filesLoaded || !old)
    {
      NSDictionary *o = origFiles ? origFiles : [NSDictionary dictionary];
      if ([hushSwitch state] != ([o objectForKey: @".hushlogin"] != nil))
        s->hushLogin = [[NSNumber numberWithBool: [hushSwitch state]] retain];
      if ([nofingerSwitch state] != ([o objectForKey: @".nofinger"] != nil))
        s->noFinger = [[NSNumber numberWithBool: [nofingerSwitch state]] retain];
      if (!sameText([o objectForKey: @".plan"], [planView string]))
        [s->fingerFiles setObject: [planView string] forKey: @".plan"];
      if (!sameText([o objectForKey: @".project"], [projectField stringValue]))
        [s->fingerFiles setObject: [projectField stringValue] forKey: @".project"];
      if (!sameText([o objectForKey: @".pgpkey"], [pgpView string]))
        [s->fingerFiles setObject: [pgpView string] forKey: @".pgpkey"];
      if (!sameText([o objectForKey: @".forward"], [forwardField stringValue]))
        [s->fingerFiles setObject: [forwardField stringValue] forKey: @".forward"];
      if (!old && ![createHomeSwitch state])
        {
          /* no home directory: nothing to write there */
          DESTROY(s->hushLogin);
          DESTROY(s->noFinger);
          [s->fingerFiles removeAllObjects];
        }
    }
  if (origCrontab && (!sameText(origCrontab, [crontabView string])
                      || (old && ![u->name isEqualToString: old->name]
                          && [[crontabView string] length])))
    s->crontab = [[crontabView string] copy];   /* a rename moves the crontab */
  return s;
}

- (NSArray *) operations: (NSString **)problem
{
  UMUserSpec *s = [self spec];
  NSString *p;
  *problem = nil;
  if ([pwAction indexOfSelectedItem] == 1)
    {
      if ([[pw1 stringValue] length] == 0)
        {
          *problem = @"Enter the new password (or choose to keep the current one).";
          return nil;
        }
      if (![[pw1 stringValue] isEqualToString: [pw2 stringValue]])
        {
          *problem = @"The two passwords differ.";
          return nil;
        }
    }
  if (![neverSwitch state] && s->user->expireDate < 0 && [[expireField stringValue] length])
    {
      *problem = @"The expiry date must look like 2027-12-31.";
      return nil;
    }
  p = UMCheckUserSpec(s, old, db);
  if (p)
    {
      *problem = p;
      return nil;
    }
  return old ? UMOpsModifyUser(old, s, db, access) : UMOpsCreateUser(s, db, access);
}

- (void) showCommands: (id)sender
{
  NSString *problem;
  NSArray *ops = [self operations: &problem];
  NSMutableString *t = [NSMutableString string];
  NSEnumerator *e = [ops objectEnumerator];
  UMOp *o;
  if (ops == nil)
    {
      UMAlert(@"Cannot apply", problem);
      return;
    }
  while ((o = [e nextObject]) != nil)
    [t appendFormat: @"%@\n", [o commandLine]];
  if ([ops count] == 0)
    [t appendString: @"(nothing to change)\n"];
  [t appendFormat: @"\nRun %@%@.\n", [[UMPrivilege shared] modeDescription],
     UMIsPrefixed() ? [NSString stringWithFormat: @" with --prefix %@", UMRoot()] : @""];
  UMShowText(@"Commands", t);
}

- (void) setValue: (NSString *)v forField: (NSString *)k
{
  /* controls that do not exist in this mode are nil: skip them */
  id fl[] = { nameField, @"name", uidField, @"uid", fullField, @"full", roomField, @"room",
    workField, @"work", homePhoneField, @"homephone", otherField, @"other",
    homeField, @"home", shellBox, @"shell", pw1, @"password", pw2, @"password2",
    minField, @"min", maxField, @"max", warnField, @"warn", inactField, @"inactive",
    expireField, @"expire", projectField, @"project", forwardField, @"forward",
    skelField, @"skel" };
  id sw[] = { lockSwitch, @"lock", forceSwitch, @"force", neverSwitch, @"never",
    ftpSwitch, @"ftp", cronSwitch, @"cron", atSwitch, @"at", hushSwitch, @"hush",
    nofingerSwitch, @"nofinger", moveHomeSwitch, @"movehome",
    renameGroupSwitch, @"renamegroup", createHomeSwitch, @"createhome",
    userGroupSwitch, @"usergroup", systemSwitch, @"system" };
  NSMutableDictionary *fields = [NSMutableDictionary dictionary];
  NSMutableDictionary *switches = [NSMutableDictionary dictionary];
  unsigned i;
  for (i = 0; i < sizeof fl / sizeof fl[0]; i += 2)
    if (fl[i])
      [fields setObject: fl[i] forKey: fl[i + 1]];
  for (i = 0; i < sizeof sw / sizeof sw[0]; i += 2)
    if (sw[i])
      [switches setObject: sw[i] forKey: sw[i + 1]];
  id c;
  if ((c = [fields objectForKey: k]) != nil)
    {
      [c setStringValue: v];
      if (c == pw1 || c == pw2 || c == nameField)
        [self controlTextDidChange: [NSNotification notificationWithName: @"x" object: c]];
    }
  else if ((c = [switches objectForKey: k]) != nil)
    {
      [c setState: [v boolValue]];
      if (c == systemSwitch) [self systemChanged: nil];
      if (c == neverSwitch) [self neverChanged: nil];
      if (c == userGroupSwitch) [self changed: nil];
    }
  else if ([k isEqualToString: @"pwaction"])
    {
      [pwAction selectItemAtIndex: [v intValue]];
      [self pwActionChanged: nil];
    }
  else if ([k isEqualToString: @"hash"])
    [hashPopup selectItemWithTitle: v];
  else if ([k isEqualToString: @"plan"])
    [planView setString: v];
  else if ([k isEqualToString: @"pgpkey"])
    [pgpView setString: v];
  else if ([k isEqualToString: @"crontab"])
    [crontabView setString: v];
  else if ([k isEqualToString: @"primary"])
    {
      NSEnumerator *e = [[groupPopup itemArray] objectEnumerator];
      NSMenuItem *it;
      while ((it = [e nextObject]) != nil)
        if ([[[it representedObject] name] isEqualToString: v])
          [groupPopup selectItem: it];
    }
  else if ([k hasPrefix: @"group:"])
    {
      NSString *g = [k substringFromIndex: 6];
      if ([v boolValue]) [memberOf addObject: g]; else [memberOf removeObject: g];
      [groupTable reloadData];
    }
  else if ([k isEqualToString: @"generate"])
    [self generate: nil];
  else if ([k isEqualToString: @"loadfiles"])
    [self loadPrivileged: nil];
}

- (BOOL) apply
{
  NSString *problem;
  NSArray *ops = [self operations: &problem];
  if (ops == nil)
    {
      UMAlert(@"Cannot apply", problem);
      return NO;
    }
  if ([ops count] == 0)
    return YES;
  if (!UMExecute(ops, old ? [NSString stringWithFormat: @"Change user %@", old->name]
                          : [NSString stringWithFormat: @"Create user %@", [nameField stringValue]]))
    return NO;
  applied = YES;
  return YES;
}

- (void) ok: (id)sender
{
  if ([self apply])
    {
      done = YES;
      [NSApp stopModal];
    }
}

- (void) cancel: (id)sender
{
  done = YES;
  [NSApp stopModal];
}

- (BOOL) windowShouldClose: (id)w
{
  [self cancel: nil];
  return YES;
}

- (BOOL) run
{
  [panel center];
  [panel makeKeyAndOrderFront: nil];
  [panel makeFirstResponder: old ? fullField : nameField];
  [NSApp runModalForWindow: panel];
  [panel orderOut: nil];
  return applied;
}

/* ------------------------------------------------------------ tables */

- (NSInteger) numberOfRowsInTableView: (NSTableView *)t
{
  if (t == groupTable)
    return [groupRows count];
  return [history count];
}

- (id) tableView: (NSTableView *)t objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  NSString *ident = [c identifier];
  if (t == groupTable)
    {
      UMGroup *g = [groupRows objectAtIndex: row];
      if ([ident isEqualToString: @"member"])
        return [NSNumber numberWithBool: [memberOf containsObject: g->name]];
      if ([ident isEqualToString: @"name"])
        {
          UMGroup *pg = [[groupPopup selectedItem] representedObject];
          return pg == g ? [g->name stringByAppendingString: @"  (primary)"] : g->name;
        }
      if ([ident isEqualToString: @"gid"])
        return [NSString stringWithFormat: @"%ld", g->gid];
      {
        NSMutableArray *m = [NSMutableArray arrayWithArray: g->members];
        if (old)
          [m removeObject: old->name];
        return [m componentsJoinedByString: @", "];
      }
    }
  else
    {
      UMSession *s = [history objectAtIndex: row];
      if ([ident isEqualToString: @"tty"]) return s->tty;
      if ([ident isEqualToString: @"host"]) return s->host;
      if ([ident isEqualToString: @"login"]) return s->login;
      if ([ident isEqualToString: @"logout"]) return s->logout;
      return s->length;
    }
}

- (void) tableView: (NSTableView *)t setObjectValue: (id)v
    forTableColumn: (NSTableColumn *)c row: (NSInteger)row
{
  if (t == groupTable && [[c identifier] isEqualToString: @"member"])
    {
      UMGroup *g = [groupRows objectAtIndex: row];
      if ([v boolValue])
        [memberOf addObject: g->name];
      else
        [memberOf removeObject: g->name];
    }
}

- (BOOL) tableView: (NSTableView *)t shouldEditTableColumn: (NSTableColumn *)c
               row: (NSInteger)row
{
  return t == groupTable && [[c identifier] isEqualToString: @"member"];
}
@end
