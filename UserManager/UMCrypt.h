/* UMCrypt - password hashing (libxcrypt), generator, strength check */
#import <Foundation/Foundation.h>

/* list of { title, prefix } for the hash method popup; first entry is
 * "System default" with the prefix from login.defs ENCRYPT_METHOD */
NSArray *UMHashMethods(void);
NSString *UMHashPrefixForEncryptMethod(NSString *encryptMethod);
/* crypt(3) hash with a fresh salt; nil if the method is not supported */
NSString *UMHashPassword(NSString *password, NSString *prefix);
BOOL UMCheckPassword(NSString *password, NSString *hash);

typedef struct {
  int length;
  BOOL lower, upper, digits, symbols, unambiguous;
} UMPasswordRules;
NSString *UMGeneratePassword(UMPasswordRules rules);
/* words from /usr/share/dict/words joined by '-' (nil if none) */
NSString *UMGeneratePassphrase(int words);

/* 0 (very weak) .. 4 (strong); *bits = entropy estimate, *advice text */
int UMPasswordStrength(NSString *pw, NSArray *personal, double *bits,
                       NSString **advice);
