/* BLFormats - Markdown, plain/ASCII text and external converters */
#import "BLFormats.h"
#import "BLStyles.h"
#import "BLFields.h"
#include <unistd.h>
#include <ctype.h>

static NSString *bulletPrefix = @"•\t";
static NSString *pageBreakMarker = @"BLPAGEBREAKMARKER7Q";
static NSString *pageBreakHTML =
  @"<div style=\"page-break-after: always;\"></div>";

/* ---------------------------------------------------------------- */
/* plain text                                                       */

NSString *BLDecodeText(NSData *data)
{
  const unsigned char *b = [data bytes];
  NSUInteger len = [data length];
  NSString *s = nil;
  NSMutableString *m;

  if (len >= 2 && ((b[0] == 0xFF && b[1] == 0xFE)
                   || (b[0] == 0xFE && b[1] == 0xFF)))
    s = [[[NSString alloc] initWithData: data
                               encoding: NSUnicodeStringEncoding]
          autorelease];
  if (s == nil && len >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF)
    data = [data subdataWithRange: NSMakeRange(3, len - 3)];
  if (s == nil)
    s = [[[NSString alloc] initWithData: data encoding: NSUTF8StringEncoding]
          autorelease];
  if (s == nil)
    s = [[[NSString alloc] initWithData: data
                               encoding: NSWindowsCP1252StringEncoding]
          autorelease];
  if (s == nil)
    s = [[[NSString alloc] initWithData: data
                               encoding: NSISOLatin1StringEncoding]
          autorelease];
  if (s == nil)
    return nil;

  m = [[s mutableCopy] autorelease];
  if ([m length] > 0 && [m characterAtIndex: 0] == 0xFEFF)
    [m deleteCharactersInRange: NSMakeRange(0, 1)];
  [m replaceOccurrencesOfString: @"\r\n" withString: @"\n"
                        options: 0 range: NSMakeRange(0, [m length])];
  [m replaceOccurrencesOfString: @"\r" withString: @"\n"
                        options: 0 range: NSMakeRange(0, [m length])];
  return m;
}

static NSString *asciiFor(unichar c)
{
  switch (c)
    {
    case 0x2018: case 0x2019: case 0x201A: case 0x201B: case 0x2032:
    case 0x00B4: case 0x0060:
      return @"'";
    case 0x201C: case 0x201D: case 0x201E: case 0x201F: case 0x2033:
      return @"\"";
    case 0x00AB: return @"<<";
    case 0x00BB: return @">>";
    case 0x2039: return @"<";
    case 0x203A: return @">";
    case 0x2010: case 0x2011: case 0x2012: case 0x2013: case 0x2212:
      return @"-";
    case 0x2014: case 0x2015: return @"--";
    case 0x2026: return @"...";
    case 0x2022: case 0x25CF: case 0x25E6: case 0x2023: return @"*";
    case 0x00B7: return @".";
    case 0x00A0: case 0x2002: case 0x2003: case 0x2009: case 0x202F:
      return @" ";
    case 0x200B: case 0x00AD: case 0xFEFF: return @"";
    case 0x2028: case 0x2029: return @"\n";
    case 0x00A9: return @"(c)";
    case 0x00AE: return @"(R)";
    case 0x2122: return @"(TM)";
    case 0x20AC: return @"EUR";
    case 0x00A3: return @"GBP";
    case 0x00A5: return @"JPY";
    case 0x00A2: return @"c";
    case 0x00B0: return @" deg";
    case 0x00B1: return @"+/-";
    case 0x00D7: return @"x";
    case 0x00F7: return @"/";
    case 0x00BC: return @"1/4";
    case 0x00BD: return @"1/2";
    case 0x00BE: return @"3/4";
    case 0x00B9: return @"1";
    case 0x00B2: return @"2";
    case 0x00B3: return @"3";
    case 0x00A1: return @"!";
    case 0x00BF: return @"?";
    case 0x00A7: return @"S";
    case 0x00B6: return @"P";
    case 0x00DF: return @"ss";
    case 0x00E6: return @"ae";
    case 0x00C6: return @"AE";
    case 0x0153: return @"oe";
    case 0x0152: return @"OE";
    case 0x00F8: return @"o";
    case 0x00D8: return @"O";
    case 0x0142: return @"l";
    case 0x0141: return @"L";
    case 0x0111: case 0x00F0: return @"d";
    case 0x0110: case 0x00D0: return @"D";
    case 0x00FE: return @"th";
    case 0x00DE: return @"TH";
    case 0x0131: return @"i";
    case 0xFB01: return @"fi";
    case 0xFB02: return @"fl";
    }
  return nil;
}

NSData *BLASCIIData(NSString *s)
{
  NSString *d = [s decomposedStringWithCanonicalMapping];
  NSUInteger i, n = [d length];
  NSMutableString *m = [NSMutableString stringWithCapacity: n];

  for (i = 0; i < n; i++)
    {
      unichar c = [d characterAtIndex: i];
      NSString *r;
      if (c < 128)
        [m appendFormat: @"%C", c];
      else if ((c >= 0x0300 && c <= 0x036F) || (c >= 0xFE20 && c <= 0xFE2F))
        ;                       /* combining accent: drop it */
      else if ((r = asciiFor(c)) != nil)
        [m appendString: r];
      else if (c >= 0xD800 && c <= 0xDBFF)
        {
          [m appendString: @"?"];
          i++;                  /* skip the low surrogate */
        }
      else
        [m appendString: @"?"];
    }
  return [m dataUsingEncoding: NSASCIIStringEncoding];
}

/* ---------------------------------------------------------------- */
/* Markdown reader                                                   */

typedef struct
{
  BOOL bold, italic, strike, code, under, sup, sub;
} MDState;

static BOOL isSpaceChar(unichar c)
{
  return c == ' ' || c == '\t' || c == '\n' || c == 0xA0;
}

static BOOL isWordChar(unichar c)
{
  return [[NSCharacterSet alphanumericCharacterSet] characterIsMember: c];
}

static BOOL isFixedFont(NSFont *f)
{
  NSString *fam = [[f familyName] lowercaseString];
  return [f isFixedPitch] || [fam rangeOfString: @"mono"].length > 0
    || [fam rangeOfString: @"courier"].length > 0;
}

static NSDictionary *runAttributes(NSDictionary *base, MDState st,
                                   NSString *link)
{
  NSMutableDictionary *a = [[base mutableCopy] autorelease];
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSFont *f = [base objectForKey: NSFontAttributeName];

  if (f == nil)
    f = [BLStyles defaultFont];
  if (st.code)
    {
      NSFontTraitMask t = [fm traitsOfFont: f]
        & (NSBoldFontMask | NSItalicFontMask);
      f = [BLStyles monoFontOfSize: [f pointSize] - 1 traits: t];
    }
  if (st.bold)
    f = [fm convertFont: f toHaveTrait: NSBoldFontMask];
  if (st.italic)
    f = [fm convertFont: f toHaveTrait: NSItalicFontMask];
  if (f != nil)
    [a setObject: f forKey: NSFontAttributeName];
  if (st.strike)
    [a setObject: [NSNumber numberWithInt: NSUnderlineStyleSingle]
          forKey: NSStrikethroughStyleAttributeName];
  if (st.under || link != nil)
    [a setObject: [NSNumber numberWithInt: NSUnderlineStyleSingle]
          forKey: NSUnderlineStyleAttributeName];
  if (st.sup || st.sub)
    [a setObject: [NSNumber numberWithInt: st.sup ? 1 : -1]
          forKey: NSSuperscriptAttributeName];
  if (link != nil)
    {
      NSURL *u = [NSURL URLWithString: link];
      [a setObject: (u != nil ? (id)u : (id)link) forKey: NSLinkAttributeName];
      [a setObject: [NSColor blueColor]
            forKey: NSForegroundColorAttributeName];
    }
  return a;
}

