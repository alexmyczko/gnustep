/* SSSelfTest - scripted test of the whole app.  Build with
 *   make selftest=yes
 * and run against the SANE "test" backend:
 *   SANE_CONFIG_DIR=/tmp/ss-sane ./ScanStep.app/ScanStep -SSSelfTest YES
 * (/tmp/ss-sane/dll.conf containing the line "test").
 * Add -SSSelfTestStay YES to keep the app open afterwards.
 */
#import <AppKit/AppKit.h>
#import "SSScanWindow.h"
#import "SSOptionsPanel.h"
#import "SSFilterPanel.h"
#import "SSOCRPanel.h"
#import "SSDocument.h"
#import "SSPage.h"
#import "SSImage.h"
#import "SSUnpaper.h"
#import "SSTask.h"
#import "SSOCR.h"
#import "SSLanguages.h"
#import "SSExport.h"
#include <unistd.h>
#include <ctype.h>

static int failures = 0, passes = 0;
static NSString *outDir = nil;

static void check(BOOL ok, NSString *name)
{
  if (ok) passes++; else failures++;
  NSLog(@"SELFTEST %@ %@", ok ? @"ok  " : @"FAIL", name);
}

static NSString *fileText(NSString *p)
{
  NSData *d = [NSData dataWithContentsOfFile: p];
  NSString *s = d ? [[[NSString alloc] initWithData: d encoding: NSISOLatin1StringEncoding]
                      autorelease] : nil;
  return s ? s : @"";
}

/* a page with known text, rendered in code */
static NSBitmapImageRep *textImage(NSString *text)
{
  NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(1400, 360)] autorelease];
  NSBitmapImageRep *r;
  NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont boldSystemFontOfSize: 96], NSFontAttributeName,
    [NSColor blackColor], NSForegroundColorAttributeName, nil];
  [img lockFocus];
  [[NSColor whiteColor] set];
  NSRectFill(NSMakeRect(0, 0, 1400, 360));
  [text drawAtPoint: NSMakePoint(60, 120) withAttributes: a];
  r = [[[NSBitmapImageRep alloc] initWithFocusedViewRect:
          NSMakeRect(0, 0, 1400, 360)] autorelease];
  [img unlockFocus];
  r = SSRepToGray(r);
  SSRepSetDPI(r, 300);
  return r;
}

@interface SSSelfTester : NSObject
{
  NSArray *steps;
  unsigned next;
  SEL waitFor;
  NSDate *deadline;
  SSDocument *doc;          /* document that receives the scans */
  NSUInteger pagesBefore;
  NSDictionary *upResult;
}
@end

@implementation SSSelfTester

- (void) run
{
  steps = [[NSArray alloc] initWithObjects:
    @"stepDevices", @"stepOptions", @"stepTestOptions", @"stepModeRes",
    @"stepPreview", @"stepScan", @"stepBatch",
    @"stepUnpaperArgs", @"stepUnpaperAllOptions", @"stepUnpaperNoMulti",
    @"stepUnpaperInsertBlank", @"stepUnpaperRun",
    @"stepUnpaperSplit", @"stepOCR", @"stepLanguages", @"stepExport",
    @"stepSaveOpen", @"stepUndo", @"stepPanels", @"stepDone", nil];
  outDir = [[NSTemporaryDirectory() stringByAppendingPathComponent:
               [NSString stringWithFormat: @"ScanStep-selftest-%d", getpid()]] retain];
  [[NSFileManager defaultManager] createDirectoryAtPath: outDir
                            withIntermediateDirectories: YES attributes: nil error: NULL];
  next = 0;
  [self performSelector: @selector(nextStep) withObject: nil afterDelay: 0.5];
}

/* wait until [self cond] is true (or 90 s), then continue */
- (void) waitUntil: (SEL)cond
{
  waitFor = cond;
  ASSIGN(deadline, [NSDate dateWithTimeIntervalSinceNow: 90]);
}

