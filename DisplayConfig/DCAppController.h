#import <AppKit/AppKit.h>
#import "DCLayoutView.h"
#import "DCColor.h"

@class DCBackend, DCOutput;

@interface DCAppController : NSObject <DCLayoutViewDelegate>
{
@public
  DCBackend *backend;
  NSArray *current;          /* as reported by the server */
  NSArray *pending;          /* being edited */
  NSArray *confirmSnapshot;  /* to revert to while confirming */
  NSMutableDictionary *hardware;   /* name -> DCHardware */
  NSMutableDictionary *modeCache;  /* name -> modes seen while it was on */
  NSString *queryError;

  NSWindow *window;
  DCLayoutView *layout;
  NSTextField *statusLabel;
  NSPopUpButton *outputPopup, *modePopup, *ratePopup, *rotationPopup,
    *flipPopup, *mirrorPopup;
  NSComboBox *scaleBox;
  NSTextField *posX, *posY, *infoLabel, *scaleLabel, *mirrorLabel;
  NSButton *enabledCheck, *primaryCheck, *vrrCheck;
  NSButton *applyButton, *revertButton, *identifyButton, *reloadButton;

  NSTextField *hwSource, *hwHint, *swMethod;
  NSSlider *hwBright, *hwContrast, *swBright, *swContrast, *swGamma, *swTemp;
  NSTextField *hwBrightVal, *hwContrastVal, *swBrightVal, *swContrastVal,
    *swGammaVal, *swTempVal;
  NSButton *swReset;

  NSPanel *confirmPanel;
  NSTextField *confirmLabel;
  NSTimer *confirmTimer;
  int confirmLeft;

  NSWindow *exportWindow;
  NSPopUpButton *exportFormat;
  NSTextView *exportText;

  NSMenu *profilesMenu, *backendMenu;
  NSMutableArray *identifyWindows;
  BOOL quiet;                /* command line: no alerts, no confirmation */
  BOOL noAlerts;             /* self-test: log alerts instead */
}
- (DCOutput *) selectedOutput;
- (void) reload: (id)sender;
- (void) apply: (id)sender;
- (void) revert: (id)sender;
- (void) refreshInspector;
- (void) setBackendKind: (NSString *)kind;
- (BOOL) applyOutputs: (NSArray *)outs confirm: (BOOL)confirm;
- (void) keepConfiguration: (id)sender;
- (void) revertConfiguration: (id)sender;
- (NSString *) exportText: (NSString *)format;
- (void) saveProfileNamed: (NSString *)name;
- (BOOL) loadProfileNamed: (NSString *)name;
- (void) showExport: (id)sender;
@end
