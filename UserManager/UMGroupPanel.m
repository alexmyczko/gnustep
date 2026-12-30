#import "UMGroupPanel.h"
#import "UMAppController.h"
#import "UMCrypt.h"
#import "UMPrivilege.h"
#import "UMUI.h"

#define W 560
#define H 540

@interface UMGroupPanel (Private)
- (void) pwChanged: (id)sender;
- (void) reloadRows: (id)sender;
@end

@implementation UMGroupPanel

+ (BOOL) runForGroup: (UMGroup *)g database: (UMDatabase *)d
{
  UMGroupPanel *p = [[[UMGroupPanel alloc] initWithGroup: g database: d] autorelease];
  return [p run];
}

- (NSPanel *) panel { return panel; }

- (id) initWithGroup: (UMGroup *)g database: (UMDatabase *)d
{
  UMFlippedView *v;
  NSButton *ok;
  NSEnumerator *e;
  NSArray *m;
  float y = 14;

  if ((self = [super init]) == nil)
    return nil;
  db = [d retain];
  old = [g retain];
  members = [[NSMutableSet alloc] initWithArray: old ? old->members : [NSArray array]];
  admins = [[NSMutableSet alloc] initWithArray: old ? old->admins : [NSArray array]];
  panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, W, H)
                                     styleMask: NSTitledWindowMask | NSClosableWindowMask
                                       backing: NSBackingStoreBuffered
                                         defer: NO];
  [panel setTitle: old ? [NSString stringWithFormat: @"Group %@", old->name] : @"New Group"];
  [panel setDelegate: (id)self];
  v = [[[UMFlippedView alloc] initWithFrame: NSMakeRect(0, 0, W, H)] autorelease];
  [panel setContentView: v];

  UMLabel(v, @"Group name:", NSMakeRect(14, y + 2, 100, 20));
  nameField = UMField(v, old ? old->name : @"", NSMakeRect(120, y, 180, 24));
  UMLabel(v, @"GID:", NSMakeRect(320, y + 2, 40, 20));
  gidField = UMField(v, old ? [NSString stringWithFormat: @"%ld", old->gid] : @"",
                     NSMakeRect(360, y, 80, 24));
  if (!old)
    UMSmallLabel(v, @"empty = next free", NSMakeRect(446, y + 6, 110, 14));
  y += 32;
  if (!old)
    {
      systemSwitch = UMSwitch(v, @"System group (GID below GID_MIN)", NSMakeRect(14, y, 300, 20), nil, NULL);
      y += 26;
    }
  else
    {
      NSArray *pu = [db usersWithPrimaryGroup: old];
      primaryLabel = UMLabel(v, [pu count]
                             ? [NSString stringWithFormat: @"Primary group of: %@",
                                         [pu componentsJoinedByString: @", "]]
                             : @"No user has this as primary group.",
                             NSMakeRect(14, y, 520, 20));
      y += 26;
    }
  UMBoldLabel(v, @"Members and administrators", NSMakeRect(14, y, 300, 18));
  y += 22;
  table = UMTable(v, NSMakeRect(14, y, W - 28, 240),
                  [NSArray arrayWithObjects: @"member", @"Member", @"70",
                           @"admin", @"Admin", @"50", @"user", @"User", @"130",
                           @"name", @"Full name", @"250", nil], self);
  UMMakeCheckColumn(table, @"member");
  UMMakeCheckColumn(table, @"admin");
  y += 246;
  sysUsersSwitch = UMSwitch(v, @"Show system users", NSMakeRect(14, y, 200, 20),
                            self, @selector(reloadRows:));
  y += 22;
  UMSmallLabel(v, @"Administrators (gshadow) may add and remove members with gpasswd(1) "
               @"and change the group password.", NSMakeRect(14, y, W - 28, 14));
  y += 26;

  UMBoldLabel(v, @"Group password (newgrp(1), sg(1))", NSMakeRect(14, y, 300, 18));
  y += 24;
  pwAction = UMPopup(v, [NSArray arrayWithObjects: @"Leave unchanged", @"Set a password",
                                 @"Remove the password (only members may newgrp)",
                                 @"Restrict to members (gpasswd -R)", nil],
                     NSMakeRect(14, y, 340, 26), self, @selector(pwChanged:));
  y += 32;
  UMLabel(v, @"Password:", NSMakeRect(14, y + 2, 80, 20));
  pw1 = UMSecureField(v, NSMakeRect(100, y, 150, 24));
  UMLabel(v, @"Repeat:", NSMakeRect(262, y + 2, 60, 20));
  pw2 = UMSecureField(v, NSMakeRect(322, y, 150, 24));
  y += 30;
  UMLabel(v, @"Hash:", NSMakeRect(14, y + 3, 80, 20));
  hashPopup = UMPopup(v, nil, NSMakeRect(100, y, 220, 26), nil, NULL);
  e = [UMHashMethods() objectEnumerator];
  while ((m = [e nextObject]) != nil)
    [hashPopup addItemWithTitle: [m objectAtIndex: 0]];
  [self pwChanged: nil];

  UMButton(v, @"Show Commands…", NSMakeRect(14, H - 38, 150, 26), self, @selector(showCommands:));
  UMButton(v, @"Cancel", NSMakeRect(W - 196, H - 38, 90, 26), self, @selector(cancel:));
  ok = UMButton(v, old ? @"Apply" : @"Create", NSMakeRect(W - 98, H - 38, 84, 26), self, @selector(ok:));
  [ok setKeyEquivalent: @"\r"];
  [self reloadRows: nil];
  return self;
}