- (void) nextStep
{
  NSString *s;
  if (waitFor)
    {
      BOOL ok = ((BOOL (*)(id, SEL))[self methodForSelector: waitFor])(self, waitFor);
      if (!ok && [deadline timeIntervalSinceNow] > 0)
        {
          [self performSelector: @selector(nextStep) withObject: nil afterDelay: 0.2];
          return;
        }
      if (!ok)
        check(NO, [NSString stringWithFormat: @"timeout waiting for %@",
                            NSStringFromSelector(waitFor)]);
      waitFor = NULL;
    }
  if (next >= [steps count])
    return;
  s = [steps objectAtIndex: next++];
  NSLog(@"SELFTEST step %@", s);
  NS_DURING
    [self performSelector: NSSelectorFromString(s)];
  NS_HANDLER
    check(NO, [NSString stringWithFormat: @"%@ raised %@: %@", s,
               [localException name], [localException reason]]);
  NS_ENDHANDLER
  [self performSelector: @selector(nextStep) withObject: nil afterDelay: 0.1];
}

- (BOOL) scannerOpen { return [[SSScanWindow shared] scanner] != nil; }
- (BOOL) scanIdle { return ![[SSScanWindow shared] isBusy]; }
- (BOOL) docIdle { return ![doc isBusy]; }

/* ---------------------------------------------------------------- */

- (void) stepDevices
{
  [self waitUntil: @selector(scannerOpen)];
}

- (void) stepOptions
{
  SSScanWindow *w = [SSScanWindow shared];
  SSScanner *s = [w scanner];
  check([[w devices] count] >= 1, @"SANE lists a device");
  check(s != nil && [[s deviceName] hasPrefix: @"test"], @"test device opened");
  check([[s options] count] > 15, [NSString stringWithFormat: @"options enumerated (%lu)",
                                            (unsigned long)[[s options] count]]);
  check([[s groups] count] >= 3, [NSString stringWithFormat: @"option groups (%@)",
                                           [[s groups] componentsJoinedByString: @", "]]);
  check([s optionNamed: @"mode"] && [[s optionNamed: @"mode"] strings],
        @"mode is a string list");
  check([[s optionNamed: @"tl-x"] constraintType] == SANE_CONSTRAINT_RANGE,
        @"geometry has a range");
  [[SSOptionsPanel shared] setScanner: s];
  [[SSOptionsPanel shared] show: nil];
  [[SSOptionsPanel shared] rebuild];
  check([[SSOptionsPanel shared] controlCount] > 10,
        [NSString stringWithFormat: @"options panel built %d rows",
                  [[SSOptionsPanel shared] controlCount]]);
}

- (void) stepTestOptions
{
  SSScanner *s = [[SSScanWindow shared] scanner];
  int before, after;
  SSScanOption *o;
  NSString *err;
  [[NSUserDefaults standardUserDefaults] setBool: YES forKey: @"SSShowAdvancedOptions"];
  [[SSOptionsPanel shared] rebuild];
  before = [[SSOptionsPanel shared] controlCount];
  /* enabling the test options activates every SANE option type */
  err = [s setValue: [NSNumber numberWithBool: YES] named: @"enable-test-options"];
  check(err == nil, [NSString stringWithFormat: @"enable test options (%@)", err]);
  [[SSOptionsPanel shared] rebuild];
  after = [[SSOptionsPanel shared] controlCount];
  check(after >= before, [NSString stringWithFormat: @"panel rebuilt %d -> %d rows",
                                   before, after]);
  o = [s optionNamed: @"int-constraint-word-list"];
  check(o && [o isActive] && [[o words] count] > 3, @"word-list option active");
  if (o)
    {
      err = [s setValue: [NSNumber numberWithInt: 42] forOption: o];
      check(err == nil && [[s valueOfOption: o] intValue] == 42, @"set int word list = 42");
    }
  o = [s optionNamed: @"fixed-constraint-range"];
  if (o)
    {
      double want = [o min] + 2 * ([o quant] > 0 ? [o quant] : 1);
      [s setValue: [NSNumber numberWithDouble: want] forOption: o];
      check(fabs([[s valueOfOption: o] doubleValue] - want) < 0.01,
            [NSString stringWithFormat: @"set fixed range %g..%g step %g: want %g got %@",
                      [o min], [o max], [o quant], want, [s valueOfOption: o]]);
    }
  o = [s optionNamed: @"string-constraint-string-list"];
  if (o)
    {
      NSString *v = [[o strings] lastObject];
      [s setValue: v forOption: o];
      check([[s valueOfOption: o] isEqual: v], @"set string list");
    }
  o = [s optionNamed: @"int-constraint-array"];
  if (o)
    check([o count] > 1 && [[s valueOfOption: o] isKindOfClass: [NSArray class]],
          [NSString stringWithFormat: @"int array option (%d values)", [o count]]);
  [s setValue: [NSNumber numberWithBool: NO] named: @"enable-test-options"];
  [[NSUserDefaults standardUserDefaults] setBool: NO forKey: @"SSShowAdvancedOptions"];
  [[SSOptionsPanel shared] rebuild];
}

