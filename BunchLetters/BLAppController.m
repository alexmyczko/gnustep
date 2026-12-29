/* BunchLetters.app - a GNUstep word processor modelled on OpenWrite
 * (NeXTSTEP).  Document windows show the text on real pages with a
 * Style popup and ruler on top and "Page n of m" / Zoom at the bottom;
 * a Tool Box inserts graphic objects, an Inspector edits paragraph and
 * character attributes, and Preferences has Launch / Misc / Undo/Redo /
 * Fonts / Autosave panes. */
#import "BLAppController.h"
#import "BLDocument.h"
#import "BLPagesView.h"
#import "BLStyles.h"
#import "BLToolBox.h"
#import "BLInspector.h"
#import "BLPreferences.h"
#import "BLPanels.h"
#import "BLFields.h"

static NSMenuItem *addItem(NSMenu *m, NSString *t, SEL a, NSString *k)
{
  return [m addItemWithTitle: t action: a keyEquivalent: k ? k : @""];
}

static NSMenu *submenu(NSMenu *parent, NSString *title)
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle: title] autorelease];
  NSMenuItem *it = addItem(parent, title, NULL, nil);
  [parent setSubmenu: m forItem: it];
  return m;
}

@interface BLAppController (Private)
- (void) prefsChanged: (NSNotification *)n;
@end

@implementation BLAppController

- (void) dealloc
{
  [autosaveTimer invalidate];
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [super dealloc];
}

/* ---------------------------------------------------------------- */
/* menus                                                             */

static NSMenuItem *addTagged(NSMenu *m, NSString *t, SEL a, NSString *k,
                             int tag)
{
  NSMenuItem *it = addItem(m, t, a, k);
  [it setTag: tag];
  return it;
}

