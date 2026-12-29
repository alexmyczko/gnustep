/* GPUtil - helpers to build panels in code, plus a tiny form binder that
 * maps controls onto keys of an NSMutableDictionary (all values are
 * stored as NSStrings so documents serialise as plain property lists).
 */
#import <AppKit/AppKit.h>

@interface GPFlippedView : NSView
@end

NSTextField *GPLabel(NSView *p, NSString *s, NSRect r);
NSTextField *GPSmallLabel(NSView *p, NSString *s, NSRect r);
NSTextField *GPField(NSView *p, NSString *s, NSRect r);
NSBox *GPBox(NSView *p, NSString *title, NSRect r);
NSButton *GPButton(NSView *p, NSString *title, NSRect r, id target, SEL action);
NSButton *GPSwitch(NSView *p, NSString *title, NSRect r, id target, SEL action);
NSPopUpButton *GPPopup(NSView *p, NSArray *items, NSRect r, id target, SEL action);
NSSlider *GPSlider(NSView *p, NSRect r, double min, double max, double val,
                   id target, SEL action);
NSColorWell *GPColorWell(NSView *p, NSRect r, id target, SEL action);

/* A scrolling text view; returns the text view, adds the scroll view to p. */
NSTextView *GPTextArea(NSView *p, NSRect r, BOOL editable, BOOL monospace);

/* A table inside a scroll view; columns are (identifier, title, width). */
NSTableView *GPTable(NSView *p, NSRect r, NSArray *columns, id dataSource);

/* Wraps a flipped content view of the given height into a scroll view. */
NSScrollView *GPScrollingPage(NSRect frame, float contentHeight,
                              GPFlippedView **content);

/* Colour conversion "#rrggbb" <-> NSColor */
NSString *GPHexFromColor(NSColor *c);
NSColor *GPColorFromHex(NSString *s);

/* String helpers */
BOOL GPBool(id v);               /* "1"/"YES"/NSNumber -> BOOL */
NSString *GPStr(id v);           /* nil-safe, trimmed */
NSString *GPQuote(NSString *s);  /* "text" for gnuplot, escapes " */
NSString *GPSQuote(NSString *s); /* 'text' for gnuplot file names */
void GPAlert(NSString *title, NSString *msg);
/* Ask for a line of text; returns nil on cancel. */
NSString *GPAskString(NSString *title, NSString *message, NSString *initial);

/* ------------------------------------------------------------------ */
/* Binder                                                             */

@class GPBinder;
@protocol GPBinderDelegate
- (void) binderDidChange: (GPBinder *)binder key: (NSString *)key;
@end

@interface GPBinder : NSObject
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