- (void) stepModeRes
{
  SSScanner *s = [[SSScanWindow shared] scanner];
  [s setValue: @"Color" named: @"mode"];
  [s setValue: [NSNumber numberWithInt: 100] named: @"resolution"];
  [s setValue: @"Color pattern" named: @"test-picture"];
  [s setValue: @"Flatbed" named: @"source"];
  check([[s valueNamed: @"mode"] isEqual: @"Color"], @"mode = Color");
  check([[s valueNamed: @"resolution"] intValue] == 100, @"resolution = 100");
  [[SSScanWindow shared] setArea: NSMakeRect(10, 10, 80, 100)];
  {
    NSRect a = [[SSScanWindow shared] area];
    check(fabs(a.origin.x - 10) < 1.1 && fabs(a.size.width - 80) < 1.1
          && fabs(a.size.height - 100) < 1.1,
          [NSString stringWithFormat: @"area set (%@)", NSStringFromRect(a)]);
  }
}

- (void) stepPreview
{
  [[SSScanWindow shared] preview: nil];
  [self waitUntil: @selector(scanIdle)];
}

- (void) stepScan
{
  SSScanner *s = [[SSScanWindow shared] scanner];
  NSRect a = [[SSScanWindow shared] area];
  check([[SSScanWindow shared] previewImage] != nil, @"preview image shown");
  check(fabs(a.size.width - 80) < 1.1, @"area restored after preview");
  check([[s valueNamed: @"resolution"] intValue] == 100, @"resolution restored after preview");
  doc = [[[NSDocumentController sharedDocumentController] documents] lastObject];
  pagesBefore = [[doc pages] count];
  [[SSScanWindow shared] setScanIntoNewDocument: NO];
  [[SSFilterPanel shared] setAutoRun: NO];
  [[SSOCRPanel shared] setAutoOCR: NO];
  [doc showWindows];
  [[doc window] makeKeyAndOrderFront: nil];
  [[SSScanWindow shared] scan: nil];
  [self waitUntil: @selector(scanIdle)];
}

- (void) stepBatch
{
  SSPage *p;
  SSScanner *s = [[SSScanWindow shared] scanner];
  check([[doc pages] count] == pagesBefore + 1, @"scan added one page");
  p = [[doc pages] lastObject];
  /* 80 x 100 mm at 100 dpi = 315 x 394 px */
  check(abs((int)[[p image] pixelsWide] - 315) <= 2 && abs((int)[[p image] pixelsHigh] - 394) <= 2,
        [NSString stringWithFormat: @"scan size %dx%d", (int)[[p image] pixelsWide],
                  (int)[[p image] pixelsHigh]]);
  check(SSRepIsColor([p image]) && [p dpi] == 100, @"color page at 100 dpi");
  pagesBefore = [[doc pages] count];
  [s setValue: @"Gray" named: @"mode"];
  [s setValue: [NSNumber numberWithInt: 50] named: @"resolution"];
  [s setValue: @"Automatic Document Feeder" named: @"source"];
  [[SSScanWindow shared] scanBatch: nil];
  [self waitUntil: @selector(scanIdle)];
}

