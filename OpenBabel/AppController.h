/* AppController - main window of OpenBabel.app, a GNUstep front-end
   for Open Babel's obabel(1). */
#import <AppKit/AppKit.h>

@interface AppController : NSObject <NSTextFieldDelegate, NSTextViewDelegate>
{
  NSWindow *window;

  /* input */
  NSMatrix *sourceMatrix;          /* File / Text */
  NSTextField *inputPathField;
  NSButton *browseButton;
  NSPopUpButton *inputFormatPopUp;
  NSTextView *inputTextView;

  /* output */
  NSPopUpButton *outputFormatPopUp;
  NSButton *toFileCheck;
  NSTextField *outputPathField;
  NSButton *chooseButton;
  NSButton *splitCheck;

  /* options */
  NSMutableArray *optionChecks;    /* NSButton, tag = index in optionTable */
  NSButton *phCheck;
  NSTextField *phField;
  NSTextField *firstField, *lastField, *titleField, *smartsField;
  NSTextField *extraField;

  /* command / results */
  NSTextField *commandField;
  NSButton *runButton, *depictButton, *helpButton;
  NSTabView *tabView;
  NSTextView *outputTextView;
  NSTextView *messagesTextView;
  NSImageView *imageView;
  NSTextField *statusField;

  NSMutableArray *readFormats;     /* NSArray: code, description */
  NSMutableArray *writeFormats;
  NSData *lastOutput;
  NSString *lastOutputFormat;
  id currentJob;
  NSMutableArray *tempFiles;
}

- (void) openDocument: (id)sender;
- (void) browseInput: (id)sender;
- (void) chooseOutput: (id)sender;
- (void) saveOutput: (id)sender;
- (void) copyCommand: (id)sender;
- (void) run: (id)sender;
- (void) depict: (id)sender;
- (void) formatHelp: (id)sender;
- (void) stop: (id)sender;
- (void) optionsChanged: (id)sender;
@end
