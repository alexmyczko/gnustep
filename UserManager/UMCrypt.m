#import "UMCrypt.h"
#include <crypt.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <sys/random.h>

NSArray *UMHashMethods(void)
{
  static NSArray *m = nil;
  if (m == nil)
    m = [[NSArray alloc] initWithObjects:
      [NSArray arrayWithObjects: @"System default (login.defs)", @"", nil],
      [NSArray arrayWithObjects: @"yescrypt", @"$y$", nil],
      [NSArray arrayWithObjects: @"gost-yescrypt", @"$gy$", nil],
      [NSArray arrayWithObjects: @"scrypt", @"$7$", nil],
      [NSArray arrayWithObjects: @"bcrypt (Blowfish)", @"$2b$", nil],
      [NSArray arrayWithObjects: @"SHA-512", @"$6$", nil],
      [NSArray arrayWithObjects: @"SHA-256", @"$5$", nil],
      [NSArray arrayWithObjects: @"MD5 (legacy, weak)", @"$1$", nil],
      nil];
  return m;
}

NSString *UMHashPrefixForEncryptMethod(NSString *m)
{
  m = [m uppercaseString];
  if ([m isEqualToString: @"SHA512"]) return @"$6$";
  if ([m isEqualToString: @"SHA256"]) return @"$5$";
  if ([m isEqualToString: @"MD5"]) return @"$1$";
  if ([m isEqualToString: @"BCRYPT"]) return @"$2b$";
  if ([m isEqualToString: @"GOST_YESCRYPT"]) return @"$gy$";
  return @"$y$";   /* YESCRYPT, Debian's default, also for DES/unknown */
}

NSString *UMHashPassword(NSString *password, NSString *prefix)
{
  char salt[CRYPT_GENSALT_OUTPUT_SIZE];
  struct crypt_data *cd;
  NSString *res = nil;
  if (password == nil)
    return nil;
  if ([prefix length] == 0)
    prefix = @"$y$";
  if (crypt_gensalt_rn([prefix UTF8String], 0, NULL, 0, salt, sizeof salt) == NULL)
    return nil;
  cd = calloc(1, sizeof *cd);
  if (crypt_r([password UTF8String], salt, cd) && cd->output[0] != '*')
    res = [NSString stringWithUTF8String: cd->output];
  explicit_bzero(cd, sizeof *cd);
  free(cd);
  return res;
}

BOOL UMCheckPassword(NSString *password, NSString *hash)
{
  struct crypt_data *cd;
  BOOL ok = NO;
  if ([hash length] < 2)
    return NO;
  cd = calloc(1, sizeof *cd);
  if (crypt_r([password UTF8String], [hash UTF8String], cd))
    ok = strcmp(cd->output, [hash UTF8String]) == 0;
  explicit_bzero(cd, sizeof *cd);
  free(cd);
  return ok;
}

static uint32_t rnd(uint32_t n)
{
  /* unbiased random number below n */
  uint32_t x, lim = UINT32_MAX - UINT32_MAX % n;
  do
    {
      if (getrandom(&x, sizeof x, 0) != sizeof x)
        x = (uint32_t)random();
    }
  while (x >= lim);
  return x % n;
}

NSString *UMGeneratePassword(UMPasswordRules r)
{
  const char *lo = "abcdefghijklmnopqrstuvwxyz", *up = "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
    *dg = "0123456789", *sy = "!#$%&()*+,-./:;<=>?@[]^_{}~";
  const char *sets[4];
  char pool[256], pw[256];
  int ns = 0, i, n;
  if (!r.lower && !r.upper && !r.digits && !r.symbols)
    r.lower = r.upper = r.digits = YES;
  if (r.lower) sets[ns++] = lo;
  if (r.upper) sets[ns++] = up;
  if (r.digits) sets[ns++] = dg;
  if (r.symbols) sets[ns++] = sy;
  pool[0] = 0;
  for (i = 0; i < ns; i++)
    strcat(pool, sets[i]);
  if (r.unambiguous)
    {
      char *s, *d;
      for (s = d = pool; *s; s++)
        if (!strchr("Il1O0o|", *s))
          *d++ = *s;
      *d = 0;
    }
  n = r.length < 4 ? 4 : (r.length > 128 ? 128 : r.length);
  for (;;)
    {
      int have[4] = { 0, 0, 0, 0 }, ok = 1;
      for (i = 0; i < n; i++)
        pw[i] = pool[rnd(strlen(pool))];
      pw[n] = 0;
      /* one of each chosen class (when long enough) */
      for (i = 0; i < n; i++)
        {
          int k;
          for (k = 0; k < ns; k++)
            if (strchr(sets[k], pw[i]))
              have[k] = 1;
        }
      for (i = 0; i < ns && n >= ns; i++)
        ok &= have[i];
      if (ok)
        break;
    }
  return [NSString stringWithUTF8String: pw];
}