- (void) stepUnpaperArgs
{
  NSDictionary *st = [NSDictionary dictionaryWithObjectsAndKeys:
    @"double", @"layout", @"1", @"no-blackfilter", @"1-2", @"no-blackfilter.range",
    @"1", @"no-deskew", @"0, 0, 10, 10; 20,20,30,30", @"pre-wipe",
    @"verbose", @"verbosity", @"-90", @"pre-rotate", @"1", @"no-multi-pages", nil];
  NSArray *a = [SSUnpaper argumentsForSettings: st];
  NSString *j = [a componentsJoinedByString: @" "];
  NSUInteger added = [[doc pages] count] - pagesBefore;
  /* the test backend's feeder is empty after 10 sheets */
  check(added >= 2, [NSString stringWithFormat: @"feeder batch added %lu pages",
                                (unsigned long)added]);
  check([j rangeOfString: @"--layout double"].location != NSNotFound, @"argv: layout");
  check([j rangeOfString: @"--no-blackfilter=1-2"].location != NSNotFound, @"argv: sheet range");
  check([a containsObject: @"--no-deskew"], @"argv: plain --no-deskew");
  check([j rangeOfString: @"--pre-wipe 0,0,10,10 --pre-wipe 20,20,30,30"].location
        != NSNotFound, @"argv: repeated option");
  check([a containsObject: @"-v"], @"argv: verbosity");
  check([j rangeOfString: @"--pre-rotate -90"].location != NSNotFound, @"argv: negative value");
  check([[SSUnpaper options] count] >= 85,
        [NSString stringWithFormat: @"%lu unpaper options",
                  (unsigned long)[[SSUnpaper options] count]]);
}

/* sample value for an option, from its hint */
static NSString *sample(SSUPOption *o)
{
  NSString *h = [o hint] ? [o hint] : @"";
  NSRange r = [h rangeOfString: @"default "];
  if ([o kind] == SSUPFlag || [o kind] == SSUPSheetOff)
    return @"1";
  if ([o kind] == SSUPEnum)
    return [[o values] lastObject];
  if (r.location != NSNotFound)
    {
      NSString *v = [[[h substringFromIndex: NSMaxRange(r)]
                       componentsSeparatedByString: @" "] objectAtIndex: 0];
      if ([v length] && ([v characterAtIndex: 0] == '-'
                         || isdigit([v characterAtIndex: 0])
                         || [v hasPrefix: @"left"]))
        return v;
    }
  if ([h rangeOfString: @"l,t,r,b"].location != NSNotFound) return @"0,0,10,10";
  if ([h rangeOfString: @"x1,y1"].location != NSNotFound) return @"0,0,150,250";
  if ([h rangeOfString: @"x,y"].location != NSNotFound) return @"100,150";
  if ([h rangeOfString: @"a4"].location != NSNotFound) return @"a5";
  if ([h rangeOfString: @"range"].location != NSNotFound) return @"1";
  if ([h rangeOfString: @"nr"].location != NSNotFound) return @"2";
  if ([h rangeOfString: @"left,right"].location != NSNotFound) return @"10";
  if ([h rangeOfString: @"vertical"].location != NSNotFound) return @"5,5";
  if ([h rangeOfString: @"h,v"].location != NSNotFound) return @"5,5";
  if ([h rangeOfString: @"factor"].location != NSNotFound) return @"1.0";
  if ([h rangeOfString: @"0..1"].location != NSNotFound) return @"0.5";
  return @"1";
}

