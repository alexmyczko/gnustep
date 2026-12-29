/* W3Document.m - tabs (W3Document) and browser windows (W3Window) */
#import "W3Document.h"

static NSMutableArray *allDocuments = nil;
static NSMutableArray *allWindows = nil;    /* most recently keyed last */

NSString *W3NormalizeAddress(NSString *s)
{
  s = [s stringByTrimmingCharactersInSet:
           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if ([s length] == 0)
    return @"about:blank";
  if ([s rangeOfString: @"://"].location != NSNotFound
      || [s hasPrefix: @"about:"] || [s hasPrefix: @"data:"]
      || [s hasPrefix: @"mailto:"] || [s hasPrefix: @"view-source:"])
    return s;
  if ([s hasPrefix: @"/"] || [s hasPrefix: @"~"])
    {
      NSString *p = [s stringByExpandingTildeInPath];
      return [[NSURL fileURLWithPath: p] absoluteString];
    }
  if ([s rangeOfString: @" "].location == NSNotFound
      && [s rangeOfString: @"."].location != NSNotFound)
    return [@"https://" stringByAppendingString: s];
  /* Looks like words: search for them. */
  return [NSString stringWithFormat: @"https://duckduckgo.com/html/?q=%@",
     [s stringByAddingPercentEscapesUsingEncoding: NSUTF8StringEncoding]];
}

static unsigned long xidForWindow(NSWindow *w)
{
  void *ref = [w windowRef];
  unsigned long v = (unsigned long)ref;
  /* Some back-ends return a pointer to the XID rather than the XID. */
  if (v > 0xFFFFFFFFUL)
    v = *(unsigned long *)ref;
  return v;
}

static NSString *str(const char *s)
{
  return s ? [NSString stringWithUTF8String: s] : nil;
}

/* ------------------------------------------------------------------ */
/* NSView that owns the embedded WebKit X child window.  It is the view */
/* of a tab item, so it is only in a window while its tab is selected;  */
/* the X child is mapped exactly then.                                  */

@interface W3HostView : NSView
{
  WHView *wh;
}
- (void) setWebView: (WHView *)v;
- (WHView *) webView;
- (void) updateGeometry;
- (void) updateVisibility;
@end

@implementation W3HostView
- (void) setWebView: (WHView *)v { wh = v; [self updateVisibility]; }
- (WHView *) webView { return wh; }
- (BOOL) isFlipped { return YES; }

- (void) updateGeometry
{
  NSWindow *w = [self window];
  NSView *cv;
  NSRect r;
  if (wh == NULL || w == nil) return;
  /* The X window GNUstep hands out is the content area (the WM draws the
   * decorations), so position relative to the content view, top-left origin. */
  cv = [w contentView];
  r = [self convertRect: [self bounds] toView: cv];
  if (![cv isFlipped])
    r.origin.y = NSHeight([cv bounds]) - NSMaxY(r);
  wh_view_set_geometry(wh, (int)NSMinX(r), (int)NSMinY(r),
                       (int)NSWidth(r), (int)NSHeight(r));
}

- (void) updateVisibility
{
  if (wh == NULL) return;
  if ([self window] != nil && [self superview] != nil)
    {
      [self updateGeometry];
      wh_view_set_visible(wh, 1);
    }
  else
    wh_view_set_visible(wh, 0);
}

- (void) setFrame: (NSRect)r       { [super setFrame: r]; [self updateGeometry]; }
- (void) setFrameSize: (NSSize)s   { [super setFrameSize: s]; [self updateGeometry]; }
- (void) setFrameOrigin: (NSPoint)p{ [super setFrameOrigin: p]; [self updateGeometry]; }
- (void) viewDidMoveToWindow       { [self updateVisibility]; }
- (void) viewWillMoveToWindow: (NSWindow *)w
{
  if (w == nil && wh) wh_view_set_visible(wh, 0);
}

- (void) drawRect: (NSRect)r
{
  /* Normally hidden by the X child window; visible only while it starts up. */
  [[NSColor whiteColor] set];
  NSRectFill(r);
}
@end

/* ------------------------------------------------------------------ */
/* C callbacks from WebHost                                            */

static void cb_title(void *ctx, const char *t);
static void cb_uri(void *ctx, const char *u);
static void cb_hover(void *ctx, const char *u);
static void cb_progress(void *ctx, double f, int loading);
static void cb_clicked(void *ctx);
static int  cb_key(void *ctx, unsigned int uc, int shift);
static WHView *cb_create(void *ctx, WHView *related);
static void cb_close(void *ctx);

static WHCallbacks callbacks = {
  cb_title, cb_uri, cb_hover, cb_progress, cb_clicked, cb_key, cb_create, cb_close
};

/* ------------------------------------------------------------------ */

@interface W3Window (Private)
- (void) _addDocument: (W3Document *)d;
- (void) _closeDocument: (W3Document *)d;
- (void) _refresh: (W3Document *)d address: (BOOL)flag;
- (NSRect) _tabContentRect;
@end

@interface W3Document (Private)
- (id) _initInWindow: (W3Window *)w related: (WHView *)related;
- (W3HostView *) _host;
- (NSTabViewItem *) _tabItem;
- (void) _setTabItem: (NSTabViewItem *)item;
- (NSString *) _status;
- (void) _setStatus: (NSString *)s;
- (void) _teardown;
- (void) _writeHTML: (NSString *)html toPath: (NSString *)path;
@end

@implementation W3Document

+ (void) initialize
{
  if (allDocuments == nil)
    allDocuments = [NSMutableArray new];
}

+ (NSArray *) documents { return allDocuments; }

+ (W3Document *) documentForWindow: (NSWindow *)w
{
  if ([w isKindOfClass: [W3Window class]])
    return [(W3Window *)w selectedDocument];
  return nil;
}

+ (W3Document *) keyDocument
{
  W3Document *d = [self documentForWindow: [NSApp keyWindow]];
  if (d == nil) d = [self documentForWindow: [NSApp mainWindow]];
  if (d == nil) d = [[W3Window keyBrowserWindow] selectedDocument];
  return d;
}

- (id) _initInWindow: (W3Window *)w related: (WHView *)related
{
  if ((self = [super init]) == nil)
    return nil;
  window = w;
  host = [[W3HostView alloc] initWithFrame: [w _tabContentRect]];
  [host setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  ASSIGN(title, @"Untitled");
  [allDocuments addObject: self];
  [w _addDocument: self];         /* creates and selects the tab */
  [host setWebView: wh_view_new(xidForWindow(w), related, &callbacks, self)];
  [w makeKeyAndOrderFront: nil];
  [host updateVisibility];
  return self;
}

static W3Window *targetWindow(void)
{
  W3Window *w = [W3Window keyBrowserWindow];
  if (w == nil)
    w = AUTORELEASE([[W3Window alloc] initBrowserWindow]);   /* kept in allWindows */
  return w;
}

- (id) initWithAddress: (NSString *)address
{
  if ((self = [self _initInWindow: targetWindow() related: NULL]) != nil)
    if (address) [self loadAddress: address];
  return self;
}

- (id) initInNewWindowWithAddress: (NSString *)address
{
  W3Window *w = AUTORELEASE([[W3Window alloc] initBrowserWindow]);
  if ((self = [self _initInWindow: w related: NULL]) != nil)
    if (address) [self loadAddress: address];
  return self;
}

- (id) initRelatedTo: (W3Document *)other
{
  W3Window *w = other ? (W3Window *)[other window] : nil;
  if (w == nil || ![allWindows containsObject: w])
    w = targetWindow();
  return [self _initInWindow: w related: [other webView]];
}

- (id) initBlank
{
  if ((self = [self _initInWindow: targetWindow() related: NULL]) != nil)
    {
      wh_view_load_html([host webView],
        "<!DOCTYPE html>\n<html><head><title>Untitled</title></head>\n"
        "<body><h1>Untitled</h1>\n<p>Type here.</p>\n</body></html>\n", NULL);
      [self setEditable: YES];
      [self _setStatus: @"New document (editable)"];
    }
  return self;
}

- (void) dealloc
{
  RELEASE(host);
  RELEASE(currentURI);
  RELEASE(title);
  RELEASE(status);
  RELEASE(savePath);
  [super dealloc];
}

- (NSWindow *) window   { return window; }
- (WHView *) webView    { return [host webView]; }
- (NSString *) currentURI { return currentURI; }
- (NSString *) title    { return title; }
- (BOOL) webFocused     { return webFocused; }
- (BOOL) isSelected     { return window && [window selectedDocument] == self; }

- (W3HostView *) _host        { return host; }
- (NSTabViewItem *) _tabItem  { return tabItem; }
- (void) _setTabItem: (NSTabViewItem *)item { tabItem = item; }
- (NSString *) _status        { return status; }

/* ---------------- navigation ---------------- */

- (void) loadAddress: (NSString *)address
{
  NSString *uri = W3NormalizeAddress(address);
  if (closing) return;
  ASSIGN(currentURI, uri);
  [window _refresh: self address: YES];
  wh_view_load_uri([host webView], [uri UTF8String]);
}

- (void) goBack    { if (!closing) wh_view_go_back([host webView]); }
- (void) goForward { if (!closing) wh_view_go_forward([host webView]); }
- (void) reload    { if (!closing) wh_view_reload([host webView]); }
- (void) stop      { if (!closing) wh_view_stop([host webView]); }

- (void) setEditable: (BOOL)flag
{
  if (closing) return;
  wh_view_set_editable([host webView], flag);
  [self _setStatus: flag ? @"Editing enabled" : @"Browsing (read-only)"];
}
- (BOOL) isEditable
{ return !closing && [host webView] && wh_view_editable([host webView]) ? YES : NO; }

- (void) zoomBy: (double)factor
{
  if (closing) return;
  wh_view_set_zoom([host webView], wh_view_zoom([host webView]) * factor);
}
- (void) resetZoom { if (!closing) wh_view_set_zoom([host webView], 1.0); }

- (void) runJavaScript: (NSString *)script
{
  if (!closing) wh_view_run_js([host webView], [script UTF8String], NULL, NULL);
}

- (void) editingCommand: (NSString *)cmd
{
  if (!closing) wh_view_editing_command([host webView], [cmd UTF8String]);
}

/* ---------------- saving ---------------- */

typedef struct { W3Document *doc; NSString *path; } SaveReq;

static void save_done(void *ctx, const char *html)
{
  SaveReq *r = ctx;
  if (html)
    [r->doc _writeHTML: [NSString stringWithUTF8String: html] toPath: r->path];
  else
    NSRunAlertPanel(@"Save", @"Could not read the document contents.", @"OK", nil, nil);
  RELEASE(r->path);
  RELEASE(r->doc);
  free(r);
}

- (void) _saveToPath: (NSString *)path
{
  SaveReq *r;
  if (closing) return;
  r = malloc(sizeof *r);
  r->doc = RETAIN(self);
  r->path = RETAIN(path);
  wh_view_run_js([host webView],
    "(document.doctype ? '<!DOCTYPE ' + document.doctype.name + '>\\n' : '')"
    " + document.documentElement.outerHTML + '\\n'", save_done, r);
}

- (void) _writeHTML: (NSString *)html toPath: (NSString *)path
{
  NSError *err = nil;
  if ([html writeToFile: path atomically: YES encoding: NSUTF8StringEncoding error: &err])
    [self _setStatus: [NSString stringWithFormat: @"Saved %@", path]];
  else
    NSRunAlertPanel(@"Save", @"Could not write %@", @"OK", nil, nil, path);
}

- (NSString *) _askSavePath: (NSString *)panelTitle
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  NSString *name = [title stringByAppendingPathExtension: @"html"];
  [sp setTitle: panelTitle];
  [sp setRequiredFileType: @"html"];
  if ([sp runModalForDirectory: nil file: name] == NSOKButton)
    return [sp filename];
  return nil;
}

- (void) saveDocument
{
  NSString *path = savePath;
  if (path == nil && [currentURI hasPrefix: @"file://"])
    path = [[NSURL URLWithString: currentURI] path];
  if (path == nil)
    {
      [self saveDocumentAs];
      return;
    }
  [self _saveToPath: path];
}

- (void) saveDocumentAs
{
  NSString *p = [self _askSavePath: @"Save"];
  if (p)
    {
      ASSIGN(savePath, p);
      [self _saveToPath: p];
    }
}

- (void) saveCopy
{
  NSString *p = [self _askSavePath: @"Save a Copy In"];
  if (p) [self _saveToPath: p];
}

- (void) print { if (!closing) wh_view_print([host webView]); }

- (void) close
{
  if (!closing) [window _closeDocument: self];
}

/* Called by the window when the tab goes away. */
- (void) _teardown
{
  WHView *v = [host webView];
  if (closing) return;
  closing = YES;
  [host setWebView: NULL];
  wh_view_destroy(v);
  window = nil;
  tabItem = nil;
  AUTORELEASE(RETAIN(self));
  [allDocuments removeObject: self];
}

/* ---------------- focus ---------------- */

- (void) focusWeb
{
  if (closing) return;
  if (![self isSelected])
    [window selectDocument: self];
  if (![window isKeyWindow])
    [window makeKeyAndOrderFront: nil];
  [window makeFirstResponder: window];
  wh_view_focus([host webView], 1, 0);
  webFocused = YES;
}

- (void) unfocusWeb
{
  webFocused = NO;
  if (!closing)
    wh_view_focus([host webView], 0, xidForWindow(window));
}

/* ---------------- callbacks ---------------- */

- (void) _titleChanged: (NSString *)t
{
  if ([t length] == 0)
    t = currentURI ? [currentURI lastPathComponent] : @"Untitled";
  ASSIGN(title, t);
  [window _refresh: self address: NO];
}

- (void) _uriChanged: (NSString *)u
{
  ASSIGN(currentURI, u);
  if (![u hasPrefix: @"file://"])
    DESTROY(savePath);
  [window _refresh: self address: (u && ![u hasPrefix: @"about:"])];
}

- (void) _setStatus: (NSString *)s
{
  ASSIGN(status, s ? s : @"");
  [window _refresh: self address: NO];
}

- (void) _hover: (NSString *)u { [self _setStatus: u]; }

- (void) _progress: (double)f loading: (BOOL)l
{
  if (l)
    [self _setStatus: [NSString stringWithFormat: @"Loading... %d%%", (int)(f * 100)]];
  else
    [self _setStatus: @""];
}
@end

/* ------------------------------------------------------------------ */
/* Browser window: back/forward + address bar, tab view, status line   */

@implementation W3Window

+ (void) initialize
{
  if (allWindows == nil)
    allWindows = [NSMutableArray new];
}

+ (NSArray *) browserWindows { return allWindows; }

+ (W3Window *) keyBrowserWindow
{
  NSWindow *k = [NSApp keyWindow];
  if ([k isKindOfClass: [W3Window class]] && [allWindows containsObject: k])
    return (W3Window *)k;
  return [allWindows lastObject];
}

static NSButton *arrowButton(NSView *v, NSRect r, NSString *image, NSString *fallback,
                             NSString *tip, id target, SEL action)
{
  NSButton *b = AUTORELEASE([[NSButton alloc] initWithFrame: r]);
  NSImage *img = [NSImage imageNamed: image];
  [b setButtonType: NSMomentaryPushInButton];
  [b setBezelStyle: NSRegularSquareBezelStyle];
  if (img)
    {
      [b setImage: img];
      [b setImagePosition: NSImageOnly];
    }
  else
    [b setTitle: fallback];
  [b setToolTip: tip];
  [b setTarget: target];
  [b setAction: action];
  [b setAutoresizingMask: NSViewMaxXMargin | NSViewMinYMargin];
  [v addSubview: b];
  return b;
}

- (id) initBrowserWindow
{
  static int cascade = 0;
  float W = 680, H = 740;
  NSRect frame = NSMakeRect(80 + 24 * (cascade % 8), 60 + 24 * (cascade % 8), W, H);
  NSView *content;

  cascade++;
  self = [super initWithContentRect: frame
                          styleMask: NSTitledWindowMask | NSClosableWindowMask
                                    | NSMiniaturizableWindowMask | NSResizableWindowMask
                            backing: NSBackingStoreBuffered
                              defer: NO];
  if (self == nil) return nil;

  [self setReleasedWhenClosed: NO];
  [self setTitle: @"Untitled"];
  [self setMinSize: NSMakeSize(280, 200)];
  content = [self contentView];

  backButton = arrowButton(content, NSMakeRect(4, H - 28, 26, 24),
                           @"common_ArrowLeft", @"<", @"Back",
                           self, @selector(goBackClicked:));
  forwardButton = arrowButton(content, NSMakeRect(32, H - 28, 26, 24),
                              @"common_ArrowRight", @">", @"Forward",
                              self, @selector(goForwardClicked:));
  [backButton setEnabled: NO];
  [forwardButton setEnabled: NO];

  addressField = [[NSTextField alloc] initWithFrame: NSMakeRect(62, H - 27, W - 66, 22)];
  [addressField setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  [addressField setTarget: self];
  [addressField setAction: @selector(addressEntered:)];
  [content addSubview: addressField];

  tabView = [[NSTabView alloc] initWithFrame: NSMakeRect(2, 20, W - 4, H - 52)];
  [tabView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [tabView setTabViewType: NSTopTabsBezelBorder];
  [tabView setAllowsTruncatedLabels: YES];
  [tabView setDelegate: self];
  [content addSubview: tabView];

  statusField = [[NSTextField alloc] initWithFrame: NSMakeRect(4, 2, W - 8, 16)];
  [statusField setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
  [statusField setEditable: NO];
  [statusField setSelectable: NO];
  [statusField setBezeled: NO];
  [statusField setDrawsBackground: NO];
  [statusField setFont: [NSFont systemFontOfSize: 10]];
  [statusField setStringValue: @""];
  [content addSubview: statusField];

  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(_didResize:)
           name: NSWindowDidResizeNotification object: self];

  [allWindows addObject: self];
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  RELEASE(addressField);
  RELEASE(statusField);
  RELEASE(tabView);
  [super dealloc];
}

- (void) selectDocument: (W3Document *)d
{
  if ([d _tabItem]) [tabView selectTabViewItem: [d _tabItem]];
}

- (NSUInteger) numberOfTabs { return [tabView numberOfTabViewItems]; }

- (NSArray *) tabDocuments
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [[tabView tabViewItems] objectEnumerator];
  NSTabViewItem *it;
  while ((it = [e nextObject]) != nil)
    [a addObject: [it identifier]];
  return a;
}

- (W3Document *) selectedDocument
{
  return [[tabView selectedTabViewItem] identifier];
}

- (NSRect) _tabContentRect { return [tabView contentRect]; }

- (void) selectNextTab
{
  NSInteger n = [tabView numberOfTabViewItems];
  NSInteger i = [tabView indexOfTabViewItem: [tabView selectedTabViewItem]];
  if (n > 1) [tabView selectTabViewItemAtIndex: (i + 1) % n];
}

- (void) selectPreviousTab
{
  NSInteger n = [tabView numberOfTabViewItems];
  NSInteger i = [tabView indexOfTabViewItem: [tabView selectedTabViewItem]];
  if (n > 1) [tabView selectTabViewItemAtIndex: (i + n - 1) % n];
}

static NSString *tabLabel(NSString *t)
{
  if ([t length] == 0) t = @"Untitled";
  if ([t length] > 24)
    t = [[t substringToIndex: 22] stringByAppendingString: @"..."];
  return t;
}

- (void) _addDocument: (W3Document *)d
{
  NSTabViewItem *it = AUTORELEASE([[NSTabViewItem alloc] initWithIdentifier: (id)d]);
  [it setLabel: tabLabel([d title])];
  [it setView: [d _host]];
  [d _setTabItem: it];
  [tabView addTabViewItem: it];
  [tabView selectTabViewItem: it];
}

- (void) _closeDocument: (W3Document *)d
{
  NSTabViewItem *it = [d _tabItem];
  if ([tabView numberOfTabViewItems] <= 1)
    {
      [self performClose: nil];
      return;
    }
  if ([tabView selectedTabViewItem] == it)
    {
      NSInteger i = [tabView indexOfTabViewItem: it];
      [tabView selectTabViewItemAtIndex: i > 0 ? i - 1 : 1];
    }
  RETAIN(d);
  [d _teardown];
  [tabView removeTabViewItem: it];
  [tabView setNeedsDisplay: YES];
  RELEASE(d);
}

- (void) closeOtherTabs
{
  W3Document *keep = [self selectedDocument];
  NSEnumerator *e = [[self tabDocuments] objectEnumerator];
  W3Document *d;
  while ((d = [e nextObject]) != nil)
    if (d != keep)
      [self _closeDocument: d];
}

- (void) _updateNavButtons
{
  W3Document *d = [self selectedDocument];
  WHView *v = [d webView];
  [backButton setEnabled: v && wh_view_can_go_back(v)];
  [forwardButton setEnabled: v && wh_view_can_go_forward(v)];
}

- (void) _refresh: (W3Document *)d address: (BOOL)flag
{
  NSTabViewItem *it = [d _tabItem];
  NSString *l = tabLabel([d title]);
  if (it && ![[it label] isEqualToString: l])
    {
      [it setLabel: l];
      [tabView setNeedsDisplay: YES];
    }
  if (d != [self selectedDocument])
    return;
  [self setTitle: [d title] ? [d title] : @"Untitled"];
  [statusField setStringValue: [d _status] ? [d _status] : @""];
  if (flag || [[addressField stringValue] length] == 0)
    [addressField setStringValue: [d currentURI] ? [d currentURI] : @""];
  [self _updateNavButtons];
}

/* ---------------- actions ---------------- */

- (void) goBackClicked: (id)sender    { [[self selectedDocument] goBack]; }
- (void) goForwardClicked: (id)sender { [[self selectedDocument] goForward]; }

- (void) addressEntered: (id)sender
{
  W3Document *d = [self selectedDocument];
  [d loadAddress: [addressField stringValue]];
  [d focusWeb];
}

/* ---------------- tab view delegate ---------------- */

- (void) tabView: (NSTabView *)tv willSelectTabViewItem: (NSTabViewItem *)it
{
  W3Document *old = [self selectedDocument];
  if ([old webFocused]) [old unfocusWeb];
}

- (void) tabView: (NSTabView *)tv didSelectTabViewItem: (NSTabViewItem *)it
{
  NSEnumerator *e = [[tv tabViewItems] objectEnumerator];
  NSTabViewItem *t;
  W3Document *d = [it identifier];

  /* Make sure only the selected tab's X child is mapped. */
  while ((t = [e nextObject]) != nil)
    if (t != it)
      {
        WHView *v = [[t identifier] webView];
        if (v) wh_view_set_visible(v, 0);
      }
  [[d _host] setFrame: [tv contentRect]];
  [[d _host] updateVisibility];
  [addressField setStringValue: @""];
  [self _refresh: d address: YES];
}

/* ---------------- window behaviour ---------------- */

- (void) _didResize: (NSNotification *)n
{
  W3HostView *h = [[self selectedDocument] _host];
  [h setFrame: [tabView contentRect]];
  [h updateGeometry];
}

/* A click on any GNUstep control takes focus back from the page. */
- (void) sendEvent: (NSEvent *)e
{
  if ([e type] == NSLeftMouseDown)
    {
      W3Document *d = [self selectedDocument];
      if ([d webFocused])
        [d unfocusWeb];
    }
  [super sendEvent: e];
}

- (void) becomeKeyWindow
{
  [super becomeKeyWindow];
  if ([allWindows containsObject: self])
    {
      RETAIN(self);
      [allWindows removeObject: self];
      [allWindows addObject: self];
      RELEASE(self);
    }
}

- (void) close
{
  if (!closing)
    {
      NSEnumerator *e = [[self tabDocuments] objectEnumerator];
      W3Document *d;
      closing = YES;
      while ((d = [e nextObject]) != nil)
        [d _teardown];
      [super close];
      AUTORELEASE(RETAIN(self));
      [allWindows removeObject: self];
      return;
    }
  [super close];
}
@end

/* ------------------------------------------------------------------ */

static void cb_title(void *ctx, const char *t)  { [(W3Document *)ctx _titleChanged: str(t)]; }
static void cb_uri(void *ctx, const char *u)    { [(W3Document *)ctx _uriChanged: str(u)]; }
static void cb_hover(void *ctx, const char *u)  { [(W3Document *)ctx _hover: str(u)]; }
static void cb_progress(void *ctx, double f, int l)
{ [(W3Document *)ctx _progress: f loading: l ? YES : NO]; }
static void cb_clicked(void *ctx)               { [(W3Document *)ctx focusWeb]; }

static int cb_key(void *ctx, unsigned int uc, int shift)
{
  W3Document *d = ctx;
  unichar c = (unichar)uc;
  NSString *chars = [NSString stringWithCharacters: &c length: 1];
  NSEvent *e;
  if (shift) chars = [chars uppercaseString];
  e = [NSEvent keyEventWithType: NSKeyDown
                       location: NSZeroPoint
                  modifierFlags: NSCommandKeyMask | (shift ? NSShiftKeyMask : 0)
                      timestamp: [[NSDate date] timeIntervalSinceReferenceDate]
                   windowNumber: [[d window] windowNumber]
                        context: nil
                     characters: chars
    charactersIgnoringModifiers: chars
                      isARepeat: NO
                        keyCode: 0];
  return [[NSApp mainMenu] performKeyEquivalent: e] ? 1 : 0;
}

static WHView *cb_create(void *ctx, WHView *related)
{
  /* target=_blank, "Open Link in New Window": open a tab next to it. */
  W3Document *d = [[W3Document alloc] initRelatedTo: (W3Document *)ctx];
  AUTORELEASE(d);   /* retained by allDocuments */
  return [d webView];
}

static void cb_close(void *ctx)
{
  /* Defer: the close comes from inside a WebKit signal. */
  [(W3Document *)ctx performSelector: @selector(close) withObject: nil afterDelay: 0];
}
