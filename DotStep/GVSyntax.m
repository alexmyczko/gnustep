#import "GVSyntax.h"

static BOOL isIDStart(unichar c)
{
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_' || c >= 128;
}

static BOOL isIDChar(unichar c)
{
  return isIDStart(c) || (c >= '0' && c <= '9');
}

GVToken *GVTokenize(NSString *s, NSUInteger *count)
{
  NSUInteger len = [s length], i = 0, n = 0, cap = 256;
  unichar *b = malloc(sizeof(unichar) * (len + 1));
  GVToken *t = malloc(sizeof(GVToken) * cap);
  BOOL lineStart = YES;

  [s getCharacters: b];
  b[len] = 0;
  while (i < len)
    {
      unichar c = b[i];
      GVToken k;
      if (c == '\n') { lineStart = YES; i++; continue; }
      if (c == ' ' || c == '\t' || c == '\r' || c == '\f') { i++; continue; }
      k.start = i;
      k.ch = 0;
      if (c == '#' && lineStart)
        {
          while (i < len && b[i] != '\n') i++;
          k.type = GVTokComment;
        }
      else if (c == '/' && i + 1 < len && b[i + 1] == '/')
        {
          while (i < len && b[i] != '\n') i++;
          k.type = GVTokComment;
        }
      else if (c == '/' && i + 1 < len && b[i + 1] == '*')
        {
          i += 2;
          while (i < len && !(b[i] == '*' && i + 1 < len && b[i + 1] == '/')) i++;
          i = (i + 2 <= len) ? i + 2 : len;
          k.type = GVTokComment;
        }
      else if (c == '"')
        {
          i++;
          while (i < len && b[i] != '"')
            {
              if (b[i] == '\\' && i + 1 < len) i++;
              i++;
            }
          if (i < len) i++;
          k.type = GVTokString;
        }
      else if (c == '<')
        {
          int depth = 0;
          while (i < len)
            {
              if (b[i] == '<') depth++;
              else if (b[i] == '>') { depth--; if (depth == 0) { i++; break; } }
              i++;
            }
          k.type = GVTokHTML;
        }
      else if ((c == '-' && i + 1 < len && (b[i + 1] == '>' || b[i + 1] == '-')))
        {
          i += 2;
          k.type = GVTokEdgeOp;
        }
      else if ((c >= '0' && c <= '9') || c == '.'
               || (c == '-' && i + 1 < len && ((b[i+1] >= '0' && b[i+1] <= '9') || b[i+1] == '.')))
        {
          i++;
          while (i < len && ((b[i] >= '0' && b[i] <= '9') || b[i] == '.')) i++;
          k.type = GVTokNumber;
        }
      else if (isIDStart(c))
        {
          NSString *w;
          while (i < len && isIDChar(b[i])) i++;
          w = [[NSString stringWithCharacters: b + k.start length: i - k.start]
                lowercaseString];
          if ([w isEqualToString: @"graph"] || [w isEqualToString: @"digraph"]
              || [w isEqualToString: @"subgraph"] || [w isEqualToString: @"node"]
              || [w isEqualToString: @"edge"] || [w isEqualToString: @"strict"])
            k.type = GVTokKeyword;
          else
            k.type = GVTokID;
        }
      else if (c == '{' || c == '}' || c == '[' || c == ']' || c == '='
               || c == ';' || c == ',' || c == ':')
        {
          i++;
          k.type = GVTokPunct;
          k.ch = c;
        }
      else
        {
          i++;
          k.type = GVTokOther;
          k.ch = c;
        }
      lineStart = NO;
      k.length = i - k.start;
      if (n == cap)
        {
          cap *= 2;
          t = realloc(t, sizeof(GVToken) * cap);
        }
      t[n++] = k;
    }
  free(b);
  *count = n;
  return t;
}

NSString *GVTokenValue(NSString *src, GVToken t)
{
  NSString *s = [src substringWithRange: NSMakeRange(t.start, t.length)];
  if (t.type == GVTokString && [s length] >= 2)
    {
      s = [s substringWithRange: NSMakeRange(1, [s length] - 2)];
      s = [s stringByReplacingOccurrencesOfString: @"\\\"" withString: @"\""];
      s = [s stringByReplacingOccurrencesOfString: @"\\\n" withString: @""];
    }
  return s;
}

/* ---- highlighting ----------------------------------------------------- */

static BOOL darkColors = NO;

void GVSetHighlightColorsDark(BOOL dark)
{
  darkColors = dark;
}

static NSColor *rgb(float r, float g, float b)
{
  return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: 1];
}

