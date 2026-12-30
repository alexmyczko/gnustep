#import "UMFilesView.h"
#import "UMAppController.h"
#import "UMPrivilege.h"

#define LISTW 230

static BOOL sameString(NSString *a, NSString *b)
{
  if (a == nil || b == nil)
    return a == b;
  return [a isEqualToString: b];
}

@interface UMFilesView (Private)
- (void) buildEditor;
- (void) buildText: (NSRect)b;
- (void) buildUserList: (NSRect)b;
- (void) buildPathList: (NSRect)b;
- (void) buildLoginDefs: (NSRect)b;
- (void) buildServices: (NSRect)b;
- (void) updateStatus;
- (void) filterServices: (id)sender;
@end

@implementation UMFilesView

- (NSView *) view { return view; }
- (UMSpecialFile *) current { return current; }
- (NSTextView *) textView { return textView; }

- (id) initWithFrame: (NSRect)r database: (UMDatabase *)d
{
  UMFlippedView *v;
  float w = r.size.width, h = r.size.height;
  if ((self = [super init]) == nil)
    return nil;
  db = [d retain];
  v = [[UMFlippedView alloc] initWithFrame: r];
  [v setAutoresizingMask: UM_FILL];
  view = v;
  fileTable = UMTable(v, NSMakeRect(8, 8, LISTW, h - 16),
                      [NSArray arrayWithObjects: @"title", @"File", @"150",
                               @"state", @"", @"60", nil], self);
  [[fileTable enclosingScrollView] setAutoresizingMask: NSViewHeightSizable | NSViewMaxXMargin];
  [[fileTable enclosingScrollView] setHasHorizontalScroller: NO];

  titleLabel = UMBoldLabel(v, @"", NSMakeRect(LISTW + 20, 8, 400, 20));
  [titleLabel setFont: [NSFont boldSystemFontOfSize: 14]];
  pathLabel = UMLabel(v, @"", NSMakeRect(LISTW + 20, 30, w - LISTW - 30, 18));
  [pathLabel setAutoresizingMask: NSViewWidthSizable];
  summaryLabel = UMWrapLabel(v, @"", NSMakeRect(LISTW + 20, 50, w - LISTW - 30, 58));
  [summaryLabel setAutoresizingMask: NSViewWidthSizable];
  editor = [[[UMFlippedView alloc] initWithFrame:
               NSMakeRect(LISTW + 16, 110, w - LISTW - 24, h - 156)] autorelease];
  [editor setAutoresizingMask: UM_FILL];
  [v addSubview: editor];
  statusLabel = UMLabel(v, @"", NSMakeRect(LISTW + 20, h - 36, 400, 20));
  [statusLabel setAutoresizingMask: UM_STICK_BOTTOM | NSViewWidthSizable];
  revertButton = UMButton(v, @"Revert", NSMakeRect(w - 190, h - 40, 86, 26), self, @selector(revert:));
  [revertButton setAutoresizingMask: UM_STICK_BOTTOM | NSViewMinXMargin];
  saveButton = UMButton(v, @"Save", NSMakeRect(w - 96, h - 40, 86, 26), self, @selector(save:));
  [saveButton setAutoresizingMask: UM_STICK_BOTTOM | NSViewMinXMargin];
  [fileTable reloadData];
  [self selectPath: @"/etc/nologin"];
  return self;
}

- (void) dealloc
{
  RELEASE(db); RELEASE(view); RELEASE(current); RELEASE(original);
  RELEASE(listRows); RELEASE(motdScripts); RELEASE(motdChanges);
  RELEASE(defsRows); RELEASE(services); RELEASE(serviceRows);
  [super dealloc];
}

/* ------------------------------------------------------------ loading */

- (void) clearEditor
{
  NSArray *subs = [[[editor subviews] copy] autorelease];
  NSEnumerator *e = [subs objectEnumerator];
  NSView *s;
  while ((s = [e nextObject]) != nil)
    [s removeFromSuperview];
  textView = previewView = nil;
  existsSwitch = systemSwitch = nil;
  listTable = nil;
  addField = searchField = nil;
}

- (void) readOriginal
{
  NSString *t = UMReadFile(current->path, &denied);
  if (t == nil && denied && [[UMPrivilege shared] canRunSilently])
    {
      NSString *err;
      t = [[UMPrivilege shared] outputOf: [UMOp cat: current->path] error: &err];
      denied = (t == nil);
    }
  ASSIGN(original, t);
}

- (void) authenticate: (id)sender
{
  NSString *err = nil;
  NSString *t = [[UMPrivilege shared] outputOf: [UMOp cat: current->path] error: &err];
  if (t == nil)
    {
      UMAlert(@"Cannot read the file", err);
      return;
    }
  denied = NO;
  ASSIGN(original, [t length] || UMFileExists(current->path) ? t : nil);
  [self buildEditor];
}