static void flushText(NSMutableAttributedString *out, NSMutableString *buf,
                      NSDictionary *base, MDState st, NSString *link)
{
  NSAttributedString *as;
  if ([buf length] == 0)
    return;
  as = [[NSAttributedString alloc]
         initWithString: buf attributes: runAttributes(base, st, link)];
  [out appendAttributedString: as];
  [as release];
  [buf setString: @""];
}

/* index of the ']' matching the '[' at i, or NSNotFound */
static NSUInteger matchBracket(NSString *s, NSUInteger i)
{
  NSUInteger n = [s length], depth = 0;
  for (; i < n; i++)
    {
      unichar c = [s characterAtIndex: i];
      if (c == '\\')
        i++;
      else if (c == '[')
        depth++;
      else if (c == ']' && --depth == 0)
        return i;
    }
  return NSNotFound;
}

static NSString *entity(NSString *s, NSUInteger i, NSUInteger *len)
{
  static NSDictionary *ents = nil;
  NSRange semi;
  NSString *name, *r;

  if (ents == nil)
    ents = [[NSDictionary alloc] initWithObjectsAndKeys:
              @"&", @"amp", @"<", @"lt", @">", @"gt", @"\"", @"quot",
              @"'", @"apos", @" ", @"nbsp", @"—", @"mdash",
              @"–", @"ndash", @"…", @"hellip", @"©", @"copy",
              nil];
  semi = [s rangeOfString: @";" options: 0
                    range: NSMakeRange(i, MIN((NSUInteger)10, [s length] - i))];
  if (semi.location == NSNotFound)
    return nil;
  name = [s substringWithRange: NSMakeRange(i + 1, semi.location - i - 1)];
  if ([name hasPrefix: @"#"] && [name length] > 1)
    {
      unsigned v = 0;
      BOOL hex = [name characterAtIndex: 1] == 'x'
        || [name characterAtIndex: 1] == 'X';
      NSScanner *sc = [NSScanner scannerWithString:
                         [name substringFromIndex: hex ? 2 : 1]];
      int iv = 0;
      if (hex ? ![sc scanHexInt: &v] : ![sc scanInt: &iv])
        return nil;
      if (!hex)
        v = iv;
      if (v == 0 || v > 0xFFFF)
        return nil;
      r = [NSString stringWithFormat: @"%C", (unichar)v];
    }
  else if ((r = [ents objectForKey: name]) == nil)
    return nil;
  *len = semi.location - i + 1;
  return r;
}

static void parseInline(NSString *s, NSDictionary *base, NSString *link,
                        MDState st, NSMutableAttributedString *out)
{
  NSUInteger i = 0, n = [s length];
  NSMutableString *buf = [NSMutableString string];

  while (i < n)
    {
      unichar c = [s characterAtIndex: i];

      if (c == '\\' && i + 1 < n
          && [[NSCharacterSet punctuationCharacterSet]
               characterIsMember: [s characterAtIndex: i + 1]])
        {
          [buf appendFormat: @"%C", [s characterAtIndex: i + 1]];
          i += 2;
          continue;
        }
      if (c == '\\' && i + 1 < n
          && [[NSCharacterSet symbolCharacterSet]
               characterIsMember: [s characterAtIndex: i + 1]])
        {
          [buf appendFormat: @"%C", [s characterAtIndex: i + 1]];
          i += 2;
          continue;
        }

      if (c == '`')
        {
          NSUInteger k = 0, j;
          NSString *ticks;
          NSRange close;
          while (i + k < n && [s characterAtIndex: i + k] == '`')
            k++;
          ticks = [s substringWithRange: NSMakeRange(i, k)];
          close = [s rangeOfString: ticks options: 0
                             range: NSMakeRange(i + k, n - i - k)];
          if (close.location != NSNotFound)
            {
              NSString *code = [s substringWithRange:
                                 NSMakeRange(i + k, close.location - i - k)];
              MDState cs = st;
              if ([code length] > 1 && [code hasPrefix: @" "]
                  && [code hasSuffix: @" "])
                code = [code substringWithRange:
                         NSMakeRange(1, [code length] - 2)];
              flushText(out, buf, base, st, link);
              cs.code = YES;
              [buf appendString: code];
              flushText(out, buf, base, cs, link);
              j = NSMaxRange(close);
              i = j;
              continue;
            }
          [buf appendString: ticks];
          i += k;
          continue;
        }

      if (c == '*' || c == '_')
        {
          NSUInteger k = 0, use;
          unichar prev, next;
          BOOL canOpen, canClose;
          while (i + k < n && [s characterAtIndex: i + k] == c)
            k++;
          prev = i > 0 ? [s characterAtIndex: i - 1] : ' ';
          next = i + k < n ? [s characterAtIndex: i + k] : ' ';
          canOpen = !isSpaceChar(next);
          canClose = !isSpaceChar(prev);
          if (c == '_')
            {
              canOpen = canOpen && !isWordChar(prev);
              canClose = canClose && !isWordChar(next);
            }
          if (canClose && (st.bold || st.italic))
            {
              use = 0;
              flushText(out, buf, base, st, link);
              if (k >= 3 && st.bold && st.italic)
                st.bold = st.italic = NO, use = 3;
              else if (k >= 2 && st.bold)
                st.bold = NO, use = 2;
              else if (st.italic)
                st.italic = NO, use = 1;
              if (use > 0)
                {
                  i += use;
                  continue;
                }
            }
          if (canOpen)
            {
              NSUInteger want = k > 3 ? 3 : k;
              NSString *d = [s substringWithRange: NSMakeRange(i, want)];
              NSRange cl = [s rangeOfString: d options: 0
                                      range: NSMakeRange(i + k, n - i - k)];
              /* "**a *b***": a shorter closer will do for the inner one */
              if (cl.location == NSNotFound && want == 3)
                cl = [s rangeOfString: [d substringToIndex: 1] options: 0
                                range: NSMakeRange(i + k, n - i - k)];
              if (cl.location != NSNotFound
                  && !isSpaceChar([s characterAtIndex: cl.location - 1]))
                {
                  flushText(out, buf, base, st, link);
                  if (want >= 2)
                    st.bold = YES;
                  if (want != 2)
                    st.italic = YES;
                  i += want;
                  continue;
                }
            }
          [buf appendString: [s substringWithRange: NSMakeRange(i, k)]];
          i += k;
          continue;
        }

      if (c == '~' && i + 1 < n && [s characterAtIndex: i + 1] == '~')
        {
          unichar prev = i > 0 ? [s characterAtIndex: i - 1] : ' ';
          unichar next = i + 2 < n ? [s characterAtIndex: i + 2] : ' ';
          if (st.strike && !isSpaceChar(prev))
            {
              flushText(out, buf, base, st, link);
              st.strike = NO;
              i += 2;
              continue;
            }
          if (!st.strike && !isSpaceChar(next)
              && [s rangeOfString: @"~~" options: 0
                            range: NSMakeRange(i + 2, n - i - 2)].length > 0)
            {
              flushText(out, buf, base, st, link);
              st.strike = YES;
              i += 2;
              continue;
            }
        }

      if (c == '[' || (c == '!' && i + 1 < n
                       && [s characterAtIndex: i + 1] == '['))
        {
          BOOL image = (c == '!');
          NSUInteger open = image ? i + 1 : i;
          NSUInteger close = matchBracket(s, open);
          if (close != NSNotFound && close + 1 < n
              && [s characterAtIndex: close + 1] == '(')
            {
              NSRange par = [s rangeOfString: @")" options: 0
                                       range: NSMakeRange(close + 2,
                                                          n - close - 2)];
              if (par.location != NSNotFound)
                {
                  NSString *inner = [s substringWithRange:
                    NSMakeRange(open + 1, close - open - 1)];
                  NSString *url = [[s substringWithRange:
                    NSMakeRange(close + 2, par.location - close - 2)]
                    stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceCharacterSet]];
                  NSRange sp = [url rangeOfString: @" "];
                  if (sp.location != NSNotFound)       /* drop "title" */
                    url = [url substringToIndex: sp.location];
                  if ([url hasPrefix: @"<"] && [url hasSuffix: @">"])
                    url = [url substringWithRange:
                            NSMakeRange(1, [url length] - 2)];
                  flushText(out, buf, base, st, link);
                  if (image)
                    {
                      /* images are not imported: keep the description */
                      [buf appendFormat: @"[%@]",
                           [inner length] ? inner : [url lastPathComponent]];
                      flushText(out, buf, base, st, link);
                    }
                  else
                    parseInline(inner, base, [url length] ? url : link,
                                st, out);
                  i = NSMaxRange(par);
                  continue;
                }
            }
        }

      if (c == '<')
        {
          NSRange gt = [s rangeOfString: @">" options: 0
                                  range: NSMakeRange(i, n - i)];
          if (gt.location != NSNotFound)
            {
              NSString *tag = [[s substringWithRange:
                NSMakeRange(i + 1, gt.location - i - 1)] lowercaseString];
              MDState ns = st;
              BOOL known = YES;
              if ([tag isEqualToString: @"u"] || [tag isEqualToString: @"ins"])
                ns.under = YES;
              else if ([tag isEqualToString: @"/u"]
                       || [tag isEqualToString: @"/ins"])
                ns.under = NO;
              else if ([tag isEqualToString: @"sup"])
                ns.sup = YES, ns.sub = NO;
              else if ([tag isEqualToString: @"/sup"])
                ns.sup = NO;
              else if ([tag isEqualToString: @"sub"])
                ns.sub = YES, ns.sup = NO;
              else if ([tag isEqualToString: @"/sub"])
                ns.sub = NO;
              else if ([tag isEqualToString: @"b"]
                       || [tag isEqualToString: @"strong"])
                ns.bold = YES;
              else if ([tag isEqualToString: @"/b"]
                       || [tag isEqualToString: @"/strong"])
                ns.bold = NO;
              else if ([tag isEqualToString: @"i"]
                       || [tag isEqualToString: @"em"])
                ns.italic = YES;
              else if ([tag isEqualToString: @"/i"]
                       || [tag isEqualToString: @"/em"])
                ns.italic = NO;
              else if ([tag isEqualToString: @"s"]
                       || [tag isEqualToString: @"del"])
                ns.strike = YES;
              else if ([tag isEqualToString: @"/s"]
                       || [tag isEqualToString: @"/del"])
                ns.strike = NO;
              else if ([tag isEqualToString: @"br"]
                       || [tag isEqualToString: @"br/"]
                       || [tag isEqualToString: @"br /"])
                {
                  [buf appendString: @" "];
                }
              else if ([tag rangeOfString: @"://"].length > 0
                       && [tag rangeOfString: @" "].length == 0)
                {
                  NSString *u = [s substringWithRange:
                    NSMakeRange(i + 1, gt.location - i - 1)];
                  flushText(out, buf, base, st, link);
                  [buf appendString: u];
                  flushText(out, buf, base, st, u);
                }
              else
                {
                  /* other HTML (<span id=...>, </div>, <a name=...>):
                   * drop the tag, keep the text */
                  NSString *name = [tag hasPrefix: @"/"]
                    ? [tag substringFromIndex: 1] : tag;
                  NSUInteger k = 0;
                  while (k < [name length]
                         && isWordChar([name characterAtIndex: k]))
                    k++;
                  known = k > 0 && isalpha([name characterAtIndex: 0])
                    && (k == [name length]
                        || isSpaceChar([name characterAtIndex: k])
                        || [name characterAtIndex: k] == '/');
                }
              if (known)
                {
                  flushText(out, buf, base, st, link);
                  st = ns;
                  i = NSMaxRange(gt);
                  continue;
                }
            }
        }

      if (c == '&')
        {
          NSUInteger len = 0;
          NSString *e = entity(s, i, &len);
          if (e != nil)
            {
              [buf appendString: e];
              i += len;
              continue;
            }
        }

      [buf appendFormat: @"%C", c];
      i++;
    }
  flushText(out, buf, base, st, link);
}

