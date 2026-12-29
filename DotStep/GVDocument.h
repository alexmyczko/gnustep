/* GVDocument - a DOT source document with a live-rendered graph. */

#import <AppKit/AppKit.h>
#import "GVGraph.h"
#import "GVGraphView.h"
#import "GVRenderer.h"

extern NSString *GVDocumentGraphDidChangeNotification;
extern NSString *GVDocumentSelectionDidChangeNotification;

@interface GVDocument : NSDocument <GVGraphViewDelegate>
{
  NSString *pendingText;
  NSWindow *window;
  NSTextView *textView;
  NSScrollView *textScroll, *graphScroll, *msgScroll;
  GVGraphView *graphView;
  NSSplitView *hsplit, *vsplit;
  NSTextView *messages;
  NSPopUpButton *enginePopup, *modePopup;
  NSButton *autoCheck;
  NSTextField *argsField, *findField, *zoomField, *statusField, *cursorField;
  GVGraph *graph;
  GVRenderJob *job, *exportJob;
  NSString *exportPath, *exportFormat;
  NSTimer *renderTimer, *highlightTimer, *watchTimer;
  NSDate *fileDate;
  int errorLine;
  BOOL firstRender;
  BOOL colorInsertActive;
  NSRange colorRange;
  NSUInteger findIndex;
  float editorFontSize;
  BOOL keepLog;
  BOOL jobHadNotranslate;
}
- (void) setSourceText: (NSString *)s;
- (NSString *) sourceText;
- (GVGraph *) graph;
- (GVObject *) selection;
- (void) selectObject: (GVObject *)o;
- (NSString *) engine;

/* source editing (undoable) */
- (void) replaceRange: (NSRange)r withString: (NSString *)s;
- (void) setAttribute: (NSString *)attr value: (NSString *)val forObject: (GVObject *)o;
- (void) insertSnippet: (id)sender;

/* actions */
- (void) render: (id)sender;
- (void) toggleAutoRender: (id)sender;
- (void) selectEngine: (id)sender;
- (void) selectRenderMode: (id)sender;
- (void) zoomIn: (id)sender;
- (void) zoomOut: (id)sender;
- (void) zoomToFit: (id)sender;
- (void) actualSize: (id)sender;
- (void) toggleGrid: (id)sender;
- (void) exportGraph: (id)sender;
- (void) copyImage: (id)sender;
- (void) copySVG: (id)sender;
- (void) goToLine: (id)sender;
- (void) goToSource: (id)sender;
- (void) goToError: (id)sender;
- (void) showInGraph: (id)sender;
- (void) addNode: (id)sender;
- (void) deleteSelection: (id)sender;
- (void) runFilter: (id)sender;
- (void) runGvpr: (id)sender;
- (void) reindentSource: (id)sender;
- (void) insertColor: (id)sender;
- (void) biggerFont: (id)sender;
- (void) smallerFont: (id)sender;
- (void) findInGraph: (id)sender;
- (void) freezeLayout: (id)sender;
@end

/* Modal single/multi line text prompt; returns nil on cancel. */
NSString *GVRunPrompt(NSString *title, NSString *message, NSString *def, BOOL multiline);