static NSArray *wordList(void)
{
  static NSArray *words = nil;
  if (words == nil)
    {
      NSString *s = [NSString stringWithContentsOfFile: @"/usr/share/dict/words"];
      NSMutableArray *a = [NSMutableArray array];
      NSEnumerator *e = [[s componentsSeparatedByString: @"\n"] objectEnumerator];
      NSCharacterSet *lower = [NSCharacterSet lowercaseLetterCharacterSet];
      NSString *w;
      while ((w = [e nextObject]) != nil)
        if ([w length] >= 4 && [w length] <= 8
            && [[w stringByTrimmingCharactersInSet: lower] length] == 0
            && [w canBeConvertedToEncoding: NSASCIIStringEncoding])
          [a addObject: w];
      words = [a retain];
    }
  return words;
}

NSString *UMGeneratePassphrase(int n)
{
  NSArray *w = wordList();
  NSMutableArray *a = [NSMutableArray array];
  int i;
  if ([w count] < 1000)
    return nil;
  for (i = 0; i < n; i++)
    [a addObject: [w objectAtIndex: rnd([w count])]];
  return [a componentsJoinedByString: @"-"];
}

static BOOL isDictionaryWord(NSString *pw)
{
  static NSSet *set = nil;
  if (set == nil)
    {
      NSString *s = [NSString stringWithContentsOfFile: @"/usr/share/dict/words"];
      NSMutableSet *m = [NSMutableSet set];
      NSEnumerator *e = [[s componentsSeparatedByString: @"\n"] objectEnumerator];
      NSString *w;
      while ((w = [e nextObject]) != nil)
        if ([w length] >= 3)
          [m addObject: [w lowercaseString]];
      set = [m copy];
    }
  {
    /* strip trailing digits/symbols: "Password123!" -> "password" */
    NSString *core = [[pw lowercaseString] stringByTrimmingCharactersInSet:
      [[NSCharacterSet letterCharacterSet] invertedSet]];
    return [set containsObject: [pw lowercaseString]] || [set containsObject: core];
  }
}

int UMPasswordStrength(NSString *pw, NSArray *personal, double *bits,
                       NSString **advice)
{
  NSUInteger len = [pw length], i, pool = 0, distinct;
  BOOL lo = NO, up = NO, dg = NO, sy = NO, other = NO;
  NSMutableSet *chars = [NSMutableSet set];
  double b;
  int score;
  NSString *why = nil;
  NSEnumerator *e;
  NSString *p;

  for (i = 0; i < len; i++)
    {
      unichar c = [pw characterAtIndex: i];
      [chars addObject: [NSNumber numberWithInt: c]];
      if (c >= 'a' && c <= 'z') lo = YES;
      else if (c >= 'A' && c <= 'Z') up = YES;
      else if (c >= '0' && c <= '9') dg = YES;
      else if (c < 128) sy = YES;
      else other = YES;
    }
  pool = (lo ? 26 : 0) + (up ? 26 : 0) + (dg ? 10 : 0) + (sy ? 32 : 0)
    + (other ? 100 : 0);
  distinct = [chars count];
  b = len && pool ? len * log2((double)pool) : 0;
  /* repeated characters add little */
  if (len && distinct < len)
    b *= 0.5 + 0.5 * (double)distinct / len;
  if (len == 0)
    why = @"No password.";
  e = [personal objectEnumerator];
  while (why == nil && (p = [e nextObject]) != nil)
    if ([p length] >= 3
        && [[pw lowercaseString] rangeOfString: [p lowercaseString]].location != NSNotFound)
      {
        b = MIN(b, 20);
        why = [NSString stringWithFormat: @"It contains \"%@\".", p];
      }
  if (why == nil && isDictionaryWord(pw))
    {
      b = MIN(b, 16);
      why = @"It is a dictionary word.";
    }
  if (b < 28) score = 0;
  else if (b < 36) score = 1;
  else if (b < 60) score = 2;
  else if (b < 80) score = 3;
  else score = 4;
  if (why == nil)
    {
      if (len < 8)
        why = @"Use at least 8 characters, better 12 or more.";
      else if (score < 3)
        why = @"Make it longer or mix letters, digits and symbols.";
      else
        why = score == 4 ? @"Strong." : @"Good.";
    }
  if (bits)
    *bits = b;
  if (advice)
    *advice = why;
  return score;
}
