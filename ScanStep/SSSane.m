#import "SSSane.h"
#import "SSImage.h"
#import <AppKit/AppKit.h>
#include <string.h>
#include <stdlib.h>

NSString *SSScannerOptionsChangedNotification = @"SSScannerOptionsChanged";

static BOOL saneReady = NO;

static void saneInitOnce(void)
{
  if (!saneReady)
    {
      SANE_Int version = 0;
      if (sane_init(&version, NULL) == SANE_STATUS_GOOD)
        saneReady = YES;
    }
}

static NSString *str(const char *s)
{
  if (s == NULL)
    return @"";
  return [NSString stringWithUTF8String: s];
}

@implementation SSScanOption

- (void) dealloc
{
  [name release];
  [title release];
  [desc release];
  [words release];
  [strings release];
  [group release];
  [super dealloc];
}

- (NSString *) name { return name; }
- (NSString *) title { return [title length] ? title : name; }
- (NSString *) desc { return desc; }
- (NSString *) group { return group; }
- (SANE_Value_Type) type { return type; }
- (SANE_Unit) unit { return unit; }
- (int) count
{
  if (type == SANE_TYPE_INT || type == SANE_TYPE_FIXED
      || type == SANE_TYPE_BOOL)
    return size / (int)sizeof(SANE_Word) > 0 ? size / (int)sizeof(SANE_Word) : 1;
  return 1;
}
- (BOOL) isActive { return SANE_OPTION_IS_ACTIVE(cap); }
- (BOOL) isSettable { return SANE_OPTION_IS_SETTABLE(cap); }
- (BOOL) isAdvanced { return (cap & SANE_CAP_ADVANCED) != 0; }
- (BOOL) canAuto { return (cap & SANE_CAP_AUTOMATIC) != 0; }
- (SANE_Constraint_Type) constraintType { return constraintType; }
- (double) min { return min; }
- (double) max { return max; }
- (double) quant { return quant; }
- (NSArray *) words { return words; }
- (NSArray *) strings { return strings; }

- (NSString *) unitString
{
  switch (unit)
    {
    case SANE_UNIT_PIXEL: return @"px";
    case SANE_UNIT_BIT: return @"bit";
    case SANE_UNIT_MM: return @"mm";
    case SANE_UNIT_DPI: return @"dpi";
    case SANE_UNIT_PERCENT: return @"%";
    case SANE_UNIT_MICROSECOND: return @"us";
    default: return @"";
    }
}

- (NSString *) description
{
  return [NSString stringWithFormat: @"<option %d %@ type=%d cap=%x>",
                   index, name, type, cap];
}
@end

/* ------------------------------------------------------------------ */

@interface SSScanner (Private)
- (int) currentDPI;
- (void) handleInfo: (SANE_Int)info;
- (NSBitmapImageRep *) readImage: (SANE_Status *)stOut;
@end

@implementation SSScanner

+ (NSArray *) devices
{
  const SANE_Device **list = NULL;
  NSMutableArray *a = [NSMutableArray array];
  int i;
  saneInitOnce();
  if (!saneReady)
    return a;
  if (sane_get_devices(&list, SANE_FALSE) != SANE_STATUS_GOOD || list == NULL)
    return a;
  for (i = 0; list[i] != NULL; i++)
    [a addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                    str(list[i]->name), @"name",
                    str(list[i]->vendor), @"vendor",
                    str(list[i]->model), @"model",
                    str(list[i]->type), @"type", nil]];
  return a;
}

+ (NSString *) statusString: (SANE_Status)st
{
  return str(sane_strstatus(st));
}

- (id) initWithDevice: (NSString *)n error: (NSString **)err
{
  SANE_Status st;
  if ((self = [super init]) == nil)
    return nil;
  saneInitOnce();
  st = sane_open([n UTF8String], &handle);
  if (st != SANE_STATUS_GOOD)
    {
      if (err)
        *err = [NSString stringWithFormat: @"Cannot open %@: %@", n,
                         [SSScanner statusString: st]];
      [self release];
      return nil;
    }
  deviceName = [n copy];
  options = [NSMutableArray new];
  [self reloadOptions];
  return self;
}

- (void) close
{
  if (handle)
    {
      if (scanning)
        {
          cancelled = YES;
          sane_cancel(handle);
          /* the worker thread notices and leaves; wait for it a little */
          {
            int i;
            for (i = 0; i < 100 && scanning; i++)
              [NSThread sleepForTimeInterval: 0.02];
          }
        }
      if (!scanning)
        {
          sane_close(handle);
          handle = NULL;
        }
    }
}

