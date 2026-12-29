/* W3Controller.m */
#import "W3Controller.h"
#import "W3Document.h"
#include "WebHost.h"

#define DOC  ([W3Document keyDocument])

static NSMenuItem *addItem(NSMenu *m, NSString *title, SEL action, NSString *key)
{
  return [m addItemWithTitle: title action: action keyEquivalent: key ? key : @""];
}

static NSMenu *addSubmenu(NSMenu *parent, NSString *title)
{
  NSMenu *sub = AUTORELEASE([[NSMenu alloc] initWithTitle: title]);
  NSMenuItem *it = [parent addItemWithTitle: title action: NULL keyEquivalent: @""];
  [parent setSubmenu: sub forItem: it];
  return sub;
}

static NSButton *makeButton(NSView *v, NSRect r, NSString *title, id target, SEL action)
{
  NSButton *b = AUTORELEASE([[NSButton alloc] initWithFrame: r]);
  [b setTitle: title];
  [b setTarget: target];
  [b setAction: action];
  [b setBezelStyle: NSRoundedBezelStyle];
  [v addSubview: b];
  return b;
}

static NSTextField *makeLabel(NSView *v, NSRect r, NSString *text, NSFont *f)
{
  NSTextField *t = AUTORELEASE([[NSTextField alloc] initWithFrame: r]);
  [t setStringValue: text];
  [t setEditable: NO];
  [t setSelectable: NO];
  [t setBezeled: NO];
  [t setDrawsBackground: NO];
  if (f) [t setFont: f];
  [v addSubview: t];
  return t;
}

@implementation W3Controller

/* ---------------- GLib main loop integration ---------------- */

- (void) pump: (NSTimer *)t { wh_pump(); }

- (void) startPump
{
  NSRunLoop *rl = [NSRunLoop currentRunLoop];
  pumpTimer = [NSTimer timerWithTimeInterval: 0.008 target: self
                                    selector: @selector(pump:)
                                    userInfo: nil repeats: YES];
  [rl addTimer: pumpTimer forMode: NSDefaultRunLoopMode];
  [rl addTimer: pumpTimer forMode: NSModalPanelRunLoopMode];
  [rl addTimer: pumpTimer forMode: NSEventTrackingRunLoopMode];
}

/* ---------------- menus ---------------- */

