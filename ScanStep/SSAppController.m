#import "SSAppController.h"
#import "SSScanWindow.h"
#import "SSOptionsPanel.h"
#import "SSFilterPanel.h"
#import "SSOCRPanel.h"
#import "SSIcons.h"
#import "SSUnpaper.h"
#import "SSOCR.h"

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

@implementation SSAppController

- (void) buildMenus
{
  NSMenu *main = [[[NSMenu alloc] initWithTitle: @"ScanStep"] autorelease];
  NSMenu *m;
  NSMenuItem *it;

  m = submenu(main, @"Info");
  it = addItem(m, @"Info Panel...", @selector(showInfo:), nil);
  [it setTarget: self];

  m = submenu(main, @"Document");
  addItem(m, @"New", @selector(newDocument:), @"n");
  addItem(m, @"Open...", @selector(openDocument:), @"o");
  addItem(m, @"Save", @selector(saveDocument:), @"s");
  addItem(m, @"Save As...", @selector(saveDocumentAs:), @"S");
  addItem(m, @"Import Images...", @selector(importImage:), @"i");
  addItem(m, @"Export...", @selector(exportDocument:), @"e");
  addItem(m, @"Revert to Saved", @selector(revertDocumentToSaved:), nil);
  addItem(m, @"Close", @selector(performClose:), @"w");

  m = submenu(main, @"Edit");
  addItem(m, @"Undo", @selector(undo:), @"z");
  addItem(m, @"Redo", @selector(redo:), @"Z");
  addItem(m, @"Cut", @selector(cut:), @"x");
  addItem(m, @"Copy", @selector(copy:), @"c");
  addItem(m, @"Paste", @selector(paste:), @"v");
  addItem(m, @"Select All", @selector(selectAll:), @"a");

  m = submenu(main, @"Scan");
  it = addItem(m, @"Scanner Window...", @selector(showScanWindow:), @"1");
  [it setTarget: self];
  it = addItem(m, @"Scanner Options...", @selector(showOptions:), @"O");
  [it setTarget: self];
  it = addItem(m, @"Preview", @selector(previewScan:), @"p");
  [it setTarget: self];
  it = addItem(m, @"Scan", @selector(scan:), @"r");
  [it setTarget: self];
  it = addItem(m, @"Scan All from Feeder", @selector(scanBatch:), @"R");
  [it setTarget: self];
  it = addItem(m, @"Stop Scanning", @selector(stopScan:), @".");
  [it setTarget: self];
  it = addItem(m, @"Find Scanners", @selector(refreshDevices:), nil);
  [it setTarget: self];

  m = submenu(main, @"Page");
  addItem(m, @"Previous Page", @selector(previousPage:), @"[");
  addItem(m, @"Next Page", @selector(nextPage:), @"]");
  addItem(m, @"Move Page Up", @selector(movePageUp:), @"{");
  addItem(m, @"Move Page Down", @selector(movePageDown:), @"}");
  addItem(m, @"Rotate Left", @selector(rotateLeft:), @"l");
  addItem(m, @"Rotate Right", @selector(rotateRight:), @"L");
  addItem(m, @"Resolution...", @selector(setPageDPI:), nil);
  addItem(m, @"Revert to Original", @selector(revertPageToOriginal:), nil);
  addItem(m, @"Delete Page", @selector(deletePage:), @"\b");

  m = submenu(main, @"Tools");
  it = addItem(m, @"Filter (unpaper)...", @selector(showFilter:), @"F");
  [it setTarget: self];
  addItem(m, @"Clean Up Page", @selector(unpaperPage:), @"u");
  addItem(m, @"Clean Up All Pages", @selector(unpaperAllPages:), @"U");
  addItem(m, @"Preview Clean Up", @selector(unpaperPreview:), nil);
  addItem(m, @"End Preview", @selector(endUnpaperPreview:), nil);
  it = addItem(m, @"Stop Clean Up", @selector(stopUnpaper:), nil);
  [it setTarget: self];
  it = addItem(m, @"OCR Settings...", @selector(showOCR:), @"T");
  [it setTarget: self];
  addItem(m, @"OCR Page", @selector(ocrPage:), @"t");
  addItem(m, @"OCR All Pages", @selector(ocrAllPages:), @"k");

  m = submenu(main, @"Windows");
  addItem(m, @"Arrange in Front", @selector(arrangeInFront:), nil);
  addItem(m, @"Miniaturize Window", @selector(performMiniaturize:), @"m");
  addItem(m, @"Close Window", @selector(performClose:), @"W");
  [NSApp setWindowsMenu: m];

  m = submenu(main, @"Services");
  [NSApp setServicesMenu: m];

  addItem(main, @"Hide", @selector(hide:), @"h");
  addItem(main, @"Quit", @selector(terminate:), @"q");
  [NSApp setMainMenu: main];
}

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSString *iconDir = [d stringForKey: @"SSWriteIcons"];
  if (iconDir)
    {
      /* "make icons": write the icon TIFFs and leave */
      BOOL ok = SSWriteIcons(iconDir);
      fprintf(stderr, "ScanStep: icons %s %s\n", ok ? "written to" : "FAILED for",
              [iconDir fileSystemRepresentation]);
      exit(ok ? 0 : 1);
    }
  [self buildMenus];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  [[SSScanWindow shared] show: nil];
  if ([[[NSDocumentController sharedDocumentController] documents] count] == 0)
    [[NSDocumentController sharedDocumentController] newDocument: nil];
