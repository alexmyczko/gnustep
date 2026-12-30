#import "UMAppController.h"
#import "UMCommands.h"
#import "UMFiles.h"
#import "UMFilesView.h"
#import "UMGroupPanel.h"
#import "UMIcon.h"
#import "UMPrivilege.h"
#import "UMSessions.h"
#import "UMTask.h"
#import "UMUI.h"
#import "UMUserPanel.h"
#include <unistd.h>

#define WW 1000
#define WH 680

static UMAppController *sharedController = nil;

@interface UMAppController (Private)
- (BOOL) execute: (NSArray *)ops title: (NSString *)title;
- (void) showUserInfo;
- (void) showGroupInfo;
@end

BOOL UMExecute(NSArray *ops, NSString *title)
{
  return [sharedController execute: ops title: title];
}

@implementation UMAppController

+ (UMAppController *) shared { return sharedController; }
- (UMDatabase *) database { return db; }
- (NSWindow *) window { return window; }
- (UMFilesView *) filesView { return filesView; }
- (NSTabView *) tabs { return tabs; }
- (NSTableView *) userTable { return userTable; }
- (NSTableView *) groupTable { return groupTable; }
- (NSArray *) userRows { return userRows; }

- (id) init
{
  if ((self = [super init]) != nil)
    {
      sharedController = self;
      db = [UMDatabase new];
      log = [NSMutableString new];
      userSort = @"uid";
      groupSort = @"gid";
    }
  return self;
}

/* ------------------------------------------------------------ menus */

- (NSMenuItem *) item: (NSMenu *)m title: (NSString *)t action: (SEL)a key: (NSString *)k
{
  NSMenuItem *i = (NSMenuItem *)[m addItemWithTitle: t action: a keyEquivalent: k ? k : @""];
  [i setTarget: self];
  return i;
}

- (void) buildMenu
{
  NSMenu *main = [[[NSMenu alloc] initWithTitle: @"UserManager"] autorelease];
  NSMenu *info = [[[NSMenu alloc] init] autorelease];
  NSMenu *acc = [[[NSMenu alloc] init] autorelease];
  NSMenu *files = [[[NSMenu alloc] init] autorelease];
  NSMenu *view = [[[NSMenu alloc] init] autorelease];
  NSMenu *tools = [[[NSMenu alloc] init] autorelease];
  NSMenu *edit = [[[NSMenu alloc] init] autorelease];
  NSMenu *win = [[[NSMenu alloc] init] autorelease];
  NSMenu *serv = [[[NSMenu alloc] init] autorelease];
  NSEnumerator *e;
  UMSpecialFile *f;

  [self item: info title: @"About UserManager" action: @selector(about:) key: nil];
  [self item: info title: @"Preferences…" action: @selector(showPrefs:) key: @","];
  [[main addItemWithTitle: @"Info" action: NULL keyEquivalent: @""] setSubmenu: info];

  [self item: acc title: @"New User…" action: @selector(newUser:) key: @"n"];
  [self item: acc title: @"New Group…" action: @selector(newGroup:) key: @"g"];
  [self item: acc title: @"Properties…" action: @selector(properties:) key: @"i"];
  [self item: acc title: @"Delete…" action: @selector(delete:) key: @"d"];
  [acc addItem: [NSMenuItem separatorItem]];
  [self item: acc title: @"Lock Account" action: @selector(lockUser:) key: @"l"];
  [self item: acc title: @"Unlock Account" action: @selector(unlockUser:) key: nil];
  [self item: acc title: @"Expire Password Now" action: @selector(expirePassword:) key: nil];
  [[main addItemWithTitle: @"Accounts" action: NULL keyEquivalent: @""] setSubmenu: acc];

  [edit addItemWithTitle: @"Cut" action: @selector(cut:) keyEquivalent: @"x"];
  [edit addItemWithTitle: @"Copy" action: @selector(copy:) keyEquivalent: @"c"];
  [edit addItemWithTitle: @"Paste" action: @selector(paste:) keyEquivalent: @"v"];
  [edit addItemWithTitle: @"Select All" action: @selector(selectAll:) keyEquivalent: @"a"];
  [[main addItemWithTitle: @"Edit" action: NULL keyEquivalent: @""] setSubmenu: edit];

  e = [UMSpecialFiles() objectEnumerator];
  while ((f = [e nextObject]) != nil)
    [[self item: files title: f->title action: @selector(openFile:) key: nil]
      setRepresentedObject: f->path];
  [files addItem: [NSMenuItem separatorItem]];
  [self item: files title: @"Save File" action: @selector(saveFile:) key: @"s"];
  [[main addItemWithTitle: @"Files" action: NULL keyEquivalent: @""] setSubmenu: files];

  [self item: view title: @"Users" action: @selector(showTab:) key: @"1"];
  [self item: view title: @"Groups" action: @selector(showTab:) key: @"2"];
  [self item: view title: @"Special Files" action: @selector(showTab:) key: @"3"];
  [self item: view title: @"Logins" action: @selector(showTab:) key: @"4"];
  [view addItem: [NSMenuItem separatorItem]];
  [self item: view title: @"Refresh" action: @selector(refresh:) key: @"r"];
  [[main addItemWithTitle: @"View" action: NULL keyEquivalent: @""] setSubmenu: view];

  [self item: tools title: @"Authenticate…" action: @selector(authenticate:) key: nil];
  [self item: tools title: @"Forget Password" action: @selector(forgetPassword:) key: nil];
  [tools addItem: [NSMenuItem separatorItem]];
  [self item: tools title: @"Check passwd and group files (pwck/grpck)" action: @selector(check:) key: nil];
  [self item: tools title: @"Command Log" action: @selector(showLog:) key: nil];
  [[main addItemWithTitle: @"Tools" action: NULL keyEquivalent: @""] setSubmenu: tools];

  [win addItemWithTitle: @"Miniaturize" action: @selector(performMiniaturize:) keyEquivalent: @"m"];
  [win addItemWithTitle: @"Close" action: @selector(performClose:) keyEquivalent: @"w"];
  [[main addItemWithTitle: @"Windows" action: NULL keyEquivalent: @""] setSubmenu: win];
  [NSApp setWindowsMenu: win];
  [[main addItemWithTitle: @"Services" action: NULL keyEquivalent: @""] setSubmenu: serv];
  [NSApp setServicesMenu: serv];
  [main addItemWithTitle: @"Hide" action: @selector(hide:) keyEquivalent: @"h"];
  [main addItemWithTitle: @"Quit" action: @selector(terminate:) keyEquivalent: @"q"];
  [NSApp setMainMenu: main];
}