- (void) buildMenus
{
  NSMenu *main = AUTORELEASE([[NSMenu alloc] initWithTitle: @"Tentacle"]);
  NSMenu *m, *s;

  m = addSubmenu(main, @"Info");
  addItem(m, @"Info Panel...", @selector(showInfo:), nil);
  addItem(m, @"Help", @selector(showHelp:), @"?");
  addItem(m, @"Preferences...", @selector(showPrefs:), nil);

  m = addSubmenu(main, @"Navigate");
  addItem(m, @"Back", @selector(goBack:), @"^");
  addItem(m, @"Next", @selector(goForward:), @">");
  addItem(m, @"Previous", @selector(goBack:), @"<");
  addItem(m, @"Home", @selector(goHome:), @"H");
  addItem(m, @"Reload", @selector(reload:), @"r");
  addItem(m, @"Stop", @selector(stop:), @".");
  addItem(m, @"Panel...", @selector(showNavPanel:), nil);

  m = addSubmenu(main, @"Document");
  addItem(m, @"Open file...", @selector(openFile:), @"o");
  addItem(m, @"Open given document address...", @selector(showOpenPanel:), @"O");
  addItem(m, @"New file", @selector(newDocument:), @"n");
  addItem(m, @"Save", @selector(saveDocument:), @"s");
  addItem(m, @"Save as...", @selector(saveDocumentAs:), @"S");
  addItem(m, @"Save a copy in...", @selector(saveCopy:), nil);
  addItem(m, @"Save all edited windows", @selector(saveAll:), nil);
  addItem(m, @"Inspect source", @selector(viewSource:), @"3");
  addItem(m, @"New window", @selector(newWindow:), nil);
  addItem(m, @"Miniaturize", @selector(miniaturize:), @"m");
  addItem(m, @"Close all other windows", @selector(closeOthers:), @"W");
  addItem(m, @"Close window", @selector(closeWindow:), nil);

  m = addSubmenu(main, @"Tabs");
  addItem(m, @"New tab", @selector(newTab:), @"t");
  addItem(m, @"Close tab", @selector(closeDocument:), @"w");
  addItem(m, @"Next tab", @selector(nextTab:), @"]");
  addItem(m, @"Previous tab", @selector(previousTab:), @"[");
  addItem(m, @"Close other tabs", @selector(closeOtherTabs:), nil);

  m = addSubmenu(main, @"Find");
  addItem(m, @"Find Panel...", @selector(showFindPanel:), @"f");
  addItem(m, @"Find Next", @selector(findNext:), @"g");
  addItem(m, @"Find Previous", @selector(findPrevious:), @"d");
  addItem(m, @"Enter Selection", @selector(enterSelection:), @"e");

  m = addSubmenu(main, @"Edit");
  addItem(m, @"Cut", @selector(webCut:), @"x");
  addItem(m, @"Copy", @selector(webCopy:), @"c");
  addItem(m, @"Paste", @selector(webPaste:), @"v");
  addItem(m, @"Select All", @selector(webSelectAll:), @"a");
  addItem(m, @"Undo", @selector(webUndo:), @"z");
  addItem(m, @"Redo", @selector(webRedo:), @"Z");
  addItem(m, @"Editable", @selector(toggleEditable:), @"E");

  m = addSubmenu(main, @"Links");
  addItem(m, @"Mark all", @selector(markAll:), @"A");
  addItem(m, @"Mark selection", @selector(markSelection:), @"M");
  addItem(m, @"Link to marked", @selector(linkToMarked:), @"L");
  addItem(m, @"Link to new", @selector(linkToNew:), @"N");
  addItem(m, @"Link to file...", @selector(linkToFile:), nil);
  addItem(m, @"Unlink", @selector(unlink:), @"U");

  m = addSubmenu(main, @"Style");
  addItem(m, @"Normal", @selector(styleNormal:), @"0");
  addItem(m, @"Heading 1", @selector(styleH1:), @"!");
  addItem(m, @"Heading 2", @selector(styleH2:), @"@");
  addItem(m, @"Heading 3", @selector(styleH3:), @"#");
  addItem(m, @"Heading 4", @selector(styleH4:), @"$");
  addItem(m, @"Address", @selector(styleAddress:), @"6");
  addItem(m, @"Example", @selector(styleExample:), @"9");
  s = addSubmenu(m, @"Lists");
  addItem(s, @"Bulleted list", @selector(styleBullets:), @"7");
  addItem(s, @"Numbered list", @selector(styleNumbers:), nil);
  s = addSubmenu(m, @"Format");
  addItem(s, @"Bold", @selector(styleBold:), @"b");
  addItem(s, @"Italic", @selector(styleItalic:), @"i");
  addItem(s, @"Underline", @selector(styleUnderline:), @"u");
  addItem(s, @"Remove formatting", @selector(styleRemove:), nil);
  s = addSubmenu(m, @"Text size");
  addItem(s, @"Bigger", @selector(zoomIn:), @"+");
  addItem(s, @"Smaller", @selector(zoomOut:), @"-");
  addItem(s, @"Actual size", @selector(zoomReset:), @"=");

  addItem(main, @"Print...", @selector(printDocument:), @"p");

  m = addSubmenu(main, @"Windows");
  addItem(m, @"Arrange in Front", @selector(arrangeInFront:), nil);
  addItem(m, @"Miniaturize Window", @selector(performMiniaturize:), nil);
  addItem(m, @"Close Window", @selector(performClose:), nil);
  [NSApp setWindowsMenu: m];

  m = addSubmenu(main, @"Services");
  [NSApp setServicesMenu: m];

  addItem(main, @"Hide", @selector(hide:), @"h");
  addItem(main, @"Quit", @selector(terminate:), @"q");

  [NSApp setMainMenu: main];
}

