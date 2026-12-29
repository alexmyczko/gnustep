/* AppController - application delegate: menus, documents, preferences
 * and the gnuplot help browser.
 */
#import <AppKit/AppKit.h>

@interface AppController : NSObject
{
  NSMutableArray *documents;
  NSPanel *prefsPanel;
  NSTextField *prefPath, *prefFont, *prefDir, *prefHelp;
  NSPopUpButton *prefTerm;
  NSButton *prefAuto;
  NSPanel *helpPanel;
  NSTextField *helpTopic;
  NSTextView *helpText;
  NSTask *helpTask;
  NSMutableData *helpData;
}
- (BOOL) openPath: (NSString *)p;
- (void) newDocument: (id)sender;
- (void) openDocument: (id)sender;
- (void) showPreferences: (id)sender;
- (void) showHelp: (id)sender;
- (void) showHelpTopic: (NSString *)topic;
@end
