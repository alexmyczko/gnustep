#import "AppController.h"
#import "GVDocument.h"
#import "GVPanels.h"
#import "GVAttributes.h"
#import "GVRenderer.h"

static NSMenuItem *add(NSMenu *m, NSString *title, SEL a, NSString *key)
{
  return [m addItemWithTitle: title action: a keyEquivalent: key ? key : @""];
}

static NSMenu *submenu(NSMenu *parent, NSString *title)
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle: title] autorelease];
  NSMenuItem *it = add(parent, title, NULL, nil);
  [parent setSubmenu: m forItem: it];
  return m;
}

static NSMenuItem *addObj(NSMenu *m, NSString *title, SEL a, id obj)
{
  NSMenuItem *it = add(m, title, a, nil);
  [it setRepresentedObject: obj];
  return it;
}

@implementation AppController

- (NSString *) examplesDir
{
  return [[[NSBundle mainBundle] resourcePath] stringByAppendingPathComponent: @"Examples"];
}

- (void) buildMenus
{
  NSMenu *main = [[[NSMenu alloc] initWithTitle: @"DotStep"] autorelease];
  NSMenu *m, *sub;
  NSArray *a;
  NSUInteger i;
  NSMenuItem *it;

  /* Info */
  m = submenu(main, @"Info");
  add(m, @"About DotStep...", @selector(showAbout:), nil);
  add(m, @"Preferences...", @selector(showPrefs:), @",");
  add(m, @"Help...", @selector(showHelp:), @"?");
  add(m, @"Graphviz Documentation", @selector(openGraphvizDocs:), nil);

  /* Document */
  m = submenu(main, @"Document");
  add(m, @"New", @selector(newDocument:), @"n");
  add(m, @"Open...", @selector(openDocument:), @"o");
  sub = submenu(m, @"New from Example");
  a = [[[NSFileManager defaultManager] directoryContentsAtPath: [self examplesDir]]
        sortedArrayUsingSelector: @selector(compare:)];
  for (i = 0; i < [a count]; i++)
    if ([[[a objectAtIndex: i] pathExtension] isEqualToString: @"gv"])
      {
        NSString *t = [[[a objectAtIndex: i] stringByDeletingPathExtension]
                        stringByReplacingOccurrencesOfString: @"_" withString: @" "];
        if ([t length] > 3 && [t characterAtIndex: 2] == ' ')
          t = [t substringFromIndex: 3];  /* strip "01 " ordering prefix */
        addObj(sub, t, @selector(openExample:),
               [[self examplesDir] stringByAppendingPathComponent: [a objectAtIndex: i]]);
      }
  add(m, @"Save", @selector(saveDocument:), @"s");
  add(m, @"Save As...", @selector(saveDocumentAs:), @"S");
  add(m, @"Save To...", @selector(saveDocumentTo:), nil);
  add(m, @"Revert to Saved", @selector(revertDocumentToSaved:), nil);
  add(m, @"Export...", @selector(exportGraph:), @"e");
  add(m, @"Copy Image", @selector(copyImage:), @"C");
  add(m, @"Copy SVG", @selector(copySVG:), nil);
  add(m, @"Print...", @selector(printDocument:), @"p");
  add(m, @"Close", @selector(performClose:), @"w");

  /* Edit */
  m = submenu(main, @"Edit");
  add(m, @"Undo", @selector(undo:), @"z");
  add(m, @"Redo", @selector(redo:), @"Z");
  add(m, @"Cut", @selector(cut:), @"x");
  add(m, @"Copy", @selector(copy:), @"c");
  add(m, @"Paste", @selector(paste:), @"v");
  add(m, @"Delete", @selector(delete:), nil);
  add(m, @"Select All", @selector(selectAll:), @"a");
  sub = submenu(m, @"Find");
  it = add(sub, @"Find Panel...", @selector(performFindPanelAction:), @"f");
  [it setTag: NSFindPanelActionShowFindPanel];
  it = add(sub, @"Find Next", @selector(performFindPanelAction:), @"g");
  [it setTag: NSFindPanelActionNext];
  it = add(sub, @"Find Previous", @selector(performFindPanelAction:), @"d");
  [it setTag: NSFindPanelActionPrevious];
  it = add(sub, @"Use Selection for Find", @selector(performFindPanelAction:), @"E");
  [it setTag: NSFindPanelActionSetFindString];
  add(m, @"Go to Line...", @selector(goToLine:), @"l");
  add(m, @"Reindent Source", @selector(reindentSource:), @"i");
  add(m, @"Bigger Font", @selector(biggerFont:), @"+");
  add(m, @"Smaller Font", @selector(smallerFont:), @"-");

  /* Graph */
  m = submenu(main, @"Graph");
  add(m, @"Render Now", @selector(render:), @"r");
  add(m, @"Live Rendering", @selector(toggleAutoRender:), nil);
  sub = submenu(m, @"Layout Engine");
  a = [GVTools layoutEngines];
  for (i = 0; i < [a count]; i++)
    add(sub, [a objectAtIndex: i], @selector(selectEngine:), nil);
  sub = submenu(m, @"Render Mode");
  it = add(sub, @"Vector (native)", @selector(selectRenderMode:), nil);
  [it setTag: 0];
  it = add(sub, @"Bitmap (Graphviz cairo)", @selector(selectRenderMode:), nil);
  [it setTag: 1];
  add(m, @"Zoom In", @selector(zoomIn:), @"=");
  add(m, @"Zoom Out", @selector(zoomOut:), @"_");
  add(m, @"Zoom to Fit", @selector(zoomToFit:), @"0");
  add(m, @"Actual Size", @selector(actualSize:), @"1");
  add(m, @"Show Grid", @selector(toggleGrid:), nil);
  add(m, @"Go to Source", @selector(goToSource:), @"j");
  add(m, @"Show in Graph", @selector(showInGraph:), @"J");
  add(m, @"Go to Error", @selector(goToError:), nil);
  add(m, @"Add Node...", @selector(addNode:), nil);
  add(m, @"Freeze Layout (pin all nodes)", @selector(freezeLayout:), nil);
  add(m, @"Delete Selected Object", @selector(deleteSelection:), nil);

  /* Insert */
  m = submenu(main, @"Insert");
  addObj(m, @"Node", @selector(insertSnippet:),
         @"$|name [label=\"Label\", shape=box];\n");
  addObj(m, @"Edge", @selector(insertSnippet:), @"$|a -> b [label=\"\"];\n");
  addObj(m, @"Cluster", @selector(insertSnippet:),
         @"subgraph cluster_$|name {\n    label=\"Cluster\";\n    style=\"rounded,filled\";\n"
         @"    fillcolor=\"#f4f4f4\";\n    a; b;\n  }\n");
  addObj(m, @"Same-Rank Group", @selector(insertSnippet:), @"{ rank=same; $|a; b; }\n");
  addObj(m, @"Record Node", @selector(insertSnippet:),
         @"$|rec [shape=record, label=\"<f0> left|<f1> middle|<f2> right\"];\n");
  addObj(m, @"HTML Table Node", @selector(insertSnippet:),
         @"$|tbl [shape=plain, label=<\n"
         @"    <table border=\"0\" cellborder=\"1\" cellspacing=\"0\" cellpadding=\"4\">\n"
         @"      <tr><td bgcolor=\"lightblue\" colspan=\"2\"><b>Title</b></td></tr>\n"
         @"      <tr><td port=\"p1\">one</td><td port=\"p2\">two</td></tr>\n"
         @"    </table>>];\n");
  addObj(m, @"Graph Attributes", @selector(insertSnippet:),
         @"graph [rankdir=LR, splines=true, nodesep=0.4, ranksep=0.6, fontname=\"Helvetica\"$|];\n");
  addObj(m, @"Node Defaults", @selector(insertSnippet:),
         @"node [shape=box, style=\"rounded,filled\", fillcolor=\"#eef3ff\", fontname=\"Helvetica\"$|];\n");
  addObj(m, @"Edge Defaults", @selector(insertSnippet:),
         @"edge [color=\"#555555\", arrowsize=0.8, fontname=\"Helvetica\"$|];\n");
  addObj(m, @"Graph Label", @selector(insertSnippet:),
         @"label=\"$|Title\"; labelloc=t; fontsize=20;\n");
  addObj(m, @"Gradient Fill", @selector(insertSnippet:),
         @"style=filled, fillcolor=\"$|lightblue:white\", gradientangle=90");
  addObj(m, @"Comment Block", @selector(insertSnippet:), @"/* $| */\n");
  add(m, @"Color...", @selector(insertColor:), @"k");
  add(m, @"Attribute...", @selector(showAttributeReference:), @"t");

  /* Tools */
  m = submenu(main, @"Tools");
  addObj(m, @"Transitive Reduction (tred)", @selector(runFilter:), @"tred");
  addObj(m, @"Unflatten...", @selector(runFilter:), @"unflatten");
  addObj(m, @"Make Acyclic (acyclic)", @selector(runFilter:), @"acyclic");
  addObj(m, @"Pretty Print (nop)", @selector(runFilter:), @"nop");
  addObj(m, @"Canonical Form (dot -Tcanon)", @selector(runFilter:), @"canon");
  addObj(m, @"Connected Components (ccomps)", @selector(runFilter:), @"ccomps");
  addObj(m, @"Strongly Connected Components (sccmap)", @selector(runFilter:), @"sccmap");
  addObj(m, @"Biconnected Components (bcomps)", @selector(runFilter:), @"bcomps");
  addObj(m, @"Pack Components (gvpack)", @selector(runFilter:), @"gvpack");
  addObj(m, @"Statistics (gc)", @selector(runFilter:), @"gc");
  add(m, @"Run gvpr Program...", @selector(runGvpr:), nil);

  /* Windows */
  m = submenu(main, @"Windows");
  add(m, @"Inspector", @selector(showInspector:), @"I");
  add(m, @"Attribute Reference", @selector(showAttributeReference:), nil);
  add(m, @"Node Shapes Gallery", @selector(showShapes:), nil);
  add(m, @"Arrowheads Gallery", @selector(showArrows:), nil);
  add(m, @"Styles Gallery", @selector(showStyles:), nil);
  add(m, @"Colors Gallery", @selector(showColors:), nil);
  add(m, @"Arrange in Front", @selector(arrangeInFront:), nil);
  add(m, @"Miniaturize Window", @selector(performMiniaturize:), @"m");
  [NSApp setWindowsMenu: m];

  m = submenu(main, @"Services");
  [NSApp setServicesMenu: m];

  add(main, @"Hide", @selector(hide:), @"h");
  add(main, @"Quit", @selector(terminate:), @"q");
  [NSApp setMainMenu: main];
}

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  [self buildMenus];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  NSArray *args = [[NSProcessInfo processInfo] arguments];
  NSDocumentController *dc = [NSDocumentController sharedDocumentController];
  NSUInteger i;
  BOOL opened = NO;
  for (i = 1; i < [args count]; i++)
    {
      NSString *a = [args objectAtIndex: i];
      if ([a hasPrefix: @"-"])
        {
          i++;   /* skip GNUstep "-Key value" defaults */
          continue;
        }
      if ([[NSFileManager defaultManager] fileExistsAtPath: a])
        {
          NSString *p = [a isAbsolutePath] ? a
            : [[[NSFileManager defaultManager] currentDirectoryPath]
                stringByAppendingPathComponent: a];
          if ([dc documentForFileName: p] == nil)
            [dc openDocumentWithContentsOfFile: p display: YES];
          opened = YES;
        }
    }
  if (!opened && [[dc documents] count] == 0)
    [dc newDocument: nil];
}