/* ---------------- app delegate ---------------- */

- (NSString *) homePage
{
  NSString *h = [[NSUserDefaults standardUserDefaults] stringForKey: @"W3HomePage"];
  if ([h length] == 0)
    {
      NSString *p = [[NSBundle mainBundle] pathForResource: @"Welcome" ofType: @"html"];
      h = p ? [[NSURL fileURLWithPath: p] absoluteString] : @"about:blank";
    }
  return h;
}

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  [self buildMenus];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  NSArray *args = [[NSProcessInfo processInfo] arguments];
  NSEnumerator *e = [args objectEnumerator];
  NSString *a;
  BOOL opened = NO;

  [self startPump];
  [e nextObject];   /* program name */
  while ((a = [e nextObject]) != nil)
    {
      if ([a hasPrefix: @"-"]) { [e nextObject]; continue; }  /* -GSFoo value */
      AUTORELEASE([[W3Document alloc] initWithAddress: a]);
      opened = YES;
    }
  if (!opened)
    AUTORELEASE([[W3Document alloc] initWithAddress: [self homePage]]);
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)file
{
  AUTORELEASE([[W3Document alloc] initWithAddress: file]);
  return YES;
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)sender { return NO; }

- (void) applicationWillTerminate: (NSNotification *)n
{
  NSArray *wins = [NSArray arrayWithArray: [W3Window browserWindows]];
  NSEnumerator *e = [wins objectEnumerator];
  W3Window *w;
  while ((w = [e nextObject]) != nil)
    [w close];
  [pumpTimer invalidate];
}

/* ---------------- Info ---------------- */

- (void) showInfo: (id)sender
{
  if (infoPanel == nil)
    {
      NSView *v;
      NSTextView *tv;
      NSScrollView *sv;
      infoPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(200, 300, 460, 320)
                                             styleMask: NSTitledWindowMask | NSClosableWindowMask
                                               backing: NSBackingStoreBuffered defer: NO];
      [infoPanel setTitle: @"Info"];
      [infoPanel setReleasedWhenClosed: NO];
      v = [infoPanel contentView];
      makeLabel(v, NSMakeRect(16, 272, 430, 34), @"Tentacle",
                [NSFont boldSystemFontOfSize: 24]);
      makeLabel(v, NSMakeRect(16, 248, 430, 20), @"A hypertext browser/editor for GNUstep",
                [NSFont systemFontOfSize: 14]);
      makeLabel(v, NSMakeRect(16, 228, 430, 18),
                @"Version 0.1 - rendering by WebKitGTK", [NSFont systemFontOfSize: 11]);
      makeLabel(v, NSMakeRect(16, 210, 430, 18),
                @"Author: Alex Myczko <tar@debian.org>", [NSFont systemFontOfSize: 11]);
      sv = AUTORELEASE([[NSScrollView alloc] initWithFrame: NSMakeRect(16, 16, 428, 186)]);
      [sv setHasVerticalScroller: YES];
      [sv setBorderType: NSBezelBorder];
      tv = AUTORELEASE([[NSTextView alloc] initWithFrame: NSMakeRect(0, 0, 410, 186)]);
      [tv setEditable: NO];
      [tv setString:
        @"Tentacle is a small homage to the first web browsers of the NeXT era, "
        @"when browsing and editing hypertext were one and the same activity.\n\n"
        @"Any page can be made editable (Edit > Editable). Use the Style menu to "
        @"turn paragraphs into headings, addresses or examples, the Links menu "
        @"to mark a document and link selected text to it, and Document > Save "
        @"to write the result back as HTML.\n\n"
        @"Each window can hold several documents as tabs (Tabs menu). "
        @"The user interface is GNUstep AppKit; each tab hosts an embedded "
        @"WebKitGTK view."];
      [sv setDocumentView: tv];
      [v addSubview: sv];
    }
  [infoPanel makeKeyAndOrderFront: nil];
}