- (void) stepUnpaperAllOptions
{
  /* every option alone, against the real unpaper binary */
  NSString *prog = [SSUnpaper program];
  NSString *dir = [outDir stringByAppendingPathComponent: @"upopts"];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSEnumerator *e = [[SSUnpaper options] objectEnumerator];
  SSUPOption *o;
  NSMutableArray *bad = [NSMutableArray array];
  NSBitmapImageRep *img = SSNewRep(300, 400, NO);
  int n = 0;
  memset([img bitmapData], 255, 300 * 400);
  memset([img bitmapData] + 300 * 100, 0, 300 * 10);   /* a black bar */
  check(prog != nil, @"unpaper found");
  if (prog == nil)
    return;
  [fm createDirectoryAtPath: dir withIntermediateDirectories: YES attributes: nil error: NULL];
  [SSPNMData(img) writeToFile: [dir stringByAppendingPathComponent: @"in001.pnm"]
                   atomically: NO];
  [SSPNMData(img) writeToFile: [dir stringByAppendingPathComponent: @"in002.pnm"]
                   atomically: NO];
  while ((o = [e nextObject]) != nil)
    {
      NSMutableDictionary *st = [NSMutableDictionary dictionary];
      NSMutableArray *args;
      int status = -1;
      NSString *outv;
      [st setObject: sample(o) forKey: [o key]];
      if ([[o key] isEqual: @"start-input"] || [[o key] isEqual: @"start-output"])
        [st setObject: @"1" forKey: [o key]];
      args = [NSMutableArray arrayWithArray: [SSUnpaper argumentsForSettings: st]];
      [args addObject: @"--overwrite"];
      if ([[o key] isEqual: @"no-multi-pages"])
        /* the app passes explicit file names in this mode */
        [args addObjectsFromArray: [NSArray arrayWithObjects:
          [dir stringByAppendingPathComponent: @"in001.pnm"],
          [dir stringByAppendingPathComponent: @"out001.pnm"], nil]];
      else
        {
          if ([[o key] isEqual: @"insert-blank"])
            /* the app always bounds a batch with blank insertion */
            [args addObjectsFromArray: [NSArray arrayWithObjects:
                                          @"--end-sheet", @"3", nil]];
          [args addObjectsFromArray: [NSArray arrayWithObjects:
            [dir stringByAppendingPathComponent: @"in%03d.pnm"],
            [dir stringByAppendingPathComponent: @"out%03d.pnm"], nil]];
        }
      outv = [SSTask runSync: prog args: args status: &status timeout: 15];
      n++;
      if (status != 0)
        [bad addObject: [NSString stringWithFormat: @"%@ (%@) -> %d: %@",
                                  [o key], [args componentsJoinedByString: @" "], status,
                                  [[outv componentsSeparatedByString: @"\n"] lastObject]]];
    }
  if ([bad count])
    NSLog(@"SELFTEST unpaper rejected: %@", bad);
  check([bad count] == 0, [NSString stringWithFormat: @"unpaper accepts all %d options (%lu failed)",
                                    n, (unsigned long)[bad count]]);
}

- (void) upDone: (NSDictionary *)r
{
  ASSIGN(upResult, r);
}

- (BOOL) upFinished { return upResult != nil; }

- (void) runUp: (NSDictionary *)st
{
  NSBitmapImageRep *img = SSNewRep(300, 400, NO);
  memset([img bitmapData], 255, 300 * 400);
  DESTROY(upResult);
  [SSUnpaper runOnImages: [NSArray arrayWithObjects: img, img, nil] dpi: 150
                settings: st target: self action: @selector(upDone:) context: nil];
  [self waitUntil: @selector(upFinished)];
}

- (void) stepUnpaperNoMulti
{
  [self runUp: [NSDictionary dictionaryWithObject: @"1" forKey: @"no-multi-pages"]];
}

- (void) stepUnpaperInsertBlank
{
  check([[upResult objectForKey: @"status"] intValue] == 0
        && [(NSArray *)[upResult objectForKey: @"images"] count] == 2,
        [NSString stringWithFormat: @"--no-multi-pages: 2 pages in, %lu out (%@)",
                  (unsigned long)[(NSArray *)[upResult objectForKey: @"images"] count],
                  [upResult objectForKey: @"status"]]);
  [self runUp: [NSDictionary dictionaryWithObject: @"2" forKey: @"insert-blank"]];
}