- (void) buildEditor
{
  NSRect b = [editor bounds];
  [self clearEditor];
  if (denied)
    {
      UMLabel(editor, @"This file is not readable without privileges.", NSMakeRect(4, 10, 400, 20));
      UMButton(editor, @"Authenticate…", NSMakeRect(4, 40, 140, 26), self, @selector(authenticate:));
      [saveButton setEnabled: NO];
      [revertButton setEnabled: NO];
      return;
    }
  [saveButton setEnabled: YES];
  [revertButton setEnabled: YES];
  switch (current->kind)
    {
    case UMKindNologin:
    case UMKindIssue:
    case UMKindIssueNet:
    case UMKindMotd:
      [self buildText: b];
      break;
    case UMKindUserList:
      [self buildUserList: b];
      break;
    case UMKindShells:
    case UMKindTtyList:
      [self buildPathList: b];
      break;
    case UMKindLoginDefs:
      [self buildLoginDefs: b];
      break;
    case UMKindServices:
      [self buildServices: b];
      break;
    }
  [self updateStatus];
}

- (void) selectPath: (NSString *)path
{
  UMSpecialFile *f = UMSpecialFileForPath(path);
  if (f == nil)
    return;
  ASSIGN(current, f);
  [titleLabel setStringValue: f->title];
  [pathLabel setStringValue: [NSString stringWithFormat: @"%@%@    — see %@",
                                       UMIsPrefixed() ? UMRoot() : @"", f->path, f->manPage]];
  [summaryLabel setStringValue: f->summary];
  [self readOriginal];
  [self buildEditor];
  {
    NSUInteger i = [UMSpecialFiles() indexOfObject: f];
    if (i != NSNotFound && [fileTable selectedRow] != (NSInteger)i)
      [fileTable selectRow: i byExtendingSelection: NO];
  }
}

- (void) reload
{
  if (current)
    {
      [self readOriginal];
      [self buildEditor];
    }
  [fileTable reloadData];
}

/* ------------------------------------------------------------ text editors */

- (void) insertEscape: (id)sender
{
  NSString *e = [[sender selectedItem] representedObject];
  if (e)
    [textView insertText: e];
  [sender selectItemAtIndex: 0];
}

- (void) updatePreview: (id)sender
{
  [previewView setString: [self preview]];
}

- (NSString *) preview
{
  NSString *t = [textView string];
  if (current->kind == UMKindIssue)
    return UMExpandIssue(t, @"tty1");
  if (current->kind == UMKindIssueNet)
    return UMExpandIssueNet(t, @"pts/0");
  return t;
}

- (void) textDidChange: (NSNotification *)n
{
  if (previewView)
    [self updatePreview: nil];
  [self updateStatus];
}

- (void) buildText: (NSRect)b
{
  float y = 0, textH;
  NSString *initial = original;
  if (current->kind == UMKindNologin)
    {
      existsSwitch = UMSwitch(editor, @"Refuse logins of everyone except root (the file exists)",
                              NSMakeRect(2, y, 500, 20), self, @selector(somethingChanged:));
      [existsSwitch setState: original != nil];
      y += 28;
      UMLabel(editor, @"Message shown to users who try to log in:", NSMakeRect(2, y, 400, 18));
      y += 22;
      if (initial == nil)
        initial = @"The system is down for maintenance. Please try again later.\n";
    }
  if (current->kind == UMKindIssue || current->kind == UMKindIssueNet)
    {
      NSPopUpButton *p = UMPopup(editor, nil, NSMakeRect(2, y, 300, 24), self, @selector(insertEscape:));
      NSEnumerator *e = [(current->kind == UMKindIssue ? UMIssueEscapes() : UMIssueNetEscapes())
                          objectEnumerator];
      NSArray *x;
      [p addItemWithTitle: @"Insert escape…"];
      while ((x = [e nextObject]) != nil)
        {
          [p addItemWithTitle: [NSString stringWithFormat: @"%@   %@",
                                         [x objectAtIndex: 0], [x objectAtIndex: 1]]];
          [[p lastItem] setRepresentedObject: [x objectAtIndex: 0]];
        }
      y += 32;
    }
  textH = (current->kind == UMKindNologin) ? b.size.height - y
    : (b.size.height - y) * 0.5 - 14;
  textView = UMTextArea(editor, NSMakeRect(2, y, b.size.width - 4, textH), YES, YES);
  [[textView enclosingScrollView] setAutoresizingMask:
     current->kind == UMKindNologin ? UM_FILL : (NSViewWidthSizable | UM_STICK_TOP)];
  [textView setString: initial ? initial : @""];
  [textView setDelegate: (id)self];
  y += textH + 8;
  if (current->kind == UMKindIssue || current->kind == UMKindIssueNet)
    {
      NSTextField *l = UMLabel(editor, @"Preview (as shown on this machine now):",
                               NSMakeRect(2, y, 400, 18));
      [l setAutoresizingMask: UM_STICK_TOP];
      y += 20;
      previewView = UMTextArea(editor, NSMakeRect(2, y, b.size.width - 4, b.size.height - y), NO, YES);
      [self updatePreview: nil];
    }
  else if (current->kind == UMKindMotd)
    {
      NSTextField *l = UMLabel(editor, @"Scripts in /etc/update-motd.d (their output is shown before the motd):",
                               NSMakeRect(2, y, 500, 18));
      [l setAutoresizingMask: UM_STICK_TOP];
      y += 20;
      ASSIGN(motdScripts, UMMotdScripts());
      ASSIGN(motdChanges, [NSMutableDictionary dictionary]);
      listTable = UMTable(editor, NSMakeRect(2, y, b.size.width - 4, b.size.height - y),
                          [NSArray arrayWithObjects: @"enabled", @"Run", @"40",
                                   @"name", @"Script", @"300", nil], self);
      UMMakeCheckColumn(listTable, @"enabled");
    }
}

