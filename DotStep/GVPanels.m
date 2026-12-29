#import "GVPanels.h"
#import "GVDocument.h"
#import "GVAttributes.h"
#import "GVRenderer.h"
#import "GVSyntax.h"

@interface GVInspector (Private)
- (void) reloadObjects;
- (void) selectionChanged: (NSNotification *)n;
- (void) nameChanged: (id)sender;
@end
@interface GVGallery (Private)
- (void) setupWithTitle: (NSString *)t source: (NSString *)s attribute: (NSString *)a;
@end

static NSTextField *label(NSView *p, NSString *s, NSRect r)
{
  NSTextField *t = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [t setStringValue: s];
  [t setEditable: NO];
  [t setSelectable: NO];
  [t setBezeled: NO];
  [t setBordered: NO];
  [t setDrawsBackground: NO];
  [t setFont: [NSFont systemFontOfSize: 11]];
  [p addSubview: t];
  return t;
}

static NSTableView *makeTable(NSView *parent, NSRect r, NSArray *idents,
                              NSArray *titles, NSArray *widths, id owner,
                              NSScrollView **svOut)
{
  NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: r] autorelease];
  NSTableView *t;
  NSUInteger i;
  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  t = [[[NSTableView alloc] initWithFrame: [[sv contentView] bounds]] autorelease];
  for (i = 0; i < [idents count]; i++)
    {
      NSTableColumn *c = [[[NSTableColumn alloc] initWithIdentifier:
                                                   [idents objectAtIndex: i]] autorelease];
      [[c headerCell] setStringValue: [titles objectAtIndex: i]];
      [c setWidth: [[widths objectAtIndex: i] floatValue]];
      [c setEditable: NO];
      [t addTableColumn: c];
    }
  [t setDataSource: owner];
  [t setDelegate: owner];
  [sv setDocumentView: t];
  [parent addSubview: sv];
  if (svOut) *svOut = sv;
  return t;
}

/* ================================================================== */
/* Inspector                                                          */
/* ================================================================== */

@implementation GVInspector

+ (GVInspector *) sharedInspector
{
  static GVInspector *i = nil;
  if (i == nil)
    i = [GVInspector new];
  return i;
}

- (id) init
{
  NSView *cv;
  NSScrollView *sv;
  NSButton *b;

  self = [super init];
  objects = [NSMutableArray new];
  panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(900, 100, 380, 640)
                                     styleMask: NSTitledWindowMask | NSClosableWindowMask
                                              | NSResizableWindowMask
                                       backing: NSBackingStoreBuffered
                                         defer: YES];
  [panel setTitle: @"Inspector"];
  [panel setReleasedWhenClosed: NO];
  [panel setFrameAutosaveName: @"Inspector"];
  [panel setMinSize: NSMakeSize(300, 400)];
  [(NSPanel *)panel setBecomesKeyOnlyIfNeeded: NO];
  cv = [panel contentView];

  titleField = label(cv, @"No document", NSMakeRect(8, 612, 250, 20));
  [titleField setFont: [NSFont boldSystemFontOfSize: 12]];
  [titleField setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
  filterPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(262, 610, 110, 24)]
                  autorelease];
  [filterPopup addItemsWithTitles: [NSArray arrayWithObjects: @"All", @"Nodes",
                                      @"Edges", @"Clusters", nil]];
  [filterPopup setTarget: self];
  [filterPopup setAction: @selector(reloadObjects)];
  [filterPopup setAutoresizingMask: NSViewMinYMargin | NSViewMinXMargin];
  [cv addSubview: filterPopup];

  objectTable = makeTable(cv, NSMakeRect(8, 360, 364, 244),
    [NSArray arrayWithObjects: @"kind", @"name", nil],
    [NSArray arrayWithObjects: @"Kind", @"Name", nil],
    [NSArray arrayWithObjects: @"70", @"270", nil], self, &sv);
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

  attrTable = makeTable(cv, NSMakeRect(8, 100, 364, 254),
    [NSArray arrayWithObjects: @"attr", @"value", nil],
    [NSArray arrayWithObjects: @"Attribute", @"Value (editable)", nil],
    [NSArray arrayWithObjects: @"110", @"230", nil], self, &sv);
  [[attrTable tableColumnWithIdentifier: @"value"] setEditable: YES];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];

  label(cv, @"Attribute", NSMakeRect(8, 74, 120, 16));
  label(cv, @"Value", NSMakeRect(146, 74, 120, 16));
  nameCombo = [[[NSComboBox alloc] initWithFrame: NSMakeRect(8, 48, 134, 24)] autorelease];
  [nameCombo setTarget: self];
  [nameCombo setAction: @selector(nameChanged:)];
  [nameCombo setDelegate: self];
  [cv addSubview: nameCombo];
  valueCombo = [[[NSComboBox alloc] initWithFrame: NSMakeRect(146, 48, 156, 24)] autorelease];
  [valueCombo setTarget: self];
  [valueCombo setAction: @selector(setAttr:)];
  [valueCombo setAutoresizingMask: NSViewWidthSizable];
  [cv addSubview: valueCombo];
  b = [[[NSButton alloc] initWithFrame: NSMakeRect(306, 48, 66, 24)] autorelease];
  [b setTitle: @"Set"];
  [b setTarget: self];
  [b setAction: @selector(setAttr:)];
  [b setAutoresizingMask: NSViewMinXMargin];
  [cv addSubview: b];
  helpField = label(cv, @"Select an object in the graph or in the list above.",
                    NSMakeRect(8, 4, 364, 40));
  [helpField setFont: [NSFont systemFontOfSize: 10]];
  [helpField setAutoresizingMask: NSViewWidthSizable];

  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(graphChanged:)
           name: GVDocumentGraphDidChangeNotification object: nil];
  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(selectionChanged:)
           name: GVDocumentSelectionDidChangeNotification object: nil];
  return self;
}

