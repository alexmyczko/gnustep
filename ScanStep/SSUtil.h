/* SSUtil - helpers to build panels in code, plus a tiny form binder that
 * maps controls onto keys of an NSMutableDictionary (all values are
 * stored as NSStrings so documents serialise as plain property lists).
 */
#import <AppKit/AppKit.h>

@interface SSFlippedView : NSView
@end

NSTextField *SSLabel(NSView *p, NSString *s, NSRect r);
NSTextField *SSSmallLabel(NSView *p, NSString *s, NSRect r);
NSTextField *SSField(NSView *p, NSString *s, NSRect r);
NSBox *SSBox(NSView *p, NSString *title, NSRect r);
NSButton *SSButton(NSView *p, NSString *title, NSRect r, id target, SEL action);
NSButton *SSSwitch(NSView *p, NSString *title, NSRect r, id target, SEL action);
NSPopUpButton *SSPopup(NSView *p, NSArray *items, NSRect r, id target, SEL action);
NSSlider *SSSlider(NSView *p, NSRect r, double min, double max, double val,
                   id target, SEL action);
NSColorWell *SSColorWell(NSView *p, NSRect r, id target, SEL action);

/* A scrolling text view; returns the text view, adds the scroll view to p. */
NSTextView *SSTextArea(NSView *p, NSRect r, BOOL editable, BOOL monospace);

/* A table inside a scroll view; columns are (identifier, title, width). */
NSTableView *SSTable(NSView *p, NSRect r, NSArray *columns, id dataSource);

/* Wraps a flipped content view of the given height into a scroll view. */
NSScrollView *SSScrollingPage(NSRect frame, float contentHeight,
                              SSFlippedView **content);

/* Colour conversion "#rrggbb" <-> NSColor */
NSString *SSHexFromColor(NSColor *c);
NSColor *SSColorFromHex(NSString *s);

/* String helpers */
BOOL SSBool(id v);               /* "1"/"YES"/NSNumber -> BOOL */
NSString *SSStr(id v);           /* nil-safe, trimmed */
NSString *SSQuote(NSString *s);  /* "text" for the app, escapes " */
NSString *SSSQuote(NSString *s); /* 'text' for the app file names */
void SSAlert(NSString *title, NSString *msg);
/* Ask for a line of text; returns nil on cancel. */
NSString *SSAskString(NSString *title, NSString *message, NSString *initial);

/* ------------------------------------------------------------------ */
/* Binder                                                             */

@class SSBinder;
@protocol SSBinderDelegate
- (void) binderDidChange: (SSBinder *)binder key: (NSString *)key;
@end

@interface SSBinder : NSObject
{
  NSMutableArray *controls;
  NSMutableArray *keys;
  NSMutableDictionary *dict;   /* not retained, owned by the document */
  NSString *prefix;
  id delegate;
  BOOL loading;
}
- (id) initWithDelegate: (id)d;
/* Bind a control. The binder becomes target/delegate of the control.
   Supported: NSTextField, NSButton (switch), NSPopUpButton, NSSlider,
   NSColorWell, NSTextView. */
- (id) bind: (id)control key: (NSString *)key;
- (void) setDictionary: (NSMutableDictionary *)d prefix: (NSString *)p;
- (NSMutableDictionary *) dictionary;
- (NSString *) prefix;
- (void) reload;
- (void) setEnabled: (BOOL)flag;
- (id) controlForKey: (NSString *)key;
@end