- (void) stepUnpaperRun
{
  check([[upResult objectForKey: @"status"] intValue] == 0
        && [(NSArray *)[upResult objectForKey: @"images"] count] == 3,
        [NSString stringWithFormat: @"--insert-blank 2: 2 pages in, %lu out, no hang",
                  (unsigned long)[(NSArray *)[upResult objectForKey: @"images"] count]]);
  [[SSFilterPanel shared] setSettings: [NSDictionary dictionary]];
  [doc selectPage: (int)pagesBefore - 1];      /* the color scan */
  [doc unpaperPage: nil];
  [self waitUntil: @selector(docIdle)];
}

- (void) stepUnpaperSplit
{
  SSPage *p = [doc currentPage];
  NSUInteger n;
  check([p processed] != nil, @"unpaper result stored as processed image");
  check([[p processed] pixelsWide] > 100, @"processed image has a size");
  n = [[doc pages] count];
  pagesBefore = n;
  /* double layout with two output pages turns one page into two */
  [[SSFilterPanel shared] setSettings: [NSDictionary dictionaryWithObjectsAndKeys:
                                          @"double", @"layout", @"2", @"output-pages", nil]];
  [doc unpaperPage: nil];
  [self waitUntil: @selector(docIdle)];
}

- (void) stepOCR
{
  SSPage *p;
  check([[doc pages] count] == pagesBefore + 1,
        [NSString stringWithFormat: @"split into two pages (%lu -> %lu)",
                  (unsigned long)pagesBefore, (unsigned long)[[doc pages] count]]);
  [[SSFilterPanel shared] setSettings: [NSDictionary dictionary]];
  p = [SSPage pageWithImage: textImage(@"SCANSTEP 1994") dpi: 300];
  [[SSOCRPanel shared] setLanguages: [NSArray arrayWithObject: @"eng"]];
  [doc addPages: [NSArray arrayWithObject: p]];
  [doc ocrPage: nil];
  [self waitUntil: @selector(docIdle)];
}

- (void) stepLanguages
{
  SSPage *p = [doc currentPage];
  NSString *t = [[p text] uppercaseString];
  NSArray *all;
  SSLanguage *l;
  check([t rangeOfString: @"SCANSTEP"].location != NSNotFound,
        [NSString stringWithFormat: @"OCR read \"%@\" (conf %d)",
                  [[p text] stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]], [p confidence]]);
  check([t rangeOfString: @"1994"].location != NSNotFound, @"OCR read the digits");
  check([[p hocr] rangeOfString: @"ocrx_word"].location != NSNotFound, @"hOCR produced");
  check([[SSLanguages installedCodes] containsObject: @"eng"], @"eng installed");
  all = [SSLanguages all];
  check([all count] > 100, [NSString stringWithFormat: @"%lu languages known from apt",
                                     (unsigned long)[all count]]);
  l = [SSLanguages languageForCode: @"deu"];
  check(l && [[l package] isEqual: @"tesseract-ocr-deu"] && [[l name] isEqual: @"German"],
        @"deu = German, tesseract-ocr-deu");
  l = [SSLanguages languageForCode: @"chi_sim_vert"];
  check(l != nil, @"chi_sim_vert mapped");
  l = [SSLanguages languageForCode: @"script/Latin"];
  check(l && [[l package] isEqual: @"tesseract-ocr-script-latn"], @"script/Latin mapped");
  if (![[SSLanguages languageForCode: @"deu"] isInstalled])
    {
      check([[SSLanguages aptCommandForCodes: [NSArray arrayWithObjects: @"eng", @"deu", nil]]
              isEqual: @"apt install tesseract-ocr-deu"], @"apt hint for missing deu");
      check([[SSOCR languageString: [NSDictionary dictionaryWithObject:
                [NSArray arrayWithObjects: @"eng", @"deu", nil] forKey: @"languages"]]
              isEqual: @"eng"], @"missing language skipped");
    }
}