- (void) dealloc
{
  [self close];
  [deviceName release];
  [options release];
  [super dealloc];
}

- (NSString *) deviceName { return deviceName; }
- (NSArray *) options { return options; }

- (NSArray *) groups
{
  NSMutableArray *g = [NSMutableArray array];
  NSEnumerator *e = [options objectEnumerator];
  SSScanOption *o;
  while ((o = [e nextObject]) != nil)
    if (![g containsObject: [o group]])
      [g addObject: [o group]];
  return g;
}

- (SSScanOption *) optionNamed: (NSString *)n
{
  NSEnumerator *e = [options objectEnumerator];
  SSScanOption *o;
  while ((o = [e nextObject]) != nil)
    if ([o->name isEqualToString: n])
      return o;
  return nil;
}

- (void) reloadOptions
{
  SANE_Int count = 0;
  int i;
  NSString *grp = @"General";
  [options removeAllObjects];
  if (handle == NULL)
    return;
  if (sane_control_option(handle, 0, SANE_ACTION_GET_VALUE, &count, NULL)
      != SANE_STATUS_GOOD)
    {
      const SANE_Option_Descriptor *d0 = sane_get_option_descriptor(handle, 0);
      count = d0 ? 1 : 0;
    }
  for (i = 1; i < count; i++)
    {
      const SANE_Option_Descriptor *d = sane_get_option_descriptor(handle, i);
      SSScanOption *o;
      if (d == NULL)
        continue;
      if (d->type == SANE_TYPE_GROUP)
        {
          grp = [str(d->title) length] ? str(d->title) : @"Options";
          continue;
        }
      o = [[SSScanOption new] autorelease];
      o->index = i;
      o->name = [str(d->name) copy];
      o->title = [str(d->title) copy];
      o->desc = [str(d->desc) copy];
      o->type = d->type;
      o->unit = d->unit;
      o->size = d->size;
      o->cap = d->cap;
      o->group = [grp copy];
      o->constraintType = d->constraint_type;
      if (d->constraint_type == SANE_CONSTRAINT_RANGE && d->constraint.range)
        {
          const SANE_Range *r = d->constraint.range;
          if (d->type == SANE_TYPE_FIXED)
            {
              o->min = SANE_UNFIX(r->min);
              o->max = SANE_UNFIX(r->max);
              o->quant = SANE_UNFIX(r->quant);
            }
          else
            {
              o->min = r->min;
              o->max = r->max;
              o->quant = r->quant;
            }
        }
      else if (d->constraint_type == SANE_CONSTRAINT_WORD_LIST
               && d->constraint.word_list)
        {
          const SANE_Word *w = d->constraint.word_list;
          NSMutableArray *a = [NSMutableArray array];
          int k;
          for (k = 1; k <= w[0]; k++)
            [a addObject: [NSNumber numberWithDouble:
              d->type == SANE_TYPE_FIXED ? SANE_UNFIX(w[k]) : (double)w[k]]];
          o->words = [a copy];
          if ([a count])
            {
              o->min = [[a valueForKeyPath: @"@min.doubleValue"] doubleValue];
              o->max = [[a valueForKeyPath: @"@max.doubleValue"] doubleValue];
            }
        }
      else if (d->constraint_type == SANE_CONSTRAINT_STRING_LIST
               && d->constraint.string_list)
        {
          NSMutableArray *a = [NSMutableArray array];
          int k;
          for (k = 0; d->constraint.string_list[k] != NULL; k++)
            [a addObject: str(d->constraint.string_list[k])];
          o->strings = [a copy];
        }
      [options addObject: o];
    }
}

- (id) valueOfOption: (SSScanOption *)o
{
  void *buf;
  id result = nil;
  int n, k;
  if (o == nil || handle == NULL || ![o isActive]
      || o->type == SANE_TYPE_BUTTON || o->size <= 0)
    return nil;
  if (scanning)
    return nil;
  buf = calloc(1, o->size + 1);
  if (sane_control_option(handle, o->index, SANE_ACTION_GET_VALUE, buf, NULL)
      != SANE_STATUS_GOOD)
    {
      free(buf);
      return nil;
    }
  n = [o count];
  if (o->type == SANE_TYPE_STRING)
    result = str(buf);
  else
    {
      NSMutableArray *a = [NSMutableArray arrayWithCapacity: n];
      SANE_Word *w = buf;
      for (k = 0; k < n; k++)
        {
          if (o->type == SANE_TYPE_FIXED)
            [a addObject: [NSNumber numberWithDouble: SANE_UNFIX(w[k])]];
          else if (o->type == SANE_TYPE_BOOL)
            [a addObject: [NSNumber numberWithBool: w[k] != 0]];
          else
            [a addObject: [NSNumber numberWithInt: w[k]]];
        }
      result = n == 1 ? [a objectAtIndex: 0] : (id)a;
    }
  free(buf);
  return result;
}