- (void) buildMenus
{
  NSMenu *main = [[[NSMenu alloc] initWithTitle: @"BunchLetters"] autorelease];
  NSMenu *m, *s;
  NSMenuItem *it;
  NSFontManager *fm = [NSFontManager sharedFontManager];

  /* Info */
  m = submenu(main, @"Info");
  addItem(m, @"Info Panel...", @selector(orderFrontStandardInfoPanel:), nil);
  addItem(m, @"Preferences...", @selector(showPreferences:), @",");
  addItem(m, @"Help...", @selector(showHelp:), @"?");

  /* Document */
  m = submenu(main, @"Document");
  addItem(m, @"Open...", @selector(openDocument:), @"o");
  addItem(m, @"New", @selector(newDocument:), @"n");
  addItem(m, @"Save", @selector(saveDocument:), @"s");
  addItem(m, @"Save As...", @selector(saveDocumentAs:), @"S");
  addItem(m, @"Save To...", @selector(saveDocumentTo:), nil);
  addItem(m, @"Save All", @selector(saveAllDocuments:), nil);
  addItem(m, @"Revert to Saved", @selector(revertDocumentToSaved:), @"u");
  addItem(m, @"Close", @selector(performClose:), @"w");

  /* Edit */
  m = submenu(main, @"Edit");
  addItem(m, @"Undo", @selector(undo:), @"z");
  addItem(m, @"Redo", @selector(redo:), @"Z");
  addItem(m, @"Cut", @selector(cut:), @"x");
  addItem(m, @"Copy", @selector(copy:), @"c");
  addItem(m, @"Paste", @selector(paste:), @"v");
  addItem(m, @"Paste As Plain Text", @selector(pasteAsPlainText:), @"V");
  addItem(m, @"Delete", @selector(delete:), nil);
  addItem(m, @"Select All", @selector(selectAll:), @"a");
  s = submenu(m, @"Find");
  addTagged(s, @"Find Panel...", @selector(performFindPanelAction:), @"f", 1);
  addTagged(s, @"Find Next", @selector(performFindPanelAction:), @"g", 2);
  addTagged(s, @"Find Previous", @selector(performFindPanelAction:), @"d", 3);
  addTagged(s, @"Enter Selection", @selector(performFindPanelAction:), @"e", 7);
  addItem(s, @"Jump to Selection", @selector(jumpToSelection:), @"j");
  s = submenu(m, @"Spelling");
  addItem(s, @"Spelling...", @selector(showGuessPanel:), @":");
  addItem(s, @"Check Spelling", @selector(checkSpelling:), @";");

  /* Format */
  m = submenu(main, @"Format");
  s = submenu(m, @"Character");
  addItem(s, @"Font Panel...", @selector(orderFrontFontPanel:), @"t");
  addItem(s, @"Character inspector...", @selector(showCharacterInspector:),
          @"6");
  it = addTagged(s, @"Bold", @selector(addFontTrait:), @"b", NSBoldFontMask);
  [it setTarget: fm];
  it = addTagged(s, @"Italic", @selector(addFontTrait:), @"i",
                 NSItalicFontMask);
  [it setTarget: fm];
  addItem(s, @"Underline", @selector(underline:), @"U");
  addItem(s, @"Superscript", @selector(superscript:), @"+");
  addItem(s, @"Subscript", @selector(subscript:), @"-");
  addItem(s, @"Unscript", @selector(unscript:), @"_");
  it = addTagged(s, @"Bigger", @selector(modifyFont:), nil,
                 NSSizeUpFontAction);
  [it setTarget: fm];
  it = addTagged(s, @"Smaller", @selector(modifyFont:), nil,
                 NSSizeDownFontAction);
  [it setTarget: fm];
  addItem(s, @"Colors...", @selector(orderFrontColorPanel:), nil);
  addItem(s, @"Copy character settings", @selector(copyFont:), @"3");
  addItem(s, @"Paste character settings", @selector(pasteFont:), @"4");

  s = submenu(m, @"Paragraph");
  addItem(s, @"Align Left", @selector(alignLeft:), @"L");
  addItem(s, @"Center", @selector(alignCenter:), @"E");
  addItem(s, @"Align Right", @selector(alignRight:), @"R");
  addItem(s, @"Justify", @selector(alignJustified:), @"J");
  addTagged(s, @"Increase indentation", @selector(changeIndent:), @"]", 1);
  addTagged(s, @"Decrease indentation", @selector(changeIndent:), @"[", -1);
  addTagged(s, @"Increase hanging indent", @selector(changeHanging:), @"}", 1);
  addTagged(s, @"Decrease hanging indent", @selector(changeHanging:), @"{", -1);
  addItem(s, @"Copy paragraph settings", @selector(copyRuler:), @"1");
  addItem(s, @"Paste paragraph settings", @selector(pasteRuler:), @"2");
  addItem(s, @"Paragraph inspector...", @selector(showParagraphInspector:),
          @"5");
  addItem(s, @"Tab inspector...", @selector(showTabInspector:), @"7");
  addItem(s, @"Style inspector...", @selector(showStyles:), @"8");

  addItem(m, @"Document Layout...", @selector(showDocumentLayout:), @"P");
  addItem(m, @"Inspector...", @selector(showInspector:), @"I");
  addItem(m, @"Styles...", @selector(showStyles:), @"y");
  addItem(m, @"Change Style...", @selector(changeStyle:), @"Y");

  /* Insert */
  m = submenu(main, @"Insert");
  addItem(m, @"Page Break", @selector(insertPageBreak:), @"\r");
  addItem(m, @"Date / Time...", @selector(insertDateTime:), nil);
  addItem(m, @"Page Number...", @selector(insertPageNumber:), nil);
  addItem(m, @"Image...", @selector(insertImageMenu:), nil);
  addItem(m, @"Table...", @selector(insertTableMenu:), nil);
  addItem(m, @"Symbol...", @selector(showSymbols:), nil);
  addItem(m, @"Tool Box...", @selector(showToolBox:), @"B");

  /* Display */
  m = submenu(main, @"Display");
  addItem(m, @"Hide Ruler", @selector(toggleRulerDisplay:), @"r");
  addItem(m, @"Hide Formatting Bar", @selector(toggleFormattingBar:), nil);
  addItem(m, @"Toggle Header & Footer", @selector(toggleHeaderFooter:), @"T");
  addItem(m, @"Show Header", @selector(showHeader:), @"H");
  addItem(m, @"Show Footer", @selector(showFooter:), @"F");
  addItem(m, @"Hide Markers", @selector(toggleMarkers:), nil);
  addItem(m, @"Statistics...", @selector(wordCount:), nil);
  s = submenu(m, @"Zoom");
  addItem(s, @"Zoom In", @selector(zoomIn:), @">");
  addItem(s, @"Zoom Out", @selector(zoomOut:), @"<");
  addItem(s, @"Actual Size", @selector(zoomActual:), @"=");

  /* Go to */
  m = submenu(main, @"Go to");
  addTagged(m, @"Start of text", @selector(goTo:), nil, 0);
  addTagged(m, @"End of text", @selector(goTo:), nil, 1);
  addTagged(m, @"Start of page", @selector(goTo:), nil, 2);
  addTagged(m, @"Next page", @selector(goTo:), nil, 3);
  addTagged(m, @"Page...", @selector(goTo:), @"l", 4);
  addTagged(m, @"Start of paragraph", @selector(goTo:), nil, 5);
  addTagged(m, @"Next paragraph", @selector(goTo:), nil, 6);
  addTagged(m, @"Start of line", @selector(goTo:), nil, 7);
  addTagged(m, @"End of line", @selector(goTo:), nil, 8);
  addTagged(m, @"Next line", @selector(goTo:), nil, 9);
  addTagged(m, @"Start of word", @selector(goTo:), nil, 10);
  addTagged(m, @"Next word", @selector(goTo:), nil, 11);

  /* Windows */
  m = submenu(main, @"Windows");
  addItem(m, @"Arrange in Front", @selector(arrangeInFront:), nil);
  addItem(m, @"Miniaturize Window", @selector(performMiniaturize:), @"m");
  addItem(m, @"Close Window", @selector(performClose:), nil);
  [NSApp setWindowsMenu: m];

  addItem(main, @"Print...", @selector(printDocument:), @"p");

  m = submenu(main, @"Services");
  [NSApp setServicesMenu: m];

  addItem(main, @"Hide", @selector(hide:), @"h");
  addItem(main, @"Quit", @selector(terminate:), @"q");

  [NSApp setMainMenu: main];
}

