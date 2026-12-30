/* UMUI - small helpers to build windows in code.  All container views
 * are flipped (y grows downwards), so layouts read top to bottom. */
#import <AppKit/AppKit.h>

@interface UMFlippedView : NSView
@end

/* autoresizing shortcuts for flipped parents.  GNUstep applies the masks
   visually in a flipped superview: MinYMargin is the flexible margin below
   the view (it stays at the top), MaxYMargin the one above it. */
#define UM_STICK_TOP    (NSViewMinYMargin)
#define UM_STICK_BOTTOM (NSViewMaxYMargin)
#define UM_FILL        (NSViewWidthSizable | NSViewHeightSizable)

NSTextField *UMLabel(NSView *p, NSString *s, NSRect r);
NSTextField *UMBoldLabel(NSView *p, NSString *s, NSRect r);
NSTextField *UMSmallLabel(NSView *p, NSString *s, NSRect r);
/* wrapping multi-line label */
NSTextField *UMWrapLabel(NSView *p, NSString *s, NSRect r);
NSTextField *UMField(NSView *p, NSString *s, NSRect r);
NSSecureTextField *UMSecureField(NSView *p, NSRect r);
NSButton *UMButton(NSView *p, NSString *title, NSRect r, id target, SEL action);
NSButton *UMSwitch(NSView *p, NSString *title, NSRect r, id target, SEL action);
NSPopUpButton *UMPopup(NSView *p, NSArray *items, NSRect r, id target, SEL action);
NSBox *UMBox(NSView *p, NSString *title, NSRect r);
/* flipped content view of a box */
UMFlippedView *UMBoxContent(NSBox *b);
NSTextView *UMTextArea(NSView *p, NSRect r, BOOL editable, BOOL monospace);
/* table in a scroll view; columns: (identifier, title, width) triples */
NSTableView *UMTable(NSView *p, NSRect r, NSArray *columns, id dataSource);
/* a column with a checkbox cell */
void UMMakeCheckColumn(NSTableView *t, NSString *identifier);
/* a tab with a flipped view, returns the view */
UMFlippedView *UMAddTab(NSTabView *tv, NSString *ident, NSString *label);

/* self-test: no modal dialogs; alerts are logged, confirmations say yes */
extern BOOL UMNoDialogs;
extern NSString *UMLastAlert;
void UMAlert(NSString *title, NSString *msg);
BOOL UMConfirm(NSString *title, NSString *msg, NSString *ok);
/* modal password prompt; nil on cancel */
NSString *UMAskPassword(NSString *title, NSString *message);
/* modal one-line question; nil on cancel */
NSString *UMAskString(NSString *title, NSString *message, NSString *initial);
/* modal text display with a Close button */
void UMShowText(NSString *title, NSString *text);
/* shared fixed-pitch font */
NSFont *UMMonoFont(void);