static NSDictionary *styleAttributes(NSString *style)
{
  NSMutableDictionary *a = [[[BLStyles attributesForStyle: style]
                              mutableCopy] autorelease];
  [a setObject: style forKey: BLStyleAttributeName];
  return a;
}

static void addParagraph(NSMutableAttributedString *out, NSString *text,
                         NSString *style, NSString *prefix, BOOL literal)
{
  NSDictionary *base = styleAttributes(style);
  MDState st;
  NSAttributedString *as;

  memset(&st, 0, sizeof st);
  if (prefix != nil)
    {
      as = [[NSAttributedString alloc] initWithString: prefix
                                           attributes: base];
      [out appendAttributedString: as];
      [as release];
    }
  if (literal)
    {
      as = [[NSAttributedString alloc] initWithString: text attributes: base];
      [out appendAttributedString: as];
      [as release];
    }
  else
    parseInline(text, base, nil, st, out);
  as = [[NSAttributedString alloc] initWithString: @"\n" attributes: base];
  [out appendAttributedString: as];
  [as release];
}

/* "---", "* * *", "___" ... */
static BOOL isRule(NSString *t)
{
  NSUInteger i, n = [t length], count = 0;
  unichar ch;
  if (n < 3)
    return NO;
  ch = [t characterAtIndex: 0];
  if (ch != '-' && ch != '*' && ch != '_')
    return NO;
  for (i = 0; i < n; i++)
    {
      unichar c = [t characterAtIndex: i];
      if (c == ch)
        count++;
      else if (c != ' ' && c != '\t')
        return NO;
    }
  return count >= 3;
}

static BOOL isAll(NSString *t, unichar ch)
{
  NSUInteger i, n = [t length];
  if (n == 0)
    return NO;
  for (i = 0; i < n; i++)
    if ([t characterAtIndex: i] != ch)
      return NO;
  return YES;
}

static NSUInteger leadingSpaces(NSString *line)
{
  NSUInteger i, col = 0;
  for (i = 0; i < [line length]; i++)
    {
      unichar c = [line characterAtIndex: i];
      if (c == ' ')
        col++;
      else if (c == '\t')
        col = (col / 4 + 1) * 4;
      else
        break;
    }
  return col;
}

static NSString *stripColumns(NSString *line, NSUInteger cols)
{
  NSUInteger i, col = 0;
  for (i = 0; i < [line length] && col < cols; i++)
    {
      unichar c = [line characterAtIndex: i];
      if (c == ' ')
        col++;
      else if (c == '\t')
        col = (col / 4 + 1) * 4;
      else
        break;
    }
  return [line substringFromIndex: i];
}

/* returns the list item text and sets *prefix, or nil */
static NSString *listItem(NSString *t, NSString **prefix)
{
  NSUInteger n = [t length], i = 0;
  unichar c;
  if (n < 2)
    return nil;
  c = [t characterAtIndex: 0];
  if ((c == '-' || c == '*' || c == '+') && isSpaceChar([t characterAtIndex: 1]))
    {
      NSString *rest = [[t substringFromIndex: 2]
                         stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceCharacterSet]];
      /* task lists */
      if ([rest hasPrefix: @"[ ] "])
        rest = [@"☐ " stringByAppendingString: [rest substringFromIndex: 4]];
      else if ([rest hasPrefix: @"[x] "] || [rest hasPrefix: @"[X] "])
        rest = [@"☑ " stringByAppendingString: [rest substringFromIndex: 4]];
      *prefix = bulletPrefix;
      return rest;
    }
  while (i < n && i < 9 && [t characterAtIndex: i] >= '0'
         && [t characterAtIndex: i] <= '9')
    i++;
  if (i > 0 && i + 1 < n
      && ([t characterAtIndex: i] == '.' || [t characterAtIndex: i] == ')')
      && isSpaceChar([t characterAtIndex: i + 1]))
    {
      *prefix = [NSString stringWithFormat: @"%@.\t",
                          [t substringToIndex: i]];
      return [[t substringFromIndex: i + 2]
               stringByTrimmingCharactersInSet:
                 [NSCharacterSet whitespaceCharacterSet]];
    }
  return nil;
}

