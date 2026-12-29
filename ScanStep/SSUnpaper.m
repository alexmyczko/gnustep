#import "SSUnpaper.h"
#import "SSTask.h"
#import "SSImage.h"

@implementation SSUPOption
- (void) dealloc
{
  [key release];
  [title release];
  [values release];
  [hint release];
  [help release];
  [group release];
  [super dealloc];
}
- (NSString *) key { return key; }
- (NSString *) title { return title; }
- (SSUPKind) kind { return kind; }
- (NSArray *) values { return values; }
- (NSString *) hint { return hint; }
- (NSString *) help { return help; }
- (NSString *) group { return group; }
- (BOOL) repeatable { return repeatable; }
@end

/* The option table.  Fields: group, kind, key, title, values ("|"
 * separated, enums only), hint (format / default), help.  A leading '*'
 * on the key marks options that may be given several times. */
typedef struct {
  const char *group;
  SSUPKind kind;
  const char *key, *title, *values, *hint, *help;
} UPDef;

static const UPDef defs[] = {
  /* ---- sheet: layout, selection, page assembly, global settings */
  { "sheet", SSUPEnum, "layout", "Layout", "single|double|none", "default single",
    "Basic layout of the sheet: one page per sheet, two pages side by side, or no layout detection. Sets defaults for the mask scan points." },
  { "sheet", SSUPNumber, "start-sheet", "Start sheet", NULL, "default 1",
    "Number of the first sheet to process." },
  { "sheet", SSUPNumber, "end-sheet", "End sheet", NULL, "default: last",
    "Number of the last sheet to process." },
  { "sheet", SSUPText, "sheet", "Sheets", NULL, "range, e.g. 1-3,5",
    "Process only these sheets." },
  { "sheet", SSUPText, "exclude", "Exclude sheets", NULL, "range, e.g. 2,4-6",
    "Copy these sheets unchanged (skip all processing). An empty value excludes all sheets." },
  { "sheet", SSUPEnum, "input-pages", "Input pages", "1|2", "default 1",
    "Number of input pages per sheet. 2 combines two scans (e.g. 2 halves) into one sheet." },
  { "sheet", SSUPEnum, "output-pages", "Output pages", "1|2", "default 1",
    "Number of output pages per sheet. 2 splits a double-page sheet into two pages." },
  { "sheet", SSUPText, "sheet-size", "Sheet size", NULL, "w,h | a4, letter, ...",
    "Size of the virtual sheet the input is placed on. Size names: a5, a4, a3, letter, legal, append -landscape to rotate. Units: px, or cm/mm/in suffix." },
  { "sheet", SSUPEnum, "sheet-background", "Sheet background", "white|black", "default white",
    "Colour used to fill the sheet where the input does not cover it." },
  { "sheet", SSUPText, "no-processing", "No processing", NULL, "sheet range",
    "Do not process these sheets at all (pre/post rotation etc. still apply)." },
  { "sheet", SSUPNumber, "start-input", "Start input #", NULL, "default 1",
    "Number of the first input file (ScanStep numbers its pages from this value)." },
  { "sheet", SSUPNumber, "start-output", "Start output #", NULL, "default = start input",
    "Number of the first output file." },
  { "sheet", SSUPText, "insert-blank", "Insert blank", NULL, "nr[,nr...]",
    "Insert blank sheets at these sheet positions." },
  { "sheet", SSUPText, "replace-blank", "Replace with blank", NULL, "nr[,nr...]",
    "Replace these sheets with blank sheets." },
  { "sheet", SSUPNumber, "white-threshold", "White threshold", NULL, "0..1, default 0.9",
    "Brightness ratio above which a pixel counts as white." },
  { "sheet", SSUPNumber, "black-threshold", "Black threshold", NULL, "0..1, default 0.33",
    "Brightness ratio below which a pixel counts as black." },
  { "sheet", SSUPNumber, "dpi", "DPI", NULL, "default 300",
    "Resolution used to convert physical sizes (cm, mm, in) into pixels. Leave empty to use the page resolution." },
  { "sheet", SSUPEnum, "interpolate", "Interpolation", "nearest|linear|cubic", "default cubic",
    "Interpolation used for deskewing, zooming and stretching." },
  { "sheet", SSUPEnum, "type", "Output type", "pbm|pgm|ppm", "default: as input",
    "Output file type: black and white (pbm), grayscale (pgm) or colour (ppm)." },
  { "sheet", SSUPFlag, "no-multi-pages", "No multi pages", NULL, NULL,
    "Disable multi-page processing even if the file names contain a page counter." },
  { "sheet", SSUPFlag, "test-only", "Test only", NULL, NULL,
    "Do not write any output, only run the detection (see the log)." },
  { "sheet", SSUPEnum, "verbosity", "Messages", "quiet|verbose|very verbose", "default normal",
    "How much unpaper writes to the log." },

  /* ---- pre-processing */
  { "pre", SSUPEnum, "pre-rotate", "Pre rotate", "-90|90", NULL,
    "Rotate the sheet before processing (degrees)." },
  { "pre", SSUPEnum, "pre-mirror", "Pre mirror", "v|h|v,h", NULL,
    "Mirror the sheet vertically, horizontally or both before processing." },
  { "pre", SSUPText, "pre-shift", "Pre shift", NULL, "h,v",
    "Shift the sheet content by h, v pixels before processing (may be negative)." },
  { "*pre", SSUPText, "pre-wipe", "Pre wipe", NULL, "l,t,r,b ; ...",
    "Fill these areas with white before processing." },
  { "pre", SSUPText, "pre-border", "Pre border", NULL, "l,t,r,b",
    "Clear a border of the given widths before processing." },
  { "*pre", SSUPText, "pre-mask", "Pre mask", NULL, "x1,y1,x2,y2 ; ...",
    "Keep only these areas before processing (everything else is wiped)." },
  { "pre", SSUPText, "size", "Size", NULL, "w,h | a4, letter, ...",
    "Stretch the sheet to this size before processing, keeping the aspect ratio." },
  { "pre", SSUPText, "stretch", "Stretch", NULL, "w,h | a4, letter, ...",
    "Stretch the sheet to exactly this size before processing." },
  { "pre", SSUPNumber, "zoom", "Zoom", NULL, "factor, e.g. 0.5",
    "Zoom the sheet by this factor before processing." },

  /* ---- post-processing */
  { "post", SSUPEnum, "post-rotate", "Post rotate", "-90|90", NULL,
    "Rotate the sheet after processing (degrees)." },
  { "post", SSUPEnum, "post-mirror", "Post mirror", "v|h|v,h", NULL,
    "Mirror the sheet after processing." },
  { "post", SSUPText, "post-shift", "Post shift", NULL, "h,v",
    "Shift the sheet content by h, v pixels after processing." },
  { "*post", SSUPText, "post-wipe", "Post wipe", NULL, "l,t,r,b ; ...",
    "Fill these areas with white after processing." },
  { "post", SSUPText, "post-border", "Post border", NULL, "l,t,r,b",
    "Clear a border of the given widths after processing." },
  { "post", SSUPText, "post-size", "Post size", NULL, "w,h | a4, letter, ...",
    "Stretch the result to this size, keeping the aspect ratio." },
  { "post", SSUPText, "post-stretch", "Post stretch", NULL, "w,h | a4, letter, ...",
    "Stretch the result to exactly this size." },
  { "post", SSUPNumber, "post-zoom", "Post zoom", NULL, "factor",
    "Zoom the result by this factor." },

  /* ---- black filter */
  { "black", SSUPSheetOff, "no-blackfilter", "Disable black filter", NULL, "sheet range",
    "Do not remove large black areas (e.g. from the scanner lid or book edges)." },
  { "black", SSUPEnum, "blackfilter-scan-direction", "Scan direction", "v|h|v,h", "default h,v",
    "Directions in which the black filter scans for black bars." },
  { "black", SSUPText, "blackfilter-scan-size", "Scan size", NULL, "size | h,v; default 20,20",
    "Width of the virtual bar used to detect black areas." },
  { "black", SSUPText, "blackfilter-scan-depth", "Scan depth", NULL, "depth | h,v; default 500,500",
    "Depth of the virtual bar." },
  { "black", SSUPText, "blackfilter-scan-step", "Scan step", NULL, "step | h,v; default 5,5",
    "Step by which the bar moves." },
  { "black", SSUPNumber, "blackfilter-scan-threshold", "Threshold", NULL, "0..1, default 0.95",
    "Ratio of dark pixels above which an area counts as black." },
  { "*black", SSUPText, "blackfilter-scan-exclude", "Exclude areas", NULL, "l,t,r,b ; ...",
    "Areas the black filter leaves alone." },
  { "black", SSUPNumber, "blackfilter-intensity", "Intensity", NULL, "default 20",
    "Fill neighbouring dark pixels up to this distance." },

  /* ---- noise, blur and gray filters */
  { "filters", SSUPSheetOff, "no-noisefilter", "Disable noise filter", NULL, "sheet range",
    "Do not remove small dark specks." },
  { "filters", SSUPNumber, "noisefilter-intensity", "Noise intensity", NULL, "default 4",
    "Specks with at most this many pixels are removed." },
  { "filters", SSUPSheetOff, "no-blurfilter", "Disable blur filter", NULL, "sheet range",
    "Do not remove isolated sparse areas." },
  { "filters", SSUPText, "blurfilter-size", "Blur size", NULL, "size | h,v; default 100,100",
    "Size of the area the blur filter examines." },
  { "filters", SSUPText, "blurfilter-step", "Blur step", NULL, "step | h,v; default 50,50",
    "Step by which the blur area moves." },
  { "filters", SSUPNumber, "blurfilter-intensity", "Blur intensity", NULL, "ratio, default 0.01",
    "Areas with at most this ratio of dark pixels are cleared." },
  { "filters", SSUPSheetOff, "no-grayfilter", "Disable gray filter", NULL, "sheet range",
    "Do not remove areas that contain only light gray." },
  { "filters", SSUPText, "grayfilter-size", "Gray size", NULL, "size | h,v; default 50,50",
    "Size of the area the gray filter examines." },
  { "filters", SSUPText, "grayfilter-step", "Gray step", NULL, "step | h,v; default 20,20",
    "Step by which the gray area moves." },
  { "filters", SSUPNumber, "grayfilter-threshold", "Gray threshold", NULL, "ratio, default 0.5",
    "Areas whose darkest pixel is lighter than this are cleared." },

  /* ---- mask detection / centering */
  { "mask", SSUPSheetOff, "no-mask-scan", "Disable mask scan", NULL, "sheet range",
    "Do not detect the content area (the 'mask') of the page." },
  { "mask", SSUPSheetOff, "no-mask-center", "Disable mask centering", NULL, "sheet range",
    "Do not center the detected content on the page." },
  { "*mask", SSUPText, "mask-scan-point", "Scan points", NULL, "x,y ; ...",
    "Start points for the mask detection (default: page center, or both page centers for double layout)." },
  { "*mask", SSUPText, "mask", "Masks", NULL, "x1,y1,x2,y2 ; ...",
    "Use these masks instead of (or in addition to) detected ones." },
  { "mask", SSUPEnum, "mask-scan-direction", "Scan direction", "v|h|v,h", "default h",
    "Directions in which the mask edges are searched." },
  { "mask", SSUPText, "mask-scan-size", "Scan size", NULL, "size | h,v; default 50,50",
    "Width of the virtual bar used for the mask scan." },
  { "mask", SSUPText, "mask-scan-depth", "Scan depth", NULL, "depth | h,v; default -1,-1",
    "Depth of the bar (-1 = whole sheet)." },
  { "mask", SSUPText, "mask-scan-step", "Scan step", NULL, "step | h,v; default 5,5",
    "Step by which the bar moves." },
  { "mask", SSUPText, "mask-scan-threshold", "Threshold", NULL, "t | h,v; default 0.1,0.1",
    "Ratio of dark pixels below which the bar is outside the content." },
  { "mask", SSUPText, "mask-scan-minimum", "Minimum size", NULL, "w,h; default 100,100",
    "Masks smaller than this are ignored." },
  { "mask", SSUPText, "mask-scan-maximum", "Maximum size", NULL, "w,h; default -1,-1",
    "Masks larger than this are ignored (-1 = no limit)." },
  { "mask", SSUPNumber, "mask-color", "Mask colour", NULL, "0..255, default 255",
    "Brightness used to fill the area outside the masks." },

  /* ---- deskew */
  { "deskew", SSUPSheetOff, "no-deskew", "Disable deskew", NULL, "sheet range",
    "Do not straighten rotated pages." },
  { "deskew", SSUPText, "deskew-scan-direction", "Scan edges", NULL, "left,top,right,bottom; default left,right",
    "Edges of the mask used to detect the rotation." },
  { "deskew", SSUPNumber, "deskew-scan-size", "Scan size", NULL, "pixels, default 1500",
    "Length of the line used to detect the rotation." },
  { "deskew", SSUPNumber, "deskew-scan-depth", "Scan depth", NULL, "ratio, default 0.5",
    "How deep into the content the scan goes." },
  { "deskew", SSUPNumber, "deskew-scan-range", "Range", NULL, "degrees, default 5.0",
    "Largest rotation that is detected." },
  { "deskew", SSUPNumber, "deskew-scan-step", "Step", NULL, "degrees, default 0.1",
    "Precision of the rotation detection." },
  { "deskew", SSUPNumber, "deskew-scan-deviation", "Deviation", NULL, "default 1.0",
    "Largest allowed difference between the edges' angles." },

  /* ---- wipe and border */
  { "border", SSUPSheetOff, "no-wipe", "Disable wipe", NULL, "sheet range",
    "Do not apply the wipe areas." },
  { "*border", SSUPText, "wipe", "Wipe", NULL, "l,t,r,b ; ...",
    "Fill these areas with white (after the filters)." },
  { "border", SSUPText, "middle-wipe", "Middle wipe", NULL, "size | left,right",
    "Wipe a band in the middle of a double-page sheet (the book fold)." },
  { "border", SSUPSheetOff, "no-border", "Disable border", NULL, "sheet range",
    "Do not apply the fixed border." },
  { "border", SSUPText, "border", "Border", NULL, "l,t,r,b",
    "Clear a fixed border of the given widths." },
  { "border", SSUPSheetOff, "no-border-scan", "Disable border scan", NULL, "sheet range",
    "Do not detect the border automatically." },
  { "border", SSUPEnum, "border-scan-direction", "Scan direction", "v|h|v,h", "default v",
    "Directions in which the border is detected." },
  { "border", SSUPText, "border-scan-size", "Scan size", NULL, "size | h,v; default 5,5",
    "Width of the bar used for the border scan." },
  { "border", SSUPText, "border-scan-step", "Scan step", NULL, "step | h,v; default 5,5",
    "Step by which the bar moves." },
  { "border", SSUPText, "border-scan-threshold", "Threshold", NULL, "t | h,v; default 5,5",
    "Number of dark pixels at which the border ends." },
  { "border", SSUPSheetOff, "no-border-align", "Disable border align", NULL, "sheet range",
    "Do not move the content towards an edge." },
  { "border", SSUPEnum, "border-align", "Align to", "left|top|right|bottom|left,top|right,top|left,bottom|right,bottom", NULL,
    "Move the content to this edge of the sheet after the border is found." },
  { "border", SSUPText, "border-margin", "Align margin", NULL, "vertical,horizontal",
    "Distance kept from the edge when aligning." },
  { NULL, 0, NULL, NULL, NULL, NULL, NULL }
};

