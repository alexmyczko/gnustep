/* GPDocument - one plot document: window, editors, preview, console and
 * its own gnuplot session.
 */
#import <AppKit/AppKit.h>
#import "GPUtil.h"

@class GPEngine, GPPlotView;

@interface GPDocument : NSObject
{
  NSMutableDictionary *doc;
  NSString *path;
  NSString *sourcePath;  /* file this document was created from */
  BOOL dirty;
  NSMutableDictionary *zoom;
  NSTimer *replotTimer;
  GPEngine *engine;

  NSWindow *window;
  NSView *rootView;
  GPPlotView *plotView;
  NSTextField *readout;
  NSTextField *statusField;
  NSTextView *console;
  NSTextField *commandField;
  NSMutableArray *history;
  NSInteger historyPos;

  NSButton *autoSwitch;
  NSPopUpButton *panelPopup;
  NSButton *mpSwitch;
  NSTabView *tabs;

  /* binders */
  GPBinder *plotBinder, *axisBinder, *styleBinder, *threeDBinder;
  GPBinder *elementBinder, *objectBinder, *blockBinder;
  GPBinder *fitBinder, *scriptBinder, *mpBinder;

  NSPopUpButton *axisPopup;
  NSTableView *elementTable, *objectTable, *blockTable;
  NSMutableArray *dataOnlyControls;
  NSTextField *exprLabel;
  NSTextField *pos1Label, *pos2Label, *angleLabel;
  NSTextView *fitResults;

  NSPanel *mpPanel;
  NSPanel *exportPanel;
  NSPopUpButton *exportTerm;
  NSTextField *exportSize, *exportFont, *exportOpts;
  NSPanel *scriptPanel;
  NSTextView *scriptView;

  NSSize rotAccum;
}

- (id) initWithPath: (NSString *)p;
- (NSWindow *) window;
- (NSString *) path;
- (NSString *) sourcePath;
- (BOOL) isDirty;
- (BOOL) loadFile: (NSString *)p;
- (void) replot: (id)sender;
- (void) applyPreferences;

/* menu actions */
- (void) saveDocument: (id)sender;
- (void) saveDocumentAs: (id)sender;
- (void) exportPlot: (id)sender;
- (void) exportToFile: (NSString *)file terminal: (NSString *)term size: (NSString *)size
                 font: (NSString *)font options: (NSString *)opts;
- (void) saveGeneratedScript: (id)sender;
- (void) printPlot: (id)sender;
- (void) unzoom: (id)sender;
- (void) keepZoom: (id)sender;
- (void) toggleAuto: (id)sender;
- (void) showGeneratedScript: (id)sender;
- (void) openInGnuplotWindow: (id)sender;
- (void) restartGnuplot: (id)sender;
- (void) interruptGnuplot: (id)sender;
- (void) clearConsole: (id)sender;
@end