- (void) show
{
  NSDocument *d = [[NSDocumentController sharedDocumentController] currentDocument];
  [panel orderFront: nil];
  if ([d isKindOfClass: [GVDocument class]])
    doc = (GVDocument *)d;
  [self reloadObjects];
}

- (void) reloadObjects
{
  GVGraph *g = [doc graph];
  NSInteger f = [filterPopup indexOfSelectedItem];
  [objects removeAllObjects];
  if (g)
    {
      if (f == 0) [objects addObject: g->root];
      if (f == 0 || f == 3) [objects addObjectsFromArray: g->clusters];
      if (f == 0 || f == 1) [objects addObjectsFromArray: g->nodes];
      if (f == 0 || f == 2) [objects addObjectsFromArray: g->edges];
    }
  [titleField setStringValue: doc ? [doc displayName] : @"No document"];
  updating = YES;
  [objectTable reloadData];
  updating = NO;
  [self selectionChanged: nil];
}

- (void) graphChanged: (NSNotification *)n
{
  if ([n object] == nil)
    {
      NSDocument *d = [[NSDocumentController sharedDocumentController] currentDocument];
      doc = [d isKindOfClass: [GVDocument class]] ? (GVDocument *)d : nil;
    }
  else
    doc = [n object];
  if (![panel isVisible])
    return;
  [self reloadObjects];
}

- (void) showAttributesOf: (GVObject *)o
{
  ASSIGN(current, o);
  [attrKeys release];
  attrKeys = [[[o->attrs allKeys] sortedArrayUsingSelector:
                                    @selector(caseInsensitiveCompare:)] retain];
  [attrTable reloadData];
  {
    NSString *codes[] = { @"G", @"C", @"S", @"N", @"E" };
    NSString *code = codes[o->kind];
    NSMutableArray *names = [NSMutableArray array];
    unsigned i;
    for (i = 0; i < GVAttributeCount; i++)
      if (strchr(GVAllAttributes[i].usedBy, [code characterAtIndex: 0]))
        [names addObject: [NSString stringWithUTF8String: GVAllAttributes[i].name]];
    [nameCombo removeAllItems];
    [nameCombo addItemsWithObjectValues: names];
  }
  [helpField setStringValue: [NSString stringWithFormat: @"%@ %@: double-click a value "
                                       @"to edit it, or set any attribute below.",
                                       GVKindName(o->kind), [o displayName]]];
}