/* ---------------------------------------------------------------- */
/* application delegate                                              */

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  [BLPreferences registerDefaults];
  [self buildMenus];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSDocumentController *dc = [NSDocumentController sharedDocumentController];

  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(prefsChanged:)
           name: BLPreferencesChangedNotification object: nil];
  [self prefsChanged: nil];

  if ([d boolForKey: @"BLOpenToolBox"])
    [[BLToolBox sharedToolBox] show];
  if ([d boolForKey: @"BLOpenInspector"])
    [[BLInspector sharedInspector] show];

#ifdef BL_SELFTEST
  if ([d boolForKey: @"BLSelfTest"])
    {
      extern void BLRunSelfTest(void);
      BLRunSelfTest();
      return;
    }
  if ([d boolForKey: @"BLFormatTest"])
    {
      extern void BLRunFormatTest(void);
      BLRunFormatTest();
      return;
    }
#endif
  if (!openedFile && [[dc documents] count] == 0)
    {
      NSString *start = [[d stringForKey: @"BLStartupDocument"]
                          stringByExpandingTildeInPath];
      if ([start length] && [[NSFileManager defaultManager]
                               fileExistsAtPath: start])
        [dc openDocumentWithContentsOfFile: start display: YES];
      else if ([d boolForKey: @"BLCreateNewDocument"])
        [dc newDocument: self];
    }
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)file
{
  openedFile = YES;
  return [[NSDocumentController sharedDocumentController]
           openDocumentWithContentsOfFile: file display: YES] != nil;
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)sender
{
  return NO;
}

/* the startup document is handled in applicationDidFinishLaunching: */
- (BOOL) applicationShouldOpenUntitledFile: (NSApplication *)app
{
  return NO;
}

/* ---------------------------------------------------------------- */
/* preferences / autosave                                            */

