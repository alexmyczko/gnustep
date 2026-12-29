/* GPSelfTest - drives the document UI programmatically (build with
   "make SELFTEST=1", run with "-GPSelfTest YES"). Development aid only. */
#ifdef GP_SELFTEST
#import "GPDocument.h"
#import "GPModel.h"
#import "GPEngine.h"
#import "GPPlotView.h"
#import "AppController.h"

@interface GPDocument (SelfTestPrivate)
- (void) runConsoleCommand: (NSString *)c;
- (NSMutableDictionary *) panel;
- (void) loadPanel;
- (void) addBlock: (id)s;
- (void) plotBlock: (id)s;
- (void) runFit: (id)s;
- (void) addFitCurve: (id)s;
- (void) addPanel: (id)s;
- (void) writeToPath: (NSString *)p;
- (void) selectObject: (NSInteger)i;
- (void) showMultiplotPanel: (id)s;
@end

@implementation GPDocument (SelfTest)

- (void) selfTest: (id)arg
{
  static int step = 0;
  NSMutableDictionary *p = [self panel];
  NSLog(@"SELFTEST step %d", step);
  switch (step++)
    {
    case 0:
      [self runConsoleCommand: @"set title \"console test\"; plot cos(x) w lp pt 7 ps 0.5"];
      break;
    case 1:
      [self replot: nil];
      [self performSelector: @selector(zoomStep) withObject: nil afterDelay: 1];
      break;
    case 2:
      [tabs selectTabViewItemAtIndex: 1];
      [p setObject: @"Distance [m]" forKey: @"x.label"];
      [p setObject: @"1" forKey: @"x.grid"];
      [p setObject: @"1" forKey: @"y.grid"];
      [axisBinder reload];
      [self replot: nil];
      break;
    case 3:
      [tabs selectTabViewItemAtIndex: 2];
      [p setObject: @"Styled title" forKey: @"title"];
      [p setObject: @"bottom left" forKey: @"key.pos"];
      [p setObject: @"1" forKey: @"key.box"];
      [styleBinder reload];
      [self replot: nil];
      break;
    case 4:
      [tabs selectTabViewItemAtIndex: 3];
      [p setObject: @"splot" forKey: @"kind"];
      [p setObject: @"1" forKey: @"pm3d"];
      [p setObject: @"viridis" forKey: @"palette"];
      [p setObject: @"40" forKey: @"isosamples"];
      [[[p objectForKey: @"elements"] objectAtIndex: 0] setObject: @"sin(x)*cos(y)" forKey: @"expr"];
      [[[p objectForKey: @"elements"] objectAtIndex: 0] setObject: @"pm3d" forKey: @"style"];
      [self loadPanel];
      [self replot: nil];
      break;
    case 5:
      [self plotView: plotView rotateBy: NSMakeSize(-60, 20) finished: NO];
      [self plotView: plotView rotateBy: NSZeroSize finished: YES];
      break;
    case 6:
      [tabs selectTabViewItemAtIndex: 4];
      [p setObject: @"" forKey: @"kind"];
      [p setObject: @"" forKey: @"pm3d"];
      [[[p objectForKey: @"elements"] objectAtIndex: 0] setObject: @"sin(x)" forKey: @"expr"];
      [[[p objectForKey: @"elements"] objectAtIndex: 0] setObject: @"" forKey: @"style"];
      [[p objectForKey: @"objects"] addObject: GPNewObject(@"arrow")];
      [[p objectForKey: @"objects"] addObject: GPNewObject(@"rectangle")];
      [self loadPanel];
      {
        NSMutableDictionary *o = GPNewObject(@"label");
        [o setObject: @"Peak" forKey: @"text"];
        [o setObject: @"first 1.57, first 1.05" forKey: @"pos1"];
        [o setObject: @"center" forKey: @"align"];
        [[p objectForKey: @"objects"] addObject: o];
      }
      [self loadPanel];
      [self selectObject: 2];
      [self replot: nil];
      break;
    case 7:
      [tabs selectTabViewItemAtIndex: 5];
      [self addBlock: nil];
      [self plotBlock: nil];
      [tabs selectTabViewItemAtIndex: 5];
      break;
    case 8:
      [tabs selectTabViewItemAtIndex: 6];
      [doc setObject: @"f(x) = a*x**2 + b" forKey: @"fit.func"];
      [doc setObject: @"a=1; b=1" forKey: @"fit.params"];
      [doc setObject: @"$data" forKey: @"fit.source"];
      [doc setObject: @"1:2" forKey: @"fit.using"];
      [doc setObject: @"a,b" forKey: @"fit.via"];
      [fitBinder reload];
      [self runFit: nil];
      [self performSelector: @selector(addFitCurve:) withObject: nil afterDelay: 1];
      [self performSelector: @selector(selectFitTab) withObject: nil afterDelay: 1.2];
      break;
    case 9:
      [tabs selectTabViewItemAtIndex: 7];
      [doc setObject: @"set grid" forKey: @"preamble"];
      [scriptBinder reload];
      [self replot: nil];
      break;
    case 10:
      [tabs selectTabViewItemAtIndex: 0];
      [self addPanel: nil];
      [[self panel] setObject: @"Second" forKey: @"title"];
      [[self panel] setObject: @"1" forKey: @"y.log"];
      [self loadPanel];
      [self replot: nil];
      break;
    case 11:
      [self exportToFile: @"/tmp/gptest/exp.png" terminal: @"pngcairo" size: @"640,480"
                    font: @"Sans,10" options: @"enhanced"];
      [self exportToFile: @"/tmp/gptest/exp.svg" terminal: @"svg" size: @"640,480"
                    font: @"Sans,10" options: @""];
      [self exportToFile: @"/tmp/gptest/exp.pdf" terminal: @"pdfcairo" size: @"5in,3.5in"
                    font: @"Sans,10" options: @""];
      [self exportToFile: @"/tmp/gptest/exp.txt" terminal: @"dumb" size: @"80,25"
                    font: @"" options: @""];
      [self writeToPath: @"/tmp/gptest/selftest.gpproj"];
      break;
    case 12:
      [[NSApp delegate] showHelp: nil];
      break;
    case 13:
      [self showGeneratedScript: nil];
      [self showMultiplotPanel: nil];
      break;
    default:
      NSLog(@"SELFTEST done");
      return;
    }
  [self performSelector: @selector(selfTest:) withObject: nil afterDelay: 4];
}

- (void) selectFitTab
{
  [tabs selectTabViewItemAtIndex: 6];
}

- (void) zoomStep
{
  [self plotView: plotView zoomX: -2 : 2 y: -0.5 : 1];
}
@end
#endif