- (id) valueNamed: (NSString *)n
{
  return [self valueOfOption: [self optionNamed: n]];
}

- (void) handleInfo: (SANE_Int)info
{
  if (info & (SANE_INFO_RELOAD_OPTIONS | SANE_INFO_RELOAD_PARAMS))
    {
      if (info & SANE_INFO_RELOAD_OPTIONS)
        [self reloadOptions];
      [[NSNotificationCenter defaultCenter]
        postNotificationName: SSScannerOptionsChangedNotification object: self];
    }
}

- (NSString *) setValue: (id)v forOption: (SSScanOption *)o
{
  void *buf;
  SANE_Int info = 0;
  SANE_Status st;
  int n, k;

  if (o == nil)
    return @"No such option";
  if (handle == NULL || scanning)
    return @"Scanner busy";
  if (![o isSettable] || ![o isActive])
    return [NSString stringWithFormat: @"%@ cannot be set now", [o title]];
  if (o->type == SANE_TYPE_BUTTON)
    return [self pressButton: o];

  buf = calloc(1, o->size + 1);
  n = [o count];
  if (o->type == SANE_TYPE_STRING)
    {
      const char *s = [[v description] UTF8String];
      strncpy(buf, s ? s : "", o->size - 1);
    }
  else
    {
      SANE_Word *w = buf;
      NSArray *vals;
      if ([v isKindOfClass: [NSArray class]])
        vals = v;
      else if ([v isKindOfClass: [NSString class]]
               && [v rangeOfString: @","].location != NSNotFound)
        vals = [v componentsSeparatedByString: @","];
      else
        vals = [NSArray arrayWithObject: v ? v : @"0"];
      for (k = 0; k < n; k++)
        {
          id x = [vals objectAtIndex: k < (int)[vals count] ? k : [vals count] - 1];
          double d = [x doubleValue];
          if (o->type == SANE_TYPE_FIXED)
            w[k] = SANE_FIX(d);
          else if (o->type == SANE_TYPE_BOOL)
            w[k] = ([x isKindOfClass: [NSString class]]
                    ? ([x boolValue] || [x isEqual: @"yes"]) : d != 0)
                   ? SANE_TRUE : SANE_FALSE;
          else
            w[k] = (SANE_Word)lrint(d);
        }
    }
  st = sane_control_option(handle, o->index, SANE_ACTION_SET_VALUE, buf, &info);
  free(buf);
  if (st != SANE_STATUS_GOOD)
    return [NSString stringWithFormat: @"%@: %@", [o title],
                     [SSScanner statusString: st]];
  [self handleInfo: info];
  return nil;
}

- (NSString *) setValue: (id)v named: (NSString *)n
{
  return [self setValue: v forOption: [self optionNamed: n]];
}

- (NSString *) setAutoOption: (SSScanOption *)o
{
  SANE_Int info = 0;
  SANE_Status st;
  if (o == nil || handle == NULL || scanning)
    return @"Scanner busy";
  st = sane_control_option(handle, o->index, SANE_ACTION_SET_AUTO, NULL, &info);
  if (st != SANE_STATUS_GOOD)
    return [SSScanner statusString: st];
  [self handleInfo: info];
  return nil;
}

- (NSString *) pressButton: (SSScanOption *)o
{
  SANE_Int info = 0;
  SANE_Status st;
  if (handle == NULL || scanning)
    return @"Scanner busy";
  st = sane_control_option(handle, o->index, SANE_ACTION_SET_VALUE, NULL, &info);
  if (st != SANE_STATUS_GOOD)
    return [SSScanner statusString: st];
  [self handleInfo: info];
  return nil;
}

- (NSDictionary *) settings
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  NSEnumerator *e = [options objectEnumerator];
  SSScanOption *o;
  while ((o = [e nextObject]) != nil)
    {
      id v;
      if (![o isSettable] || ![o isActive] || o->type == SANE_TYPE_BUTTON
          || [o->name length] == 0)
        continue;
      v = [self valueOfOption: o];
      if (v)
        [d setObject: v forKey: o->name];
    }
  return d;
}

