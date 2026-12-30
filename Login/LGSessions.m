#import "LGSessions.h"
#include <unistd.h>

NSDictionary *LGParseDesktopFile(NSString *file)
{
  NSString *s = [NSString stringWithContentsOfFile: file
                                          encoding: NSUTF8StringEncoding
                                             error: NULL];
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  NSEnumerator *e;
  NSString *line;
  BOOL inEntry = NO;

  if (s == nil) return nil;
  e = [[s componentsSeparatedByString: @"\n"] objectEnumerator];
  while ((line = [e nextObject]) != nil)
    {
      NSRange r;
      line = [line stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      if ([line length] == 0 || [line hasPrefix: @"#"]) continue;
      if ([line hasPrefix: @"["])
        {
          inEntry = [line isEqualToString: @"[Desktop Entry]"];
          continue;
        }
      if (!inEntry) continue;
      r = [line rangeOfString: @"="];
      if (r.location == NSNotFound) continue;
      {
        NSString *k = [[line substringToIndex: r.location]
                         stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceCharacterSet]];
        NSString *v = [[line substringFromIndex: NSMaxRange(r)]
                         stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceCharacterSet]];
        if ([d objectForKey: k] == nil)
          [d setObject: v forKey: k];
      }
    }
  return d;
}

NSArray *LGSplitExec(NSString *exec)
{
  NSMutableArray *args = [NSMutableArray array];
  NSMutableString *cur = nil;
  NSUInteger i, n = [exec length];
  BOOL quoted = NO;

  for (i = 0; i < n; i++)
    {
      unichar c = [exec characterAtIndex: i];
      if (quoted)
        {
          if (c == '"')
            quoted = NO;
          else if (c == '\\' && i + 1 < n)
            {
              unichar nx = [exec characterAtIndex: i + 1];
              if (nx == '"' || nx == '`' || nx == '$' || nx == '\\')
                { [cur appendFormat: @"%C", nx]; i++; }
              else
                [cur appendFormat: @"%C", c];
            }
          else
            [cur appendFormat: @"%C", c];
          continue;
        }
      if (c == ' ' || c == '\t')
        {
          if (cur != nil) { [args addObject: cur]; cur = nil; }
          continue;
        }
      if (cur == nil) cur = [NSMutableString string];
      if (c == '"')
        quoted = YES;
      else if (c == '%' && i + 1 < n)
        {
          unichar nx = [exec characterAtIndex: ++i];
          if (nx == '%') [cur appendString: @"%"];
          /* every other field code (%f %U %i %c %k ...) expands to nothing */
        }
      else
        [cur appendFormat: @"%C", c];
    }
  if (cur != nil && [cur length] > 0) [args addObject: cur];
  return args;
}

BOOL LGProgramExists(NSString *prog)
{
  NSEnumerator *e;
  NSString *dir;

  if ([prog length] == 0) return NO;
  if ([prog isAbsolutePath])
    return access([prog fileSystemRepresentation], X_OK) == 0;
  e = [[[[[NSProcessInfo processInfo] environment] objectForKey: @"PATH"]
          componentsSeparatedByString: @":"] objectEnumerator];
  while ((dir = [e nextObject]) != nil)
    {
      NSString *p = [dir stringByAppendingPathComponent: prog];
      if ([dir length] && access([p fileSystemRepresentation], X_OK) == 0)
        return YES;
    }
  return NO;
}

static BOOL isTrue(NSString *v)
{
  return [v isEqualToString: @"true"] || [v isEqualToString: @"1"];
}

/* Name[ll_CC] / Name[ll] / Name for the current LANG */
static NSString *localized(NSDictionary *d, NSString *key)
{
  NSString *lang = [[[NSProcessInfo processInfo] environment] objectForKey: @"LANG"];
  if ([lang length] > 0)
    {
      NSString *full = [[lang componentsSeparatedByString: @"."] objectAtIndex: 0];
      NSString *shrt = [[full componentsSeparatedByString: @"_"] objectAtIndex: 0];
      NSString *v = [d objectForKey: [NSString stringWithFormat: @"%@[%@]", key, full]];
      if (v == nil)
        v = [d objectForKey: [NSString stringWithFormat: @"%@[%@]", key, shrt]];
      if (v != nil) return v;
    }
  return [d objectForKey: key];
}

@implementation LGSession