static BOOL isPageBreakLine(NSString *t)
{
  NSString *l = [t lowercaseString];
  if ([l isEqualToString: @"\\newpage"] || [l isEqualToString: @"\\pagebreak"]
      || [l isEqualToString: @"\\clearpage"] || [l isEqualToString: @"\f"])
    return YES;
  return ([l hasPrefix: @"<div"] || [l hasPrefix: @"<p"]
          || [l hasPrefix: @"<br"])
    && [l rangeOfString: @"page-break"].length > 0;
}

NSAttributedString *BLAttributedStringFromMarkdown(NSString *md)
{
  NSMutableAttributedString *out = [[NSMutableAttributedString new]
                                     autorelease];
  NSArray *lines;
  NSMutableString *para = nil;
  NSString *paraStyle = nil, *paraPrefix = nil;
  NSString *fence = nil;
  BOOL inYAML = NO;
  NSUInteger li, count;
  NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];

#define FLUSH_PARA() \
  do { if (para != nil) { \
         addParagraph(out, para, paraStyle, paraPrefix, NO); \
         para = nil; paraPrefix = nil; } } while (0)

  md = [md stringByReplacingOccurrencesOfString: @"\r\n" withString: @"\n"];
  md = [md stringByReplacingOccurrencesOfString: @"\f"
                                     withString: @"\n\\newpage\n"];
  lines = [md componentsSeparatedByString: @"\n"];
  count = [lines count];

  for (li = 0; li < count; li++)
    {
      NSString *line = [lines objectAtIndex: li];
      NSString *t = [line stringByTrimmingCharactersInSet: ws];
      NSUInteger indent = leadingSpaces(line);
      NSString *item, *prefix = nil;

      /* YAML front matter (pandoc/Jekyll): skip it */
      if (li == 0 && [t isEqualToString: @"---"])
        {
          NSUInteger k;
          for (k = 1; k < count; k++)
            {
              NSString *e = [[lines objectAtIndex: k]
                              stringByTrimmingCharactersInSet: ws];
              if ([e isEqualToString: @"---"] || [e isEqualToString: @"..."])
                break;
              if ([e length] && [e rangeOfString: @":"].length == 0
                  && ![e hasPrefix: @"-"] && ![e hasPrefix: @" "])
                k = count;
            }
          if (k < count)
            inYAML = YES;
        }
      if (inYAML)
        {
          if (li > 0 && ([t isEqualToString: @"---"]
                         || [t isEqualToString: @"..."]))
            inYAML = NO;
          continue;
        }

      if (fence != nil)
        {
          if ([t hasPrefix: fence] && [[t stringByTrimmingCharactersInSet:
                [NSCharacterSet characterSetWithCharactersInString:
                  [fence substringToIndex: 1]]] length] == 0)
            fence = nil;
          else
            addParagraph(out, line, @"Code", nil, YES);
          continue;
        }

      if ([t length] == 0)
        {
          FLUSH_PARA();
          continue;
        }

      /* setext headings */
      if (para != nil && [paraStyle isEqualToString: @"Normal"]
          && indent < 4 && (isAll(t, '=') || isAll(t, '-')))
        {
          paraStyle = isAll(t, '=') ? @"Title" : @"Heading 2";
          FLUSH_PARA();
          continue;
        }

      if (indent >= 4 && para == nil)
        {
          addParagraph(out, stripColumns(line, 4), @"Code", nil, YES);
          continue;
        }

      if ([t hasPrefix: @"```"] || [t hasPrefix: @"~~~"])
        {
          NSUInteger k = 0;
          unichar fc = [t characterAtIndex: 0];
          FLUSH_PARA();
          while (k < [t length] && [t characterAtIndex: k] == fc)
            k++;
          fence = [t substringToIndex: k];
          continue;
        }

      if (isPageBreakLine(t))
        {
          FLUSH_PARA();
          [out appendAttributedString:
                 BLPageBreakString(styleAttributes(@"Normal"))];
          continue;
        }

      if (isRule(t))
        {
          NSMutableDictionary *a;
          NSMutableParagraphStyle *p;
          NSAttributedString *as;
          FLUSH_PARA();
          a = [[styleAttributes(@"Normal") mutableCopy] autorelease];
          p = [[[a objectForKey: NSParagraphStyleAttributeName] mutableCopy]
                autorelease];
          [p setAlignment: NSCenterTextAlignment];
          [a setObject: p forKey: NSParagraphStyleAttributeName];
          as = [[NSAttributedString alloc] initWithString: @"* * *\n"
                                               attributes: a];
          [out appendAttributedString: as];
          [as release];
          continue;
        }

      if ([t hasPrefix: @"#"] && indent < 4)
        {
          NSUInteger level = 0;
          while (level < [t length] && [t characterAtIndex: level] == '#')
            level++;
          if (level <= 6 && (level == [t length]
                             || isSpaceChar([t characterAtIndex: level])))
            {
              NSString *h = [[t substringFromIndex: level]
                              stringByTrimmingCharactersInSet: ws];
              /* optional closing #'s */
              while ([h hasSuffix: @"#"])
                h = [h substringToIndex: [h length] - 1];
              h = [h stringByTrimmingCharactersInSet: ws];
              FLUSH_PARA();
              addParagraph(out, h, level == 1 ? @"Heading 1"
                           : level == 2 ? @"Heading 2" : @"Heading 3",
                           nil, NO);
              continue;
            }
        }

      if ([t hasPrefix: @">"])
        {
          NSString *q = [t substringFromIndex: 1];
          if ([q hasPrefix: @" "])
            q = [q substringFromIndex: 1];
          q = [q stringByTrimmingCharactersInSet: ws];
          if (para != nil && [paraStyle isEqualToString: @"Quotation"])
            {
              if ([q length] == 0)
                FLUSH_PARA();
              else
                [para appendFormat: @" %@", q];
            }
          else
            {
              FLUSH_PARA();
              if ([q length] > 0)
                {
                  para = [NSMutableString stringWithString: q];
                  paraStyle = @"Quotation";
                }
            }
          continue;
        }

      if ((item = listItem(t, &prefix)) != nil)
        {
          FLUSH_PARA();
          para = [NSMutableString stringWithString: item];
          paraStyle = @"Bullet";
          paraPrefix = prefix;
          continue;
        }

      if (para != nil)
        {
          /* hard line break: two trailing spaces or a backslash */
          if ([para hasSuffix: @"\\"])
            {
              [para deleteCharactersInRange: NSMakeRange([para length] - 1, 1)];
              FLUSH_PARA();
            }
          else
            {
              [para appendFormat: @" %@", t];
              if ([line hasSuffix: @"  "])
                {
                  NSString *s = paraStyle;
                  FLUSH_PARA();
                  paraStyle = s;
                  para = nil;
                }
              continue;
            }
        }
      para = [NSMutableString stringWithString: t];
      paraStyle = @"Normal";
    }
  FLUSH_PARA();
#undef FLUSH_PARA

  /* no newline after the last paragraph */
  if ([out length] > 0
      && [[out string] characterAtIndex: [out length] - 1] == '\n')
    [out deleteCharactersInRange: NSMakeRange([out length] - 1, 1)];
  return out;
}

/* ---------------------------------------------------------------- */
/* Markdown writer                                                   */