/* ------------------------------------------------------------ window */

- (void) buildUsersTab: (UMFlippedView *)v
{
  NSRect r = [v bounds];
  float tableH = (r.size.height - 40) * 0.62;
  userTable = UMTable(v, NSMakeRect(8, 8, r.size.width - 16, tableH),
                      [NSArray arrayWithObjects: @"name", @"Login", @"110", @"uid", @"UID", @"60",
                               @"group", @"Group", @"100", @"full", @"Full name", @"170",
                               @"home", @"Home", @"150", @"shell", @"Shell", @"130",
                               @"status", @"Status", @"130", @"last", @"Last login", @"120", nil],
                      self);
  [[userTable enclosingScrollView] setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [userTable setDoubleAction: @selector(properties:)];
  [userTable setTarget: self];
  userInfo = UMTextArea(v, NSMakeRect(8, tableH + 14, r.size.width - 16,
                                      r.size.height - tableH - 48), NO, YES);
  [[userInfo enclosingScrollView] setAutoresizingMask: NSViewWidthSizable | UM_STICK_BOTTOM];
  sysUsersSwitch = UMSwitch(v, @"Show system accounts", NSMakeRect(8, r.size.height - 28, 220, 20),
                            self, @selector(refreshTables:));
  [sysUsersSwitch setAutoresizingMask: UM_STICK_BOTTOM];
}

- (void) buildGroupsTab: (UMFlippedView *)v
{
  NSRect r = [v bounds];
  float tableH = (r.size.height - 40) * 0.66;
  groupTable = UMTable(v, NSMakeRect(8, 8, r.size.width - 16, tableH),
                       [NSArray arrayWithObjects: @"name", @"Group", @"130", @"gid", @"GID", @"60",
                                @"members", @"Members", @"340", @"primary", @"Primary group of", @"200",
                                @"admins", @"Administrators", @"120", @"pw", @"Password", @"80", nil],
                       self);
  [[groupTable enclosingScrollView] setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [groupTable setDoubleAction: @selector(properties:)];
  [groupTable setTarget: self];
  groupInfo = UMTextArea(v, NSMakeRect(8, tableH + 14, r.size.width - 16,
                                       r.size.height - tableH - 48), NO, YES);
  [[groupInfo enclosingScrollView] setAutoresizingMask: NSViewWidthSizable | UM_STICK_BOTTOM];
  sysGroupsSwitch = UMSwitch(v, @"Show system groups", NSMakeRect(8, r.size.height - 28, 220, 20),
                             self, @selector(refreshTables:));
  [sysGroupsSwitch setAutoresizingMask: UM_STICK_BOTTOM];
}

- (void) buildLoginsTab: (UMFlippedView *)v
{
  NSRect r = [v bounds];
  float w = r.size.width - 16, h1 = 150, y = 8;
  NSTextField *l;
  l = UMBoldLabel(v, @"Logged in now (utmp or logind, as who(1) shows it)", NSMakeRect(8, y, 400, 18));
  y += 22;
  sessionTable = UMTable(v, NSMakeRect(8, y, w, h1),
                         [NSArray arrayWithObjects: @"user", @"User", @"110", @"tty", @"Terminal", @"90",
                                  @"host", @"From", @"200", @"login", @"Since", @"140",
                                  @"idle", @"Idle", @"80", @"pid", @"PID", @"70", nil], self);
  [[sessionTable enclosingScrollView] setAutoresizingMask: NSViewWidthSizable | UM_STICK_TOP];
  y += h1 + 12;
  l = UMBoldLabel(v, @"Login history (wtmp, as last(1) shows it)", NSMakeRect(8, y, 400, 18));
  [l setAutoresizingMask: UM_STICK_TOP];
  historyUserSwitch = UMSwitch(v, @"Only the user selected on the Users tab",
                               NSMakeRect(420, y, 320, 20), self, @selector(refreshLogins:));
  [historyUserSwitch setAutoresizingMask: UM_STICK_TOP];
  y += 22;
  historyTable = UMTable(v, NSMakeRect(8, y, w, r.size.height - y - 40),
                         [NSArray arrayWithObjects: @"user", @"User", @"110", @"tty", @"Terminal", @"90",
                                  @"host", @"From", @"200", @"login", @"Login", @"140",
                                  @"logout", @"Logout", @"160", @"length", @"Time", @"70", nil], self);
  [[historyTable enclosingScrollView] setAutoresizingMask: UM_FILL];
  l = UMSmallLabel(v, @"login(1) records sessions in /var/run/utmp and the wtmp database; "
                   @"it shows /etc/motd unless ~/.hushlogin exists, and refuses users while /etc/nologin exists.",
                   NSMakeRect(8, r.size.height - 30, w - 110, 14));
  [l setAutoresizingMask: UM_STICK_BOTTOM | NSViewWidthSizable];
  [[UMButton(v, @"Refresh", NSMakeRect(r.size.width - 100, r.size.height - 34, 92, 26),
             self, @selector(refreshLogins:)) retain] autorelease];
  [[[v subviews] lastObject] setAutoresizingMask: UM_STICK_BOTTOM | NSViewMinXMargin];
}

- (void) buildWindow
{
  UMFlippedView *v;
  NSArray *buttons;
  NSUInteger i;
  float x = 10;
  window = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, WW, WH)
                                       styleMask: NSTitledWindowMask | NSClosableWindowMask
                                                | NSMiniaturizableWindowMask | NSResizableWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [window setTitle: @"UserManager"];
  [window setMinSize: NSMakeSize(800, 560)];
  v = [[[UMFlippedView alloc] initWithFrame: NSMakeRect(0, 0, WW, WH)] autorelease];
  [window setContentView: v];

  buttons = [NSArray arrayWithObjects: @"New User", @"newUser:", @"New Group", @"newGroup:",
                     @"Properties", @"properties:", @"Delete", @"delete:",
                     @"Refresh", @"refresh:", nil];
  for (i = 0; i < [buttons count]; i += 2)
    {
      NSButton *b = UMButton(v, [buttons objectAtIndex: i], NSMakeRect(x, 8, 100, 28), self,
                             NSSelectorFromString([buttons objectAtIndex: i + 1]));
      x += (i == 6) ? 120 : 104;
      (void)b;
    }
  authButton = UMButton(v, @"Authenticate", NSMakeRect(x, 8, 120, 28), self, @selector(authenticate:));
  search = [[[NSSearchField alloc] initWithFrame: NSMakeRect(WW - 230, 10, 220, 24)] autorelease];
  [search setAutoresizingMask: NSViewMinXMargin];
  [search setTarget: self];
  [search setAction: @selector(refreshTables:)];
  [search setDelegate: (id)self];
  [v addSubview: search];

  tabs = [[[NSTabView alloc] initWithFrame: NSMakeRect(6, 44, WW - 12, WH - 72)] autorelease];
  [tabs setAutoresizingMask: UM_FILL];
  [tabs setDelegate: (id)self];
  [v addSubview: tabs];
  [self buildUsersTab: UMAddTab(tabs, @"users", @"Users")];
  [self buildGroupsTab: UMAddTab(tabs, @"groups", @"Groups")];
  {
    UMFlippedView *fv = UMAddTab(tabs, @"files", @"Special Files");
    filesView = [[UMFilesView alloc] initWithFrame: [fv bounds] database: db];
    [fv addSubview: [filesView view]];
  }
  [self buildLoginsTab: UMAddTab(tabs, @"logins", @"Logins")];

  status = UMLabel(v, @"", NSMakeRect(10, WH - 24, WW - 20, 18));
  [status setAutoresizingMask: UM_STICK_BOTTOM | NSViewWidthSizable];
  /* Restore the saved frame only now: the layout above assumes WW x WH, and
     the resize from there to the saved size is what moves everything into
     place through the autoresizing masks. */
  [window setFrameAutosaveName: @"UserManagerMain"];
}

/* ------------------------------------------------------------ data */

- (void) loadShadowIfPossible
{
  if ([db->unreadable count] == 0 || ![[UMPrivilege shared] canRunSilently])
    return;
  {
    NSMutableArray *ops = [NSMutableArray array];
    NSEnumerator *e = [db->unreadable objectEnumerator];
    NSString *p, *err;
    NSArray *res;
    NSUInteger i;
    while ((p = [e nextObject]) != nil)
      [ops addObject: [UMOp cat: p]];
    res = [[UMPrivilege shared] run: ops error: &err];
    for (i = 0; i < [res count]; i++)
      {
        UMResult *r = [res objectAtIndex: i];
        NSString *path = [r->op->args objectAtIndex: 0];
        if (r->status != 0)
          continue;
        if ([path isEqualToString: @"/etc/shadow"])
          [db parseShadow: r->output];
        else
          [db parseGShadow: r->output];
      }
    if ([res count] == [ops count])
      [db->unreadable removeAllObjects];
  }
}

- (void) updateStatus
{
  NSString *shadow = db->shadowLoaded ? @"shadow data loaded"
    : @"shadow data not loaded (Authenticate to see password states)";
  [status setStringValue: [NSString stringWithFormat: @"%lu users, %lu groups  —  target %@  —  changes %@  —  %@",
                                    (unsigned long)[db->users count], (unsigned long)[db->groups count],
                                    UMRoot(), [[UMPrivilege shared] modeDescription], shadow]];
  [authButton setEnabled: !db->shadowLoaded || !db->gshadowLoaded];
}

- (BOOL) matches: (NSString *)q in: (NSArray *)strings
{
  NSEnumerator *e = [strings objectEnumerator];
  NSString *s;
  if ([q length] == 0)
    return YES;
  while ((s = [e nextObject]) != nil)
    if ([[s lowercaseString] rangeOfString: q].location != NSNotFound)
      return YES;
  return NO;
}

- (void) refreshTables: (id)sender
{
  NSString *q = [[search stringValue] lowercaseString];
  NSMutableArray *u = [NSMutableArray array], *g = [NSMutableArray array];
  NSEnumerator *e;
  UMUser *x;
  UMGroup *y;
  NSString *selUser = nil, *selGroup = nil;

  if ([userTable selectedRow] >= 0 && [userTable selectedRow] < (NSInteger)[userRows count])
    selUser = [[[userRows objectAtIndex: [userTable selectedRow]] name] retain];
  if ([groupTable selectedRow] >= 0 && [groupTable selectedRow] < (NSInteger)[groupRows count])
    selGroup = [[[groupRows objectAtIndex: [groupTable selectedRow]] name] retain];

  e = [db->users objectEnumerator];
  while ((x = [e nextObject]) != nil)
    if (([sysUsersSwitch state] || ![db isSystemUser: x] || x->uid == 0)
        && [self matches: q in: [NSArray arrayWithObjects: x->name, x->gecos, x->home,
                                         [NSString stringWithFormat: @"%ld", x->uid], nil]])
      [u addObject: x];
  [u sortUsingSelector: [userSort isEqualToString: @"name"] ? @selector(compareByName:)
                                                            : @selector(compareByUID:)];
  ASSIGN(userRows, u);
  e = [db->groups objectEnumerator];
  while ((y = [e nextObject]) != nil)
    if (([sysGroupsSwitch state] || ![db isSystemGroup: y])
        && [self matches: q in: [[NSArray arrayWithObjects: y->name,
                                          [NSString stringWithFormat: @"%ld", y->gid], nil]
                                  arrayByAddingObjectsFromArray: y->members]])
      [g addObject: y];
  [g sortUsingSelector: [groupSort isEqualToString: @"name"] ? @selector(compareByName:)
                                                             : @selector(compareByGID:)];
  ASSIGN(groupRows, g);
  [userTable reloadData];
  [groupTable reloadData];
  if (selUser)
    [self selectUserNamed: [selUser autorelease]];
  if (selGroup)
    [self selectGroupNamed: [selGroup autorelease]];
  [self showUserInfo];
  [self showGroupInfo];
  [self updateStatus];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  if ([n object] == search)
    [self refreshTables: nil];
}

- (void) refreshLogins: (id)sender
{
  NSString *user = nil;
  ASSIGN(sessions, UMCurrentSessions());
  if ([historyUserSwitch state] && [userTable selectedRow] >= 0)
    user = [[userRows objectAtIndex: [userTable selectedRow]] name];
  ASSIGN(historyRows, UMLoginHistory(user, 500));
  [sessionTable reloadData];
  [historyTable reloadData];
}

- (void) reload
{
  [db reload];
  [self loadShadowIfPossible];
  ASSIGN(lastLogins, UMLastLogins());
  [self refreshTables: nil];
  [filesView reload];
  if ([[[tabs selectedTabViewItem] identifier] isEqual: @"logins"])
    [self refreshLogins: nil];
}

- (void) refresh: (id)sender
{
  if (![filesView confirmLeave])
    return;
  [self reload];
}

- (void) selectUserNamed: (NSString *)n
{
  NSUInteger i;
  for (i = 0; i < [userRows count]; i++)
    if ([[[userRows objectAtIndex: i] name] isEqualToString: n])
      {
        [userTable selectRow: i byExtendingSelection: NO];
        [userTable scrollRowToVisible: i];
        return;
      }
}

- (void) selectGroupNamed: (NSString *)n
{
  NSUInteger i;
  for (i = 0; i < [groupRows count]; i++)
    if ([[[groupRows objectAtIndex: i] name] isEqualToString: n])
      {
        [groupTable selectRow: i byExtendingSelection: NO];
        [groupTable scrollRowToVisible: i];
        return;
      }
}

- (UMUser *) selectedUser
{
  NSInteger r = [userTable selectedRow];
  return (r >= 0 && r < (NSInteger)[userRows count]) ? [userRows objectAtIndex: r] : nil;
}

- (UMGroup *) selectedGroup
{
  NSInteger r = [groupTable selectedRow];
  return (r >= 0 && r < (NSInteger)[groupRows count]) ? [groupRows objectAtIndex: r] : nil;
}

- (void) showUserInfo
{
  UMUser *u = [self selectedUser];
  NSMutableString *s;
  NSArray *g;
  if (u == nil)
    {
      [userInfo setString: @""];
      return;
    }
  s = [NSMutableString stringWithString: UMFingerReport(u, UMCurrentSessions(), UMReadFingerFiles(u))];
  g = [db groupNamesOfUser: u->name];
  [s appendFormat: @"\nPrimary group: %@    Groups: %@\n", [db groupNameForGID: u->gid],
     [g count] ? [g componentsJoinedByString: @", "] : @"(none)"];
  if (u->hasShadow)
    [s appendFormat: @"Password: %@, %@; last change %@; valid %@ days; account expires %@\n",
       [u hashMethodName], [u statusString],
       u->lastChange == 0 ? @"(must change)" : (u->lastChange < 0 ? @"never" : UMDayString(u->lastChange)),
       (u->maxDays < 0 || u->maxDays >= 99999) ? @"unlimited" : [NSString stringWithFormat: @"%ld", u->maxDays],
       u->expireDate < 0 ? @"never" : UMDayString(u->expireDate)];
  [userInfo setString: s];
}

- (void) showGroupInfo
{
  UMGroup *g = [self selectedGroup];
  NSMutableString *s;
  NSArray *pu;
  if (g == nil)
    {
      [groupInfo setString: @""];
      return;
    }
  pu = [db usersWithPrimaryGroup: g];
  s = [NSMutableString stringWithFormat: @"Group %@ (GID %ld)%@\n", g->name, g->gid,
                       [db isSystemGroup: g] ? @", system group" : @""];
  [s appendFormat: @"Members: %@\n", [g->members count] ? [g->members componentsJoinedByString: @", "] : @"(none)"];
  [s appendFormat: @"Primary group of: %@\n", [pu count] ? [pu componentsJoinedByString: @", "] : @"(nobody)"];
  if (g->hasShadow)
    {
      [s appendFormat: @"Administrators: %@\n", [g->admins count] ? [g->admins componentsJoinedByString: @", "] : @"(none)"];
      [s appendFormat: @"Group password: %@\n", [g hasPassword] ? @"set (newgrp asks non-members for it)"
                                                                : @"none (only members can newgrp)"];
      if (![[NSSet setWithArray: g->shadowMembers] isEqualToSet: [NSSet setWithArray: g->members]])
        [s appendFormat: @"Warning: /etc/gshadow lists other members: %@ (grpck can fix this)\n",
           [g->shadowMembers componentsJoinedByString: @", "]];
    }
  [groupInfo setString: s];
}

/* ------------------------------------------------------------ actions */

- (BOOL) execute: (NSArray *)ops title: (NSString *)title
{
  NSString *err = nil;
  NSArray *res;
  NSEnumerator *e;
  UMResult *r;
  NSMutableString *entry = [NSMutableString string];
  [entry appendFormat: @"=== %@ — %@ (%@)\n", [[NSDate date] description], title,
         [[UMPrivilege shared] modeDescription]];
  res = [[UMPrivilege shared] run: ops error: &err];
  e = [res objectEnumerator];
  while ((r = [e nextObject]) != nil)
    {
      [entry appendFormat: @"$ %@\n", [r->op commandLine]];
      if ([r->output length] && !([r->op->op isEqualToString: @"cat"]
                                  || [r->op->op isEqualToString: @"crontab"]))
        [entry appendString: r->output];
      if (r->status)
        [entry appendFormat: @"  -> status %d\n", r->status];
    }
  if (err)
    [entry appendFormat: @"!!! %@\n", err];
  [self logText: entry];
  [self reload];
  if (!err)
    {
      /* the shadow tools are silent on success: show what they said */
      NSMutableString *msg = [NSMutableString string];
      e = [res objectEnumerator];
      while ((r = [e nextObject]) != nil)
        {
          NSEnumerator *le;
          NSString *l;
          if (![r->op->op isEqualToString: @"exec"])
            continue;
          le = [[r->output componentsSeparatedByString: @"\n"] objectEnumerator];
          while ((l = [le nextObject]) != nil)
            if ([l length] && [l rangeOfString: @"mail spool"].location == NSNotFound)
              [msg appendFormat: @"%@\n", l];
        }
      if ([msg length])
        UMAlert([NSString stringWithFormat: @"%@: done, with messages", title], msg);
    }
  if (err)
    {
      if (![err isEqualToString: @"Cancelled."])
        {
          UMResult *last = [res lastObject];
          unsigned long ok = [res count] - ((last && last->status) ? 1 : 0);
          UMAlert(title, [NSString stringWithFormat: @"%@\n\n%lu of %lu operations were done.",
                                   err, ok, (unsigned long)[ops count]]);
        }
      return NO;
    }
  return YES;
}

- (void) logText: (NSString *)s
{
  [log appendString: s];
  if (getenv("UM_LOG"))
    fprintf(stderr, "%s", [s UTF8String]);
}

- (NSString *) logContents { return log; }

- (void) newUser: (id)sender
{
  [tabs selectTabViewItemWithIdentifier: @"users"];
  [UMUserPanel runForUser: nil database: db];
}

- (void) newGroup: (id)sender
{
  [tabs selectTabViewItemWithIdentifier: @"groups"];
  [UMGroupPanel runForGroup: nil database: db];
}

- (BOOL) onGroupsTab
{
  return [[[tabs selectedTabViewItem] identifier] isEqual: @"groups"];
}

- (void) properties: (id)sender
{
  if ([self onGroupsTab])
    {
      UMGroup *g = [self selectedGroup];
      if (g)
        [UMGroupPanel runForGroup: g database: db];
      return;
    }
  if ([self selectedUser])
    {
      [tabs selectTabViewItemWithIdentifier: @"users"];
      [UMUserPanel runForUser: [self selectedUser] database: db];
    }
}

- (void) deleteUser: (UMUser *)u
{
  NSPanel *p = [[[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 460, 210)
                                           styleMask: NSTitledWindowMask
                                             backing: NSBackingStoreBuffered defer: NO] autorelease];
  UMFlippedView *v = [[[UMFlippedView alloc] initWithFrame: NSMakeRect(0, 0, 460, 210)] autorelease];
  NSButton *homeSw, *listSw, *ok, *cancel;
  NSInteger r;
  [p setTitle: @"Delete User"];
  [p setContentView: v];
  UMBoldLabel(v, [NSString stringWithFormat: @"Delete the user %@ (%@)?", u->name,
                           [[u fullName] length] ? [u fullName] : [NSString stringWithFormat: @"UID %ld", u->uid]],
              NSMakeRect(16, 14, 420, 20));
  homeSw = UMSwitch(v, [NSString stringWithFormat: @"Also remove %@ and the mail spool (userdel -r)", u->home],
                    NSMakeRect(16, 50, 420, 20), nil, NULL);
  listSw = UMSwitch(v, @"Remove the name from ftpusers, cron.allow/deny and at.allow/deny",
                    NSMakeRect(16, 78, 420, 20), nil, NULL);
  [listSw setState: NSOnState];
  UMWrapLabel(v, @"The user's crontab is removed as well. Files owned by the user elsewhere stay "
              @"and will show the bare UID.", NSMakeRect(16, 106, 428, 36));
  cancel = UMButton(v, @"Cancel", NSMakeRect(256, 168, 90, 26), NSApp, @selector(abortModal));
  ok = UMButton(v, @"Delete", NSMakeRect(354, 168, 90, 26), NSApp, @selector(stopModal));
  [ok setKeyEquivalent: @"\r"];
  (void)cancel;
  [p center];
  r = [NSApp runModalForWindow: p];
  [p orderOut: nil];
  if (r != NSRunStoppedResponse)
    return;
  if (u->uid == 0 && !UMConfirm(@"Delete root?", @"This is the superuser account. Really delete it?", @"Delete"))
    return;
  UMExecute(UMOpsDeleteUser(u, [homeSw state], [listSw state], db, [UMAccessFiles current]),
            [NSString stringWithFormat: @"Delete user %@", u->name]);
}

- (void) delete: (id)sender
{
  if ([self onGroupsTab])
    {
      UMGroup *g = [self selectedGroup];
      NSArray *pu;
      if (g == nil)
        return;
      pu = [db usersWithPrimaryGroup: g];
      if ([pu count])
        {
          UMAlert(@"Cannot delete the group", [NSString stringWithFormat:
            @"%@ is the primary group of %@. Give them another primary group first.",
            g->name, [pu componentsJoinedByString: @", "]]);
          return;
        }
      if (UMConfirm(@"Delete Group", [NSString stringWithFormat: @"Delete the group %@ (GID %ld)?",
                                               g->name, g->gid], @"Delete"))
        UMExecute(UMOpsDeleteGroup(g), [NSString stringWithFormat: @"Delete group %@", g->name]);
      return;
    }
  if ([self selectedUser])
    [self deleteUser: [self selectedUser]];
}

- (void) simpleUserOp: (NSArray *)argv title: (NSString *)t
{
  UMUser *u = [self selectedUser];
  if (u == nil)
    return;
  UMExecute([NSArray arrayWithObject: [UMOp exec: [argv arrayByAddingObject: u->name]]],
            [NSString stringWithFormat: t, u->name]);
}

- (void) lockUser: (id)sender
{
  [self simpleUserOp: [NSArray arrayWithObjects: @"usermod", @"-L", nil] title: @"Lock %@"];
}

- (void) unlockUser: (id)sender
{
  [self simpleUserOp: [NSArray arrayWithObjects: @"usermod", @"-U", nil] title: @"Unlock %@"];
}

- (void) expirePassword: (id)sender
{
  [self simpleUserOp: [NSArray arrayWithObjects: @"chage", @"-d", @"0", nil]
               title: @"Force %@ to change the password"];
}

- (void) authenticate: (id)sender
{
  NSMutableArray *ops = [NSMutableArray array];
  NSString *err = nil;
  NSArray *res;
  NSUInteger i;
  [ops addObject: [UMOp cat: @"/etc/shadow"]];
  [ops addObject: [UMOp cat: @"/etc/gshadow"]];
  res = [[UMPrivilege shared] run: ops error: &err];
  if (err)
    {
      if (![err isEqualToString: @"Cancelled."])
        UMAlert(@"Authentication failed", err);
      return;
    }
  [db reload];
  for (i = 0; i < [res count]; i++)
    {
      UMResult *r = [res objectAtIndex: i];
      if (i == 0)
        [db parseShadow: r->output];
      else
        [db parseGShadow: r->output];
    }
  [db->unreadable removeAllObjects];
  ASSIGN(lastLogins, UMLastLogins());
  [self refreshTables: nil];
  [filesView reload];
}

- (void) forgetPassword: (id)sender
{
  [[UMPrivilege shared] forgetPassword];
}

- (void) check: (id)sender
{
  NSString *err = nil;
  NSArray *res = [[UMPrivilege shared] run:
    [NSArray arrayWithObjects: [UMOp exec: [NSArray arrayWithObjects: @"pwck", @"-r", nil]],
             [UMOp exec: [NSArray arrayWithObjects: @"grpck", @"-r", nil]], nil] error: &err];
  NSMutableString *s = [NSMutableString string];
  NSEnumerator *e = [res objectEnumerator];
  UMResult *r;
  while ((r = [e nextObject]) != nil)
    [s appendFormat: @"$ %@\n%@(status %d: %@)\n\n", [r->op commandLine], r->output, r->status,
       r->status == 0 ? @"no problems" : @"problems found, see above"];
  if (err && [res count] < 2)
    [s appendFormat: @"%@\n", err];
  UMShowText(@"Check passwd and group files", s);
}

- (void) showLog: (id)sender
{
  UMShowText(@"Command Log", [log length] ? (NSString *)log : @"(nothing run yet)");
}

- (void) openFile: (id)sender
{
  [tabs selectTabViewItemWithIdentifier: @"files"];
  if ([filesView confirmLeave])
    [filesView selectPath: [sender representedObject]];
}

- (void) saveFile: (id)sender
{
  if ([[[tabs selectedTabViewItem] identifier] isEqual: @"files"])
    [filesView save];
}

- (void) showTab: (id)sender
{
  NSString *t = [sender title];
  NSString *ident = [t isEqualToString: @"Users"] ? @"users" : [t isEqualToString: @"Groups"] ? @"groups"
    : [t isEqualToString: @"Logins"] ? @"logins" : @"files";
  [tabs selectTabViewItemWithIdentifier: ident];
}

- (void) tabView: (NSTabView *)tv didSelectTabViewItem: (NSTabViewItem *)item
{
  if ([[item identifier] isEqual: @"logins"])
    [self refreshLogins: nil];
}

- (BOOL) tabView: (NSTabView *)tv shouldSelectTabViewItem: (NSTabViewItem *)item
{
  if ([[[tv selectedTabViewItem] identifier] isEqual: @"files"]
      && ![[item identifier] isEqual: @"files"])
    return [filesView confirmLeave];
  return YES;
}

- (BOOL) validateMenuItem: (id)item
{
  SEL a = [item action];
  if (a == @selector(lockUser:) || a == @selector(unlockUser:) || a == @selector(expirePassword:))
    return ![self onGroupsTab] && [self selectedUser] != nil;
  if (a == @selector(properties:) || a == @selector(delete:))
    return [self onGroupsTab] ? [self selectedGroup] != nil : [self selectedUser] != nil;
  return YES;
}

- (void) about: (id)sender
{
  [NSApp orderFrontStandardAboutPanelWithOptions:
    [NSDictionary dictionaryWithObjectsAndKeys:
      @"Users, groups, passwords and the login-related files of a Debian system.",
      @"Credits", nil]];
}

/* ------------------------------------------------------------ prefs */

- (NSString *) askPassword: (NSString *)why
{
  return UMAskPassword(@"Authentication", why);
}

- (void) showPrefs: (id)sender
{
  if (prefsPanel == nil)
    {
      UMFlippedView *v;
      prefsPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 500, 230)
                                              styleMask: NSTitledWindowMask | NSClosableWindowMask
                                                backing: NSBackingStoreBuffered defer: NO];
      [prefsPanel setTitle: @"UserManager Preferences"];
      v = [[[UMFlippedView alloc] initWithFrame: NSMakeRect(0, 0, 500, 230)] autorelease];
      [prefsPanel setContentView: v];
      UMLabel(v, @"Run changes:", NSMakeRect(16, 18, 110, 20));
      prefsMode = UMPopup(v, [NSArray arrayWithObjects: @"Automatically", @"Directly (as root)",
                                      @"With sudo", @"With pkexec (polkit agent needed)",
                                      @"In a user namespace (unshare -r, for --prefix trees)", nil],
                          NSMakeRect(130, 14, 350, 26), nil, NULL);
      prefsRemember = UMSwitch(v, @"Remember the sudo password until UserManager quits",
                               NSMakeRect(130, 48, 350, 20), nil, NULL);
      UMLabel(v, @"Target root:", NSMakeRect(16, 86, 110, 20));
      prefsRoot = UMField(v, @"/", NSMakeRect(130, 84, 350, 24));
      UMWrapLabel(v, @"\"/\" manages this system. Another directory (a mounted image, a "
                  @"chroot) is changed with the tools' --prefix option; logins and finger "
                  @"data then refer to that tree.", NSMakeRect(130, 112, 350, 48));
      UMButton(v, @"Apply", NSMakeRect(394, 186, 86, 26), self, @selector(applyPrefs:));
    }
  [prefsMode selectItemAtIndex: [[UMPrivilege shared] mode]];
  [prefsRoot setStringValue: UMRoot()];
  [prefsRemember setState: [[NSUserDefaults standardUserDefaults] objectForKey: @"UMRememberPassword"]
                 ? [[NSUserDefaults standardUserDefaults] boolForKey: @"UMRememberPassword"] : YES];
  [prefsPanel center];
  [prefsPanel makeKeyAndOrderFront: nil];
}