void GVHighlight(NSTextStorage *ts, NSFont *font)
{
  NSString *s = [ts string];
  NSUInteger n, i;
  GVToken *t = GVTokenize(s, &n);
  NSColor *cText = darkColors ? rgb(0.9, 0.9, 0.9) : [NSColor blackColor];
  NSColor *cComment = darkColors ? rgb(0.5, 0.6, 0.5) : rgb(0.45, 0.5, 0.45);
  NSColor *cString = darkColors ? rgb(1.0, 0.6, 0.5) : rgb(0.70, 0.10, 0.10);
  NSColor *cHTML = darkColors ? rgb(0.8, 0.6, 1.0) : rgb(0.50, 0.15, 0.60);
  NSColor *cKey = darkColors ? rgb(0.5, 0.7, 1.0) : rgb(0.05, 0.20, 0.75);
  NSColor *cNum = darkColors ? rgb(0.6, 0.9, 0.6) : rgb(0.10, 0.50, 0.10);
  NSColor *cAttr = darkColors ? rgb(0.4, 0.9, 0.9) : rgb(0.00, 0.45, 0.50);
  NSColor *cOp = darkColors ? rgb(1.0, 0.8, 0.3) : rgb(0.75, 0.35, 0.00);
  NSFont *bold = [[NSFontManager sharedFontManager] convertFont: font
                                                    toHaveTrait: NSBoldFontMask];
  NSFont *ital = [[NSFontManager sharedFontManager] convertFont: font
                                                    toHaveTrait: NSItalicFontMask];

  [ts beginEditing];
  [ts setAttributes: [NSDictionary dictionaryWithObjectsAndKeys:
                        font, NSFontAttributeName,
                        cText, NSForegroundColorAttributeName, nil]
              range: NSMakeRange(0, [s length])];
  for (i = 0; i < n; i++)
    {
      NSRange r = NSMakeRange(t[i].start, t[i].length);
      NSColor *c = nil;
      NSFont *f = nil;
      switch (t[i].type)
        {
        case GVTokComment: c = cComment; f = ital; break;
        case GVTokString: c = cString; break;
        case GVTokHTML: c = cHTML; break;
        case GVTokKeyword: c = cKey; f = bold; break;
        case GVTokNumber: c = cNum; break;
        case GVTokEdgeOp: c = cOp; f = bold; break;
        case GVTokID:
          if (i + 1 < n && t[i + 1].type == GVTokPunct && t[i + 1].ch == '=')
            c = cAttr;
          break;
        case GVTokPunct:
          if (t[i].ch == '{' || t[i].ch == '}' || t[i].ch == '[' || t[i].ch == ']')
            f = bold;
          break;
        default: break;
        }
      if (c)
        [ts addAttribute: NSForegroundColorAttributeName value: c range: r];
      if (f)
        [ts addAttribute: NSFontAttributeName value: f range: r];
    }
  [ts endEditing];
  free(t);
}

/* ---- source navigation ------------------------------------------------ */

NSUInteger GVAppendLocation(NSString *src)
{
  NSUInteger n, i, res = NSNotFound;
  GVToken *t = GVTokenize(src, &n);
  for (i = n; i > 0; i--)
    if (t[i - 1].type == GVTokPunct && t[i - 1].ch == '}')
      {
        res = t[i - 1].start;
        break;
      }
  free(t);
  return res;
}

NSRange GVRangeOfLine(NSString *src, int line)
{
  NSUInteger idx = 0, len = [src length];
  int l = 1;
  NSRange r;
  while (l < line && idx < len)
    {
      NSRange nl = [src rangeOfString: @"\n" options: 0
                                range: NSMakeRange(idx, len - idx)];
      if (nl.location == NSNotFound)
        break;
      idx = NSMaxRange(nl);
      l++;
    }
  if (idx > len) idx = len;
  r = [src lineRangeForRange: NSMakeRange(idx, 0)];
  return r;
}

int GVLineOfIndex(NSString *src, NSUInteger idx, int *column)
{
  NSUInteger i, len = [src length], ls = 0;
  int line = 1;
  if (idx > len) idx = len;
  for (i = 0; i < idx; i++)
    if ([src characterAtIndex: i] == '\n')
      {
        line++;
        ls = i + 1;
      }
  if (column)
    *column = (int)(idx - ls) + 1;
  return line;
}

static BOOL tokIsID(GVToken t)
{
  return t.type == GVTokID || t.type == GVTokString || t.type == GVTokNumber
    || t.type == GVTokHTML;
}

/* Find the first occurrence of name used as a node ID (not as an attribute
   name or value).  Prefers an occurrence that starts a node statement
   with attributes, i.e. "name [". */
NSRange GVFindNode(NSString *src, NSString *name)
{
  NSUInteger n, i;
  GVToken *t = GVTokenize(src, &n);
  NSRange first = NSMakeRange(NSNotFound, 0);
  int depth = 0;
  for (i = 0; i < n; i++)
    {
      if (t[i].type == GVTokPunct && t[i].ch == '[') depth++;
      if (t[i].type == GVTokPunct && t[i].ch == ']') depth--;
      if (depth > 0 || !tokIsID(t[i]))
        continue;
      if (i > 0 && t[i - 1].type == GVTokKeyword)  /* graph/subgraph name */
        continue;
      if (i + 1 < n && t[i + 1].type == GVTokPunct && t[i + 1].ch == '=')
        continue;
      if (i > 0 && t[i - 1].type == GVTokPunct && t[i - 1].ch == '=')
        continue;
      if (![GVTokenValue(src, t[i]) isEqualToString: name])
        continue;
      if (first.location == NSNotFound)
        first = NSMakeRange(t[i].start, t[i].length);
      if (i + 1 < n && t[i + 1].type == GVTokPunct && t[i + 1].ch == '['
          && (i == 0 || t[i - 1].type != GVTokEdgeOp))
        {
          first = NSMakeRange(t[i].start, t[i].length);
          break;
        }
    }
  free(t);
  return first;
}