- (void) applySettings: (NSDictionary *)d
{
  /* options depend on each other (mode enables depth, source enables
     ADF options, ...), so set the important ones first and do two passes */
  static NSString *first[] = { @"source", @"mode", @"depth", @"resolution", nil };
  int pass, i;
  for (i = 0; first[i]; i++)
    if ([d objectForKey: first[i]] && [self optionNamed: first[i]])
      [self setValue: [d objectForKey: first[i]] named: first[i]];
  for (pass = 0; pass < 2; pass++)
    {
      NSEnumerator *e = [d keyEnumerator];
      NSString *k;
      while ((k = [e nextObject]) != nil)
        {
          SSScanOption *o = [self optionNamed: k];
          id cur;
          if (o == nil || ![o isActive] || ![o isSettable])
            continue;
          cur = [self valueOfOption: o];
          if (cur && [cur isEqual: [d objectForKey: k]])
            continue;
          [self setValue: [d objectForKey: k] forOption: o];
        }
    }
}

/* ------------------------------------------------------------------ */
/* scanning                                                           */

- (BOOL) isScanning { return scanning; }

- (void) scanWithDelegate: (id)d batch: (BOOL)b
{
  if (scanning || handle == NULL)
    return;
  delegate = d;
  batch = b;
  scanDPI = [self currentDPI];   /* options cannot be read while scanning */
  scanning = YES;
  cancelled = NO;
  [NSThread detachNewThreadSelector: @selector(scanThread:)
                           toTarget: self withObject: nil];
}

- (void) cancel
{
  if (scanning && handle)
    {
      cancelled = YES;
      sane_cancel(handle);
    }
}

- (void) mainProgress: (NSNumber *)f
{
  [delegate scanner: self progress: [f doubleValue]];
}

- (void) mainImage: (NSArray *)a
{
  [delegate scanner: self didScanImage: [a objectAtIndex: 0]
                dpi: [[a objectAtIndex: 1] intValue]];
}

- (void) mainFinished: (id)err
{
  scanning = NO;
  [delegate scanner: self didFinishWithError: err == [NSNull null] ? nil : err];
}

- (int) currentDPI
{
  id v = [self valueNamed: @"resolution"];
  if (v == nil)
    v = [self valueNamed: @"y-resolution"];
  if (v == nil)
    v = [self valueNamed: @"x-resolution"];
  if ([v isKindOfClass: [NSArray class]])
    v = [v lastObject];
  return v ? (int)lrint([v doubleValue]) : 0;
}

/* Read one image (one or three frames).  Returns nil and sets *st on
 * error or end of documents. */