- (void) applyPrefs: (id)sender
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSString *root = [[prefsRoot stringValue] stringByTrimmingCharactersInSet:
                                              [NSCharacterSet whitespaceCharacterSet]];
  BOOL isDir;
  if (![root isAbsolutePath] || ![[NSFileManager defaultManager] fileExistsAtPath:
                                    [root stringByAppendingPathComponent: @"etc/passwd"] isDirectory: &isDir])
    {
      UMAlert(@"Invalid target root", @"The directory must be absolute and contain etc/passwd.");
      return;
    }
  [[UMPrivilege shared] setMode: [prefsMode indexOfSelectedItem]];
  [[UMPrivilege shared] setRememberPassword: [prefsRemember state]];
  [d setInteger: [prefsMode indexOfSelectedItem] forKey: @"UMPrivilegeMode"];
  [d setBool: [prefsRemember state] forKey: @"UMRememberPassword"];
  if (![root isEqualToString: UMRoot()])
    {
      [[UMPrivilege shared] forgetPassword];
      UMSetRoot(root);
      [d setObject: root forKey: @"UMRoot"];
      [window setTitle: UMIsPrefixed() ? [NSString stringWithFormat: @"UserManager — %@", root]
                                       : @"UserManager"];
    }
  [prefsPanel orderOut: nil];
  [self reload];
}