static NSArray *allOptions = nil;

static NSString *s(const char *c) { return c ? [NSString stringWithUTF8String: c] : nil; }

@interface SSUnpaper (Private)
+ (void) runNext: (NSMutableDictionary *)ctx;
+ (void) collect: (NSDictionary *)ctx;
@end

@implementation SSUnpaper

+ (NSArray *) options
{
  if (allOptions == nil)
    {
      NSMutableArray *a = [NSMutableArray array];
      int i;
      for (i = 0; defs[i].key; i++)
        {
          SSUPOption *o = [[SSUPOption new] autorelease];
          const char *g = defs[i].group;
          o->repeatable = (g[0] == '*');
          o->group = [s(o->repeatable ? g + 1 : g) retain];
          o->kind = defs[i].kind;
          o->key = [s(defs[i].key) retain];
          o->title = [s(defs[i].title) retain];
          o->values = defs[i].values
            ? [[s(defs[i].values) componentsSeparatedByString: @"|"] retain] : nil;
          o->hint = [s(defs[i].hint) retain];
          o->help = [s(defs[i].help) retain];
          [a addObject: o];
        }
      allOptions = [a copy];
    }
  return allOptions;
}

+ (NSArray *) groups
{
  return [NSArray arrayWithObjects:
    @"sheet", @"Sheet", @"pre", @"Pre", @"post", @"Post",
    @"black", @"Black filter", @"filters", @"Noise/Blur/Gray",
    @"mask", @"Mask", @"deskew", @"Deskew", @"border", @"Border/Wipe", nil];
}

