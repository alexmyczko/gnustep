/* UMPrivilege - batches of privileged operations run by um-helper,
 * started directly (root), through sudo, pkexec, or "unshare -r" (for a
 * --prefix tree owned by the user). */
#import <Foundation/Foundation.h>

typedef enum {
  UMModeAuto = 0, UMModeDirect, UMModeSudo, UMModePkexec, UMModeUnshare
} UMMode;

@interface UMOp : NSObject
{
@public
  NSString *op;
  NSArray *args;
  NSData *data;
  BOOL secret;        /* data must not be shown */
}
+ (UMOp *) exec: (NSArray *)argv;
+ (UMOp *) exec: (NSArray *)argv input: (NSString *)text secret: (BOOL)secret;
+ (UMOp *) write: (NSString *)path text: (NSString *)text mode: (NSString *)octal;
+ (UMOp *) remove: (NSString *)path;
+ (UMOp *) cat: (NSString *)path;
+ (UMOp *) chmod: (NSString *)path mode: (NSString *)octal;
/* text nil = remove the file */
+ (UMOp *) userFile: (NSString *)user name: (NSString *)name text: (NSString *)text;
+ (UMOp *) readUserFile: (NSString *)user name: (NSString *)name;
+ (UMOp *) crontab: (NSString *)user text: (NSString *)text;
+ (UMOp *) readCrontab: (NSString *)user;
+ (UMOp *) du: (NSString *)user;
+ (UMOp *) quota: (NSString *)user;
/* exec argv, if any */
- (NSArray *) argv;
/* human readable, e.g. "useradd -m alice" or "write /etc/motd (3 lines)" */
- (NSString *) commandLine;
- (NSData *) encoded;
@end

@interface UMResult : NSObject
{
@public
  UMOp *op;
  int status;
  NSString *output;
}
@end

@interface UMPrivilege : NSObject
{
  NSString *helper;
  NSString *password;     /* sudo password, kept for this session only */
  UMMode mode;
  BOOL rememberPassword;
  id passwordProvider;    /* - (NSString *) askPassword: (NSString *)why */
}
+ (UMPrivilege *) shared;
- (void) setHelperPath: (NSString *)p;
- (NSString *) helperPath;
- (void) setMode: (UMMode)m;
- (UMMode) mode;
- (UMMode) effectiveMode;
- (NSString *) modeDescription;
- (void) setRememberPassword: (BOOL)flag;
- (void) setPasswordProvider: (id)p;
- (void) forgetPassword;
/* true if a batch can run without asking anything */
- (BOOL) canRunSilently;
/* run ops; returns one result per executed op.  *error is set (and the
 * result list may be short) if authentication or an op failed. */
- (NSArray *) run: (NSArray *)ops error: (NSString **)error;
/* convenience: contents of a privileged file/ op output, nil on failure */
- (NSString *) outputOf: (UMOp *)op error: (NSString **)error;
/* parse the helper's reply (exposed for the self-test) */
+ (NSArray *) parseReply: (NSData *)d ops: (NSArray *)ops;
@end