- (void) showHelp: (id)sender
{
  NSString *p = [[NSBundle mainBundle] pathForResource: @"Help" ofType: @"html"];
  AUTORELEASE([[W3Document alloc] initWithAddress: p ? p : @"about:blank"]);
}

- (void) showPrefs: (id)sender
{
  NSString *cur = [[NSUserDefaults standardUserDefaults] stringForKey: @"W3HomePage"];
  NSString *addr = [DOC currentURI];
  int r = NSRunAlertPanel(@"Preferences",
                          @"Home page is currently:\n%@\n\nUse the current document as home page?",
                          @"Use current", @"Cancel", @"Reset to default",
                          cur ? cur : @"(built-in welcome page)");
  if (r == NSAlertDefaultReturn && addr)
    [[NSUserDefaults standardUserDefaults] setObject: addr forKey: @"W3HomePage"];
  else if (r == NSAlertOtherReturn)
    [[NSUserDefaults standardUserDefaults] removeObjectForKey: @"W3HomePage"];
}

/* ---------------- Navigate ---------------- */

- (void) goBack: (id)sender    { [DOC goBack]; }
- (void) goForward: (id)sender { [DOC goForward]; }
- (void) reload: (id)sender    { [DOC reload]; }
- (void) stop: (id)sender      { [DOC stop]; }
- (void) goHome: (id)sender
{
  W3Document *d = DOC;
  if (d) [d loadAddress: [self homePage]];
  else AUTORELEASE([[W3Document alloc] initWithAddress: [self homePage]]);
}

- (void) showNavPanel: (id)sender
{
  if (navPanel == nil)
    {
      NSView *v;
      navPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(760, 500, 196, 112)
                                            styleMask: NSTitledWindowMask | NSClosableWindowMask
                                              backing: NSBackingStoreBuffered defer: NO];
      [navPanel setTitle: @"Navigate"];
      [navPanel setReleasedWhenClosed: NO];
      [navPanel setFloatingPanel: YES];
      [navPanel setBecomesKeyOnlyIfNeeded: YES];
      v = [navPanel contentView];
      makeButton(v, NSMakeRect(8, 76, 88, 26), @"Back", self, @selector(goBack:));
      makeButton(v, NSMakeRect(100, 76, 88, 26), @"Next", self, @selector(goForward:));
      makeButton(v, NSMakeRect(8, 44, 88, 26), @"Home", self, @selector(goHome:));
      makeButton(v, NSMakeRect(100, 44, 88, 26), @"Reload", self, @selector(reload:));
      makeButton(v, NSMakeRect(8, 12, 180, 26), @"Open address...", self,
                 @selector(showOpenPanel:));
    }
  [navPanel orderFront: nil];
}

/* ---------------- Document ---------------- */

- (void) openFile: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  NSEnumerator *e;
  NSString *f;
  [op setAllowsMultipleSelection: YES];
  if ([op runModalForTypes: nil] != NSOKButton)
    return;
  e = [[op filenames] objectEnumerator];
  while ((f = [e nextObject]) != nil)
    AUTORELEASE([[W3Document alloc] initWithAddress: f]);
}

- (void) showOpenPanel: (id)sender
{
  if (openPanel == nil)
    {
      NSView *v;
      openPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(240, 360, 480, 104)
                                             styleMask: NSTitledWindowMask | NSClosableWindowMask
                                               backing: NSBackingStoreBuffered defer: NO];
      [openPanel setTitle: @"Open Given Document Address"];
      [openPanel setReleasedWhenClosed: NO];
      v = [openPanel contentView];
      makeLabel(v, NSMakeRect(12, 70, 80, 20), @"Address:", nil);
      openField = [[NSTextField alloc] initWithFrame: NSMakeRect(84, 68, 384, 24)];
      [openField setTarget: self];
      [openField setAction: @selector(openAddress:)];
      [v addSubview: openField];
      openNewWindow = RETAIN(makeButton(v, NSMakeRect(84, 38, 200, 22),
                                        @"Open in new tab", nil, NULL));
      [openNewWindow setButtonType: NSSwitchButton];
      [openNewWindow setState: NSOnState];
      [makeButton(v, NSMakeRect(368, 8, 100, 26), @"Open", self, @selector(openAddress:))
        setKeyEquivalent: @"\r"];
    }
  if ([[openField stringValue] length] == 0 && [DOC currentURI])
    [openField setStringValue: [DOC currentURI]];
  [openPanel makeKeyAndOrderFront: nil];
  [openPanel makeFirstResponder: openField];
}