/* ------------------------------------------------------------ user lists */

- (BOOL) isAllowDeny
{
  return [current->path hasSuffix: @".allow"] || [current->path hasSuffix: @".deny"];
}

- (void) rebuildListRows
{
  NSMutableArray *rows = [NSMutableArray array];
  NSArray *entries = UMListEntries(original);
  NSMutableSet *listed = [NSMutableSet setWithArray: entries];
  NSEnumerator *e;
  UMUser *u;
  NSString *n;
  /* keep the ticks the user made */
  if (listRows)
    {
      NSDictionary *r;
      [listed removeAllObjects];
      e = [listRows objectEnumerator];
      while ((r = [e nextObject]) != nil)
        if ([[r objectForKey: @"listed"] boolValue])
          [listed addObject: [r objectForKey: @"name"]];
    }
  e = [entries objectEnumerator];
  while ((n = [e nextObject]) != nil)
    if (![db userNamed: n])
      [listed addObject: n];
  e = [[db->users sortedArrayUsingSelector: @selector(compareByUID:)] objectEnumerator];
  while ((u = [e nextObject]) != nil)
    {
      NSString *note;
      if (![systemSwitch state] && [db isSystemUser: u] && ![listed containsObject: u->name]
          && u->uid != 0)
        continue;
      note = [db isSystemUser: u] ? @"system" : [[u fullName] length] ? [u fullName] : @"";
      [rows addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
        u->name, @"name", [NSNumber numberWithBool: [listed containsObject: u->name]], @"listed",
        [NSString stringWithFormat: @"%ld", u->uid], @"uid", note, @"note", nil]];
    }
  e = [[[listed allObjects] sortedArrayUsingSelector: @selector(compare:)] objectEnumerator];
  while ((n = [e nextObject]) != nil)
    if (![db userNamed: n])
      [rows addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
        n, @"name", [NSNumber numberWithBool: YES], @"listed", @"", @"uid",
        @"(no such user here)", @"note", nil]];
  ASSIGN(listRows, rows);
  [listTable reloadData];
}

- (void) toggleSystem: (id)sender
{
  [self rebuildListRows];
}

- (void) addName: (id)sender
{
  NSString *n = [[addField stringValue] stringByTrimmingCharactersInSet:
                                          [NSCharacterSet whitespaceCharacterSet]];
  NSEnumerator *e = [listRows objectEnumerator];
  NSMutableDictionary *r;
  if ([n length] == 0)
    return;
  if (current->kind == UMKindShells || current->kind == UMKindTtyList)
    {
      if (current->kind == UMKindShells && ![n isAbsolutePath])
        {
          UMAlert(@"Not a path", @"A shell must be given as an absolute path.");
          return;
        }
      while ((r = [e nextObject]) != nil)
        if ([[r objectForKey: @"name"] isEqualToString: n])
          return;
      [listRows addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
        n, @"name", [NSNumber numberWithBool: YES], @"listed", @"", @"uid",
        @"", @"note", nil]];
    }
  else
    {
      BOOL found = NO;
      while ((r = [e nextObject]) != nil)
        if ([[r objectForKey: @"name"] isEqualToString: n])
          {
            [r setObject: [NSNumber numberWithBool: YES] forKey: @"listed"];
            found = YES;
          }
      if (!found)
        [listRows addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
          n, @"name", [NSNumber numberWithBool: YES], @"listed", @"", @"uid",
          [db userNamed: n] ? @"" : @"(no such user here)", @"note", nil]];
    }
  [addField setStringValue: @""];
  if (existsSwitch)
    [existsSwitch setState: NSOnState];
  [listTable reloadData];
  [self updateStatus];
}

