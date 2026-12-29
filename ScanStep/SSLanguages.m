#import "SSLanguages.h"
#import "SSTask.h"

NSString *SSLanguagesChangedNotification = @"SSLanguagesChanged";

@implementation SSLanguage
- (void) dealloc
{
  [code release];
  [name release];
  [package release];
  [super dealloc];
}
- (NSString *) code { return code; }
- (NSString *) name { return name ? name : code; }
- (NSString *) package { return package; }
- (BOOL) isInstalled { return installed; }
- (BOOL) isScript { return [code hasPrefix: @"script/"]; }
@end

static NSMutableArray *langs = nil;     /* SSLanguage */
static NSArray *aptLines = nil;         /* cached apt-cache output */
static BOOL querying = NO;

/* Debian script packages use ISO 15924 codes; tessdata uses names */
static NSString *scriptFile(NSString *iso)
{
  static NSDictionary *map = nil;
  if (map == nil)
    map = [[NSDictionary alloc] initWithObjectsAndKeys:
      @"Arabic", @"arab", @"Armenian", @"armn", @"Bengali", @"beng",
      @"Canadian_Aboriginal", @"cans", @"Cherokee", @"cher",
      @"Cyrillic", @"cyrl", @"Devanagari", @"deva", @"Ethiopic", @"ethi",
      @"Fraktur", @"frak", @"Georgian", @"geor", @"Greek", @"grek",
      @"Gujarati", @"gujr", @"Gurmukhi", @"guru", @"Hangul", @"hang",
      @"Hangul_vert", @"hang-vert", @"HanS", @"hans", @"HanS_vert", @"hans-vert",
      @"HanT", @"hant", @"HanT_vert", @"hant-vert", @"Hebrew", @"hebr",
      @"Japanese", @"jpan", @"Japanese_vert", @"jpan-vert", @"Khmer", @"khmr",
      @"Kannada", @"knda", @"Lao", @"laoo", @"Latin", @"latn",
      @"Malayalam", @"mlym", @"Myanmar", @"mymr", @"Oriya", @"orya",
      @"Sinhala", @"sinh", @"Syriac", @"syrc", @"Tamil", @"taml",
      @"Telugu", @"telu", @"Thaana", @"thaa", @"Thai", @"thai",
      @"Tibetan", @"tibt", @"Vietnamese", @"viet", nil];
  return [map objectForKey: iso];
}

/* installed first, then languages before scripts, then by name */
static NSInteger langOrder(id a, id b, void *ctx)
{
  SSLanguage *x = a, *y = b;
  if (x->installed != y->installed)
    return x->installed ? NSOrderedAscending : NSOrderedDescending;
  if ([x isScript] != [y isScript])
    return [x isScript] ? NSOrderedDescending : NSOrderedAscending;
  return [[x name] caseInsensitiveCompare: [y name]];
}

@implementation SSLanguages

+ (NSString *) tessdataDir
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSString *env = [[[NSProcessInfo processInfo] environment]
                    objectForKey: @"TESSDATA_PREFIX"];
  NSArray *cands = [NSArray arrayWithObjects:
    @"/usr/share/tesseract-ocr/5/tessdata",
    @"/usr/share/tesseract-ocr/4.00/tessdata",
    @"/usr/share/tessdata", nil];
  NSEnumerator *e;
  NSString *d;
  if ([env length])
    {
      if ([fm fileExistsAtPath: [env stringByAppendingPathComponent: @"tessdata"]])
        return [env stringByAppendingPathComponent: @"tessdata"];
      return env;
    }
  e = [cands objectEnumerator];
  while ((d = [e nextObject]) != nil)
    if ([fm fileExistsAtPath: d])
      return d;
  return [cands objectAtIndex: 0];
}

+ (NSArray *) installedCodes
{
  NSString *dir = [self tessdataDir];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e;
  NSString *f;
  e = [[fm contentsOfDirectoryAtPath: dir error: NULL] objectEnumerator];
  while ((f = [e nextObject]) != nil)
    if ([[f pathExtension] isEqual: @"traineddata"]
        && ![f isEqual: @"osd.traineddata"])
      [a addObject: [f stringByDeletingPathExtension]];
  e = [[fm contentsOfDirectoryAtPath: [dir stringByAppendingPathComponent: @"script"]
                               error: NULL] objectEnumerator];
  while ((f = [e nextObject]) != nil)
    if ([[f pathExtension] isEqual: @"traineddata"])
      [a addObject: [@"script/" stringByAppendingString:
                       [f stringByDeletingPathExtension]]];
  [a sortUsingSelector: @selector(compare:)];
  return a;
}