- (void) stepExport
{
  NSArray *pages = [doc pages];
  NSArray *ocrPage = [NSArray arrayWithObject: [doc currentPage]];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSDictionary *o = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSNumber numberWithFloat: 80], SSExportWebPQuality,
    [NSNumber numberWithBool: YES], SSExportRTFDImages,
    @"Self Test", SSExportTitle,
    [[SSOCRPanel shared] settings], SSExportOCRSettings, nil];
  NSString *err, *p, *s;
  NSBitmapImageRep *r;
  NSAttributedString *as;

  p = [outDir stringByAppendingPathComponent: @"one.png"];
  err = [SSExport exportPages: ocrPage format: SSExportPNG toPath: p options: o];
  r = SSRepFromData([NSData dataWithContentsOfFile: p]);
  check(err == nil && r && [r pixelsWide] == 1400, @"PNG export");

  p = [outDir stringByAppendingPathComponent: @"all.png"];
  err = [SSExport exportPages: pages format: SSExportPNG toPath: p options: o];
  check(err == nil && [fm fileExistsAtPath: [outDir stringByAppendingPathComponent: @"all-001.png"]]
        && [fm fileExistsAtPath: [outDir stringByAppendingPathComponent:
              [NSString stringWithFormat: @"all-%03lu.png", (unsigned long)[pages count]]]],
        @"multi-page PNG export numbered");

  p = [outDir stringByAppendingPathComponent: @"one.webp"];
  err = [SSExport exportPages: ocrPage format: SSExportWebP toPath: p options: o];
  r = SSRepFromData([NSData dataWithContentsOfFile: p]);
  check(err == nil && r && [r pixelsWide] == 1400 && [r pixelsHigh] == 360, @"WebP export decodes");

  p = [outDir stringByAppendingPathComponent: @"image.pdf"];
  err = [SSExport exportPages: pages format: SSExportPDFImage toPath: p options: o];
  s = fileText(p);
  check(err == nil && [s hasPrefix: @"%PDF-1.4"]
        && [s rangeOfString: [NSString stringWithFormat: @"/Count %lu",
                                       (unsigned long)[pages count]]].location != NSNotFound
        && [s hasSuffix: @"%%EOF\n"], @"image PDF export");

  p = [outDir stringByAppendingPathComponent: @"search.pdf"];
  err = [SSExport exportPages: ocrPage format: SSExportPDFSearchable toPath: p options: o];
  s = fileText(p);
  check(err == nil && [s hasPrefix: @"%PDF"] && [s rangeOfString: @"/Font"].location != NSNotFound,
        [NSString stringWithFormat: @"searchable PDF export (%@)", err]);
  {
    NSString *pt = [SSTask findProgram: @"pdftotext"];
    if (pt)
      {
        int st;
        NSString *txt = [SSTask runSync: pt args: [NSArray arrayWithObjects: p, @"-", nil]
                                 status: &st];
        check([[txt uppercaseString] rangeOfString: @"SCANSTEP"].location != NSNotFound,
              @"searchable PDF has the text layer (pdftotext)");
      }
  }

  p = [outDir stringByAppendingPathComponent: @"text.txt"];
  err = [SSExport exportPages: pages format: SSExportText toPath: p options: o];
  s = [NSString stringWithContentsOfFile: p encoding: NSUTF8StringEncoding error: NULL];
  check(err == nil && [[s uppercaseString] rangeOfString: @"SCANSTEP"].location != NSNotFound
        && [[s componentsSeparatedByString: @"\f"] count] == [pages count], @"TXT export");

  p = [outDir stringByAppendingPathComponent: @"doc.rtfd"];
  err = [SSExport exportPages: [pages subarrayWithRange: NSMakeRange([pages count] - 2, 2)]
                       format: SSExportRTFD toPath: p options: o];
  check(err == nil && [fm fileExistsAtPath: [p stringByAppendingPathComponent: @"TXT.rtf"]]
        && [fm fileExistsAtPath: [p stringByAppendingPathComponent: @"page-002.png"]],
        @"RTFD export with images");
  as = [[[NSAttributedString alloc] initWithPath: p documentAttributes: NULL] autorelease];
  {
    BOOL att = NO;
    NSUInteger i;
    for (i = 0; i < [as length]; i++)
      if ([as attribute: NSAttachmentAttributeName atIndex: i effectiveRange: NULL])
        att = YES;
    check(as && att && [[[as string] uppercaseString] rangeOfString: @"SCANSTEP"].location
          != NSNotFound, @"RTFD reads back with text and attachment");
  }
}