- (void) addSystemAccounts: (id)sender
{
  NSEnumerator *e = [listRows objectEnumerator];
  NSMutableDictionary *r;
  while ((r = [e nextObject]) != nil)
    {
      UMUser *u = [db userNamed: [r objectForKey: @"name"]];
      if (u && [db isSystemUser: u])
        [r setObject: [NSNumber numberWithBool: YES] forKey: @"listed"];
    }
  [systemSwitch setState: NSOnState];
  [self rebuildListRows];
  e = [listRows objectEnumerator];
  while ((r = [e nextObject]) != nil)
    {
      UMUser *u = [db userNamed: [r objectForKey: @"name"]];
      if (u && [db isSystemUser: u])
        [r setObject: [NSNumber numberWithBool: YES] forKey: @"listed"];
    }
  [listTable reloadData];
  [self updateStatus];
}

- (NSString *) policyNote
{
  NSString *base = [[current->path lastPathComponent] stringByDeletingPathExtension];
  NSString *other = [current->path hasSuffix: @".allow"]
    ? [NSString stringWithFormat: @"/etc/%@.deny", base]
    : [NSString stringWithFormat: @"/etc/%@.allow", base];
  BOOL otherExists = UMFileExists(other);
  BOOL thisExists = [existsSwitch state];
  NSString *allowExists, *denyExists;
  if ([current->path hasSuffix: @".allow"])
    allowExists = thisExists ? @"" : nil, denyExists = otherExists ? @"" : nil;
  else
    denyExists = thisExists ? @"" : nil, allowExists = otherExists ? @"" : nil;
  switch (UMAccessPolicyFor(allowExists, denyExists))
    {
    case UMAccessAllowList:
      return [NSString stringWithFormat: @"Result: only the users in %@.allow may use %@.%@", base, base,
                       [current->path hasSuffix: @".deny"] ? @" (this file is ignored)" : @""];
    case UMAccessDenyList:
      return [NSString stringWithFormat: @"Result: everyone except the users in %@.deny may use %@.", base, base];
    default:
      return [NSString stringWithFormat: @"Result: neither file exists, so every user may use %@.", base];
    }
}

- (void) buildUserList: (NSRect)b
{
  float y = 0;
  existsSwitch = UMSwitch(editor, [self isAllowDeny]
                          ? [NSString stringWithFormat: @"Use %@ (the file exists)", current->path]
                          : @"The file exists",
                          NSMakeRect(2, y, 400, 20), self, @selector(somethingChanged:));
  [existsSwitch setState: original != nil];
  y += 24;
  if ([self isAllowDeny])
    {
      NSTextField *l = UMLabel(editor, @"", NSMakeRect(2, y, b.size.width - 4, 18));
      [l setTag: 77];
      y += 24;
    }
  listTable = UMTable(editor, NSMakeRect(2, y, b.size.width - 4, b.size.height - y - 36),
                      [NSArray arrayWithObjects: @"listed", @"Listed", @"50",
                               @"name", @"User", @"140", @"uid", @"UID", @"60",
                               @"note", @"", @"300", nil], self);
  UMMakeCheckColumn(listTable, @"listed");
  y = b.size.height - 28;
  systemSwitch = UMSwitch(editor, @"Show system users", NSMakeRect(2, y + 3, 160, 20),
                          self, @selector(toggleSystem:));
  [systemSwitch setAutoresizingMask: UM_STICK_BOTTOM];
  [systemSwitch setState: [current->path isEqualToString: @"/etc/ftpusers"]];
  addField = UMField(editor, @"", NSMakeRect(170, y, 140, 24));
  [addField setAutoresizingMask: UM_STICK_BOTTOM];
  [UMButton(editor, @"Add Name", NSMakeRect(316, y, 90, 24), self, @selector(addName:))
    setAutoresizingMask: UM_STICK_BOTTOM];
  if ([current->path isEqualToString: @"/etc/ftpusers"])
    [UMButton(editor, @"Add All System Accounts", NSMakeRect(414, y, 180, 24), self,
              @selector(addSystemAccounts:)) setAutoresizingMask: UM_STICK_BOTTOM];
  DESTROY(listRows);
  [self rebuildListRows];
}

/* ------------------------------------------------------------ shells */

- (void) removeSelected: (id)sender
{
  NSInteger r = [listTable selectedRow];
  if (current->kind == UMKindServices)
    {
      if (r >= 0 && r < (NSInteger)[serviceRows count])
        {
          [services removeObjectIdenticalTo: [serviceRows objectAtIndex: r]];
          [self filterServices: nil];
        }
    }
  else if (r >= 0 && r < (NSInteger)[listRows count])
    {
      [listRows removeObjectAtIndex: r];
      [listTable reloadData];
    }
  [self updateStatus];
}