+ (NSArray *) optionsInGroup: (NSString *)g
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [[self options] objectEnumerator];
  SSUPOption *o;
  while ((o = [e nextObject]) != nil)
    if ([o->group isEqualToString: g])
      [a addObject: o];
  return a;
}

+ (NSString *) program
{
  NSString *p = [[NSUserDefaults standardUserDefaults]
                  stringForKey: @"SSUnpaperPath"];
  return [SSTask findProgram: [p length] ? p : @"unpaper"];
}

+ (NSString *) version
{
  static NSString *v = nil;
  NSString *p = [self program];
  if (v == nil && p)
    {
      int st;
      NSString *outv = [SSTask runSync: p args: [NSArray arrayWithObject: @"--version"]
                               status: &st];
      outv = [[outv componentsSeparatedByString: @"\n"] objectAtIndex: 0];
      v = [[outv stringByTrimmingCharactersInSet:
                 [NSCharacterSet whitespaceAndNewlineCharacterSet]] retain];
    }
  return v;
}

static NSString *clean(NSString *v)
{
  /* "10, 20" -> "10,20" (unpaper wants one argv word) */
  v = [v stringByTrimmingCharactersInSet:
           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  return [[v componentsSeparatedByString: @" "] componentsJoinedByString: @""];
}

+ (NSArray *) argumentsForSettings: (NSDictionary *)st
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [[self options] objectEnumerator];
  SSUPOption *o;
  while ((o = [e nextObject]) != nil)
    {
      NSString *v = [st objectForKey: o->key];
      NSString *flag = [@"--" stringByAppendingString: o->key];
      if (![v isKindOfClass: [NSString class]])
        v = v ? [v description] : @"";
      v = [v stringByTrimmingCharactersInSet:
               [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      if ([v length] == 0)
        continue;
      switch (o->kind)
        {
        case SSUPFlag:
          if ([v boolValue] || [v isEqual: @"YES"])
            [a addObject: flag];
          break;
        case SSUPSheetOff:
          if ([v boolValue] || [v isEqual: @"YES"])
            {
              NSString *r = clean([[st objectForKey:
                [o->key stringByAppendingString: @".range"]] description] ?: @"");
              if ([r length] && ![r isEqual: @"(null)"])
                [a addObject: [NSString stringWithFormat: @"%@=%@", flag, r]];
              else
                [a addObject: flag];
            }
          break;
        case SSUPEnum:
          if ([o->key isEqual: @"verbosity"])
            {
              if ([v isEqual: @"quiet"]) [a addObject: @"--quiet"];
              else if ([v isEqual: @"verbose"]) [a addObject: @"-v"];
              else if ([v isEqual: @"very verbose"]) [a addObject: @"-vv"];
              break;
            }
          [a addObject: flag];
          [a addObject: clean(v)];
          break;
        default:
          if (o->repeatable)
            {
              NSEnumerator *pe = [[v componentsSeparatedByString: @";"]
                                   objectEnumerator];
              NSString *part;
              while ((part = [pe nextObject]) != nil)
                {
                  part = clean(part);
                  if ([part length])
                    {
                      [a addObject: flag];
                      [a addObject: part];
                    }
                }
            }
          else
            {
              [a addObject: flag];
              [a addObject: clean(v)];
            }
        }
    }
  return a;
}

+ (NSString *) commandLineForSettings: (NSDictionary *)st
{
  NSMutableArray *w = [NSMutableArray arrayWithObject: @"unpaper"];
  NSEnumerator *e = [[self argumentsForSettings: st] objectEnumerator];
  NSString *x;
  while ((x = [e nextObject]) != nil)
    {
      if ([x rangeOfCharacterFromSet:
             [NSCharacterSet characterSetWithCharactersInString: @" ;|&$'\"()<>*?"]].location
          != NSNotFound)
        x = [NSString stringWithFormat: @"'%@'", x];
      [w addObject: x];
    }
  [w addObject: @"in%03d.pnm out%03d.pnm"];
  return [w componentsJoinedByString: @" "];
}

/* ------------------------------------------------------------------ */

+ (NSString *) tempDir
{
  static int serial = 0;
  NSString *base = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [NSString stringWithFormat: @"ScanStep-%d",
              [[NSProcessInfo processInfo] processIdentifier]]];
  NSString *d = [base stringByAppendingPathComponent:
                   [NSString stringWithFormat: @"unpaper-%d", ++serial]];
  [[NSFileManager defaultManager] createDirectoryAtPath: d
                            withIntermediateDirectories: YES
                                             attributes: nil error: NULL];
  return d;
}

static SSTask *running = nil;
static NSTimer *watchdog = nil;

+ (void) cancel
{
  [running terminate];
}

+ (BOOL) isRunning { return running != nil; }

static BOOL on(NSDictionary *st, NSString *k)
{
  NSString *v = [[st objectForKey: k] description];
  return [v boolValue] || [v isEqual: @"YES"];
}

+ (void) runOnImages: (NSArray *)images dpi: (int)dpi
            settings: (NSDictionary *)st
              target: (id)t action: (SEL)a context: (id)c
{
  NSString *prog = [self program], *dir;
  NSMutableArray *base, *jobs = [NSMutableArray array];
  NSMutableDictionary *ctx;
  int first, i, inPer, outPer;

  if (prog == nil || [images count] == 0)
    {
      [t performSelector: a withObject:
           [NSDictionary dictionaryWithObjectsAndKeys:
             [NSArray array], @"images",
             prog ? @"No images" : @"unpaper was not found. Install it with: apt install unpaper",
             @"output", [NSNumber numberWithInt: -1], @"status",
             c ? c : (id)[NSNull null], @"context", nil]];
      return;
    }
  first = [[st objectForKey: @"start-input"] intValue];
  if (first <= 0)
    first = 1;
  inPer = [[st objectForKey: @"input-pages"] intValue] == 2 ? 2 : 1;
  outPer = [[st objectForKey: @"output-pages"] intValue] == 2 ? 2 : 1;
  dir = [self tempDir];
  for (i = 0; i < (int)[images count]; i++)
    [SSPNMData([images objectAtIndex: i])
      writeToFile: [dir stringByAppendingPathComponent:
                      [NSString stringWithFormat: @"in%03d.pnm", first + i]]
       atomically: NO];

  base = [NSMutableArray arrayWithArray: [self argumentsForSettings: st]];
  if ([[[st objectForKey: @"dpi"] description] length] == 0 && dpi > 0)
    {
      [base insertObject: [NSString stringWithFormat: @"%d", dpi] atIndex: 0];
      [base insertObject: @"--dpi" atIndex: 0];
    }
  [base addObject: @"--overwrite"];

  if (on(st, @"no-multi-pages"))
    {
      /* explicit file names, one unpaper run per sheet */
      int k = 0, n = (int)[images count];
      for (i = 0; i < n; i += inPer)
        {
          NSMutableArray *job = [NSMutableArray arrayWithArray: base];
          int p;
          for (p = 0; p < inPer && i + p < n; p++)
            [job addObject: [NSString stringWithFormat: @"in%03d.pnm", first + i + p]];
          for (p = 0; p < outPer; p++)
            [job addObject: [NSString stringWithFormat: @"out%03d.pnm", ++k]];
          [jobs addObject: job];
        }
    }
  else
    {
      NSMutableArray *job = [NSMutableArray arrayWithArray: base];
      /* unpaper 7 keeps inserting blank sheets forever unless it knows
         where to stop: give it the end of this batch */
      if ([[[st objectForKey: @"end-sheet"] description] length] == 0
          && [[[st objectForKey: @"insert-blank"] description] length])
        {
          int sheets = ((int)[images count] + inPer - 1) / inPer;
          int blanks = (int)[[[[st objectForKey: @"insert-blank"] description]
                               componentsSeparatedByString: @","] count];
          int start = [[st objectForKey: @"start-sheet"] intValue];
          [job addObject: @"--end-sheet"];
          [job addObject: [NSString stringWithFormat: @"%d",
                                    (start > 0 ? start : 1) - 1 + sheets + blanks]];
        }
      [job addObject: @"in%03d.pnm"];
      [job addObject: @"out%03d.pnm"];
      [jobs addObject: job];
    }

  ctx = [NSMutableDictionary dictionaryWithObjectsAndKeys:
           dir, @"dir", t, @"target", prog, @"prog",
           NSStringFromSelector(a), @"action",
           [NSNumber numberWithInt: dpi], @"dpi",
           jobs, @"jobs", [NSMutableString string], @"log",
           [NSNumber numberWithInt: 0], @"status", nil];
  if (c)
    [ctx setObject: c forKey: @"context"];
  [self runNext: ctx];
}

+ (void) runNext: (NSMutableDictionary *)ctx
{
  NSMutableArray *jobs = [ctx objectForKey: @"jobs"];
  NSArray *args;
  NSTimeInterval limit = [[NSUserDefaults standardUserDefaults]
                           doubleForKey: @"SSUnpaperTimeout"];
  if ([jobs count] == 0 || [[ctx objectForKey: @"status"] intValue] != 0)
    {
      [self collect: ctx];
      return;
    }
  args = [[[jobs objectAtIndex: 0] retain] autorelease];
  [jobs removeObjectAtIndex: 0];
  if (![ctx objectForKey: @"args"])
    [ctx setObject: args forKey: @"args"];
  ASSIGN(running, [SSTask run: [ctx objectForKey: @"prog"] args: args
                          cwd: [ctx objectForKey: @"dir"] target: self
                       action: @selector(finished:) context: ctx]);
  [watchdog invalidate];
  DESTROY(watchdog);
  watchdog = [[NSTimer scheduledTimerWithTimeInterval: limit > 0 ? limit : 300
                                               target: self
                                             selector: @selector(timedOut:)
                                             userInfo: nil repeats: NO] retain];
}

+ (void) timedOut: (NSTimer *)t
{
  NSLog(@"unpaper took too long, stopping it");
  [running terminate];
}

+ (void) finished: (NSDictionary *)res
{
  NSMutableDictionary *ctx = [res objectForKey: @"context"];
  [watchdog invalidate];
  DESTROY(watchdog);
  DESTROY(running);
  [[ctx objectForKey: @"log"] appendString: [res objectForKey: @"output"]];
  [ctx setObject: [res objectForKey: @"status"] forKey: @"status"];
  [self runNext: ctx];
}

/* filter the ffmpeg chatter unpaper 7 prints for every image */
static NSString *cleanLog(NSString *s)
{
  NSMutableArray *keep = [NSMutableArray array];
  NSEnumerator *e = [[s componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *l;
  while ((l = [e nextObject]) != nil)
    if (![l hasPrefix: @"[image2 @"] && ![l hasPrefix: @"[out#"])
      [keep addObject: l];
  return [keep componentsJoinedByString: @"\n"];
}

+ (void) collect: (NSDictionary *)ctx
{
  NSString *dir = [ctx objectForKey: @"dir"];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSMutableArray *imgs = [NSMutableArray array];
  NSArray *files = [[fm contentsOfDirectoryAtPath: dir error: NULL]
                     sortedArrayUsingSelector: @selector(compare:)];
  NSEnumerator *e = [files objectEnumerator];
  NSString *f;
  int dpi = [[ctx objectForKey: @"dpi"] intValue];
  id t = [ctx objectForKey: @"target"];
  SEL a = NSSelectorFromString([ctx objectForKey: @"action"]);

  while ((f = [e nextObject]) != nil)
    {
      NSBitmapImageRep *r;
      if (![f hasPrefix: @"out"] || ![[f pathExtension] isEqual: @"pnm"])
        continue;
      r = SSRepFromPNM([NSData dataWithContentsOfFile:
                          [dir stringByAppendingPathComponent: f]]);
      if (r)
        {
          SSRepSetDPI(r, dpi);
          [imgs addObject: r];
        }
    }
  [fm removeItemAtPath: dir error: NULL];
  [t performSelector: a withObject:
       [NSDictionary dictionaryWithObjectsAndKeys:
         imgs, @"images",
         cleanLog([ctx objectForKey: @"log"]), @"output",
         [ctx objectForKey: @"status"], @"status",
         [ctx objectForKey: @"args"] ? [ctx objectForKey: @"args"] : [NSArray array], @"args",
         [ctx objectForKey: @"context"] ? [ctx objectForKey: @"context"]
                                         : (id)[NSNull null], @"context", nil]];
}

@end