- (void) selectionChanged: (NSNotification *)n
{
  GVObject *o;
  NSUInteger idx;
  if (n && [n object] != doc)
    return;
  if (![panel isVisible])
    return;
  o = [doc selection];
  if (o == nil && [doc graph])
    o = [doc graph]->root;
  if (o == nil)
    {
      DESTROY(current);
      DESTROY(attrKeys);
      [attrTable reloadData];
      return;
    }
  idx = [objects indexOfObjectIdenticalTo: o];
  updating = YES;
  if (idx != NSNotFound)
    {
      [objectTable selectRow: idx byExtendingSelection: NO];
      [objectTable scrollRowToVisible: idx];
    }
  else
    [objectTable deselectAll: nil];
  updating = NO;
  [self showAttributesOf: o];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)t
{
  if (t == objectTable)
    return [objects count];
  return [attrKeys count];
}

- (id) tableView: (NSTableView *)t objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)r
{
  if (t == objectTable)
    {
      GVObject *o = [objects objectAtIndex: r];
      if ([[c identifier] isEqualToString: @"kind"])
        return GVKindName(o->kind);
      return o->kind == GVKindGraph ? [NSString stringWithFormat: @"%@ (root)", [o displayName]]
                                    : [o displayName];
    }
  if ([[c identifier] isEqualToString: @"attr"])
    return [attrKeys objectAtIndex: r];
  return [current->attrs objectForKey: [attrKeys objectAtIndex: r]];
}

- (void) tableView: (NSTableView *)t setObjectValue: (id)v
    forTableColumn: (NSTableColumn *)c row: (NSInteger)r
{
  NSString *key;
  if (t != attrTable || current == nil || doc == nil)
    return;
  key = [attrKeys objectAtIndex: r];
  if ([[current->attrs objectForKey: key] isEqual: v])
    return;
  [doc setAttribute: key value: [v description] forObject: current];
  [doc render: nil];
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
  NSInteger r;
  if (updating)
    return;
  if ([n object] == objectTable)
    {
      r = [objectTable selectedRow];
      if (r >= 0 && r < (NSInteger)[objects count])
        {
          GVObject *o = [objects objectAtIndex: r];
          [doc selectObject: o->kind == GVKindGraph ? nil : o];
          [self showAttributesOf: o];
        }
    }
  else if ([n object] == attrTable)
    {
      r = [attrTable selectedRow];
      if (r >= 0 && r < (NSInteger)[attrKeys count])
        {
          NSString *k = [attrKeys objectAtIndex: r];
          [nameCombo setStringValue: k];
          [valueCombo setStringValue: [current->attrs objectForKey: k]];
          [self nameChanged: nil];
        }
    }
}

- (void) nameChanged: (id)sender
{
  NSString *n = [nameCombo stringValue];
  const GVAttrInfo *i = GVLookupAttribute(n);
  NSArray *vals = GVValuesForAttribute(n);
  [valueCombo removeAllItems];
  if (vals)
    [valueCombo addItemsWithObjectValues: vals];
  if (i)
    [helpField setStringValue: [NSString stringWithFormat: @"%s (%s, default %s): %s",
                                         i->name, i->type, *i->def ? i->def : "none", i->desc]];
}

- (void) comboBoxSelectionDidChange: (NSNotification *)n
{
  if ([n object] == nameCombo)
    {
      NSInteger idx = [nameCombo indexOfSelectedItem];
      if (idx >= 0)
        [nameCombo setStringValue: [nameCombo itemObjectValueAtIndex: idx]];
      [self nameChanged: nil];
    }
}

- (void) setAttr: (id)sender
{
  NSString *n = [[nameCombo stringValue] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceCharacterSet]];
  if (doc == nil || [n length] == 0)
    {
      NSBeep();
      return;
    }
  [doc setAttribute: n value: [valueCombo stringValue]
          forObject: current ? current : [doc graph]->root];
  [doc render: nil];
}
@end

/* ================================================================== */
/* Galleries                                                          */
/* ================================================================== */

static NSMutableArray *openGalleries = nil;

@implementation GVGallery

- (void) dealloc
{
  [panel release];
  [attribute release];
  [super dealloc];
}