- (void) buildPathList: (NSRect)b
{
  NSMutableArray *rows = [NSMutableArray array];
  NSEnumerator *e = [UMListEntries(original) objectEnumerator];
  NSString *n;
  float y = 0;
  if (current->kind == UMKindTtyList)
    {
      existsSwitch = UMSwitch(editor, @"The file exists", NSMakeRect(2, y, 300, 20),
                              self, @selector(somethingChanged:));
      [existsSwitch setState: original != nil];
      y += 26;
    }
  while ((n = [e nextObject]) != nil)
    {
      NSString *note = @"";
      if (current->kind == UMKindShells)
        note = [[NSFileManager defaultManager] isExecutableFileAtPath: UMPath(n)]
          ? @"installed" : @"not installed";
      [rows addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
        n, @"name", [NSNumber numberWithBool: YES], @"listed", @"", @"uid", note, @"note", nil]];
    }
  ASSIGN(listRows, rows);
  listTable = UMTable(editor, NSMakeRect(2, y, b.size.width - 4, b.size.height - y - 36),
                      [NSArray arrayWithObjects: @"name",
                               current->kind == UMKindShells ? @"Shell" : @"Terminal", @"260",
                               @"note", @"", @"200", nil], self);
  y = b.size.height - 28;
  addField = UMField(editor, @"", NSMakeRect(2, y, 240, 24));
  [addField setAutoresizingMask: UM_STICK_BOTTOM];
  [UMButton(editor, @"Add", NSMakeRect(248, y, 80, 24), self, @selector(addName:))
    setAutoresizingMask: UM_STICK_BOTTOM];
  [UMButton(editor, @"Remove", NSMakeRect(334, y, 80, 24), self, @selector(removeSelected:))
    setAutoresizingMask: UM_STICK_BOTTOM];
}

/* ------------------------------------------------------------ login.defs */

- (void) buildLoginDefs: (NSRect)b
{
  NSMutableDictionary *defs = [UMDatabase parseLoginDefs: original];
  NSMutableArray *rows = [NSMutableArray array];
  NSEnumerator *e = [UMLoginDefsKnownKeys() objectEnumerator];
  NSArray *k;
  NSString *key;
  NSPopUpButton *p;
  float y;
  while ((k = [e nextObject]) != nil)
    {
      NSString *v = [defs objectForKey: [k objectAtIndex: 0]];
      [rows addObject: [NSMutableArray arrayWithObjects: [k objectAtIndex: 0],
                                       v ? v : @"", v ? v : @"", nil]];
    }
  e = [[[defs allKeys] sortedArrayUsingSelector: @selector(compare:)] objectEnumerator];
  while ((key = [e nextObject]) != nil)
    if ([UMLoginDefsDescription(key) length] == 0)
      [rows addObject: [NSMutableArray arrayWithObjects: key, [defs objectForKey: key],
                                       [defs objectForKey: key], nil]];
  ASSIGN(defsRows, rows);
  listTable = UMTable(editor, NSMakeRect(2, 0, b.size.width - 4, b.size.height - 36),
                      [NSArray arrayWithObjects: @"key", @"Setting", @"170",
                               @"value", @"Value (empty = not set)", @"190",
                               @"desc", @"Meaning", @"360", nil], self);
  [[listTable tableColumnWithIdentifier: @"value"] setEditable: YES];
  y = b.size.height - 28;
  UMLabel(editor, @"Double-click a value to edit it.", NSMakeRect(2, y + 4, 240, 18));
  p = UMPopup(editor, [NSArray arrayWithObject: @"Add another setting…"],
              NSMakeRect(250, y, 260, 24), self, @selector(addDefKey:));
  [p setAutoresizingMask: UM_STICK_BOTTOM];
  [[p menu] addItemWithTitle: @"Custom key…" action: NULL keyEquivalent: @""];
}

- (void) addDefKey: (id)sender
{
  NSString *k;
  NSRange r;
  if ([sender indexOfSelectedItem] == 0)
    return;
  [sender selectItemAtIndex: 0];
  k = UMAskString(@"New login.defs setting", @"Enter the setting as KEY=VALUE:", @"");
  r = [k rangeOfString: @"="];
  if (k == nil || r.location == NSNotFound || r.location == 0)
    return;
  [self setLoginDef: [[[k substringToIndex: r.location] stringByTrimmingCharactersInSet:
                         [NSCharacterSet whitespaceCharacterSet]] uppercaseString]
              value: [[k substringFromIndex: r.location + 1] stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceCharacterSet]]];
}

- (void) setLoginDef: (NSString *)key value: (NSString *)v
{
  NSEnumerator *e = [defsRows objectEnumerator];
  NSMutableArray *r;
  while ((r = [e nextObject]) != nil)
    if ([[r objectAtIndex: 0] isEqualToString: key])
      {
        [r replaceObjectAtIndex: 1 withObject: v];
        [listTable reloadData];
        [self updateStatus];
        return;
      }
  [defsRows addObject: [NSMutableArray arrayWithObjects: key, v, @"", nil]];
  [listTable reloadData];
  [self updateStatus];
}

/* ------------------------------------------------------------ services */