- (void) stepSaveOpen
{
  NSString *p = [outDir stringByAppendingPathComponent: @"test.scanstep"];
  NSError *err = nil;
  BOOL ok;
  SSDocument *d2;
  SSPage *a, *b;
  ok = [doc saveToURL: [NSURL fileURLWithPath: p] ofType: @"ScanStep"
          forSaveOperation: NSSaveAsOperation error: &err];
  check(ok && [[NSFileManager defaultManager] fileExistsAtPath:
                 [p stringByAppendingPathComponent: @"Info.plist"]], @"save .scanstep bundle");
  d2 = [[[SSDocument alloc] init] autorelease];
  ok = [d2 readFromURL: [NSURL fileURLWithPath: p] ofType: @"ScanStep" error: &err];
  check(ok && [[d2 pages] count] == [[doc pages] count], @"reopen: same page count");
  a = [[doc pages] lastObject];
  b = [[d2 pages] lastObject];
  check([[a text] isEqual: [b text]] && [a dpi] == [b dpi]
        && [[a image] pixelsWide] == [[b image] pixelsWide], @"reopen: text, dpi, size");
  a = [[doc pages] objectAtIndex: 0];
  b = [[d2 pages] objectAtIndex: 0];
  check(([a processed] != nil) == ([b processed] != nil), @"reopen: processed image kept");
}

- (void) stepUndo
{
  NSUInteger n = [[doc pages] count];
  [doc selectPage: 0];
  [doc deletePage: nil];
  check([[doc pages] count] == n - 1, @"delete page");
  [[doc undoManager] undo];
  check([[doc pages] count] == n, @"undo delete");
  [doc rotateRight: nil];
  {
    SSPage *p = [doc currentPage];
    NSBitmapImageRep *r = [p image];
    [[doc undoManager] undo];
    check([[[doc currentPage] image] pixelsWide] == [r pixelsHigh], @"rotate + undo");
  }
  [doc movePage: 0 to: 1];
  check([[doc pages] count] == n, @"move page");
}

- (void) stepPanels
{
  NSString *c;
  [[SSFilterPanel shared] setSettings: [NSDictionary dictionaryWithObjectsAndKeys:
                                          @"1", @"no-deskew", @"a4", @"sheet-size", nil]];
  [[SSFilterPanel shared] show: nil];
  [[SSOCRPanel shared] show: nil];
  c = [[SSFilterPanel shared] commandLine];
  check([c hasPrefix: @"unpaper "] && [c rangeOfString: @"--no-deskew"].location != NSNotFound
        && [c rangeOfString: @"--sheet-size a4"].location != NSNotFound, @"filter command line");
  [[SSFilterPanel shared] setSettings: [NSDictionary dictionary]];
}

- (void) stepDone
{
  NSLog(@"SELFTEST done: %d passed, %d failed", passes, failures);
  if (![[NSUserDefaults standardUserDefaults] boolForKey: @"SSSelfTestStay"])
    {
      [[NSFileManager defaultManager] removeItemAtPath: outDir error: NULL];
      [[NSUserDefaults standardUserDefaults] synchronize];
      fflush(stderr);
      _exit(failures ? 1 : 0);
    }
}

@end

void SSRunSelfTest(void)
{
  [[SSSelfTester new] run];
}