/* ------------------------------------------------------------ tables */

- (NSInteger) numberOfRowsInTableView: (NSTableView *)t
{
  if (t == userTable) return [userRows count];
  if (t == groupTable) return [groupRows count];
  if (t == sessionTable) return [sessions count];
  return [historyRows count];
}

- (id) tableView: (NSTableView *)t objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  NSString *i = [c identifier];
  if (t == userTable)
    {
      UMUser *u = [userRows objectAtIndex: row];
      if ([i isEqualToString: @"name"]) return u->name;
      if ([i isEqualToString: @"uid"]) return [NSString stringWithFormat: @"%ld", u->uid];
      if ([i isEqualToString: @"group"]) return [db groupNameForGID: u->gid];
      if ([i isEqualToString: @"full"]) return [u fullName];
      if ([i isEqualToString: @"home"]) return u->home;
      if ([i isEqualToString: @"shell"]) return u->shell;
      if ([i isEqualToString: @"status"]) return [u statusString];
      return [lastLogins objectForKey: u->name];
    }
  if (t == groupTable)
    {
      UMGroup *g = [groupRows objectAtIndex: row];
      if ([i isEqualToString: @"name"]) return g->name;
      if ([i isEqualToString: @"gid"]) return [NSString stringWithFormat: @"%ld", g->gid];
      if ([i isEqualToString: @"members"]) return [g->members componentsJoinedByString: @", "];
      if ([i isEqualToString: @"primary"]) return [[db usersWithPrimaryGroup: g] componentsJoinedByString: @", "];
      if ([i isEqualToString: @"admins"]) return [g->admins componentsJoinedByString: @", "];
      return g->hasShadow ? ([g hasPassword] ? @"set" : @"") : @"?";
    }
  {
    UMSession *s = [(t == sessionTable ? sessions : historyRows) objectAtIndex: row];
    if ([i isEqualToString: @"user"]) return s->user;
    if ([i isEqualToString: @"tty"]) return s->tty;
    if ([i isEqualToString: @"host"]) return s->host;
    if ([i isEqualToString: @"login"]) return s->login;
    if ([i isEqualToString: @"logout"]) return s->logout;
    if ([i isEqualToString: @"length"]) return s->length;
    if ([i isEqualToString: @"idle"]) return UMIdleString(s->idleSeconds);
    return [NSString stringWithFormat: @"%d", s->pid];
  }
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
  if ([n object] == userTable)
    {
      [self showUserInfo];
      if ([historyUserSwitch state])
        [self refreshLogins: nil];
    }
  else if ([n object] == groupTable)
    [self showGroupInfo];
}