- (void) filterServices: (id)sender
{
  NSString *q = [[searchField stringValue] lowercaseString];
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [services objectEnumerator];
  id x;
  while ((x = [e nextObject]) != nil)
    {
      UMService *s = x;
      if (![x isKindOfClass: [UMService class]])
        continue;
      if ([q length] == 0
          || [[s->name lowercaseString] rangeOfString: q].location != NSNotFound
          || [s->port isEqualToString: q]
          || [[[s aliasString] lowercaseString] rangeOfString: q].location != NSNotFound
          || [[s->comment lowercaseString] rangeOfString: q].location != NSNotFound)
        [a addObject: s];
    }
  ASSIGN(serviceRows, a);
  [listTable reloadData];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  if ([n object] == searchField)
    [self filterServices: nil];
}

- (void) newService: (id)sender
{
  UMService *s = [[UMService new] autorelease];
  ASSIGN(s->name, @"new-service");
  ASSIGN(s->port, @"0");
  [services addObject: s];
  [searchField setStringValue: @""];
  [self filterServices: nil];
  [listTable selectRow: [serviceRows count] - 1 byExtendingSelection: NO];
  [listTable scrollRowToVisible: [serviceRows count] - 1];
  [self updateStatus];
}

- (void) buildServices: (NSRect)b
{
  float y;
  ASSIGN(services, UMParseServices(original));
  UMLabel(editor, @"Search:", NSMakeRect(2, 2, 60, 20));
  searchField = UMField(editor, @"", NSMakeRect(64, 0, 220, 24));
  [searchField setDelegate: (id)self];
  listTable = UMTable(editor, NSMakeRect(2, 30, b.size.width - 4, b.size.height - 66),
                      [NSArray arrayWithObjects: @"name", @"Service", @"130",
                               @"port", @"Port", @"60", @"proto", @"Protocol", @"70",
                               @"aliases", @"Aliases", @"150", @"comment", @"Comment", @"300", nil],
                      self);
  [[listTable tableColumnWithIdentifier: @"name"] setEditable: YES];
  [[listTable tableColumnWithIdentifier: @"port"] setEditable: YES];
  [[listTable tableColumnWithIdentifier: @"proto"] setEditable: YES];
  [[listTable tableColumnWithIdentifier: @"aliases"] setEditable: YES];
  [[listTable tableColumnWithIdentifier: @"comment"] setEditable: YES];
  y = b.size.height - 28;
  [UMButton(editor, @"New Service", NSMakeRect(2, y, 110, 24), self, @selector(newService:))
    setAutoresizingMask: UM_STICK_BOTTOM];
  [UMButton(editor, @"Delete", NSMakeRect(118, y, 90, 24), self, @selector(removeSelected:))
    setAutoresizingMask: UM_STICK_BOTTOM];
  [UMLabel(editor, @"Double-click a cell to edit it.", NSMakeRect(220, y + 4, 300, 18))
    setAutoresizingMask: UM_STICK_BOTTOM];
  [self filterServices: nil];
}

- (void) addService: (NSString *)name port: (NSString *)port proto: (NSString *)proto
            aliases: (NSString *)aliases comment: (NSString *)c
{
  UMService *s = [[UMService new] autorelease];
  ASSIGN(s->name, name);
  ASSIGN(s->port, port);
  ASSIGN(s->proto, proto);
  [s->aliases addObjectsFromArray: [aliases length] ? [aliases componentsSeparatedByString: @" "]
                                                    : [NSArray array]];
  ASSIGN(s->comment, c ? c : @"");
  [services addObject: s];
  [self filterServices: nil];
}

- (void) removeServiceNamed: (NSString *)name proto: (NSString *)proto
{
  NSEnumerator *e = [[[services copy] autorelease] objectEnumerator];
  id x;
  while ((x = [e nextObject]) != nil)
    if ([x isKindOfClass: [UMService class]] && [((UMService *)x)->name isEqualToString: name]
        && [((UMService *)x)->proto isEqualToString: proto])
      [services removeObjectIdenticalTo: x];
  [self filterServices: nil];
}

/* ------------------------------------------------------------ edited text */

- (NSArray *) listedNames
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [listRows objectEnumerator];
  NSDictionary *r;
  while ((r = [e nextObject]) != nil)
    if ([[r objectForKey: @"listed"] boolValue])
      [a addObject: [r objectForKey: @"name"]];
  return a;
}