+ (void) rebuild
{
  NSArray *inst = [self installedCodes];
  NSMutableSet *seen = [NSMutableSet set];
  NSEnumerator *e = [aptLines objectEnumerator];
  NSString *line;
  NSMutableArray *a = [NSMutableArray array];

  while ((line = [e nextObject]) != nil)
    {
      NSRange dash = [line rangeOfString: @" - "];
      NSString *pkg, *desc, *suffix, *code, *nm;
      SSLanguage *l;
      if (dash.location == NSNotFound)
        continue;
      pkg = [line substringToIndex: dash.location];
      desc = [line substringFromIndex: NSMaxRange(dash)];
      if (![pkg hasPrefix: @"tesseract-ocr-"])
        continue;
      suffix = [pkg substringFromIndex: 14];
      if ([suffix isEqual: @"all"] || [suffix isEqual: @"osd"]
          || [suffix isEqual: @"dev"] || [suffix hasSuffix: @"-dbg"])
        continue;
      if ([suffix hasPrefix: @"script-"])
        {
          NSString *iso = [suffix substringFromIndex: 7];
          NSString *f = scriptFile(iso);
          NSRange r = [desc rangeOfString: @"data for "];
          nm = r.location != NSNotFound
            ? [desc substringFromIndex: NSMaxRange(r)] : desc;
          if (f == nil)
            f = [[[nm stringByReplacingOccurrencesOfString: @" script" withString: @""]
                   componentsSeparatedByString: @" "] componentsJoinedByString: @"_"];
          code = [@"script/" stringByAppendingString: f];
        }
      else
        {
          NSRange r = [desc rangeOfString: @"files for "];
          code = [suffix stringByReplacingOccurrencesOfString: @"-" withString: @"_"];
          nm = r.location != NSNotFound
            ? [desc substringFromIndex: NSMaxRange(r)] : desc;
        }
      l = [[SSLanguage new] autorelease];
      l->code = [code retain];
      l->name = [nm retain];
      l->package = [pkg retain];
      l->installed = [inst containsObject: code];
      [seen addObject: code];
      [a addObject: l];
    }
  /* traineddata files not from a known package (user-installed) */
  e = [inst objectEnumerator];
  while ((line = [e nextObject]) != nil)
    if (![seen containsObject: line])
      {
        SSLanguage *l = [[SSLanguage new] autorelease];
        l->code = [line retain];
        l->name = [line retain];
        l->installed = YES;
        [a addObject: l];
      }
  [a sortUsingFunction: langOrder context: NULL];
  ASSIGN(langs, a);
}

+ (void) aptThread: (id)unused
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSString *apt = [SSTask findProgram: @"apt-cache"];
  NSString *outv = nil;
  int st = 0;
  if (apt)
    outv = [SSTask runSync: apt
                     args: [NSArray arrayWithObjects: @"search", @"--names-only",
                                    @"^tesseract-ocr-", nil]
                   status: &st];
  [self performSelectorOnMainThread: @selector(aptDone:)
                         withObject: outv ? outv : @""
                      waitUntilDone: NO];
  [pool release];
}

+ (void) aptDone: (NSString *)outv
{
  querying = NO;
  ASSIGN(aptLines, [outv componentsSeparatedByString: @"\n"]);
  [self rebuild];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: SSLanguagesChangedNotification object: nil];
}

+ (NSArray *) all
{
  if (langs == nil)
    {
      [self rebuild];        /* installed only, until apt answers */
      [self refresh];
    }
  return langs;
}

+ (void) refresh
{
  if (querying)
    return;
  querying = YES;
  [NSThread detachNewThreadSelector: @selector(aptThread:)
                           toTarget: self withObject: nil];
}

+ (SSLanguage *) languageForCode: (NSString *)c
{
  NSEnumerator *e = [[self all] objectEnumerator];
  SSLanguage *l;
  while ((l = [e nextObject]) != nil)
    if ([l->code isEqual: c])
      return l;
  return nil;
}

+ (NSString *) aptCommandForCodes: (NSArray *)codes
{
  NSMutableArray *pk = [NSMutableArray array];
  NSEnumerator *e = [codes objectEnumerator];
  NSString *c;
  while ((c = [e nextObject]) != nil)
    {
      SSLanguage *l = [self languageForCode: c];
      if ([l package] && ![l isInstalled])
        [pk addObject: [l package]];
    }
  if ([pk count] == 0)
    return nil;
  return [NSString stringWithFormat: @"apt install %@",
                   [pk componentsJoinedByString: @" "]];
}

@end