+ (GVGallery *) galleryWithTitle: (NSString *)title source: (NSString *)src
                       attribute: (NSString *)attr
{
  GVGallery *g;
  NSUInteger i;
  if (openGalleries == nil)
    openGalleries = [NSMutableArray new];
  for (i = 0; i < [openGalleries count]; i++)
    {
      g = [openGalleries objectAtIndex: i];
      if ([[g->panel title] isEqualToString: title])
        {
          [g->panel makeKeyAndOrderFront: nil];
          return g;
        }
    }
  g = [[GVGallery new] autorelease];
  [g setupWithTitle: title source: src attribute: attr];
  [openGalleries addObject: g];
  return g;
}

- (void) setupWithTitle: (NSString *)title source: (NSString *)src
              attribute: (NSString *)attr
{
  NSScrollView *sv;
  NSData *json = nil;
  NSString *err = nil;
  GVGraph *g = nil;
  NSView *cv;

  attribute = [attr retain];
  panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(160, 160, 720, 560)
                                     styleMask: NSTitledWindowMask | NSClosableWindowMask
                                              | NSResizableWindowMask
                                       backing: NSBackingStoreBuffered
                                         defer: YES];
  [panel setTitle: title];
  [panel setReleasedWhenClosed: NO];
  [panel setBecomesKeyOnlyIfNeeded: YES];
  cv = [panel contentView];
  sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 26, 720, 534)] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: YES];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  view = [[[GVGraphView alloc] initWithFrame: [[sv contentView] bounds]] autorelease];
  [view setDelegate: self];
  [sv setDocumentView: view];
  [cv addSubview: sv];
  info = label(cv, @"Click an item to insert it into the current document. "
                   @"Ctrl-wheel zooms.", NSMakeRect(6, 4, 708, 18));
  [info setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];

  if ([GVTools runTool: @"dot" args: [NSArray arrayWithObject: @"-Tjson"]
                 input: src output: &json errors: &err] == 0)
    g = [GVGraph graphWithJSONData: json error: &err];
  if (g)
    {
      NSSize vis = [sv contentSize];
      float f = vis.width / (g->bb.size.width + 24);
      [view setGraph: g];
      if (f < 1)
        [view setScale: f > 0.8 ? f : 0.8];
      [view scrollPoint: NSMakePoint(0, NSMaxY([view bounds]))];
    }
  else
    [view setMessage: [NSString stringWithFormat: @"Cannot render gallery: %@", err]];
  [panel makeKeyAndOrderFront: nil];
}

- (void) graphView: (GVGraphView *)v selectionChanged: (GVObject *)o
{
  NSString *val;
  NSString *snippet;
  if (o == nil)
    return;
  val = [o attr: @"tooltip"];
  if (val == nil)
    return;
  if ([attribute length])
    snippet = [NSString stringWithFormat: @"%@=%@", attribute, GVQuoteID(val)];
  else
    snippet = GVQuoteID(val);
  [info setStringValue: [NSString stringWithFormat: @"Inserted: %@", snippet]];
  [NSApp sendAction: @selector(insertSnippet:) to: nil from: snippet];
}

- (void) graphView: (GVGraphView *)v zoomBy: (float)f
{
  [view setScale: [view scale] * f];
}

static NSString *grid(NSArray *items, int cols)
{
  /* lay items (node statement strings named g<i>) out in a grid */
  NSMutableString *s = [NSMutableString string];
  NSUInteger i, n = [items count];
  for (i = 0; i < n; i++)
    [s appendFormat: @"  %@\n", [items objectAtIndex: i]];
  for (i = 0; i < n; i += cols)
    {
      NSUInteger j;
      [s appendString: @"  { rank=same; "];
      for (j = i; j < i + cols && j < n; j++)
        [s appendFormat: @"g%lu; ", (unsigned long)j];
      [s appendString: @"}\n"];
      if (i + cols < n)
        [s appendFormat: @"  g%lu -> g%lu [style=invis];\n", (unsigned long)i,
           (unsigned long)(i + cols)];
    }
  return s;
}