NSRange GVFindEdge(NSString *src, NSString *tail, NSString *head)
{
  NSUInteger n, i;
  GVToken *t = GVTokenize(src, &n);
  NSRange res = NSMakeRange(NSNotFound, 0);
  for (i = 0; i + 2 < n; i++)
    {
      NSUInteger j = i + 1;
      if (!tokIsID(t[i]) || ![GVTokenValue(src, t[i]) isEqualToString: tail])
        continue;
      /* skip optional :port[:compass] */
      while (j + 1 < n && t[j].type == GVTokPunct && t[j].ch == ':')
        j += 2;
      if (j + 1 < n && t[j].type == GVTokEdgeOp && tokIsID(t[j + 1])
          && [GVTokenValue(src, t[j + 1]) isEqualToString: head])
        {
          res = NSMakeRange(t[i].start, NSMaxRange(NSMakeRange(t[j + 1].start, t[j + 1].length)) - t[i].start);
          break;
        }
    }
  free(t);
  return res;
}

NSString *GVQuoteID(NSString *s)
{
  NSUInteger i, len = [s length];
  BOOL plain = len > 0 && isIDStart([s characterAtIndex: 0]);
  BOOL numeric = len > 0;
  NSString *lc = [s lowercaseString];

  for (i = 0; i < len && plain; i++)
    if (!isIDChar([s characterAtIndex: i]))
      plain = NO;
  for (i = 0; i < len && numeric; i++)
    {
      unichar c = [s characterAtIndex: i];
      if (!((c >= '0' && c <= '9') || c == '.' || (c == '-' && i == 0)))
        numeric = NO;
    }
  if ([lc isEqualToString: @"graph"] || [lc isEqualToString: @"node"]
      || [lc isEqualToString: @"edge"] || [lc isEqualToString: @"digraph"]
      || [lc isEqualToString: @"subgraph"] || [lc isEqualToString: @"strict"])
    plain = NO;
  if (plain || numeric)
    return s;
  if (len > 1 && [s characterAtIndex: 0] == '<' && [s characterAtIndex: len - 1] == '>')
    return s;   /* HTML label */
  return [NSString stringWithFormat: @"\"%@\"",
                   [s stringByReplacingOccurrencesOfString: @"\"" withString: @"\\\""]];
}

NSString *GVUniqueNodeName(NSString *src, NSString *prefix)
{
  NSUInteger n, i;
  GVToken *t = GVTokenize(src, &n);
  NSMutableSet *used = [NSMutableSet set];
  int k = 1;
  for (i = 0; i < n; i++)
    if (tokIsID(t[i]))
      [used addObject: GVTokenValue(src, t[i])];
  free(t);
  while ([used containsObject: [NSString stringWithFormat: @"%@%d", prefix, k]])
    k++;
  return [NSString stringWithFormat: @"%@%d", prefix, k];
}

NSString *GVReindent(NSString *src, int width)
{
  NSArray *lines = [src componentsSeparatedByString: @"\n"];
  NSMutableString *out = [NSMutableString string];
  NSUInteger i;
  int depth = 0;
  BOOL inComment = NO;
  NSString *unit = [@"" stringByPaddingToLength: width withString: @" " startingAtIndex: 0];

  for (i = 0; i < [lines count]; i++)
    {
      NSString *l = [[lines objectAtIndex: i] stringByTrimmingCharactersInSet:
                       [NSCharacterSet whitespaceCharacterSet]];
      NSUInteger n, j;
      GVToken *t;
      int opens = 0, closesLead = 0, d;
      BOOL lead = YES;
      if (inComment)
        {
          [out appendFormat: @"%@%@", [lines objectAtIndex: i],
               i + 1 < [lines count] ? @"\n" : @""];
          if ([l rangeOfString: @"*/"].location != NSNotFound)
            inComment = NO;
          continue;
        }
      t = GVTokenize(l, &n);
      for (j = 0; j < n; j++)
        {
          if (t[j].type == GVTokPunct && t[j].ch == '{') { opens++; lead = NO; }
          else if (t[j].type == GVTokPunct && t[j].ch == '}')
            { if (lead) closesLead++; else opens--; }
          else lead = NO;
          if (t[j].type == GVTokComment && j == n - 1
              && [l hasSuffix: @"*/"] == NO
              && [[l substringWithRange: NSMakeRange(t[j].start, 2 < t[j].length ? 2 : t[j].length)]
                   isEqualToString: @"/*"])
            inComment = YES;
        }
      free(t);
      depth -= closesLead;
      if (depth < 0) depth = 0;
      if ([l length])
        for (d = 0; d < depth; d++)
          [out appendString: unit];
      [out appendString: l];
      if (i + 1 < [lines count])
        [out appendString: @"\n"];
      depth += opens;
      if (depth < 0) depth = 0;
    }
  return out;
}