- (NSString *) editedText
{
  NSString *t;
  NSEnumerator *e;
  NSArray *r;
  switch (current->kind)
    {
    case UMKindNologin:
      if (![existsSwitch state])
        return nil;
      return [textView string];
    case UMKindIssue:
    case UMKindIssueNet:
    case UMKindMotd:
      if (original == nil && [[textView string] length] == 0)
        return nil;
      return [textView string];
    case UMKindUserList:
    case UMKindTtyList:
      if (existsSwitch && ![existsSwitch state])
        return nil;
      return UMListText(original, [self listedNames], current->header);
    case UMKindShells:
      return UMListText(original, [self listedNames], current->header);
    case UMKindLoginDefs:
      t = original ? original : @"";
      e = [defsRows objectEnumerator];
      while ((r = [e nextObject]) != nil)
        {
          NSString *v = [[r objectAtIndex: 1] stringByTrimmingCharactersInSet:
                                                [NSCharacterSet whitespaceCharacterSet]];
          if (![v isEqualToString: [r objectAtIndex: 2]])
            t = UMLoginDefsSet(t, [r objectAtIndex: 0], [v length] ? v : nil);
        }
      return t;
    case UMKindServices:
      return UMServicesText(services);
    }
  return original;
}

- (BOOL) isDirty
{
  if (current == nil || denied)
    return NO;
  if ([motdChanges count] && current->kind == UMKindMotd)
    return YES;
  return !sameString([self editedText], original);
}

- (void) updateStatus
{
  NSTextField *pol = [editor viewWithTag: 77];
  if (pol)
    [pol setStringValue: [self policyNote]];
  [statusLabel setStringValue: [self isDirty] ? @"Edited — not saved yet."
               : (original ? @"" : @"The file does not exist.")];
  [fileTable reloadData];
}

- (void) somethingChanged: (id)sender
{
  [self updateStatus];
}

- (void) revert: (id)sender
{
  [self readOriginal];
  [self buildEditor];
}

- (BOOL) save
{
  NSMutableArray *ops = [NSMutableArray array];
  NSString *t = [self editedText];
  NSEnumerator *e;
  NSString *k;
  if (current->kind == UMKindServices)
    {
      id x;
      e = [services objectEnumerator];
      while ((x = [e nextObject]) != nil)
        if ([x isKindOfClass: [UMService class]] && ((UMService *)x)->raw == nil)
          {
            NSString *p = UMServiceProblem(x, services);
            if (p)
              {
                UMAlert(@"Cannot save /etc/services", p);
                return NO;
              }
          }
    }
  if (current->kind == UMKindShells)
    {
      /* refuse to drop the shell of an existing user silently */
      NSArray *now = [self listedNames];
      NSEnumerator *u = [db->users objectEnumerator];
      UMUser *x;
      while ((x = [u nextObject]) != nil)
        if ([UMListEntries(original) containsObject: x->shell] && ![now containsObject: x->shell]
            && !UMConfirm(@"Remove a shell in use?",
                          [NSString stringWithFormat: @"%@ is the login shell of %@. "
                                    @"chsh and FTP will refuse that user. Remove it anyway?",
                                    x->shell, x->name], @"Remove"))
          return NO;
    }
  if (!sameString(t, original))
    [ops addObject: t ? [UMOp write: current->path text: t mode: current->mode]
                      : [UMOp remove: current->path]];
  e = [[motdChanges allKeys] objectEnumerator];
  while ((k = [e nextObject]) != nil)
    [ops addObject: [UMOp chmod: [@"/etc/update-motd.d" stringByAppendingPathComponent: k]
                           mode: [[motdChanges objectForKey: k] boolValue] ? @"755" : @"644"]];
  if ([ops count] == 0)
    return YES;
  if (!UMExecute(ops, [NSString stringWithFormat: @"Save %@", current->path]))
    return NO;
  [motdChanges removeAllObjects];
  [self readOriginal];
  [self buildEditor];
  return YES;
}

- (void) save: (id)sender
{
  [self save];
}

- (BOOL) confirmLeave
{
  int r;
  if (![self isDirty])
    return YES;
  if (UMNoDialogs)
    {
      [motdChanges removeAllObjects];
      return YES;
    }
  r = NSRunAlertPanel(@"Unsaved changes",
                      @"%@ has been edited. Save the changes?", @"Save", @"Cancel",
                      @"Discard", current->path);
  if (r == NSAlertDefaultReturn)
    return [self save];
  if (r == NSAlertOtherReturn)
    {
      [motdChanges removeAllObjects];
      return YES;
    }
  return NO;
}

/* self-test hooks */
- (void) setListed: (BOOL)flag name: (NSString *)n
{
  NSEnumerator *e = [listRows objectEnumerator];
  NSMutableDictionary *r;
  while ((r = [e nextObject]) != nil)
    if ([[r objectForKey: @"name"] isEqualToString: n])
      {
        [r setObject: [NSNumber numberWithBool: flag] forKey: @"listed"];
        if (flag && existsSwitch && current->kind == UMKindUserList)
          [existsSwitch setState: NSOnState];
        [listTable reloadData];
        [self updateStatus];
        return;
      }
  if (flag)
    {
      [addField setStringValue: n];
      [self addName: nil];
    }
}

- (void) setExists: (BOOL)flag
{
  [existsSwitch setState: flag];
  [self updateStatus];
}