+ (void) showShapes
{
  NSArray *shapes = GVNodeShapes();
  NSMutableArray *items = [NSMutableArray array];
  NSUInteger i;
  for (i = 0; i < [shapes count]; i++)
    {
      NSString *sh = [shapes objectAtIndex: i];
      NSString *lab = sh;
      if ([sh isEqualToString: @"record"] || [sh isEqualToString: @"Mrecord"])
        lab = [NSString stringWithFormat: @"{%@|{a|b}}", sh];
      if ([sh isEqualToString: @"point"])
        [items addObject: [NSString stringWithFormat:
          @"g%lu [shape=point, width=0.15, xlabel=\"point\", tooltip=\"point\"];",
          (unsigned long)i]];
      else
        [items addObject: [NSString stringWithFormat:
          @"g%lu [shape=%@, label=\"%@\", tooltip=\"%@\"];", (unsigned long)i, sh, lab, sh]];
    }
  [self galleryWithTitle: @"Node Shapes"
                  source: [NSString stringWithFormat:
    @"digraph shapes {\n  nodesep=0.35; ranksep=0.35;\n"
    @"  node [style=filled, fillcolor=\"#eaf1ff\", color=\"#3060a0\", fontname=Helvetica, fontsize=11, width=1.1];\n%@}\n",
    grid(items, 8)]
               attribute: @"shape"];
}

+ (void) showArrows
{
  NSArray *arrows = GVArrowShapes();
  NSMutableString *s = [NSMutableString stringWithString:
    @"digraph arrows {\n  rankdir=LR; nodesep=0.12; ranksep=1.3;\n"
    @"  node [shape=point, width=0.05, color=gray50];\n"
    @"  edge [fontname=Helvetica, fontsize=11, arrowsize=1.3];\n"];
  NSUInteger i, half = ([arrows count] + 1) / 2;
  for (i = 0; i < [arrows count]; i++)
    {
      NSString *a = [arrows objectAtIndex: i];
      NSString *col = i < half ? @"" : @"c";
      [s appendFormat: @"  t%lu -> h%lu [arrowhead=%@, label=\"%@\", tooltip=\"%@\"];\n",
         (unsigned long)i, (unsigned long)i, a, a, a];
      if (i >= half)
        [s appendFormat: @"  h%lu -> t%lu [style=invis];\n",
           (unsigned long)(i - half), (unsigned long)i];
      (void)col;
    }
  [s appendString: @"}\n"];
  [self galleryWithTitle: @"Arrowheads" source: s attribute: @"arrowhead"];
}

+ (void) showStyles
{
  NSMutableString *s = [NSMutableString stringWithString:
    @"digraph styles {\n  nodesep=0.3; fontname=Helvetica;\n"
    @"  node [fontname=Helvetica, fontsize=11, shape=box, fillcolor=\"lightblue:orange:palegreen\", width=1.1];\n"
    @"  edge [fontname=Helvetica, fontsize=10];\n"];
  NSArray *ns = GVNodeStyles(), *es = GVEdgeStyles(), *cs = GVClusterStyles();
  NSUInteger i;
  [s appendString: @"  subgraph cluster_nodes { label=\"node styles\";\n"];
  for (i = 0; i < [ns count]; i++)
    {
      NSString *st = [ns objectAtIndex: i];
      NSString *shape = [st isEqualToString: @"wedged"] || [st isEqualToString: @"radial"]
        ? @"ellipse" : @"box";
      NSString *lab = [st isEqualToString: @"invis"] ? @"invis" : st;
      [s appendFormat: @"    n%lu [style=\"%@%@\", shape=%@, label=\"%@\", tooltip=\"%@\"];\n",
         (unsigned long)i, st,
         ([st isEqualToString: @"rounded"] || [st isEqualToString: @"diagonals"]) ? @",filled" : @"",
         shape, lab, st];
      if (i % 4 != 0)
        [s appendFormat: @"    n%lu -> n%lu [style=invis];\n", (unsigned long)i - 1, (unsigned long)i];
    }
  [s appendString: @"    {rank=same; n0; n1; n2; n3} {rank=same; n4; n5; n6; n7} {rank=same; n8; n9; n10}\n"
                   @"    n0 -> n4 -> n8 [style=invis];\n  }\n"];
  [s appendString: @"  subgraph cluster_edges { label=\"edge styles\"; node [shape=point, width=0.05];\n"];
  for (i = 0; i < [es count]; i++)
    {
      NSString *st = [es objectAtIndex: i];
      [s appendFormat: @"    et%lu -> eh%lu [style=%@, label=\"%@\", tooltip=\"%@\"%@];\n",
         (unsigned long)i, (unsigned long)i, st, st, st,
         [st isEqualToString: @"tapered"] ? @", penwidth=7, arrowhead=none" : @""];
    }
  [s appendString: @"  }\n  n8 -> et0 [style=invis];\n"];
  for (i = 0; i < [cs count]; i++)
    {
      NSString *st = [cs objectAtIndex: i];
      [s appendFormat: @"  subgraph cluster_c%lu { label=\"cluster %@\"; style=\"%@\"; "
                       @"fillcolor=\"lightyellow:lightpink\"; tooltip=\"%@\"; "
                       @"c%lu [label=\"\", shape=circle, width=0.3, style=solid]; }\n"
                       @"  eh%lu -> c%lu [style=invis];\n",
         (unsigned long)i, st, st, st, (unsigned long)i,
         (unsigned long)(i % [es count]), (unsigned long)i];
    }
  [s appendString: @"}\n"];
  [self galleryWithTitle: @"Styles" source: s attribute: @"style"];
}