static NSString *escapeInline(NSString *s)
{
  NSMutableString *m = [NSMutableString stringWithCapacity: [s length]];
  NSUInteger i, n = [s length];
  for (i = 0; i < n; i++)
    {
      unichar c = [s characterAtIndex: i];
      unichar next = i + 1 < n ? [s characterAtIndex: i + 1] : 0;
      unichar prev = i > 0 ? [s characterAtIndex: i - 1] : ' ';
      BOOL esc = NO;
      switch (c)
        {
        case '\\': case '*': case '`': case '[': case ']':
          esc = YES;
          break;
        case '_':
          esc = !isWordChar(prev) || !isWordChar(next);
          break;
        case '~':
          esc = (next == '~' || prev == '~');
          break;
        case '<':
          esc = isWordChar(next) || next == '/';
          break;
        case '&':
          esc = isWordChar(next) || next == '#';
          break;
        }
      if (esc)
        [m appendString: @"\\"];
      [m appendFormat: @"%C", c];
    }
  return m;
}

static NSString *escapeBlockStart(NSString *line)
{
  NSUInteger i = 0, n = [line length];
  unichar c;
  if (n == 0)
    return line;
  c = [line characterAtIndex: 0];
  if (c == '#' || c == '>' || c == '-' || c == '+' || c == '='
      || c == '|')
    return [@"\\" stringByAppendingString: line];
  while (i < n && [line characterAtIndex: i] >= '0'
         && [line characterAtIndex: i] <= '9')
    i++;
  if (i > 0 && i < n && ([line characterAtIndex: i] == '.'
                         || [line characterAtIndex: i] == ')'))
    return [NSString stringWithFormat: @"%@\\%@",
                     [line substringToIndex: i], [line substringFromIndex: i]];
  return line;
}

static NSString *openMarker(NSString *k)
{
  if ([k hasPrefix: @"L"]) return @"[";
  if ([k isEqualToString: @"B"]) return @"**";
  if ([k isEqualToString: @"I"]) return @"*";
  if ([k isEqualToString: @"S"]) return @"~~";
  if ([k isEqualToString: @"U"]) return @"<u>";
  if ([k isEqualToString: @"^"]) return @"<sup>";
  if ([k isEqualToString: @"v"]) return @"<sub>";
  return @"";
}

static NSString *closeMarker(NSString *k)
{
  if ([k hasPrefix: @"L"])
    return [NSString stringWithFormat: @"](%@)", [k substringFromIndex: 1]];
  if ([k isEqualToString: @"B"]) return @"**";
  if ([k isEqualToString: @"I"]) return @"*";
  if ([k isEqualToString: @"S"]) return @"~~";
  if ([k isEqualToString: @"U"]) return @"</u>";
  if ([k isEqualToString: @"^"]) return @"</sup>";
  if ([k isEqualToString: @"v"]) return @"</sub>";
  return @"";
}

static NSString *codeSpan(NSString *s)
{
  if ([s rangeOfString: @"`"].length == 0)
    return [NSString stringWithFormat: @"`%@`", s];
  return [NSString stringWithFormat: @"`` %@ ``", s];
}

/* render the characters in r of as with emphasis relative to base font */
static NSString *inlineMarkdown(NSAttributedString *as, NSRange r,
                                NSFont *baseFont, BOOL *pageBreak)
{
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSFontTraitMask bt = baseFont ? [fm traitsOfFont: baseFont] : 0;
  BOOL baseFixed = baseFont ? isFixedFont(baseFont) : NO;
  NSMutableString *out = [NSMutableString string];
  NSMutableArray *stack = [NSMutableArray array];
  NSMutableString *pendingWS = [NSMutableString string];
  NSString *str = [as string];
  NSUInteger loc = r.location;
  NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];

  while (loc < NSMaxRange(r))
    {
      NSRange eff;
      NSDictionary *a = [as attributesAtIndex: loc
                        longestEffectiveRange: &eff inRange: r];
      NSFont *f = [a objectForKey: NSFontAttributeName];
      NSFontTraitMask t = f ? [fm traitsOfFont: f] : bt;
      NSMutableArray *want = [NSMutableArray array];
      NSMutableString *text = [NSMutableString string];
      BOOL code = f != nil && isFixedFont(f) && !baseFixed;
      id link = [a objectForKey: NSLinkAttributeName];
      NSUInteger i, lead = 0, trail = 0, len;
      NSString *core;

      /* the text of the run; attachments are fields or graphics */
      for (i = eff.location; i < NSMaxRange(eff); i++)
        {
          unichar c = [str characterAtIndex: i];
          if (c == NSAttachmentCharacter)
            {
              NSTextAttachment *att = [as attribute: NSAttachmentAttributeName
                                            atIndex: i effectiveRange: NULL];
              id cell = [att attachmentCell];
              if ([cell isKindOfClass: [BLPageBreakCell class]])
                *pageBreak = YES;
              else if ([cell isKindOfClass: [BLPageNumberCell class]])
                [text appendString: @"#"];
            }
          else if (c == 0x2028 || c == '\n')
            [text appendString: @" "];
          else
            [text appendFormat: @"%C", c];
        }
      loc = NSMaxRange(eff);
      if ([text length] == 0)
        continue;

      if (link != nil)
        [want addObject: [@"L" stringByAppendingString:
                            [link isKindOfClass: [NSURL class]]
                            ? [link absoluteString] : [link description]]];
      if ((t & NSBoldFontMask) && !(bt & NSBoldFontMask))
        [want addObject: @"B"];
      if ((t & NSItalicFontMask) && !(bt & NSItalicFontMask))
        [want addObject: @"I"];
      if ([[a objectForKey: NSStrikethroughStyleAttributeName] intValue])
        [want addObject: @"S"];
      if ([[a objectForKey: NSUnderlineStyleAttributeName] intValue]
          && link == nil)
        [want addObject: @"U"];
      if ([[a objectForKey: NSSuperscriptAttributeName] intValue] > 0)
        [want addObject: @"^"];
      else if ([[a objectForKey: NSSuperscriptAttributeName] intValue] < 0)
        [want addObject: @"v"];

      /* split off surrounding white space: it must stay outside markers */
      len = [text length];
      while (lead < len && [ws characterIsMember: [text characterAtIndex: lead]])
        lead++;
      while (trail < len - lead
             && [ws characterIsMember:
                      [text characterAtIndex: len - 1 - trail]])
        trail++;
      core = [text substringWithRange: NSMakeRange(lead, len - lead - trail)];
      if ([core length] == 0)
        {
          [pendingWS appendString: text];
          continue;
        }

      /* close everything from the first marker no longer wanted */
      for (i = 0; i < [stack count]; i++)
        if (![want containsObject: [stack objectAtIndex: i]])
          break;
      while ([stack count] > i)
        {
          [out appendString: closeMarker([stack lastObject])];
          [stack removeLastObject];
        }
      [out appendString: pendingWS];
      [out appendString: [text substringToIndex: lead]];
      for (i = 0; i < [want count]; i++)
        if (![stack containsObject: [want objectAtIndex: i]])
          {
            [stack addObject: [want objectAtIndex: i]];
            [out appendString: openMarker([want objectAtIndex: i])];
          }
      [out appendString: code ? codeSpan(core) : escapeInline(core)];
      [pendingWS setString: [text substringFromIndex: len - trail]];
    }
  while ([stack count] > 0)
    {
      [out appendString: closeMarker([stack lastObject])];
      [stack removeLastObject];
    }
  [out appendString: pendingWS];
  return out;
}

