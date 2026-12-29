/* W3Document.h - one browser/editor tab, and the window that holds tabs */
#import <AppKit/AppKit.h>
#include "WebHost.h"

@class W3HostView, W3Window;

@interface W3Document : NSObject
{
  W3Window     *window;        /* not retained: the window owns its tabs */
  NSTabViewItem *tabItem;      /* not retained: owned by the tab view */
  W3HostView   *host;
  NSString     *currentURI;
  NSString     *title;
  NSString     *status;
  NSString     *savePath;
  BOOL          webFocused;
  BOOL          closing;
}
+ (NSArray *) documents;
+ (W3Document *) keyDocument;          /* key window's selected tab, else any */
+ (W3Document *) documentForWindow: (NSWindow *)w;

/* Each of these opens a new tab in the key browser window, or a new
 * window if there is none. */
- (id) initWithAddress: (NSString *)address;
- (id) initRelatedTo: (W3Document *)other;    /* for target=_blank */
- (id) initBlank;                             /* "New file" */
/* Always open a new window. */
- (id) initInNewWindowWithAddress: (NSString *)address;

- (NSWindow *) window;
- (WHView *) webView;
- (NSString *) currentURI;
- (NSString *) title;
- (BOOL) isSelected;

- (void) loadAddress: (NSString *)address;
- (void) goBack;
- (void) goForward;
- (void) reload;
- (void) stop;
- (void) setEditable: (BOOL)flag;
- (BOOL) isEditable;
- (void) zoomBy: (double)factor;
- (void) resetZoom;
- (void) runJavaScript: (NSString *)script;
- (void) editingCommand: (NSString *)cmd;
- (void) saveDocument;
- (void) saveDocumentAs;
- (void) saveCopy;
- (void) print;
- (void) close;                    /* closes the tab (the window if last) */

/* focus juggling between GNUstep widgets and the embedded page */
- (void) focusWeb;
- (void) unfocusWeb;
- (BOOL) webFocused;
@end

@interface W3Window : NSWindow
{
  NSTabView   *tabView;
  NSTextField *addressField;
  NSTextField *statusField;
  NSButton    *backButton;
  NSButton    *forwardButton;
  BOOL         closing;
}
+ (NSArray *) browserWindows;
+ (W3Window *) keyBrowserWindow;
- (id) initBrowserWindow;
- (NSArray *) tabDocuments;
- (W3Document *) selectedDocument;
- (void) selectDocument: (W3Document *)d;
- (NSUInteger) numberOfTabs;
- (void) closeOtherTabs;
- (void) selectNextTab;
- (void) selectPreviousTab;
@end

/* Normalises what the user typed into a loadable URI string. */
NSString *W3NormalizeAddress(NSString *s);