- (void) setMotdScript: (NSString *)name enabled: (BOOL)flag
{
  [motdChanges setObject: [NSNumber numberWithBool: flag] forKey: name];
  [listTable reloadData];
}

/* ------------------------------------------------------------ tables */

- (NSInteger) numberOfRowsInTableView: (NSTableView *)t
{
  if (t == fileTable)
    return [UMSpecialFiles() count];
  if (current == nil)
    return 0;
  if (current->kind == UMKindMotd)
    return [motdScripts count];
  if (current->kind == UMKindLoginDefs)
    return [defsRows count];
  if (current->kind == UMKindServices)
    return [serviceRows count];
  return [listRows count];
}

- (id) tableView: (NSTableView *)t objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  NSString *i = [c identifier];
  if (t != fileTable && current == nil)
    return nil;
  if (t == fileTable)
    {
      UMSpecialFile *f = [UMSpecialFiles() objectAtIndex: row];
      if ([i isEqualToString: @"title"])
        return f->title;
      if (f == current && [self isDirty])
        return @"edited";
      return UMFileExists(f->path) ? @"" : @"absent";
    }
  if (current->kind == UMKindMotd)
    {
      NSArray *s = [motdScripts objectAtIndex: row];
      if ([i isEqualToString: @"enabled"])
        {
          NSNumber *ch = [motdChanges objectForKey: [s objectAtIndex: 0]];
          return ch ? ch : [s objectAtIndex: 1];
        }
      return [s objectAtIndex: 0];
    }
  if (current->kind == UMKindLoginDefs)
    {
      NSArray *r = [defsRows objectAtIndex: row];
      if ([i isEqualToString: @"key"]) return [r objectAtIndex: 0];
      if ([i isEqualToString: @"value"]) return [r objectAtIndex: 1];
      return UMLoginDefsDescription([r objectAtIndex: 0]);
    }
  if (current->kind == UMKindServices)
    {
      UMService *s = [serviceRows objectAtIndex: row];
      if ([i isEqualToString: @"name"]) return s->name;
      if ([i isEqualToString: @"port"]) return s->port;
      if ([i isEqualToString: @"proto"]) return s->proto;
      if ([i isEqualToString: @"aliases"]) return [s aliasString];
      return s->comment;
    }
  return [[listRows objectAtIndex: row] objectForKey: i];
}

- (void) tableView: (NSTableView *)t setObjectValue: (id)v
    forTableColumn: (NSTableColumn *)c row: (NSInteger)row
{
  NSString *i = [c identifier];
  if (t == fileTable)
    return;
  if (current->kind == UMKindMotd)
    [motdChanges setObject: [NSNumber numberWithBool: [v boolValue]]
                    forKey: [[motdScripts objectAtIndex: row] objectAtIndex: 0]];
  else if (current->kind == UMKindLoginDefs)
    [[defsRows objectAtIndex: row] replaceObjectAtIndex: 1 withObject: [v description]];
  else if (current->kind == UMKindServices)
    {
      UMService *s = [serviceRows objectAtIndex: row];
      NSString *x = [[v description] stringByTrimmingCharactersInSet:
                                       [NSCharacterSet whitespaceCharacterSet]];
      if ([i isEqualToString: @"name"]) ASSIGN(s->name, x);
      else if ([i isEqualToString: @"port"]) ASSIGN(s->port, x);
      else if ([i isEqualToString: @"proto"]) ASSIGN(s->proto, x);
      else if ([i isEqualToString: @"aliases"])
        {
          NSMutableArray *a = [NSMutableArray arrayWithArray: [x componentsSeparatedByString: @" "]];
          [a removeObject: @""];
          [s->aliases setArray: a];
        }
      else ASSIGN(s->comment, x);
      DESTROY(s->raw);
    }
  else if ([i isEqualToString: @"listed"])
    {
      [[listRows objectAtIndex: row] setObject: [NSNumber numberWithBool: [v boolValue]]
                                        forKey: @"listed"];
      if ([v boolValue] && existsSwitch && ![existsSwitch state]
          && current->kind == UMKindUserList)
        [existsSwitch setState: NSOnState];
    }
  [self updateStatus];
}

- (BOOL) tableView: (NSTableView *)t shouldEditTableColumn: (NSTableColumn *)c
               row: (NSInteger)row
{
  return t != fileTable && [c isEditable];
}

- (BOOL) tableView: (NSTableView *)t shouldSelectRow: (NSInteger)row
{
  if (t == fileTable && current && [UMSpecialFiles() objectAtIndex: row] != current)
    return [self confirmLeave];
  return YES;
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
  NSInteger r;
  if ([n object] != fileTable)
    return;
  r = [fileTable selectedRow];
  if (r >= 0 && [UMSpecialFiles() objectAtIndex: r] != current)
    [self selectPath: ((UMSpecialFile *)[UMSpecialFiles() objectAtIndex: r])->path];
}
@end