NSString *BLMarkdownFromAttributedString(NSAttributedString *as)
{
  NSMutableString *out = [NSMutableString string];
  NSString *str = [as string];
  NSUInteger n = [str length], loc = 0;
  NSString *prevStyle = nil;
  BOOL inCode = NO;
  NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];

  while (loc < n)
    {
      NSUInteger start, end, contentsEnd, skip = 0;
      NSRange content;
      NSDictionary *a;
      NSString *style, *text, *line, *lead = @"";
      NSFont *baseFont;
      BOOL pageBreak = NO;

      [str getParagraphStart: &start end: &end contentsEnd: &contentsEnd
                    forRange: NSMakeRange(loc, 0)];
      loc = end;
      content = NSMakeRange(start, contentsEnd - start);
      text = [str substringWithRange: content];
      if (content.length == 0)
        continue;
      a = [as attributesAtIndex: start effectiveRange: NULL];
      style = [BLStyles styleNameForAttributes: a];

      if ([style isEqualToString: @"Code"])
        {
          NSString *plain = BLPlainString([as attributedSubstringFromRange:
                                            content]);
          if (!inCode)
            {
              if ([out length] > 0)
                [out appendString: @"\n"];
              [out appendString: @"```\n"];
              inCode = YES;
            }
          [out appendFormat: @"%@\n", plain];
          prevStyle = style;
          continue;
        }
      if (inCode)
        {
          [out appendString: @"```\n"];
          inCode = NO;
        }

      /* a paragraph that is only white space / a page break */
      baseFont = [[BLStyles attributesForStyle:
                    [[BLStyles styleNames] containsObject: style]
                    ? style : @"Normal"] objectForKey: NSFontAttributeName];

      if ([style isEqualToString: @"Bullet"])
        {
          NSUInteger i = 0;
          if ([text hasPrefix: bulletPrefix])
            skip = [bulletPrefix length], lead = @"- ";
          else
            {
              while (i < [text length] && i < 9
                     && [text characterAtIndex: i] >= '0'
                     && [text characterAtIndex: i] <= '9')
                i++;
              if (i > 0 && i + 1 < [text length]
                  && ([text characterAtIndex: i] == '.'
                      || [text characterAtIndex: i] == ')')
                  && isSpaceChar([text characterAtIndex: i + 1]))
                {
                  lead = [NSString stringWithFormat: @"%@. ",
                                   [text substringToIndex: i]];
                  skip = i + 2;
                }
              else
                lead = @"- ";
            }
        }
      else if ([style isEqualToString: @"Heading 1"])
        lead = @"# ";
      else if ([style isEqualToString: @"Heading 2"])
        lead = @"## ";
      else if ([style isEqualToString: @"Heading 3"])
        lead = @"### ";
      else if ([style isEqualToString: @"Quotation"])
        lead = @"> ";

      /* leading white space would make an indented code block */
      while (skip < content.length
             && [ws characterIsMember: [text characterAtIndex: skip]])
        skip++;
      line = inlineMarkdown(as, NSMakeRange(start + skip,
                                            content.length - skip),
                            baseFont, &pageBreak);
      line = [line stringByTrimmingCharactersInSet: ws];

      if ([line length] == 0 && !pageBreak)
        continue;

      /* separate blocks by a blank line, keep list items together */
      if ([out length] > 0 && !([style isEqualToString: @"Bullet"]
                                && [prevStyle isEqualToString: @"Bullet"]))
        [out appendString: @"\n"];
      prevStyle = style;

      if ([line length] > 0)
        {
          if ([line isEqualToString: @"\\* \\* \\*"])
            line = @"* * *";
          else if ([lead length] == 0)
            line = escapeBlockStart(line);
          if ([style isEqualToString: @"Title"])
            {
              NSUInteger k, w = MAX((NSUInteger)3, [line length]);
              [out appendFormat: @"%@\n", line];
              for (k = 0; k < w; k++)
                [out appendString: @"="];
              [out appendString: @"\n"];
            }
          else
            [out appendFormat: @"%@%@\n", lead, line];
        }
      if (pageBreak)
        {
          if ([line length] > 0)
            [out appendString: @"\n"];
          [out appendFormat: @"%@\n", pageBreakHTML];
          prevStyle = nil;
        }
    }
  if (inCode)
    [out appendString: @"```\n"];
  return out;
}

/* ---------------------------------------------------------------- */
/* page breaks for the RTF that goes to LibreOffice                  */

NSAttributedString *BLMarkPageBreaks(NSAttributedString *as)
{
  NSMutableAttributedString *m = [[as mutableCopy] autorelease];
  NSInteger i;
  for (i = (NSInteger)[m length] - 1; i >= 0; i--)
    if ([[m string] characterAtIndex: i] == NSAttachmentCharacter)
      {
        NSTextAttachment *att = [m attribute: NSAttachmentAttributeName
                                     atIndex: i effectiveRange: NULL];
        if ([[att attachmentCell] isKindOfClass: [BLPageBreakCell class]])
          {
            NSUInteger len = 1;
            NSDictionary *a;
            NSMutableDictionary *na;
            if ((NSUInteger)i + 1 < [m length]
                && [[m string] characterAtIndex: i + 1] == '\n')
              len = 2;
            a = [m attributesAtIndex: i effectiveRange: NULL];
            na = [[a mutableCopy] autorelease];
            [na removeObjectForKey: NSAttachmentAttributeName];
            /* the marker begins the paragraph after the break */
            if ((NSUInteger)i + len < [m length])
              [na setDictionary: [m attributesAtIndex: i + len
                                       effectiveRange: NULL]];
            [m replaceCharactersInRange: NSMakeRange(i, len)
                   withAttributedString:
                     [[[NSAttributedString alloc]
                        initWithString: pageBreakMarker
                            attributes: na] autorelease]];
          }
      }
  return m;
}

NSData *BLRTFPageBreaks(NSData *rtf)
{
  NSString *s = [[[NSString alloc] initWithData: rtf
                                       encoding: NSISOLatin1StringEncoding]
                  autorelease];
  if (s == nil || [s rangeOfString: pageBreakMarker].length == 0)
    return rtf;
  s = [s stringByReplacingOccurrencesOfString: pageBreakMarker
                                   withString: @"\\page "];
  return [s dataUsingEncoding: NSISOLatin1StringEncoding];
}

/* ---------------------------------------------------------------- */
/* external converters                                               */

static NSString *findTool(NSArray *names)
{
  NSString *path = [[[NSProcessInfo processInfo] environment]
                     objectForKey: @"PATH"];
  NSMutableArray *dirs = [NSMutableArray arrayWithArray:
    [(path ? path : @"/usr/bin:/bin") componentsSeparatedByString: @":"]];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSEnumerator *ne = [names objectEnumerator];
  NSString *name;

  [dirs addObject: @"/usr/local/bin"];
  [dirs addObject: @"/usr/lib/libreoffice/program"];
  [dirs addObject: @"/opt/libreoffice/program"];
  [dirs addObject: @"/Applications/LibreOffice.app/Contents/MacOS"];
  while ((name = [ne nextObject]) != nil)
    {
      NSEnumerator *de = [dirs objectEnumerator];
      NSString *d;
      while ((d = [de nextObject]) != nil)
        {
          NSString *p = [d stringByAppendingPathComponent: name];
          if ([d length] && [fm isExecutableFileAtPath: p])
            return p;
        }
    }
  return nil;
}