+ (LGSession *) sessionWithFile: (NSString *)file x11: (BOOL)isX11
{
  NSDictionary *d = LGParseDesktopFile(file);
  LGSession *s;
  NSString *tryExec, *ex, *nm;

  if (d == nil) return nil;
  if (isTrue([d objectForKey: @"Hidden"]) || isTrue([d objectForKey: @"NoDisplay"]))
    return nil;
  ex = [d objectForKey: @"Exec"];
  nm = localized(d, @"Name");
  if ([ex length] == 0 || [LGSplitExec(ex) count] == 0) return nil;
  if ([nm length] == 0)
    nm = [[file lastPathComponent] stringByDeletingPathExtension];
  tryExec = [d objectForKey: @"TryExec"];
  if (tryExec != nil && !LGProgramExists(tryExec)) return nil;

  s = [[self new] autorelease];
  s->x11 = isX11;
  s->ident = [[NSString alloc] initWithFormat: @"%@/%@", isX11 ? @"x11" : @"wayland",
                [[file lastPathComponent] stringByDeletingPathExtension]];
  s->name = [nm copy];
  s->exec = [ex copy];
  s->desktopNames = [[d objectForKey: @"DesktopNames"] copy];
  return s;
}

- (void) dealloc
{
  [ident release]; [name release]; [exec release]; [desktopNames release];
  [super dealloc];
}

- (NSString *) ident { return ident; }
- (NSString *) name { return name; }
- (void) setName: (NSString *)n { ASSIGNCOPY(name, n); }
- (NSString *) exec { return exec; }
- (BOOL) isX11 { return x11; }

- (NSArray *) commandWithX11Wrapper: (NSString *)x11Wrapper
{
  if (x11)
    /* The wrapper starts an X server on this VT and runs the session
       through the Debian Xsession scripts; it gets the Exec line as one
       argument, exactly as /etc/X11/Xsession expects it. */
    return [NSArray arrayWithObjects: x11Wrapper, exec, nil];
  return LGSplitExec(exec);
}

- (NSArray *) environment
{
  NSMutableArray *env = [NSMutableArray array];
  NSString *base = [[ident componentsSeparatedByString: @"/"] lastObject];
  NSString *dn = desktopNames;

  [env addObject: x11 ? @"XDG_SESSION_TYPE=x11" : @"XDG_SESSION_TYPE=wayland"];
  [env addObject: [@"XDG_SESSION_DESKTOP=" stringByAppendingString: base]];
  if ([dn length] > 0)
    {
      if ([dn hasSuffix: @";"]) dn = [dn substringToIndex: [dn length] - 1];
      dn = [dn stringByReplacingOccurrencesOfString: @";" withString: @":"];
      [env addObject: [@"XDG_CURRENT_DESKTOP=" stringByAppendingString: dn]];
    }
  return env;
}

@end

static void scan(NSArray *dirs, BOOL x11, NSArray *hidden,
                 NSMutableArray *out, NSMutableSet *seen)
{
  NSEnumerator *de = [dirs objectEnumerator];
  NSString *dir;
  NSFileManager *fm = [NSFileManager defaultManager];

  while ((dir = [de nextObject]) != nil)
    {
      NSArray *files = [[fm directoryContentsAtPath: dir]
                          sortedArrayUsingSelector: @selector(compare:)];
      NSEnumerator *fe = [files objectEnumerator];
      NSString *f;
      while ((f = [fe nextObject]) != nil)
        {
          LGSession *s;
          if (![[f pathExtension] isEqualToString: @"desktop"]) continue;
          s = [LGSession sessionWithFile: [dir stringByAppendingPathComponent: f]
                                     x11: x11];
          /* the first directory wins for the same file name (XDG order) */
          if (s == nil || [seen containsObject: [s ident]]) continue;
          [seen addObject: [s ident]];
          if ([hidden containsObject: [s ident]]) continue;
          [out addObject: s];
        }
    }
}

static NSComparisonResult byName(id a, id b, void *ctx)
{
  return [[a name] caseInsensitiveCompare: [b name]];
}

NSArray *LGFindSessions(NSArray *waylandDirs, NSArray *x11Dirs, NSArray *hidden)
{
  NSMutableArray *all = [NSMutableArray array];
  NSMutableSet *seen = [NSMutableSet set];
  NSCountedSet *names = [NSCountedSet set];
  NSEnumerator *e;
  LGSession *s;

  scan(waylandDirs, NO, hidden, all, seen);
  scan(x11Dirs, YES, hidden, all, seen);

  e = [all objectEnumerator];
  while ((s = [e nextObject]) != nil) [names addObject: [s name]];
  e = [all objectEnumerator];
  while ((s = [e nextObject]) != nil)
    if ([names countForObject: [s name]] > 1)
      [s setName: [NSString stringWithFormat: @"%@ (%@)", [s name],
                            [s isX11] ? @"X11" : @"Wayland"]];
  /* mutate names after counting: two X11 sessions sharing a name remain
     ambiguous, which is harmless (the ident is what gets stored) */
  [all sortUsingFunction: byName context: NULL];
  return all;
}