- (NSBitmapImageRep *) readImage: (SANE_Status *)stOut
{
  SANE_Parameters p;
  SANE_Status st;
  unsigned char *rgb = NULL;       /* assembled 8 bit image */
  int width = 0, lines = 0, alloc = 0, ch = 1;
  BOOL color = NO, first = YES;
  NSBitmapImageRep *rep;
  int frameNo = 0;

  for (;;)
    {
      unsigned char *raw = NULL;
      size_t rawLen = 0, rawAlloc = 0;
      int rows, bpl, y, x;
      int ppl;

      st = sane_start(handle);
      if (st != SANE_STATUS_GOOD)
        {
          free(rgb);
          *stOut = st;
          return nil;
        }
      st = sane_get_parameters(handle, &p);
      if (st != SANE_STATUS_GOOD)
        {
          free(rgb);
          *stOut = st;
          return nil;
        }
      if (first)
        {
          color = p.format != SANE_FRAME_GRAY;
          ch = color ? 3 : 1;
          width = p.pixels_per_line;
          first = NO;
        }
      /* read the whole frame */
      for (;;)
        {
          SANE_Int got = 0;
          if (rawAlloc - rawLen < 65536)
            {
              rawAlloc = rawAlloc ? rawAlloc * 2 : 1 << 20;
              raw = realloc(raw, rawAlloc);
              if (raw == NULL)
                {
                  free(rgb);
                  *stOut = SANE_STATUS_NO_MEM;
                  return nil;
                }
            }
          st = sane_read(handle, raw + rawLen, 65536, &got);
          if (st == SANE_STATUS_EOF)
            break;
          if (st != SANE_STATUS_GOOD || cancelled)
            {
              free(raw);
              free(rgb);
              *stOut = cancelled ? SANE_STATUS_CANCELLED : st;
              return nil;
            }
          rawLen += got;
          if (p.lines > 0 && p.bytes_per_line > 0)
            {
              double f = (double)rawLen / ((double)p.bytes_per_line * p.lines);
              if (p.format == SANE_FRAME_RED || p.format == SANE_FRAME_GREEN
                  || p.format == SANE_FRAME_BLUE)
                f = (frameNo + f) / 3.0;
              [self performSelectorOnMainThread: @selector(mainProgress:)
                                     withObject: [NSNumber numberWithDouble: f]
                                  waitUntilDone: NO];
            }
          else
            [self performSelectorOnMainThread: @selector(mainProgress:)
                                   withObject: [NSNumber numberWithDouble: -1]
                                waitUntilDone: NO];
        }
      bpl = p.bytes_per_line;
      ppl = p.pixels_per_line;
      rows = bpl > 0 ? (int)(rawLen / bpl) : 0;
      if (p.lines > 0 && rows > p.lines)
        rows = p.lines;
      if (rows > lines)
        {
          /* grow destination (hand scanners report -1 lines) */
          int need = rows;
          if (need > alloc)
            {
              rgb = realloc(rgb, (size_t)width * need * ch);
              memset(rgb + (size_t)width * alloc * ch, 255,
                     (size_t)width * (need - alloc) * ch);
              alloc = need;
            }
          lines = rows;
        }
      for (y = 0; y < rows; y++)
        {
          unsigned char *src = raw + (size_t)y * bpl;
          unsigned char *dst = rgb + (size_t)y * width * ch;
          int srcCh = p.format == SANE_FRAME_RGB ? 3 : 1;
          int off = p.format == SANE_FRAME_RED ? 0
                  : p.format == SANE_FRAME_GREEN ? 1
                  : p.format == SANE_FRAME_BLUE ? 2 : 0;
          for (x = 0; x < width && x < ppl; x++)
            {
              int c;
              for (c = 0; c < srcCh; c++)
                {
                  int v, si = x * srcCh + c;
                  if (p.depth == 1)
                    v = (src[si / 8] & (0x80 >> (si & 7))) ? 0 : 255;
                  else if (p.depth == 16)
                    v = ((uint16_t *)src)[si] >> 8;
                  else
                    v = src[si];
                  if (srcCh == 3)
                    dst[x * 3 + c] = v;
                  else if (ch == 3 && p.format == SANE_FRAME_GRAY)
                    dst[x * 3] = dst[x * 3 + 1] = dst[x * 3 + 2] = v;
                  else if (ch == 3)
                    dst[x * 3 + off] = v;
                  else
                    dst[x] = v;
                }
            }
        }
      free(raw);
      frameNo++;
      if (p.last_frame || frameNo >= 3)
        break;
    }

  if (width <= 0 || lines <= 0)
    {
      free(rgb);
      *stOut = SANE_STATUS_IO_ERROR;
      return nil;
    }
  rep = SSNewRep(width, lines, color);
  memcpy([rep bitmapData], rgb, (size_t)width * lines * ch);
  free(rgb);
  *stOut = SANE_STATUS_GOOD;
  return rep;
}

- (void) scanThread: (id)unused
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSString *err = nil;
  int dpi, pages = 0;

  dpi = scanDPI;

  for (;;)
    {
      NSAutoreleasePool *p2 = [NSAutoreleasePool new];
      SANE_Status st = SANE_STATUS_GOOD;
      NSBitmapImageRep *rep = [self readImage: &st];
      if (rep)
        {
          SSRepSetDPI(rep, dpi > 0 ? dpi : 72);
          pages++;
          [self performSelectorOnMainThread: @selector(mainImage:)
                                 withObject: [NSArray arrayWithObjects: rep,
                                               [NSNumber numberWithInt: dpi], nil]
                              waitUntilDone: NO];
        }
      else
        {
          if (st == SANE_STATUS_NO_DOCS && (batch || pages > 0))
            err = nil;            /* feeder empty: normal end of batch */
          else if (st == SANE_STATUS_CANCELLED)
            err = cancelled ? nil : [@"Scan cancelled by the scanner" retain];
          else
            err = [[SSScanner statusString: st] retain];
          [p2 release];
          break;
        }
      [p2 release];
      if (!batch || cancelled)
        break;
    }
  sane_cancel(handle);
  [self performSelectorOnMainThread: @selector(mainFinished:)
                         withObject: err ? (id)[err autorelease] : (id)[NSNull null]
                      waitUntilDone: NO];
  [pool release];
}

@end