/* run a tool, waiting at most `timeout' seconds; stdout to outFile */
static BOOL runTool(NSString *tool, NSArray *args, NSString *dir,
                    NSString *outFile, NSTimeInterval timeout,
                    NSString **why)
{
  NSTask *t = [[NSTask new] autorelease];
  NSString *log = [dir stringByAppendingPathComponent: @"stderr.log"];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSFileHandle *errH, *outH;
  NSDate *deadline;

  [fm createFileAtPath: log contents: nil attributes: nil];
  errH = [NSFileHandle fileHandleForWritingAtPath: log];
  if (outFile != nil)
    {
      [fm createFileAtPath: outFile contents: nil attributes: nil];
      outH = [NSFileHandle fileHandleForWritingAtPath: outFile];
    }
  else
    outH = errH;
  [t setLaunchPath: tool];
  [t setArguments: args];
  [t setCurrentDirectoryPath: dir];
  [t setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
  [t setStandardOutput: outH];
  [t setStandardError: errH];
  NS_DURING
    [t launch];
  NS_HANDLER
    if (why)
      *why = [NSString stringWithFormat: @"%@: %@", [tool lastPathComponent],
                       [localException reason]];
    return NO;
  NS_ENDHANDLER

  deadline = [NSDate dateWithTimeIntervalSinceNow: timeout];
  while ([t isRunning] && [deadline timeIntervalSinceNow] > 0)
    [NSThread sleepForTimeInterval: 0.05];
  if ([t isRunning])
    {
      [t terminate];
      if (why)
        *why = [NSString stringWithFormat: @"%@ timed out",
                         [tool lastPathComponent]];
      return NO;
    }
  [errH closeFile];
  if (outH != errH)
    [outH closeFile];
  if ([t terminationStatus] != 0)
    {
      NSString *msg = BLDecodeText([NSData dataWithContentsOfFile: log]);
      msg = [msg stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      if ([msg length] > 300)
        msg = [msg substringFromIndex: [msg length] - 300];
      if (why)
        *why = [NSString stringWithFormat: @"%@ failed (%d)%@%@",
                         [tool lastPathComponent], [t terminationStatus],
                         [msg length] ? @": " : @"", msg ? msg : @""];
      return NO;
    }
  return YES;
}

static NSString *officeFilter(NSString *ext)
{
  NSDictionary *d = [NSDictionary dictionaryWithObjectsAndKeys:
    @"rtf:Rich Text Format", @"rtf",
    @"docx:MS Word 2007 XML", @"docx",
    @"doc:MS Word 97", @"doc",
    @"odt:writer8", @"odt",
    @"txt:Text (encoded):UTF8", @"txt",
    nil];
  return [d objectForKey: ext];
}

static NSString *pandocFormat(NSString *ext)
{
  NSDictionary *d = [NSDictionary dictionaryWithObjectsAndKeys:
    @"docx", @"docx", @"odt", @"odt", @"markdown", @"md",
    @"plain", @"txt", nil];
  return [d objectForKey: ext];
}

static NSString *officeProfileURL(void)
{
  NSArray *libs = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,
                                                      NSUserDomainMask, YES);
  NSString *dir = [libs count] ? [libs objectAtIndex: 0]
    : NSTemporaryDirectory();
  dir = [dir stringByAppendingPathComponent: @"BunchLetters/LibreOffice"];
  [[NSFileManager defaultManager] createDirectoryAtPath: dir
                            withIntermediateDirectories: YES
                                             attributes: nil error: NULL];
  return [[NSURL fileURLWithPath: dir] absoluteString];
}

NSData *BLConvertDocument(NSData *data, NSString *fromExt, NSString *toExt,
                          NSString **why)
{
  NSFileManager *fm = [NSFileManager defaultManager];
  static unsigned counter = 0;
  NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [NSString stringWithFormat: @"BunchLetters-%d-%u",
              (int)getpid(), ++counter]];
  NSString *in, *outPath, *tool;
  NSData *result = nil;
  NSMutableArray *errors = [NSMutableArray array];
  NSString *err = nil;

  [fm removeItemAtPath: dir error: NULL];
  if (![fm createDirectoryAtPath: dir withIntermediateDirectories: YES
                      attributes: nil error: NULL])
    {
      if (why)
        *why = @"cannot create a temporary directory";
      return nil;
    }
  in = [dir stringByAppendingPathComponent:
              [@"in" stringByAppendingPathExtension: fromExt]];
  [data writeToFile: in atomically: NO];

  /* 1. LibreOffice (reads everything but Markdown) */
  if (![fromExt isEqualToString: @"md"] && officeFilter(toExt) != nil
      && (tool = findTool([NSArray arrayWithObjects: @"soffice",
                                   @"libreoffice", @"lowriter", nil])) != nil)
    {
      NSString *odir = [dir stringByAppendingPathComponent: @"out"];
      [fm createDirectoryAtPath: odir withIntermediateDirectories: YES
                     attributes: nil error: NULL];
      outPath = [odir stringByAppendingPathComponent:
                        [@"in" stringByAppendingPathExtension: toExt]];
      if (runTool(tool, [NSArray arrayWithObjects:
                  [@"-env:UserInstallation=" stringByAppendingString:
                     officeProfileURL()],
                  @"--headless", @"--invisible", @"--nologo",
                  @"--norestore", @"--nolockcheck", @"--nodefault",
                  @"--convert-to", officeFilter(toExt),
                  @"--outdir", odir, in, nil],
                  dir, nil, 180, &err))
        {
          result = [NSData dataWithContentsOfFile: outPath];
          if (result == nil)
            [errors addObject: [NSString stringWithFormat:
                                  @"%@ could not convert the file",
                                  [tool lastPathComponent]]];
        }
      else
        [errors addObject: err];
    }

  /* 2. pandoc (no .doc) */
  if (result == nil && pandocFormat(fromExt) && pandocFormat(toExt)
      && (tool = findTool([NSArray arrayWithObject: @"pandoc"])) != nil)
    {
      outPath = [dir stringByAppendingPathComponent:
                       [@"out" stringByAppendingPathExtension: toExt]];
      if (runTool(tool, [NSArray arrayWithObjects:
                  @"-f", pandocFormat(fromExt), @"-t", pandocFormat(toExt),
                  @"-s", @"-o", outPath, in, nil], dir, nil, 120, &err))
        result = [NSData dataWithContentsOfFile: outPath];
      else
        [errors addObject: err];
    }

  /* 3. antiword / catdoc for old Word files, text only */
  if (result == nil && [fromExt isEqualToString: @"doc"]
      && [toExt isEqualToString: @"txt"])
    {
      NSArray *tools = [NSArray arrayWithObjects: @"antiword", @"catdoc",
                                @"wvText", nil];
      NSUInteger k;
      for (k = 0; k < [tools count] && result == nil; k++)
        if ((tool = findTool([NSArray arrayWithObject:
                                [tools objectAtIndex: k]])) != nil)
          {
            outPath = [dir stringByAppendingPathComponent: @"out.txt"];
            if ([[tools objectAtIndex: k] isEqualToString: @"wvText"]
                ? runTool(tool, [NSArray arrayWithObjects: in, outPath, nil],
                          dir, nil, 60, &err)
                : runTool(tool, [NSArray arrayWithObject: in], dir, outPath,
                          60, &err))
              result = [NSData dataWithContentsOfFile: outPath];
            else
              [errors addObject: err];
          }
    }

  [fm removeItemAtPath: dir error: NULL];
  if ([result length] == 0)
    result = nil;
  if (result == nil && why)
    {
      if ([errors count] > 0)
        *why = [errors componentsJoinedByString: @"\n"];
      else
        *why = [NSString stringWithFormat:
          @"No converter for .%@ to .%@ found. Please install LibreOffice "
          @"(soffice)%@.", fromExt, toExt,
          [fromExt isEqualToString: @"doc"] || [toExt isEqualToString: @"doc"]
            ? @" or antiword" : @" or pandoc"];
    }
  return result;
}

/* ---------------------------------------------------------------- */
/* RTF from other programs                                           */

static BOOL isLetter(unsigned char c)
{
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
}