- (BOOL) applicationShouldOpenUntitledFile: (NSApplication *)app
{
  return NO;   /* handled in applicationDidFinishLaunching */
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)f
{
  return [[NSDocumentController sharedDocumentController]
           openDocumentWithContentsOfFile: f display: YES] != nil;
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app
{
  return NO;
}

/* ---- actions ----------------------------------------------------- */

- (void) openExample: (id)sender
{
  NSString *path = [sender representedObject];
  NSString *s = [NSString stringWithContentsOfFile: path];
  NSDocumentController *dc = [NSDocumentController sharedDocumentController];
  GVDocument *d;
  if (s == nil)
    return;
  d = [dc openUntitledDocumentOfType: [dc defaultType] display: NO];
  [d setSourceText: s];
  [d makeWindowControllers];
  [d showWindows];
}

- (void) showInspector: (id)sender
{
  [[GVInspector sharedInspector] show];
}

- (void) showAttributeReference: (id)sender
{
  [[GVAttributePanel sharedPanel] show];
}

- (void) showShapes: (id)sender { [GVGallery showShapes]; }
- (void) showArrows: (id)sender { [GVGallery showArrows]; }
- (void) showStyles: (id)sender { [GVGallery showStyles]; }
- (void) showColors: (id)sender { [GVGallery showColors]; }
- (void) showPrefs: (id)sender { [[GVPrefs sharedPrefs] show]; }

- (void) openGraphvizDocs: (id)sender
{
  [[NSWorkspace sharedWorkspace] openURL:
     [NSURL URLWithString: @"https://graphviz.org/documentation/"]];
}

- (void) showAbout: (id)sender
{
  NSDictionary *d = [NSDictionary dictionaryWithObjectsAndKeys:
    @"DotStep", @"ApplicationName",
    @"A Graphviz IDE for GNUstep", @"ApplicationDescription",
    @"1.0", @"ApplicationRelease",
    [NSArray arrayWithObject: @"Alex Myczko <tar@debian.org>"], @"Authors",
    [NSString stringWithFormat: @"Using %@", [GVTools version]], @"Copyright",
    nil];
  [NSApp orderFrontStandardInfoPanelWithOptions: d];
}

- (void) showHelp: (id)sender
{
  NSString *p = [[NSBundle mainBundle] pathForResource: @"Help" ofType: @"txt"];
  NSString *s = p ? [NSString stringWithContentsOfFile: p] : @"Help file missing.";
  static NSPanel *help = nil;
  if (help == nil)
    {
      NSScrollView *sv;
      NSTextView *tv;
      help = [[NSPanel alloc] initWithContentRect: NSMakeRect(150, 150, 620, 560)
                                        styleMask: NSTitledWindowMask | NSClosableWindowMask
                                                 | NSResizableWindowMask
                                          backing: NSBackingStoreBuffered
                                            defer: YES];
      [help setTitle: @"DotStep Help"];
      [help setReleasedWhenClosed: NO];
      sv = [[[NSScrollView alloc] initWithFrame: [[help contentView] bounds]] autorelease];
      [sv setHasVerticalScroller: YES];
      [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      tv = [[[NSTextView alloc] initWithFrame: [[sv contentView] bounds]] autorelease];
      [tv setEditable: NO];
      [tv setFont: [NSFont userFixedPitchFontOfSize: 11]];
      [tv setString: s];
      [tv setAutoresizingMask: NSViewWidthSizable];
      [sv setDocumentView: tv];
      [[help contentView] addSubview: sv];
    }
  [help makeKeyAndOrderFront: nil];
}
@end