- (void) dealloc
{
  RELEASE(db); RELEASE(old); RELEASE(members); RELEASE(admins); RELEASE(rows);
  [panel release];
  [super dealloc];
}

- (void) reloadRows: (id)sender
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [[db->users sortedArrayUsingSelector: @selector(compareByName:)] objectEnumerator];
  UMUser *u;
  while ((u = [e nextObject]) != nil)
    if ([sysUsersSwitch state] || ![db isSystemUser: u]
        || [members containsObject: u->name] || [admins containsObject: u->name])
      [a addObject: u];
  ASSIGN(rows, a);
  [table reloadData];
}

- (void) pwChanged: (id)sender
{
  BOOL set = [pwAction indexOfSelectedItem] == 1;
  [pw1 setEnabled: set];
  [pw2 setEnabled: set];
  [hashPopup setEnabled: set];
}

- (UMGroupSpec *) spec
{
  UMGroupSpec *s = [[UMGroupSpec new] autorelease];
  NSString *gidText = [[gidField stringValue] stringByTrimmingCharactersInSet:
                                               [NSCharacterSet whitespaceCharacterSet]];
  NSEnumerator *e = [UMHashMethods() objectEnumerator];
  NSArray *m;
  s->name = [[[nameField stringValue] stringByTrimmingCharactersInSet:
                                        [NSCharacterSet whitespaceCharacterSet]] copy];
  s->gid = [gidText length] ? [gidText intValue] : -1;
  ASSIGN(s->members, [[members allObjects] sortedArrayUsingSelector: @selector(compare:)]);
  ASSIGN(s->admins, [[admins allObjects] sortedArrayUsingSelector: @selector(compare:)]);
  s->passwordAction = [pwAction indexOfSelectedItem];
  s->password = [[pw1 stringValue] copy];
  while ((m = [e nextObject]) != nil)
    if ([[m objectAtIndex: 0] isEqualToString: [hashPopup titleOfSelectedItem]])
      ASSIGN(s->hashPrefix, [m objectAtIndex: 1]);
  if ([s->hashPrefix length] == 0)
    ASSIGN(s->hashPrefix, UMHashPrefixForEncryptMethod([db->loginDefs objectForKey: @"ENCRYPT_METHOD"]));
  s->systemGroup = [systemSwitch state];
  return s;
}