- (void) tableView: (NSTableView *)t didClickTableColumn: (NSTableColumn *)c
{
  NSString *i = [c identifier];
  if (t == userTable && ([i isEqualToString: @"name"] || [i isEqualToString: @"uid"]))
    ASSIGN(userSort, i);
  else if (t == groupTable && ([i isEqualToString: @"name"] || [i isEqualToString: @"gid"]))
    ASSIGN(groupSort, i);
  else
    return;
  [self refreshTables: nil];
}

/* ------------------------------------------------------------ app */

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSImage *icon = UMIconImage(64);
  [NSApp setApplicationIconImage: icon];
  if ([d stringForKey: @"UMRoot"])
    UMSetRoot([d stringForKey: @"UMRoot"]);
  [[UMPrivilege shared] setMode: [d integerForKey: @"UMPrivilegeMode"]];
  if ([d objectForKey: @"UMRememberPassword"])
    [[UMPrivilege shared] setRememberPassword: [d boolForKey: @"UMRememberPassword"]];
  [[UMPrivilege shared] setPasswordProvider: self];
  if ([d stringForKey: @"UMHelper"])
    [[UMPrivilege shared] setHelperPath: [d stringForKey: @"UMHelper"]];
  [self buildMenu];
  [self buildWindow];
  if (UMIsPrefixed())
    [window setTitle: [NSString stringWithFormat: @"UserManager — %@", UMRoot()]];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  NSString *w = [[NSUserDefaults standardUserDefaults] stringForKey: @"UMWriteIcon"];
  if (w)
    {
      UMWriteIcon(w);
      exit(0);
    }
  [self reload];
  [window makeKeyAndOrderFront: nil];
#ifdef UM_SELFTEST
  if ([[NSUserDefaults standardUserDefaults] boolForKey: @"UMSelfTest"])
    {
      extern void UMRunSelfTest(UMAppController *);
      UMRunSelfTest(self);
    }
#endif
}

- (BOOL) applicationShouldTerminate: (id)sender
{
  return [filesView confirmLeave];
}

- (void) applicationWillTerminate: (NSNotification *)n
{
  [[UMPrivilege shared] forgetPassword];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)sender
{
  return YES;
}
@end