- (void) openAddress: (id)sender
{
  NSString *a = [openField stringValue];
  W3Document *d = DOC;
  if ([a length] == 0) return;
  if (d == nil || [openNewWindow state] == NSOnState)
    AUTORELEASE([[W3Document alloc] initWithAddress: a]);
  else
    {
      [d loadAddress: a];
      [[d window] makeKeyAndOrderFront: nil];
    }
  [openPanel orderOut: nil];
}

- (void) newDocument: (id)sender  { AUTORELEASE([[W3Document alloc] initBlank]); }
- (void) newTab: (id)sender
{ AUTORELEASE([[W3Document alloc] initWithAddress: [self homePage]]); }
- (void) newWindow: (id)sender
{ AUTORELEASE([[W3Document alloc] initInNewWindowWithAddress: [self homePage]]); }
- (void) nextTab: (id)sender     { [(W3Window *)[DOC window] selectNextTab]; }
- (void) previousTab: (id)sender { [(W3Window *)[DOC window] selectPreviousTab]; }
- (void) closeOtherTabs: (id)sender { [(W3Window *)[DOC window] closeOtherTabs]; }
- (void) closeWindow: (id)sender { [[DOC window] performClose: nil]; }
- (void) saveDocument: (id)sender { [DOC saveDocument]; }
- (void) saveDocumentAs: (id)sender { [DOC saveDocumentAs]; }
- (void) saveCopy: (id)sender     { [DOC saveCopy]; }

- (void) saveAll: (id)sender
{
  NSEnumerator *e = [[W3Document documents] objectEnumerator];
  W3Document *d;
  while ((d = [e nextObject]) != nil)
    if ([d isEditable])
      [d saveDocument];
}

- (void) viewSource: (id)sender
{
  W3Document *d = DOC;
  if ([d currentURI] && ![[d currentURI] hasPrefix: @"view-source:"])
    AUTORELEASE([[W3Document alloc] initWithAddress:
      [@"view-source:" stringByAppendingString: [d currentURI]]]);
}

- (void) miniaturize: (id)sender { [[DOC window] miniaturize: nil]; }
- (void) closeDocument: (id)sender { [DOC close]; }

- (void) closeOthers: (id)sender
{
  NSWindow *keep = [DOC window];
  NSArray *wins = [NSArray arrayWithArray: [W3Window browserWindows]];
  NSEnumerator *e = [wins objectEnumerator];
  W3Window *w;
  while ((w = [e nextObject]) != nil)
    if (w != keep)
      [w performClose: nil];
}

- (void) printDocument: (id)sender { [DOC print]; }

/* ---------------- Find ---------------- */

- (void) showFindPanel: (id)sender
{
  if (findPanel == nil)
    {
      NSView *v;
      findPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(300, 420, 400, 100)
                                             styleMask: NSTitledWindowMask | NSClosableWindowMask
                                               backing: NSBackingStoreBuffered defer: NO];
      [findPanel setTitle: @"Find"];
      [findPanel setReleasedWhenClosed: NO];
      v = [findPanel contentView];
      makeLabel(v, NSMakeRect(12, 66, 60, 20), @"Find:", nil);
      findField = [[NSTextField alloc] initWithFrame: NSMakeRect(60, 64, 328, 24)];
      [findField setTarget: self];
      [findField setAction: @selector(findNext:)];
      [v addSubview: findField];
      findIgnoreCase = RETAIN(makeButton(v, NSMakeRect(60, 38, 160, 20),
                                         @"Ignore case", nil, NULL));
      [findIgnoreCase setButtonType: NSSwitchButton];
      [findIgnoreCase setState: NSOnState];
      makeButton(v, NSMakeRect(178, 8, 100, 26), @"Previous", self, @selector(findPrevious:));
      [makeButton(v, NSMakeRect(288, 8, 100, 26), @"Next", self, @selector(findNext:))
        setKeyEquivalent: @"\r"];
    }
  [findPanel makeKeyAndOrderFront: nil];
  [findPanel makeFirstResponder: findField];
}