- (NSArray *) operations: (NSString **)problem
{
  UMGroupSpec *s = [self spec];
  *problem = nil;
  if (s->passwordAction == 1)
    {
      if ([s->password length] == 0)
        *problem = @"Enter the group password.";
      else if (![s->password isEqualToString: [pw2 stringValue]])
        *problem = @"The two passwords differ.";
      if (*problem)
        return nil;
    }
  if ((*problem = UMCheckGroupSpec(s, old, db)) != nil)
    return nil;
  return old ? UMOpsModifyGroup(old, s) : UMOpsCreateGroup(s);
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
  UMShowText(@"Commands", t);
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
  if (!UMExecute(ops, old ? [NSString stringWithFormat: @"Change group %@", old->name]
                          : [NSString stringWithFormat: @"Create group %@", [nameField stringValue]]))
    return NO;
  applied = YES;
  return YES;
}

- (void) ok: (id)sender
{
  if ([self apply])
    [NSApp stopModal];
}

- (void) cancel: (id)sender
{
  [NSApp stopModal];
}

- (BOOL) windowShouldClose: (id)w
{
  [NSApp stopModal];
  return YES;
}

- (BOOL) run
{
  [panel center];
  [panel makeKeyAndOrderFront: nil];
  [panel makeFirstResponder: nameField];
  [NSApp runModalForWindow: panel];
  [panel orderOut: nil];
  return applied;
}

- (void) setValue: (NSString *)v forField: (NSString *)k
{
  if ([k isEqualToString: @"name"]) [nameField setStringValue: v];
  else if ([k isEqualToString: @"gid"]) [gidField setStringValue: v];
  else if ([k isEqualToString: @"system"]) [systemSwitch setState: [v boolValue]];
  else if ([k isEqualToString: @"pwaction"]) { [pwAction selectItemAtIndex: [v intValue]]; [self pwChanged: nil]; }
  else if ([k isEqualToString: @"password"]) { [pw1 setStringValue: v]; [pw2 setStringValue: v]; }
  else if ([k hasPrefix: @"member:"])
    {
      if ([v boolValue]) [members addObject: [k substringFromIndex: 7]];
      else [members removeObject: [k substringFromIndex: 7]];
    }
  else if ([k hasPrefix: @"admin:"])
    {
      if ([v boolValue]) [admins addObject: [k substringFromIndex: 6]];
      else [admins removeObject: [k substringFromIndex: 6]];
    }
  [table reloadData];
}

/* ---- table ---- */

- (NSInteger) numberOfRowsInTableView: (NSTableView *)t
{
  return [rows count];
}

- (id) tableView: (NSTableView *)t objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  UMUser *u = [rows objectAtIndex: row];
  NSString *i = [c identifier];
  if ([i isEqualToString: @"member"])
    return [NSNumber numberWithBool: [members containsObject: u->name]];
  if ([i isEqualToString: @"admin"])
    return [NSNumber numberWithBool: [admins containsObject: u->name]];
  if ([i isEqualToString: @"user"])
    return (old && u->gid == old->gid) ? [u->name stringByAppendingString: @" (primary)"] : u->name;
  return [u fullName];
}

- (void) tableView: (NSTableView *)t setObjectValue: (id)v
    forTableColumn: (NSTableColumn *)c row: (NSInteger)row
{
  UMUser *u = [rows objectAtIndex: row];
  NSMutableSet *set = [[c identifier] isEqualToString: @"member"] ? members : admins;
  if ([v boolValue])
    [set addObject: u->name];
  else
    [set removeObject: u->name];
}

- (BOOL) tableView: (NSTableView *)t shouldEditTableColumn: (NSTableColumn *)c
               row: (NSInteger)row
{
  return [[c identifier] isEqualToString: @"member"] || [[c identifier] isEqualToString: @"admin"];
}
@end