#ifdef SS_SELFTEST
  if ([d boolForKey: @"SSSelfTest"])
    {
      extern void SSRunSelfTest(void);
      NSLog(@"SELFTEST starting");
      SSRunSelfTest();
    }
#endif
  (void)d;
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)file
{
  NSError *err = nil;
  id doc = [[NSDocumentController sharedDocumentController]
             openDocumentWithContentsOfURL: [NSURL fileURLWithPath: file]
                                   display: YES error: &err];
  return doc != nil;
}

- (BOOL) applicationShouldOpenUntitledFile: (NSApplication *)app
{
  return NO;
}

- (void) applicationWillTerminate: (NSNotification *)n
{
  NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [NSString stringWithFormat: @"ScanStep-%d",
              [[NSProcessInfo processInfo] processIdentifier]]];
  [[[SSScanWindow shared] scanner] close];
  [[NSFileManager defaultManager] removeItemAtPath: tmp error: NULL];
}

/* ------------------------------------------------------------------ */

- (void) showInfo: (id)sender
{
  NSString *up = [SSUnpaper version];
  NSDictionary *o = [NSDictionary dictionaryWithObjectsAndKeys:
    @"ScanStep", @"ApplicationName",
    SSAppIcon(), @"ApplicationIcon",
    @"1.0", @"ApplicationRelease",
    [NSString stringWithFormat:
       @"Scanning with SANE, page clean-up with %@,\nOCR with Tesseract %@.",
       up ? up : @"unpaper (not installed)", [SSOCR tesseractVersion]],
    @"ApplicationDescription",
    @"Free software", @"Copyright", nil];
  [NSApp orderFrontStandardInfoPanelWithOptions: o];
}

- (void) showScanWindow: (id)sender { [[SSScanWindow shared] show: sender]; }
- (void) showOptions: (id)sender
{
  [[SSOptionsPanel shared] setScanner: [[SSScanWindow shared] scanner]];
  [[SSOptionsPanel shared] show: sender];
}
- (void) showFilter: (id)sender { [[SSFilterPanel shared] show: sender]; }
- (void) showOCR: (id)sender { [[SSOCRPanel shared] show: sender]; }
- (void) previewScan: (id)sender { [[SSScanWindow shared] preview: sender]; }
- (void) scan: (id)sender { [[SSScanWindow shared] scan: sender]; }
- (void) scanBatch: (id)sender { [[SSScanWindow shared] scanBatch: sender]; }
- (void) stopScan: (id)sender { [[SSScanWindow shared] stop: sender]; }
- (void) refreshDevices: (id)sender { [[SSScanWindow shared] refreshDevices: sender]; }
- (void) stopUnpaper: (id)sender { [SSUnpaper cancel]; }

- (BOOL) validateMenuItem: (NSMenuItem *)it
{
  SEL a = [it action];
  SSScanWindow *w = [SSScanWindow shared];
  if (a == @selector(previewScan:) || a == @selector(scan:) || a == @selector(scanBatch:))
    return [w scanner] != nil && ![w isBusy];
  if (a == @selector(stopScan:))
    return [w isBusy];
  if (a == @selector(stopUnpaper:))
    return [SSUnpaper isRunning];
  if (a == @selector(showOptions:))
    return [w scanner] != nil;
  return YES;
}

@end