- (void) prefsChanged: (NSNotification *)n
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSEnumerator *e;
  BLDocument *doc;

  [autosaveTimer invalidate];
  autosaveTimer = nil;
  if ([d boolForKey: @"BLAutosave"])
    {
      int mins = [d integerForKey: @"BLAutosaveMinutes"];
      if (mins < 1)
        mins = 1;
      autosaveTimer = [NSTimer scheduledTimerWithTimeInterval: mins * 60.0
                                                       target: self
                                                     selector: @selector(autosave:)
                                                     userInfo: nil
                                                      repeats: YES];
    }
  /* page numbers on/off: redraw */
  e = [[[NSDocumentController sharedDocumentController] documents]
        objectEnumerator];
  while ((doc = [e nextObject]) != nil)
    if ([doc isKindOfClass: [BLDocument class]])
      [[doc pagesView] setNeedsDisplay: YES];
}

- (void) autosave: (NSTimer *)t
{
  NSEnumerator *e = [[[NSDocumentController sharedDocumentController]
                       documents] objectEnumerator];
  NSDocument *doc;
  while ((doc = [e nextObject]) != nil)
    if ([doc isDocumentEdited] && [doc fileName] != nil)
      [doc saveDocument: self];
}

/* ---------------------------------------------------------------- */
/* actions                                                           */

- (void) showPreferences: (id)sender
{
  [[BLPreferences sharedPreferences] show];
}

- (void) showToolBox: (id)sender
{
  [[BLToolBox sharedToolBox] show];
}

- (void) showInspector: (id)sender
{
  [[BLInspector sharedInspector] show];
}

- (void) showSymbols: (id)sender
{
  [[BLToolBox sharedToolBox] showSymbols: sender];
}

- (void) insertImageMenu: (id)sender
{
  [[BLToolBox sharedToolBox] insertImage: sender];
}

- (void) insertDateMenu: (id)sender
{
  [[BLToolBox sharedToolBox] insertDate: sender];
}

- (void) wordCount: (id)sender
{
  [[BLInspector sharedInspector] showTab: @"doc"];
}

- (void) showCharacterInspector: (id)sender
{
  [[BLInspector sharedInspector] showTab: @"char"];
}

- (void) showParagraphInspector: (id)sender
{
  [[BLInspector sharedInspector] showTab: @"para"];
}

- (void) showTabInspector: (id)sender
{
  [[BLInspector sharedInspector] showTab: @"tabs"];
}

- (void) showStyles: (id)sender
{
  [[BLPanels sharedPanels] showStyles: NO];
}

- (void) changeStyle: (id)sender
{
  [[BLPanels sharedPanels] showStyles: YES];
}

- (void) showDocumentLayout: (id)sender
{
  [[BLPanels sharedPanels] showDocumentLayout];
}

- (void) insertDateTime: (id)sender
{
  [[BLPanels sharedPanels] showDateTime];
}

- (void) insertPageNumber: (id)sender
{
  [[BLPanels sharedPanels] showPageNumber];
}

- (void) insertPageBreak: (id)sender
{
  [[BLDocument currentDocument] insertPageBreak];
}

- (void) insertTableMenu: (id)sender
{
  [[BLToolBox sharedToolBox] insertTable: sender];
}

- (void) changeIndent: (id)sender
{
  [[BLDocument currentDocument] modifyParagraphs: BLParaIndent
                                          amount: 36 * [sender tag]];
}

- (void) changeHanging: (id)sender
{
  [[BLDocument currentDocument] modifyParagraphs: BLParaHanging
                                          amount: 36 * [sender tag]];
}

- (void) toggleRulerDisplay: (id)sender
{
  [[BLDocument currentDocument] toggleRulerVisible];
}

- (void) toggleFormattingBar: (id)sender
{
  [[BLDocument currentDocument] toggleFormattingBar];
}

- (void) toggleHeaderFooter: (id)sender
{
  [[BLDocument currentDocument] toggleHeaderFooter];
}

- (void) showHeader: (id)sender
{
  [[BLPanels sharedPanels] showHeaderFooter: NO];
}

- (void) showFooter: (id)sender
{
  [[BLPanels sharedPanels] showHeaderFooter: YES];
}