+ (void) showColors
{
  NSString *txt = [NSString stringWithContentsOfFile: @"/usr/share/X11/rgb.txt"];
  NSArray *lines = [txt componentsSeparatedByString: @"\n"];
  NSMutableArray *names = [NSMutableArray array];
  NSMutableArray *items = [NSMutableArray array];
  NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
  NSUInteger i;
  for (i = 0; i < [lines count]; i++)
    {
      const char *l = [[lines objectAtIndex: i] UTF8String];
      int r, g, b, n = 0;
      NSString *nm;
      if (l == NULL || sscanf(l, " %d %d %d %n", &r, &g, &b, &n) < 3)
        continue;
      nm = [NSString stringWithUTF8String: l + n];
      if ([nm rangeOfString: @" "].location != NSNotFound
          || [nm rangeOfCharacterFromSet: digits].location != NSNotFound
          || ![[nm lowercaseString] isEqualToString: nm]
          || [names containsObject: nm])
        continue;
      [names addObject: nm];
    }
  for (i = 0; i < [names count]; i++)
    {
      NSString *nm = [names objectAtIndex: i];
      [items addObject: [NSString stringWithFormat:
        @"g%lu [fillcolor=%@, label=\"%@\", tooltip=\"%@\"];", (unsigned long)i, nm, nm, nm]];
    }
  [self galleryWithTitle: @"X11 Colors"
                  source: [NSString stringWithFormat:
    @"digraph colors {\n  nodesep=0.1; ranksep=0.1;\n"
    @"  node [shape=box, style=\"filled,rounded\", fontname=Helvetica, fontsize=9, "
    @"width=1.3, height=0.35, color=gray60];\n%@}\n", grid(items, 9)]
               attribute: @""];
}
@end

/* ================================================================== */
/* Preferences                                                        */
/* ================================================================== */

@implementation GVPrefs

+ (GVPrefs *) sharedPrefs
{
  static GVPrefs *p = nil;
  if (p == nil)
    p = [GVPrefs new];
  return p;
}

- (NSTextField *) field: (NSView *)cv y: (float)y label: (NSString *)l width: (float)w
{
  NSTextField *f;
  label(cv, l, NSMakeRect(10, y + 3, 170, 18));
  f = [[[NSTextField alloc] initWithFrame: NSMakeRect(184, y, w, 22)] autorelease];
  [f setTarget: self];
  [f setAction: @selector(save:)];
  [f setDelegate: self];
  [cv addSubview: f];
  return f;
}