- (void) _find: (BOOL)backwards
{
  W3Document *d = DOC;
  NSString *t = [findField stringValue];
  if (d == nil) return;
  if ([t length] == 0) { [self showFindPanel: nil]; return; }
  wh_view_find([d webView], [t UTF8String], backwards,
               [findIgnoreCase state] == NSOnState);
}

- (void) findNext: (id)sender     { [self _find: NO]; }
- (void) findPrevious: (id)sender { [self _find: YES]; }

static void selection_done(void *ctx, const char *s)
{
  W3Controller *c = ctx;
  if (s && *s)
    {
      [c showFindPanel: nil];
      [c->findField setStringValue: [NSString stringWithUTF8String: s]];
    }
}

- (void) enterSelection: (id)sender
{
  W3Document *d = DOC;
  if (d)
    wh_view_run_js([d webView], "window.getSelection().toString()", selection_done, self);
}

/* ---------------- Edit (operates on the page) ---------------- */

- (void) _edit: (NSString *)cmd { [DOC editingCommand: cmd]; }
- (void) webCut: (id)s       { [self _edit: @"Cut"]; }
- (void) webCopy: (id)s      { [self _edit: @"Copy"]; }
- (void) webPaste: (id)s     { [self _edit: @"Paste"]; }
- (void) webSelectAll: (id)s { [self _edit: @"SelectAll"]; }
- (void) webUndo: (id)s      { [self _edit: @"Undo"]; }
- (void) webRedo: (id)s      { [self _edit: @"Redo"]; }

- (void) toggleEditable: (id)sender
{
  W3Document *d = DOC;
  [d setEditable: ![d isEditable]];
}

/* Edit menu items should target the GNUstep text field when it is active. */
- (BOOL) validateMenuItem: (id <NSMenuItem>)item
{
  SEL a = [item action];
  W3Document *d = DOC;
  if (a == @selector(toggleEditable:))
    [item setState: [d isEditable] ? NSOnState : NSOffState];
  if (a == @selector(goBack:))
    return d && wh_view_can_go_back([d webView]);
  if (a == @selector(goForward:))
    return d && wh_view_can_go_forward([d webView]);
  if (a == @selector(nextTab:) || a == @selector(previousTab:)
      || a == @selector(closeOtherTabs:))
    return d && [(W3Window *)[d window] numberOfTabs] > 1;
  if (a == @selector(closeDocument:) || a == @selector(closeWindow:))
    return d != nil;
  if (a == @selector(linkToMarked:))
    return markedAddress != nil;
  return YES;
}

/* ---------------- Links ---------------- */

- (void) _execCommand: (NSString *)cmd value: (NSString *)val
{
  W3Document *d = DOC;
  NSString *js;
  if (d == nil) return;
  if (![d isEditable])
    {
      NSRunAlertPanel(@"Read-only document",
                      @"Turn on Edit > Editable to change this document.",
                      @"OK", nil, nil);
      return;
    }
  if (val)
    {
      /* JSON-ish quoting good enough for URLs and tag names. */
      NSMutableString *q = [NSMutableString stringWithString: val];
      [q replaceOccurrencesOfString: @"\\" withString: @"\\\\" options: 0
                              range: NSMakeRange(0, [q length])];
      [q replaceOccurrencesOfString: @"'" withString: @"\\'" options: 0
                              range: NSMakeRange(0, [q length])];
      js = [NSString stringWithFormat: @"document.execCommand('%@', false, '%@')", cmd, q];
    }
  else
    js = [NSString stringWithFormat: @"document.execCommand('%@', false, null)", cmd];
  [d runJavaScript: js];
}