- (void) toggleMarkers: (id)sender
{
  [[BLDocument currentDocument] toggleMarkers];
}

- (void) jumpToSelection: (id)sender
{
  BLDocument *d = [BLDocument currentDocument];
  [[d pagesView] scrollToCharacterRange: [[d textView] selectedRange]
                                 select: NO];
}

- (int) askPageNumber: (NSUInteger)pages
{
  NSPanel *p = [[[NSPanel alloc]
                  initWithContentRect: NSMakeRect(0, 0, 240, 90)
                            styleMask: NSTitledWindowMask
                              backing: NSBackingStoreBuffered
                                defer: YES] autorelease];
  NSTextField *f, *l;
  NSButton *ok, *cancel;
  int r;

  [p setTitle: @"Go to Page"];
  l = [[[NSTextField alloc] initWithFrame: NSMakeRect(10, 52, 150, 20)]
        autorelease];
  [l setStringValue: [NSString stringWithFormat: @"Page (1 - %lu):",
                               (unsigned long)pages]];
  [l setEditable: NO];
  [l setBezeled: NO];
  [l setDrawsBackground: NO];
  [[p contentView] addSubview: l];
  f = [[[NSTextField alloc] initWithFrame: NSMakeRect(160, 50, 66, 24)]
        autorelease];
  [[p contentView] addSubview: f];
  cancel = [[[NSButton alloc] initWithFrame: NSMakeRect(60, 10, 80, 26)]
             autorelease];
  [cancel setTitle: @"Cancel"];
  [cancel setTarget: NSApp];
  [cancel setAction: @selector(abortModal)];
  [[p contentView] addSubview: cancel];
  ok = [[[NSButton alloc] initWithFrame: NSMakeRect(148, 10, 80, 26)]
         autorelease];
  [ok setTitle: @"Go"];
  [ok setKeyEquivalent: @"\r"];
  [ok setTarget: NSApp];
  [ok setAction: @selector(stopModal)];
  [[p contentView] addSubview: ok];
  [p center];
  [p makeFirstResponder: f];
  r = [NSApp runModalForWindow: p];
  [p orderOut: nil];
  return r == NSRunStoppedResponse ? [f intValue] : 0;
}

- (void) goTo: (id)sender
{
  BLDocument *d = [BLDocument currentDocument];
  NSTextView *tv = [d textView];
  BLPagesView *pv = [d pagesView];
  NSTextStorage *ts = [d textStorage];
  NSString *s = [ts string];
  NSLayoutManager *lm = [tv layoutManager];
  NSUInteger len = [s length], loc, page;
  NSRange sel, r;

  if (tv == nil)
    {
      NSBeep();
      return;
    }
  sel = [tv selectedRange];
  loc = sel.location;
  page = [pv pageOfCharacter: loc];
  switch ([sender tag])
    {
    case 0: loc = 0; break;
    case 1: loc = len; break;
    case 2: loc = [pv characterRangeOfPage: page].location; break;
    case 3:
      loc = page + 1 < [pv pageCount]
        ? [pv characterRangeOfPage: page + 1].location : len;
      break;
    case 4:
      {
        int p = [self askPageNumber: [pv pageCount]];
        if (p < 1)
          return;
        if (p > (int)[pv pageCount])
          p = [pv pageCount];
        loc = [pv characterRangeOfPage: p - 1].location;
        [d goToCharacter: loc];
        [pv scrollToPage: p - 1];
        return;
      }
    case 5: loc = [s paragraphRangeForRange: NSMakeRange(loc, 0)].location;
      break;
    case 6: loc = NSMaxRange([s paragraphRangeForRange: NSMakeRange(loc, 0)]);
      break;
    case 7: case 8: case 9:
      if (len == 0)
        break;
      {
        NSUInteger g = [lm glyphRangeForCharacterRange:
                             NSMakeRange(MIN(loc, len - 1), 1)
                                  actualCharacterRange: NULL].location;
        NSRange lg;
        [lm lineFragmentRectForGlyphAtIndex: g effectiveRange: &lg];
        r = [lm characterRangeForGlyphRange: lg actualGlyphRange: NULL];
        if ([sender tag] == 7)
          loc = r.location;
        else if ([sender tag] == 8)
          {
            loc = NSMaxRange(r);
            if (loc > r.location && loc <= len
                && [s characterAtIndex: loc - 1] == '\n')
              loc--;
          }
        else
          loc = NSMaxRange(r);
      }
      break;
    case 10:
      if (loc > 0)
        loc = [ts doubleClickAtIndex: loc - 1].location;
      break;
    case 11:
      loc = [ts nextWordFromIndex: loc forward: YES];
      break;
    }
  [d goToCharacter: loc];
}