- (id) init
{
  NSView *cv;
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSButton *b;
  self = [super init];
  panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(200, 300, 470, 300)
                                     styleMask: NSTitledWindowMask | NSClosableWindowMask
                                       backing: NSBackingStoreBuffered
                                         defer: YES];
  [panel setTitle: @"Preferences"];
  [panel setReleasedWhenClosed: NO];
  cv = [panel contentView];

  binDir = [self field: cv y: 264 label: @"Graphviz programs directory:" width: 276];
  [binDir setStringValue: [ud stringForKey: @"GraphvizBinDir"] ? [ud stringForKey: @"GraphvizBinDir"] : @""];
  [binDir setToolTip: @"Leave empty to search $PATH"];

  label(cv, @"Default layout engine:", NSMakeRect(10, 233, 170, 18));
  engine = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(184, 228, 120, 24)] autorelease];
  [engine addItemsWithTitles: [GVTools layoutEngines]];
  if ([ud stringForKey: @"DefaultEngine"])
    [engine selectItemWithTitle: [ud stringForKey: @"DefaultEngine"]];
  else
    [engine selectItemWithTitle: @"dot"];
  [engine setTarget: self];
  [engine setAction: @selector(save:)];
  [cv addSubview: engine];

  label(cv, @"Default render mode:", NSMakeRect(10, 199, 170, 18));
  mode = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(184, 194, 120, 24)] autorelease];
  [mode addItemsWithTitles: [NSArray arrayWithObjects: @"Vector", @"Bitmap", nil]];
  [mode selectItemAtIndex: [ud integerForKey: @"RenderMode"] == 1 ? 1 : 0];
  [mode setTarget: self];
  [mode setAction: @selector(save:)];
  [cv addSubview: mode];

  live = [[[NSButton alloc] initWithFrame: NSMakeRect(184, 166, 260, 22)] autorelease];
  [live setButtonType: NSSwitchButton];
  [live setTitle: @"Live rendering while typing"];
  [live setState: [ud objectForKey: @"AutoRender"] == nil || [ud boolForKey: @"AutoRender"]];
  [live setTarget: self];
  [live setAction: @selector(save:)];
  [cv addSubview: live];

  delay = [self field: cv y: 134 label: @"Live render delay (s):" width: 60];
  [delay setFloatValue: [ud floatForKey: @"RenderDelay"] > 0 ? [ud floatForKey: @"RenderDelay"] : 0.6];
  fontSize = [self field: cv y: 104 label: @"Editor font size:" width: 60];
  [fontSize setFloatValue: [ud floatForKey: @"EditorFontSize"] > 0 ? [ud floatForKey: @"EditorFontSize"] : 12];
  dpi = [self field: cv y: 74 label: @"Bitmap preview DPI:" width: 60];
  [dpi setFloatValue: [ud floatForKey: @"BitmapDPI"] > 0 ? [ud floatForKey: @"BitmapDPI"] : 144];
  defArgs = [self field: cv y: 44 label: @"Default extra arguments:" width: 276];
  [defArgs setStringValue: [ud stringForKey: @"DefaultArgs"] ? [ud stringForKey: @"DefaultArgs"] : @""];

  b = [[[NSButton alloc] initWithFrame: NSMakeRect(370, 8, 90, 26)] autorelease];
  [b setTitle: @"Done"];
  [b setTarget: self];
  [b setAction: @selector(done:)];
  [cv addSubview: b];
  label(cv, @"Settings apply to newly opened documents.", NSMakeRect(10, 12, 340, 18));
  return self;
}

- (void) show
{
  [panel center];
  [panel makeKeyAndOrderFront: nil];
}

- (void) save: (id)sender
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  [ud setObject: [binDir stringValue] forKey: @"GraphvizBinDir"];
  [ud setObject: [engine titleOfSelectedItem] forKey: @"DefaultEngine"];
  [ud setInteger: [mode indexOfSelectedItem] forKey: @"RenderMode"];
  [ud setBool: [live state] == NSOnState forKey: @"AutoRender"];
  [ud setFloat: [delay floatValue] forKey: @"RenderDelay"];
  [ud setFloat: [fontSize floatValue] forKey: @"EditorFontSize"];
  [ud setFloat: [dpi floatValue] forKey: @"BitmapDPI"];
  [ud setObject: [defArgs stringValue] forKey: @"DefaultArgs"];
  [ud synchronize];
}

- (void) controlTextDidEndEditing: (NSNotification *)n
{
  [self save: nil];
}

- (void) done: (id)sender
{
  [self save: nil];
  [panel orderOut: nil];
}
@end