- (void) markAll: (id)sender
{
  NSString *u = [DOC currentURI];
  if (u)
    {
      ASSIGN(markedAddress, u);
      NSRunAlertPanel(@"Marked", @"Marked document:\n%@", @"OK", nil, nil, u);
    }
}

static void mark_sel_done(void *ctx, const char *s)
{
  W3Controller *c = ctx;
  if (s && *s)
    ASSIGN(c->markedAddress, [NSString stringWithUTF8String: s]);
}

- (void) markSelection: (id)sender
{
  /* Marks the document, plus the id of the element holding the selection
   * (if it has one) as a fragment. */
  W3Document *d = DOC;
  if (d == nil) return;
  wh_view_run_js([d webView],
    "(function(){var s=window.getSelection();var n=s.anchorNode;"
    "while(n&&!(n.id)){n=n.parentNode;}"
    "var u=location.href.split('#')[0];return n&&n.id?u+'#'+n.id:u;})()",
    mark_sel_done, self);
}

- (void) linkToMarked: (id)sender
{
  if (markedAddress) [self _execCommand: @"createLink" value: markedAddress];
}

- (void) linkToNew: (id)sender
{
  /* Create a fresh editable document and link the selection to where it
   * will be saved. */
  NSSavePanel *sp = [NSSavePanel savePanel];
  NSString *path;
  [sp setTitle: @"Link to New Document"];
  [sp setRequiredFileType: @"html"];
  if ([sp runModalForDirectory: nil file: @"new.html"] != NSOKButton)
    return;
  path = [sp filename];
  [@"<!DOCTYPE html>\n<html><head><title>New document</title></head>\n"
   @"<body><h1>New document</h1>\n<p></p>\n</body></html>\n"
    writeToFile: path atomically: YES encoding: NSUTF8StringEncoding error: NULL];
  [self _execCommand: @"createLink"
               value: [[NSURL fileURLWithPath: path] absoluteString]];
  {
    W3Document *nd = AUTORELEASE([[W3Document alloc] initWithAddress: path]);
    [nd setEditable: YES];
  }
}

- (void) linkToFile: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  if ([op runModalForTypes: nil] == NSOKButton)
    [self _execCommand: @"createLink"
                 value: [[NSURL fileURLWithPath: [op filename]] absoluteString]];
}

- (void) unlink: (id)sender { [self _execCommand: @"unlink" value: nil]; }

/* ---------------- Style ---------------- */

- (void) _block: (NSString *)tag { [self _execCommand: @"formatBlock" value: tag]; }
- (void) styleNormal: (id)s  { [self _block: @"p"]; }
- (void) styleH1: (id)s      { [self _block: @"h1"]; }
- (void) styleH2: (id)s      { [self _block: @"h2"]; }
- (void) styleH3: (id)s      { [self _block: @"h3"]; }
- (void) styleH4: (id)s      { [self _block: @"h4"]; }
- (void) styleAddress: (id)s { [self _block: @"address"]; }
- (void) styleExample: (id)s { [self _block: @"pre"]; }
- (void) styleBullets: (id)s { [self _execCommand: @"insertUnorderedList" value: nil]; }
- (void) styleNumbers: (id)s { [self _execCommand: @"insertOrderedList" value: nil]; }
- (void) styleBold: (id)s    { [self _execCommand: @"bold" value: nil]; }
- (void) styleItalic: (id)s  { [self _execCommand: @"italic" value: nil]; }
- (void) styleUnderline: (id)s { [self _execCommand: @"underline" value: nil]; }
- (void) styleRemove: (id)s  { [self _execCommand: @"removeFormat" value: nil]; }

- (void) zoomIn: (id)s    { [DOC zoomBy: 1.1]; }
- (void) zoomOut: (id)s   { [DOC zoomBy: 1.0 / 1.1]; }
- (void) zoomReset: (id)s { [DOC resetZoom]; }

@end