- (void) applyStyleFromMenu: (id)sender
{
  BLDocument *d = [BLDocument currentDocument];
  if (d == nil)
    NSBeep();
  else
    [d applyStyleNamed: [sender title]];
}

- (void) zoomIn: (id)sender
{
  BLDocument *d = [BLDocument currentDocument];
  [d setZoom: [[d pagesView] zoom] * 1.25];
}

- (void) zoomOut: (id)sender
{
  BLDocument *d = [BLDocument currentDocument];
  [d setZoom: [[d pagesView] zoom] / 1.25];
}

- (void) zoomActual: (id)sender
{
  [[BLDocument currentDocument] setZoom: 1.0];
}

- (void) previousPageMenu: (id)sender
{
  BLPagesView *pv = [[BLDocument currentDocument] pagesView];
  NSUInteger p = [pv visiblePage];
  [pv scrollToPage: p ? p - 1 : 0];
}

- (void) nextPageMenu: (id)sender
{
  BLPagesView *pv = [[BLDocument currentDocument] pagesView];
  [pv scrollToPage: [pv visiblePage] + 1];
}

- (void) showHelp: (id)sender
{
  NSRunAlertPanel(@"BunchLetters Help",
    @"BunchLetters lays your text out on pages.\n\n"
    @"- Choose a paragraph style from the Style popup (or Format > Style).\n"
    @"- Insert adds page breaks, dates, live page numbers, images, tables\n"
    @"  and symbols; Insert > Tool Box has banners, stripes and rules.\n"
    @"- Format > Inspector edits paragraph spacing, indents, tabs, fonts and\n"
    @"  colours; Display > Statistics counts words and pages.\n"
    @"- Display > Show Header / Show Footer edit the running header and\n"
    @"  footer (#p page, #n pages, #d date, #t title).\n"
    @"- Go to moves the insertion point by text, page, paragraph, line, word.\n"
    @"- Use the Page field and arrows at the bottom to move between pages,\n"
    @"  and Zoom to change the magnification.\n"
    @"- Documents are saved as RTFD (with graphics), RTF or plain text.",
    @"OK", nil, nil);
}

- (BOOL) validateMenuItem: (id)item
{
  SEL a = [item action];
  BLDocument *d = [BLDocument currentDocument];

  if (a == @selector(toggleRulerDisplay:))
    {
      [item setTitle: d && ![d isRulerVisible] ? @"Show Ruler" : @"Hide Ruler"];
      return d != nil;
    }
  if (a == @selector(toggleFormattingBar:))
    {
      [item setTitle: d && ![d isFormattingBarVisible]
            ? @"Show Formatting Bar" : @"Hide Formatting Bar"];
      return d != nil;
    }
  if (a == @selector(toggleMarkers:))
    {
      [item setTitle: d && ![d areMarkersVisible]
            ? @"Show Markers" : @"Hide Markers"];
      return d != nil;
    }
  if (a == @selector(applyStyleFromMenu:) || a == @selector(zoomIn:)
      || a == @selector(zoomOut:) || a == @selector(zoomActual:)
      || a == @selector(previousPageMenu:) || a == @selector(nextPageMenu:)
      || a == @selector(insertImageMenu:) || a == @selector(insertDateMenu:)
      || a == @selector(insertPageBreak:) || a == @selector(goTo:)
      || a == @selector(changeIndent:) || a == @selector(changeHanging:)
      || a == @selector(toggleHeaderFooter:) || a == @selector(jumpToSelection:)
      || a == @selector(insertTableMenu:))
    return d != nil;
  return YES;
}

@end