NSData *BLFixRTFForReading(NSData *rtf)
{
  static const char *dests[] = {
    "stylesheet", "fonttbl", "colortbl", "info", "listtable",
    "listoverridetable", "pict", "shppict", "nonshppict", "object",
    "fldinst", "themedata", "colorschememapping", "latentstyles",
    "datastore", "xmlnstbl", "rsidtbl", "generator", "pgdsctbl",
    "header", "footer", "headerl", "headerr", "headerf", "footerl",
    "footerr", "footerf", "footnote", NULL };
  const unsigned char *b = [rtf bytes];
  NSUInteger n = [rtf length], i = 0;
  NSMutableData *out = [NSMutableData dataWithCapacity: n];
  int ucStack[256];
  int depth = 0, uc = 1, skipDepth = -1;
  long pendingSkip = 0;
  BOOL groupStart = NO, sawText = NO, changed = NO;

#define EMIT(p, l) [out appendBytes: (p) length: (l)]
  while (i < n)
    {
      unsigned char c = b[i];

      if (pendingSkip > 0 && c != '{' && c != '}')
        {
          if (c == '\r' || c == '\n')
            i++;
          else if (c == '\\' && i + 1 < n && b[i + 1] == '\'')
            i += 4, pendingSkip--;
          else if (c == '\\' && i + 1 < n && isLetter(b[i + 1]))
            {
              i++;
              while (i < n && isLetter(b[i])) i++;
              if (i < n && b[i] == '-') i++;
              while (i < n && b[i] >= '0' && b[i] <= '9') i++;
              if (i < n && b[i] == ' ') i++;
              pendingSkip--;
            }
          else if (c == '\\')
            i += 2, pendingSkip--;
          else
            i++, pendingSkip--;
          changed = YES;
          continue;
        }
      pendingSkip = 0;

      if (c == '{')
        {
          if (depth < 255)
            ucStack[depth] = uc;
          depth++;
          groupStart = YES;
          EMIT(b + i, 1);
          i++;
          continue;
        }
      if (c == '}')
        {
          depth--;
          if (depth >= 0 && depth < 255)
            uc = ucStack[depth];
          if (skipDepth >= 0 && depth < skipDepth)
            skipDepth = -1;
          groupStart = NO;
          EMIT(b + i, 1);
          i++;
          continue;
        }
      if (c == '\\' && i + 1 < n && isLetter(b[i + 1]))
        {
          NSUInteger ws = i + 1, we, ps, pe;
          char word[33];
          long param = 0;
          BOOL hasParam = NO;
          we = ws;
          while (we < n && isLetter(b[we])) we++;
          ps = pe = we;
          if (pe < n && b[pe] == '-') pe++;
          while (pe < n && b[pe] >= '0' && b[pe] <= '9') pe++, hasParam = YES;
          if (hasParam)
            param = strtol([[[[NSString alloc] initWithBytes: b + ps
                              length: pe - ps encoding: NSASCIIStringEncoding]
                             autorelease] UTF8String], NULL, 10);
          memset(word, 0, sizeof word);
          memcpy(word, b + ws, MIN(we - ws, (NSUInteger)32));
          i = (pe < n && b[pe] == ' ') ? pe + 1 : pe;

          if (groupStart && skipDepth < 0)
            {
              int k;
              for (k = 0; dests[k] != NULL; k++)
                if (strcmp(word, dests[k]) == 0)
                  skipDepth = depth;
            }
          groupStart = NO;

          if (strcmp(word, "uc") == 0)
            uc = (int)param;
          if (strcmp(word, "u") == 0)
            {
              char tmp[32];
              snprintf(tmp, sizeof tmp, "\\u%ld ", param);
              EMIT(tmp, strlen(tmp));
              pendingSkip = uc;
              if (skipDepth < 0)
                sawText = YES;
              continue;
            }
          if ((strcmp(word, "page") == 0 || strcmp(word, "pagebb") == 0)
              && skipDepth < 0 && sawText)
            {
              EMIT("\\'0c", 4);
              changed = YES;
              continue;
            }
          if (strcmp(word, "bin") == 0 && param > 0)
            {
              NSUInteger len = MIN((NSUInteger)param, n - i);
              EMIT(b + ws - 1, i - ws + 1);
              EMIT(b + i, len);
              i += len;
              continue;
            }
          EMIT(b + ws - 1, i - ws + 1);
          continue;
        }
      if (c == '\\' && i + 1 < n)
        {
          unsigned char d = b[i + 1];
          if (d == '*' && groupStart && skipDepth < 0)
            skipDepth = depth;
          if (d == '\'')
            {
              EMIT(b + i, MIN((NSUInteger)4, n - i));
              if (skipDepth < 0)
                sawText = YES;
              i += 4;
            }
          else
            {
              EMIT(b + i, 2);
              i += 2;
            }
          if (d != '*')
            groupStart = NO;
          continue;
        }
      if (c != '\r' && c != '\n')
        {
          groupStart = NO;
          if (skipDepth < 0 && c != ' ' && c != '\t')
            sawText = YES;
        }
      EMIT(b + i, 1);
      i++;
    }
#undef EMIT
  return changed ? out : rtf;
}

NSAttributedString *BLImportOfficeDocument(NSData *data, NSString *ext,
                                           NSDictionary **docAttrs,
                                           NSString **why)
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSMutableArray *errors = [NSMutableArray array];
  NSString *err = nil, *tool;
  NSAttributedString *as = nil;
  NSData *conv;

  /* LibreOffice -> RTF keeps fonts, sizes, indents, page layout */
  if ((conv = BLConvertDocument(data, ext, @"rtf", &err)) != nil)
    {
      as = [[[NSAttributedString alloc]
              initWithRTF: BLFixRTFForReading(conv)
              documentAttributes: docAttrs] autorelease];
      if (as != nil)
        return as;
    }
  else if (err)
    [errors addObject: err];

  /* pandoc -> Markdown maps headings, lists, quotes to our styles */
  if (![ext isEqualToString: @"doc"] && ![ext isEqualToString: @"sxw"]
      && ![ext isEqualToString: @"wpd"]
      && (tool = findTool([NSArray arrayWithObject: @"pandoc"])) != nil)
    {
      NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [NSString stringWithFormat: @"BunchLetters-%d-pandoc", (int)getpid()]];
      NSString *in = [dir stringByAppendingPathComponent:
                            [@"in" stringByAppendingPathExtension: ext]];
      NSString *outPath = [dir stringByAppendingPathComponent: @"out.md"];
      [fm removeItemAtPath: dir error: NULL];
      [fm createDirectoryAtPath: dir withIntermediateDirectories: YES
                     attributes: nil error: NULL];
      [data writeToFile: in atomically: NO];
      if (runTool(tool, [NSArray arrayWithObjects: @"-f", ext,
                  @"-t", @"gfm-raw_html+raw_html", @"--wrap=none",
                  @"-o", outPath, in, nil], dir, nil, 120, &err))
        {
          NSString *md = BLDecodeText([NSData dataWithContentsOfFile:
                                                outPath]);
          if (md != nil)
            as = BLAttributedStringFromMarkdown(md);
        }
      else
        [errors addObject: err];
      [fm removeItemAtPath: dir error: NULL];
      if (as != nil)
        return as;
    }

  /* last resort: text only */
  if ((conv = BLConvertDocument(data, ext, @"txt", &err)) != nil)
    {
      NSString *s = BLDecodeText(conv);
      if (s != nil)
        return [[[NSAttributedString alloc]
                  initWithString: s
                      attributes: [BLStyles attributesForStyle: @"Normal"]]
                 autorelease];
    }
  else if (err && ![errors containsObject: err])
    [errors addObject: err];
  if (why)
    *why = [errors count] ? [errors componentsJoinedByString: @"\n"]
      : @"The converted document could not be read.";
  return nil;
}

NSData *BLExportOfficeDocument(NSData *rtf, NSString *markdown,
                               NSString *ext, NSString **why)
{
  NSString *err1 = nil, *err2 = nil;
  NSData *d = BLConvertDocument(rtf, @"rtf", ext, &err1);
  if (d == nil && ![ext isEqualToString: @"doc"])
    {
      /* pandoc drops raw <u>/<sub>/<sup> in Word/ODT; use its syntax */
      NSMutableString *m = [[markdown mutableCopy] autorelease];
      NSString *map[] = { @"<u>", @"[", @"</u>", @"]{.underline}",
                          @"<sub>", @"~", @"</sub>", @"~",
                          @"<sup>", @"^", @"</sup>", @"^", nil };
      int k;
      for (k = 0; map[k] != nil; k += 2)
        [m replaceOccurrencesOfString: map[k] withString: map[k + 1]
                              options: 0 range: NSMakeRange(0, [m length])];
      d = BLConvertDocument([m dataUsingEncoding: NSUTF8StringEncoding],
                            @"md", ext, &err2);
    }
  if (d == nil && why)
    *why = err2 && ![err2 isEqualToString: err1]
      ? [NSString stringWithFormat: @"%@\n%@", err1, err2] : err1;
  return d;
}
