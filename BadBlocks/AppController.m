/* BadBlocks.app - a GNUstep front end for badblocks(8).
 *
 * badblocks is run as a child process.  Its progress output (-s, on stderr,
 * redrawn with backspaces) is fed through a tiny line emulator and parsed
 * to drive the progress bars; the bad block list (stdout) fills the table.
 *
 * The child is always started through a small /bin/sh wrapper that sends
 * badblocks SIGTERM as soon as a line (or EOF) arrives on its stdin.  That
 * lets the GUI stop a root-owned badblocks started through pkexec without a
 * second authorization, and makes badblocks stop cleanly (restoring the
 * original data in -n mode) if the GUI goes away.
 */
#import "AppController.h"
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
#include <errno.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>

#define DEFAULT_BADBLOCKS @"/usr/sbin/badblocks"
#define PKEXEC @"/usr/bin/pkexec"
#define STDBUF @"/usr/bin/stdbuf"
#define SHELL @"/bin/sh"

/* design size of the form and the smallest size it is laid out at */
#define FORM_W 1000
#define FORM_H 820
#define FORM_MIN_W 1000
#define FORM_MIN_H 760

static NSString *kWrapper =
  @"exec 3<&0\n"
  @"\"$@\" </dev/null 3<&- &\n"
  @"p=$!\n"
  @"( read x <&3; kill -TERM $p ) </dev/null >/dev/null 2>&1 &\n"
  @"r=$!\n"
  @"exec 3<&-\n"
  @"wait $p; s=$?\n"
  @"kill $r 2>/dev/null\n"
  @"exit $s\n";

static NSString *fmtTime(double s)
{
  long t = (long)(s + 0.5);
  return [NSString stringWithFormat: @"%ld:%02ld:%02ld",
                   t / 3600, (t / 60) % 60, t % 60];
}

static NSString *fmtBytes(unsigned long long b)
{
  const char *u[] = { "B", "kB", "MB", "GB", "TB", "PB" };
  double v = b;
  int i = 0;
  while (v >= 1000 && i < 5)
    {
      v /= 1000;
      i++;
    }
  return i == 0 ? [NSString stringWithFormat: @"%llu B", b]
                : [NSString stringWithFormat: @"%.1f %s", v, u[i]];
}

static NSString *shellQuote(NSString *s)
{
  if ([s length] == 0)
    return @"''";
  NSCharacterSet *safe = [NSCharacterSet characterSetWithCharactersInString:
    @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-./=:,+@%"];
  if ([[s stringByTrimmingCharactersInSet: safe] length] == 0)
    return s;
  return [NSString stringWithFormat: @"'%@'",
    [s stringByReplacingOccurrencesOfString: @"'" withString: @"'\\''"]];
}

static NSString *trim(NSString *s)
{
  return [s stringByTrimmingCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *readSys(NSString *path)
{
  NSString *s = [NSString stringWithContentsOfFile: path];
  return s ? trim(s) : nil;
}

/* Parses an unsigned decimal integer filling the whole string. */
static BOOL parseULL(NSString *s, unsigned long long *v)
{
  const char *c = [trim(s) UTF8String];
  char *end;
  if (c == NULL || *c == '\0' || *c == '-' || *c == '+')
    return NO;
  errno = 0;
  *v = strtoull(c, &end, 10);
  return errno == 0 && *end == '\0';
}

static NSColor *okColor(void)
{
  return [NSColor colorWithCalibratedRed: 0 green: 0.5 blue: 0 alpha: 1];
}

@implementation AppController

/* ------------------------------------------------------------------ */
/* UI helpers                                                          */

- (NSTextField *) label: (NSString *)text frame: (NSRect)r in: (NSView *)v
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [f setStringValue: text];
  [f setEditable: NO];
  [f setSelectable: NO];
  [f setBezeled: NO];
  [f setBordered: NO];
  [f setDrawsBackground: NO];
  [v addSubview: f];
  return f;
}

- (NSTextField *) note: (NSString *)text frame: (NSRect)r in: (NSView *)v
{
  NSTextField *f = [self label: text frame: r in: v];
  [[f cell] setWraps: YES];
  [f setFont: [NSFont systemFontOfSize: 10]];
  [f setTextColor: [NSColor darkGrayColor]];
  return f;
}

- (NSTextField *) field: (NSString *)text frame: (NSRect)r in: (NSView *)v
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [f setStringValue: text];
  [f setDelegate: self];
  [v addSubview: f];
  return f;
}

- (NSButton *) check: (NSString *)title frame: (NSRect)r in: (NSView *)v
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setButtonType: NSSwitchButton];
  [b setTitle: title];
  [b setTarget: self];
  [b setAction: @selector(optionChanged:)];
  [v addSubview: b];
  return b;
}

- (NSButton *) button: (NSString *)title frame: (NSRect)r action: (SEL)a
                   in: (NSView *)v
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setTitle: title];
  [b setTarget: self];
  [b setAction: a];
  [v addSubview: b];
  return b;
}

- (NSBox *) box: (NSString *)title frame: (NSRect)r in: (NSView *)v
{
  NSBox *b = [[[NSBox alloc] initWithFrame: r] autorelease];
  [b setTitle: title];
  [b setContentViewMargins: NSMakeSize(6, 4)];
  [v addSubview: b];
  [b sizeToFit];
  [b setFrame: r];
  [b setAutoresizingMask: NSViewMinYMargin];
  return b;
}

/* ------------------------------------------------------------------ */
/* Device discovery (sysfs)                                            */

/* "maj:min" -> mount point (or "swap") for every mounted block device */
- (NSDictionary *) mountedDevices
{
  NSMutableDictionary *m = [NSMutableDictionary dictionary];
  NSArray *files = [NSArray arrayWithObjects: @"/proc/mounts", @"/proc/swaps",
                            nil];
  int fi;
  for (fi = 0; fi < 2; fi++)
    {
      NSString *s = [NSString stringWithContentsOfFile:
                                [files objectAtIndex: fi]];
      NSEnumerator *e = [[s componentsSeparatedByString: @"\n"]
                          objectEnumerator];
      NSString *line;
      while ((line = [e nextObject]) != nil)
        {
          NSArray *w = [line componentsSeparatedByString: @" "];
          struct stat st;
          if ([w count] < 2 || ![[w objectAtIndex: 0] hasPrefix: @"/"])
            continue;
          if (stat([[w objectAtIndex: 0] fileSystemRepresentation], &st) != 0
              || !S_ISBLK(st.st_mode))
            continue;
          NSString *key = [NSString stringWithFormat: @"%u:%u",
                                    major(st.st_rdev), minor(st.st_rdev)];
          NSString *where = fi == 0
            ? [NSString stringWithFormat: @"mounted at %@",
                        [[w objectAtIndex: 1]
                          stringByReplacingOccurrencesOfString: @"\\040"
                                                    withString: @" "]]
            : @"active swap";
          if ([m objectForKey: key] == nil)
            [m setObject: where forKey: key];
        }
    }
  return m;
}

/* Why the device at sysfs dir `sys` must not be written to, or nil. */
- (NSString *) busyReason: (NSString *)sys mounts: (NSDictionary *)mounts
                    depth: (int)depth
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSString *dev = readSys([sys stringByAppendingPathComponent: @"dev"]);
  NSString *r;
  NSEnumerator *e;
  NSString *n;

  if (depth > 8)
    return nil;
  if (dev != nil && (r = [mounts objectForKey: dev]) != nil)
    return r;

  e = [[fm directoryContentsAtPath:
             [sys stringByAppendingPathComponent: @"holders"]] objectEnumerator];
  while ((n = [e nextObject]) != nil)
    {
      NSString *dmName = readSys([NSString stringWithFormat:
                                   @"/sys/class/block/%@/dm/name", n]);
      NSString *sub = [self busyReason: [@"/sys/class/block"
                                          stringByAppendingPathComponent: n]
                                mounts: mounts depth: depth + 1];
      NSString *who = dmName ? dmName : n;
      return sub ? [NSString stringWithFormat: @"used by %@, %@", who, sub]
                 : [NSString stringWithFormat: @"used by %@", who];
    }

  e = [[fm directoryContentsAtPath: sys] objectEnumerator];
  while ((n = [e nextObject]) != nil)
    {
      NSString *p = [sys stringByAppendingPathComponent: n];
      if (![fm fileExistsAtPath: [p stringByAppendingPathComponent:
                                      @"partition"]])
        continue;
      if ((r = [self busyReason: p mounts: mounts depth: depth + 1]) != nil)
        return [NSString stringWithFormat: @"%@ %@", n, r];
    }
  return nil;
}

- (unsigned) sectorSize: (NSString *)sys
{
  NSString *s = readSys([sys stringByAppendingPathComponent:
                               @"queue/physical_block_size"]);
  if (s == nil)
    s = readSys([sys stringByAppendingPathComponent:
                       @"../queue/physical_block_size"]);
  return s ? (unsigned)[s intValue] : 0;
}

- (void) scanDevices: (id)sender
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSDictionary *mounts = [self mountedDevices];
  NSArray *names = [[fm directoryContentsAtPath: @"/sys/class/block"]
                     sortedArrayUsingSelector: @selector(compare:)];
  NSEnumerator *e = [names objectEnumerator];
  NSString *name;

  [devices removeAllObjects];
  while ((name = [e nextObject]) != nil)
    {
      NSString *sys = [@"/sys/class/block" stringByAppendingPathComponent: name];
      unsigned long long sectors = 0;
      NSString *path, *dm, *model, *busy, *title;
      BOOL part;

      if ([name hasPrefix: @"ram"])
        continue;
      if (!parseULL(readSys([sys stringByAppendingPathComponent: @"size"]),
                    &sectors) || sectors == 0)
        continue;
      part = [fm fileExistsAtPath: [sys stringByAppendingPathComponent:
                                         @"partition"]];
      dm = readSys([sys stringByAppendingPathComponent: @"dm/name"]);
      path = dm ? [@"/dev/mapper" stringByAppendingPathComponent: dm]
                : [@"/dev" stringByAppendingPathComponent: name];
      if (![fm fileExistsAtPath: path])
        path = [@"/dev" stringByAppendingPathComponent: name];
      model = readSys([sys stringByAppendingPathComponent: @"device/model"]);
      if (model == nil)
        model = readSys([sys stringByAppendingPathComponent:
                               @"loop/backing_file"]);
      busy = [self busyReason: sys mounts: mounts depth: 0];

      title = [NSString stringWithFormat: @"%@%@  -  %@%@%@%@",
        part ? @"    " : @"", path, fmtBytes(sectors * 512),
        model ? @"  " : @"", model ? model : @"",
        busy ? @"  [in use]" : @""];
      [devices addObject: [NSDictionary dictionaryWithObjectsAndKeys:
        path, @"path", title, @"title",
        [NSNumber numberWithInt: (dm || [name hasPrefix: @"md"]) ? 1
          : ([name hasPrefix: @"loop"] || [name hasPrefix: @"zram"]) ? 2 : 0],
        @"rank", nil]];
    }
  /* physical disks first, then RAID / device-mapper, then loop & zram */
  {
    NSMutableArray *sorted = [NSMutableArray array];
    int rank;
    for (rank = 0; rank < 3; rank++)
      {
        NSEnumerator *de = [devices objectEnumerator];
        NSDictionary *dd;
        while ((dd = [de nextObject]) != nil)
          if ([[dd objectForKey: @"rank"] intValue] == rank)
            [sorted addObject: dd];
      }
    [devices setArray: sorted];
  }

  [devicePopup removeAllItems];
  [devicePopup addItemWithTitle: @"Choose a block device..."];
  e = [devices objectEnumerator];
  NSDictionary *d;
  while ((d = [e nextObject]) != nil)
    [devicePopup addItemWithTitle: [d objectForKey: @"title"]];
  [self selectPopupForDevice];
  if (sender != nil)
    [self optionChanged: deviceField];
}

- (void) selectPopupForDevice
{
  NSUInteger i;
  NSString *cur = trim([deviceField stringValue]);
  [devicePopup selectItemAtIndex: 0];
  for (i = 0; i < [devices count]; i++)
    if ([[[devices objectAtIndex: i] objectForKey: @"path"] isEqual: cur])
      [devicePopup selectItemAtIndex: i + 1];
}

- (void) devicePicked: (id)sender
{
  NSInteger i = [devicePopup indexOfSelectedItem];
  if (i <= 0 || i > (NSInteger)[devices count])
    return;
  [deviceField setStringValue:
    [[devices objectAtIndex: i - 1] objectForKey: @"path"]];
  [self optionChanged: deviceField];
}

/* Fill deviceBytes / deviceBusy / deviceInfo for the path in deviceField. */
- (void) inspectDevice
{
  NSString *path = trim([deviceField stringValue]);
  struct stat st;
  NSString *info;
  NSColor *col = [NSColor darkGrayColor];

  deviceBytes = 0;
  deviceIsBlock = NO;
  [deviceBusy release];
  deviceBusy = nil;

  if ([path length] == 0)
    info = @"No device selected.";
  else if (stat([path fileSystemRepresentation], &st) != 0)
    {
      info = [NSString stringWithFormat: @"%@: %s", path, strerror(errno)];
      col = [NSColor redColor];
    }
  else if (S_ISBLK(st.st_mode))
    {
      NSString *sys = [NSString stringWithFormat: @"/sys/dev/block/%u:%u",
                                major(st.st_rdev), minor(st.st_rdev)];
      unsigned long long sectors = 0;
      NSString *model = readSys([sys stringByAppendingPathComponent:
                                       @"device/model"]);
      NSString *ro = readSys([sys stringByAppendingPathComponent: @"ro"]);
      unsigned ss = [self sectorSize: sys];
      deviceIsBlock = YES;
      if (parseULL(readSys([sys stringByAppendingPathComponent: @"size"]),
                   &sectors))
        deviceBytes = sectors * 512;
      deviceBusy = [[self busyReason: sys mounts: [self mountedDevices]
                               depth: 0] retain];
      NSMutableString *m = [NSMutableString stringWithFormat:
        @"Block device, %@ (%llu bytes)", fmtBytes(deviceBytes), deviceBytes];
      if (ss)
        [m appendFormat: @", %u-byte physical sectors", ss];
      if (model)
        [m appendFormat: @", %@", model];
      if ([ro isEqual: @"1"])
        [m appendString: @", READ-ONLY"];
      if (deviceBusy)
        {
          [m appendFormat: @".  IN USE: %@", deviceBusy];
          col = [NSColor redColor];
        }
      info = m;
    }
  else if (S_ISREG(st.st_mode))
    {
      deviceBytes = st.st_size;
      info = [NSString stringWithFormat:
        @"Regular file (disk image), %@ (%llu bytes)",
        fmtBytes(deviceBytes), deviceBytes];
    }
  else
    {
      info = @"Not a block device or regular file.";
      col = [NSColor redColor];
    }
  [deviceInfo setStringValue: info];
  [deviceInfo setTextColor: col];
}

/* ------------------------------------------------------------------ */
/* Setup                                                               */

- (void) setupMenu
{
  NSMenu *menu = [[[NSMenu alloc] initWithTitle: @"BadBlocks"] autorelease];
  [menu addItemWithTitle: @"Info..."
                  action: @selector(orderFrontStandardInfoPanel:)
           keyEquivalent: @""];
  [menu addItemWithTitle: @"Refresh Devices"
                  action: @selector(scanDevices:)
           keyEquivalent: @"r"];
  [menu addItemWithTitle: @"Save Bad Block List..."
                  action: @selector(saveList:)
           keyEquivalent: @"S"];
  [menu addItemWithTitle: @"Save Log..."
                  action: @selector(saveLog:)
           keyEquivalent: @"s"];
  [menu addItemWithTitle: @"Hide" action: @selector(hide:) keyEquivalent: @"h"];
  [menu addItemWithTitle: @"Quit" action: @selector(terminate:)
           keyEquivalent: @"q"];
  [NSApp setMainMenu: menu];
}

- (void) buildWindow
{
  /* Fit the initial window on screen (e.g. 1280x800 laptop panels). */
  NSRect wr = NSMakeRect(100, 100, FORM_W, FORM_H);
  NSScreen *scr = [NSScreen mainScreen];
  if (scr != nil)
    {
      NSRect vf = [scr visibleFrame];
      float maxW = vf.size.width - 20, maxH = vf.size.height - 40;
      if (wr.size.width > maxW) wr.size.width = maxW;
      if (wr.size.height > maxH) wr.size.height = maxH;
    }
  window = [[NSWindow alloc] initWithContentRect: wr
                                       styleMask: NSTitledWindowMask
                                                | NSClosableWindowMask
                                                | NSMiniaturizableWindowMask
                                                | NSResizableWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [window setTitle: @"BadBlocks"];
  [window setMinSize: NSMakeSize(400, 300)];

  /* The form is laid out at FORM_W x FORM_H inside a scroll view.  The
     form follows the window size but never shrinks below FORM_MIN_*;
     a smaller window (tiling WMs ignore the min size) gets scroll bars
     instead of clipped / negative-size controls. */
  formScroll = [[[NSScrollView alloc]
                  initWithFrame: [[window contentView] bounds]] autorelease];
  [formScroll setHasVerticalScroller: YES];
  [formScroll setHasHorizontalScroller: YES];
  if ([formScroll respondsToSelector: @selector(setAutohidesScrollers:)])
    [formScroll setAutohidesScrollers: YES];
  [formScroll setBorderType: NSNoBorder];
  [formScroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  formView = [[[NSView alloc]
                initWithFrame: NSMakeRect(0, 0, FORM_W, FORM_H)] autorelease];
  [formView setAutoresizesSubviews: YES];
  [formScroll setDocumentView: formView];
  [[window contentView] addSubview: formScroll];
  [[formScroll contentView] setPostsFrameChangedNotifications: YES];
  [[NSNotificationCenter defaultCenter]
    addObserver: self
       selector: @selector(formClipChanged:)
           name: NSViewFrameDidChangeNotification
         object: [formScroll contentView]];
  NSView *cv = formView;
  NSBox *b; NSView *v; int i;

  /* ---- Device ----------------------------------------------------- */
  b = [self box: @"Device" frame: NSMakeRect(10, 715, 980, 98) in: cv];
  [b setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
  v = [b contentView];
  devicePopup = [[[NSPopUpButton alloc]
                   initWithFrame: NSMakeRect(4, 46, 860, 24)
                       pullsDown: NO] autorelease];
  [devicePopup setTarget: self];
  [devicePopup setAction: @selector(devicePicked:)];
  [devicePopup setAutoresizingMask: NSViewWidthSizable];
  [v addSubview: devicePopup];
  refreshButton = [self button: @"Refresh" frame: NSMakeRect(872, 46, 90, 24)
                        action: @selector(scanDevices:) in: v];
  [refreshButton setAutoresizingMask: NSViewMinXMargin];
  [self label: @"Device or image:" frame: NSMakeRect(4, 22, 110, 22) in: v];
  deviceField = [self field: @"" frame: NSMakeRect(118, 22, 746, 22) in: v];
  [deviceField setAutoresizingMask: NSViewWidthSizable];
  deviceBrowse = [self button: @"Browse..." frame: NSMakeRect(872, 21, 90, 24)
                       action: @selector(browseDevice:) in: v];
  [deviceBrowse setAutoresizingMask: NSViewMinXMargin];
  deviceInfo = [self label: @"" frame: NSMakeRect(4, 0, 958, 20) in: v];
  [deviceInfo setAutoresizingMask: NSViewWidthSizable];

  /* ---- Test mode -------------------------------------------------- */
  b = [self box: @"Test Mode" frame: NSMakeRect(10, 520, 320, 190) in: cv];
  v = [b contentView];
  {
    NSString *t[3] = { @"Read-only test (default, safe)",
                       @"Non-destructive read-write (-n)",
                       @"Destructive write test (-w)" };
    for (i = 0; i < 3; i++)
      {
        modeRadio[i] = [[[NSButton alloc]
                          initWithFrame: NSMakeRect(4, 134 - i * 26, 296, 22)]
                         autorelease];
        [modeRadio[i] setButtonType: NSRadioButton];
        [modeRadio[i] setTitle: t[i]];
        [modeRadio[i] setTarget: self];
        [modeRadio[i] setAction: @selector(modeChanged:)];
        [v addSubview: modeRadio[i]];
      }
    [modeRadio[0] setState: NSOnState];
  }
  modeHelp = [self note: @"" frame: NSMakeRect(4, 0, 296, 76) in: v];

  /* ---- Blocks & range --------------------------------------------- */
  b = [self box: @"Blocks & Range" frame: NSMakeRect(340, 520, 320, 190) in: cv];
  v = [b contentView];
  [self label: @"Block size (-b):" frame: NSMakeRect(4, 134, 140, 22) in: v];
  blockSizeCombo = [[[NSComboBox alloc]
                      initWithFrame: NSMakeRect(148, 132, 100, 24)] autorelease];
  [blockSizeCombo addItemsWithObjectValues: [NSArray arrayWithObjects:
    @"512", @"1024", @"2048", @"4096", @"8192", @"16384", @"32768", @"65536",
    nil]];
  [blockSizeCombo setStringValue: @"4096"];
  [blockSizeCombo setDelegate: self];
  [blockSizeCombo setTarget: self];
  [blockSizeCombo setAction: @selector(optionChanged:)];
  [v addSubview: blockSizeCombo];
  [self label: @"bytes" frame: NSMakeRect(252, 134, 50, 22) in: v];

  [self label: @"Blocks at once (-c):" frame: NSMakeRect(4, 106, 140, 22) in: v];
  blocksAtOnceField = [self field: @"64" frame: NSMakeRect(148, 106, 100, 22)
                               in: v];
  [self label: @"Read delay % (-d):" frame: NSMakeRect(4, 80, 140, 22) in: v];
  delayField = [self field: @"0" frame: NSMakeRect(148, 80, 100, 22) in: v];

  [self label: @"First:" frame: NSMakeRect(4, 52, 40, 22) in: v];
  firstField = [self field: @"" frame: NSMakeRect(46, 52, 100, 22) in: v];
  [self label: @"Last:" frame: NSMakeRect(154, 52, 40, 22) in: v];
  lastField = [self field: @"" frame: NSMakeRect(196, 52, 104, 22) in: v];
  rangeInfo = [self note: @"" frame: NSMakeRect(4, 0, 296, 48) in: v];

  /* ---- Patterns & passes ------------------------------------------ */
  b = [self box: @"Patterns & Passes" frame: NSMakeRect(670, 520, 320, 190)
             in: cv];
  [b setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
  v = [b contentView];
  [self label: @"Test patterns (-t), space separated:"
        frame: NSMakeRect(4, 134, 296, 22) in: v];
  patternField = [self field: @"" frame: NSMakeRect(4, 110, 296, 22) in: v];
  [patternField setAutoresizingMask: NSViewWidthSizable];
  patternHelp = [self note: @"" frame: NSMakeRect(4, 58, 296, 50) in: v];
  [patternHelp setAutoresizingMask: NSViewWidthSizable];
  [self label: @"Passes (-p):" frame: NSMakeRect(4, 30, 140, 22) in: v];
  passesField = [self field: @"0" frame: NSMakeRect(148, 30, 60, 22) in: v];
  [self note: @"repeat until N clean passes" frame: NSMakeRect(212, 26, 90, 30)
          in: v];
  [self label: @"Max bad blocks (-e):" frame: NSMakeRect(4, 4, 140, 22) in: v];
  maxBadField = [self field: @"0" frame: NSMakeRect(148, 4, 60, 22) in: v];
  [self note: @"abort after N (0 = never)" frame: NSMakeRect(212, 0, 90, 30)
          in: v];

  /* ---- Flags ------------------------------------------------------ */
  b = [self box: @"Options" frame: NSMakeRect(10, 380, 320, 135) in: cv];
  v = [b contentView];
  progressCheck = [self check: @"Show progress (-s)"
                        frame: NSMakeRect(4, 84, 296, 20) in: v];
  [progressCheck setState: NSOnState];
  verboseCheck = [self check: @"Verbose, report error counts (-v)"
                       frame: NSMakeRect(4, 63, 296, 20) in: v];
  [verboseCheck setState: NSOnState];
  bufferedCheck = [self check: @"Buffered I/O instead of Direct I/O (-B)"
                        frame: NSMakeRect(4, 42, 296, 20) in: v];
  forceCheck = [self check: @"Force, even if mounted (-f)  DANGEROUS"
                     frame: NSMakeRect(4, 21, 296, 20) in: v];
  exclusiveCheck = [self check: @"Skip exclusive-open check (-X)  internal"
                         frame: NSMakeRect(4, 0, 296, 20) in: v];

  /* ---- Files & execution ------------------------------------------ */
  b = [self box: @"Files & Execution" frame: NSMakeRect(340, 380, 650, 135)
             in: cv];
  [b setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
  v = [b contentView];
  inputCheck = [self check: @"Skip known bad blocks (-i):"
                     frame: NSMakeRect(4, 80, 200, 22) in: v];
  inputField = [self field: @"" frame: NSMakeRect(208, 80, 330, 22) in: v];
  [inputField setAutoresizingMask: NSViewWidthSizable];
  inputBrowse = [self button: @"Browse..." frame: NSMakeRect(544, 79, 84, 24)
                      action: @selector(browseInput:) in: v];
  [inputBrowse setAutoresizingMask: NSViewMinXMargin];
  outputCheck = [self check: @"Write bad block list to (-o):"
                      frame: NSMakeRect(4, 54, 200, 22) in: v];
  outputField = [self field: [NSHomeDirectory()
                               stringByAppendingPathComponent: @"badblocks.txt"]
                      frame: NSMakeRect(208, 54, 330, 22) in: v];
  [outputField setAutoresizingMask: NSViewWidthSizable];
  outputBrowse = [self button: @"Browse..." frame: NSMakeRect(544, 53, 84, 24)
                       action: @selector(browseOutput:) in: v];
  [outputBrowse setAutoresizingMask: NSViewMinXMargin];
  rootCheck = [self check: @"Run as root via pkexec (needed for disk devices)"
                    frame: NSMakeRect(4, 28, 600, 22) in: v];
  [rootCheck setState: NSOnState];
  [self label: @"badblocks:" frame: NSMakeRect(4, 2, 80, 22) in: v];
  pathField = [self field: DEFAULT_BADBLOCKS
                    frame: NSMakeRect(88, 2, 450, 22) in: v];
  [pathField setAutoresizingMask: NSViewWidthSizable];
  pathBrowse = [self button: @"Browse..." frame: NSMakeRect(544, 1, 84, 24)
                     action: @selector(browseBadblocks:) in: v];
  [pathBrowse setAutoresizingMask: NSViewMinXMargin];

  /* ---- Command preview & buttons ---------------------------------- */
  [[self label: @"Command:" frame: NSMakeRect(10, 350, 70, 22) in: cv]
    setAutoresizingMask: NSViewMinYMargin];
  commandField = [self label: @"" frame: NSMakeRect(80, 350, 910, 22) in: cv];
  [commandField setSelectable: YES];
  [commandField setBezeled: YES];
  [commandField setDrawsBackground: YES];
  [commandField setBackgroundColor: [NSColor controlBackgroundColor]];
  [commandField setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];

  startButton = [self button: @"Start" frame: NSMakeRect(10, 316, 100, 26)
                      action: @selector(start:) in: cv];
  [startButton setKeyEquivalent: @"\r"];
  stopButton = [self button: @"Stop" frame: NSMakeRect(116, 316, 100, 26)
                     action: @selector(stop:) in: cv];
  [stopButton setEnabled: NO];
  clearButton = [self button: @"Clear Log" frame: NSMakeRect(222, 316, 100, 26)
                      action: @selector(clearLog:) in: cv];
  saveLogButton = [self button: @"Save Log..."
                         frame: NSMakeRect(328, 316, 100, 26)
                        action: @selector(saveLog:) in: cv];
  saveListButton = [self button: @"Save List..."
                          frame: NSMakeRect(434, 316, 100, 26)
                         action: @selector(saveList:) in: cv];
  {
    NSButton *bs[] = { startButton, stopButton, clearButton, saveLogButton,
                       saveListButton };
    for (i = 0; i < 5; i++)
      [bs[i] setAutoresizingMask: NSViewMinYMargin];
  }
  infoLabel = [self label: @"" frame: NSMakeRect(544, 318, 446, 22) in: cv];
  [infoLabel setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];

  /* ---- Progress --------------------------------------------------- */
  b = [self box: @"Progress" frame: NSMakeRect(10, 185, 980, 125) in: cv];
  [b setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
  v = [b contentView];
  passLabel = [self label: @"Idle" frame: NSMakeRect(4, 76, 700, 20) in: v];
  [passLabel setAutoresizingMask: NSViewWidthSizable];
  timeLabel = [self label: @"" frame: NSMakeRect(708, 76, 250, 20) in: v];
  [timeLabel setAlignment: NSRightTextAlignment];
  [timeLabel setAutoresizingMask: NSViewMinXMargin];
  overallBar = [[[NSProgressIndicator alloc]
                  initWithFrame: NSMakeRect(4, 54, 954, 18)] autorelease];
  [overallBar setIndeterminate: NO];
  [overallBar setMinValue: 0];
  [overallBar setMaxValue: 100];
  [overallBar setAutoresizingMask: NSViewWidthSizable];
  [v addSubview: overallBar];
  phaseLabel = [self label: @"" frame: NSMakeRect(4, 26, 560, 20) in: v];
  [phaseLabel setAutoresizingMask: NSViewWidthSizable];
  errorLabel = [self label: @"" frame: NSMakeRect(570, 26, 388, 20) in: v];
  [errorLabel setAlignment: NSRightTextAlignment];
  [errorLabel setAutoresizingMask: NSViewMinXMargin];
  phaseBar = [[[NSProgressIndicator alloc]
                initWithFrame: NSMakeRect(4, 4, 954, 18)] autorelease];
  [phaseBar setIndeterminate: NO];
  [phaseBar setMinValue: 0];
  [phaseBar setMaxValue: 100];
  [phaseBar setAutoresizingMask: NSViewWidthSizable];
  [v addSubview: phaseBar];

  /* ---- Bad block table -------------------------------------------- */
  NSScrollView *sv = [[[NSScrollView alloc]
                        initWithFrame: NSMakeRect(10, 10, 360, 170)]
                       autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewHeightSizable];
  table = [[[NSTableView alloc]
             initWithFrame: [[sv contentView] bounds]] autorelease];
  {
    NSArray *cols = [NSArray arrayWithObjects:
      @"Bad block", @"Byte offset", @"Pass", nil];
    float widths[] = { 110, 150, 50 };
    for (i = 0; i < 3; i++)
      {
        NSTableColumn *c = [[[NSTableColumn alloc]
                              initWithIdentifier: [cols objectAtIndex: i]]
                             autorelease];
        [[c headerCell] setStringValue: [cols objectAtIndex: i]];
        [c setWidth: widths[i]];
        [c setEditable: NO];
        [table addTableColumn: c];
      }
  }
  [table setDataSource: self];
  [table setDelegate: self];
  [sv setDocumentView: table];
  [cv addSubview: sv];

  /* ---- Log -------------------------------------------------------- */
  sv = [[[NSScrollView alloc]
          initWithFrame: NSMakeRect(380, 10, 610, 170)] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  NSSize cs = [sv contentSize];
  logView = [[[NSTextView alloc]
               initWithFrame: NSMakeRect(0, 0, cs.width, cs.height)]
              autorelease];
  [logView setEditable: NO];
  [logView setRichText: YES];
  [logView setMinSize: NSMakeSize(0, cs.height)];
  [logView setMaxSize: NSMakeSize(1e7, 1e7)];
  [logView setVerticallyResizable: YES];
  [logView setHorizontallyResizable: NO];
  [logView setAutoresizingMask: NSViewWidthSizable];
  [[logView textContainer] setWidthTracksTextView: YES];
  [logView setFont: [NSFont userFixedPitchFontOfSize: 11]];
  [sv setDocumentView: logView];
  [cv addSubview: sv];
}

/* Clip view of the form scroller resized: make the form fill it, but not
   below the minimum layout size. */
- (void) formClipChanged: (NSNotification *)n
{
  if (inFormLayout)
    return;
  inFormLayout = YES;
  NSSize clip = [[formScroll contentView] frame].size;
  NSSize old = [formView frame].size;
  NSSize sz = NSMakeSize(clip.width < FORM_MIN_W ? FORM_MIN_W : clip.width,
                         clip.height < FORM_MIN_H ? FORM_MIN_H : clip.height);
  if (!NSEqualSizes(sz, old))
    {
      [formView setFrameSize: sz];
      /* keep the top of the form in view */
      [formView scrollPoint: NSMakePoint(0, sz.height)];
    }
  inFormLayout = NO;
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  devices = [NSMutableArray new];
  badBlocks = [NSMutableArray new];
  badPass = [NSMutableArray new];
  badSet = [NSMutableSet new];
  phaseName = [@"" retain];
  [self setupMenu];
  [self buildWindow];
  [self scanDevices: nil];
  [self optionChanged: deviceField];
  [self formClipChanged: nil];
  [window center];
  [window makeKeyAndOrderFront: nil];
  [self appendLog: @"BadBlocks - GUI for badblocks(8).\n"
                   @"Pick a device (or a disk image file), choose a test mode "
                   @"and press Start.\n\n"
            color: [NSColor darkGrayColor]];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)sender
{
  return YES;
}

- (void) requestStop
{
  /* tells the wrapper to SIGTERM badblocks; EOF would do the same */
  NS_DURING
    {
      [[stdinPipe fileHandleForWriting] writeData:
        [@"stop\n" dataUsingEncoding: NSASCIIStringEncoding]];
    }
  NS_HANDLER
  NS_ENDHANDLER
}

- (NSApplicationTerminateReply) applicationShouldTerminate: (NSApplication *)sender
{
  if (task == nil)
    return NSTerminateNow;
  if (NSRunAlertPanel(@"BadBlocks", @"A test is still running. Stop it and "
                      @"quit?", @"Cancel", @"Stop and Quit", nil)
      != NSAlertAlternateReturn)
    return NSTerminateCancel;
  return NSTerminateNow;
}

- (void) applicationWillTerminate: (NSNotification *)n
{
  if (task != nil)
    {
      [self requestStop];
      [[stdinPipe fileHandleForWriting] closeFile];
    }
}

/* ------------------------------------------------------------------ */
/* Options                                                             */

- (BBMode) mode
{
  if ([modeRadio[2] state] == NSOnState) return BBModeWrite;
  if ([modeRadio[1] state] == NSOnState) return BBModeNonDestructive;
  return BBModeReadOnly;
}

- (void) modeChanged: (id)sender
{
  int i;
  for (i = 0; i < 3; i++)
    [modeRadio[i] setState: modeRadio[i] == sender ? NSOnState : NSOffState];
  [self optionChanged: sender];
}

- (NSArray *) patterns
{
  NSString *s = [[patternField stringValue]
                  stringByReplacingOccurrencesOfString: @"," withString: @" "];
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [[s componentsSeparatedByString: @" "] objectEnumerator];
  NSString *w;
  while ((w = [e nextObject]) != nil)
    if ([(w = trim(w)) length] > 0)
      [a addObject: w];
  return a;
}

- (unsigned long long) blockSize
{
  unsigned long long bs = 0;
  return parseULL([blockSizeCombo stringValue], &bs) ? bs : 0;
}

/* Returns the badblocks argument list, or nil with *err set. */
- (NSArray *) badblocksArgs: (NSString **)err
{
  NSMutableArray *a = [NSMutableArray array];
  BBMode m = [self mode];
  unsigned long long v, bs, first = 0, last = 0;
  BOOL haveFirst, haveLast;
  NSString *dev = trim([deviceField stringValue]);
  NSArray *pats = [self patterns];
  NSEnumerator *e;
  NSString *p;
  NSString *flags;

#define FAIL(msg) do { if (err) *err = (msg); return nil; } while (0)

  bs = [self blockSize];
  if (bs == 0 || (bs & (bs - 1)) != 0 || bs < 512)
    FAIL(@"Block size must be a power of two, at least 512.");
  [a addObject: @"-b"];
  [a addObject: [NSString stringWithFormat: @"%llu", bs]];

  if ([[blocksAtOnceField stringValue] length] > 0)
    {
      if (!parseULL([blocksAtOnceField stringValue], &v) || v == 0)
        FAIL(@"Blocks at once (-c) must be a positive number.");
      if (v != 64)
        {
          [a addObject: @"-c"];
          [a addObject: [NSString stringWithFormat: @"%llu", v]];
        }
    }
  if ([[delayField stringValue] length] > 0)
    {
      if (!parseULL([delayField stringValue], &v))
        FAIL(@"Read delay (-d) must be a whole number (percent).");
      if (v)
        {
          [a addObject: @"-d"];
          [a addObject: [NSString stringWithFormat: @"%llu", v]];
        }
    }
  if ([[maxBadField stringValue] length] > 0)
    {
      if (!parseULL([maxBadField stringValue], &v))
        FAIL(@"Max bad blocks (-e) must be a whole number.");
      if (v)
        {
          [a addObject: @"-e"];
          [a addObject: [NSString stringWithFormat: @"%llu", v]];
        }
    }
  if ([[passesField stringValue] length] > 0)
    {
      if (!parseULL([passesField stringValue], &v))
        FAIL(@"Passes (-p) must be a whole number.");
      if (v)
        {
          [a addObject: @"-p"];
          [a addObject: [NSString stringWithFormat: @"%llu", v]];
        }
    }
  if ([inputCheck state] == NSOnState)
    {
      if ([trim([inputField stringValue]) length] == 0)
        FAIL(@"Known bad blocks file (-i) is empty.");
      [a addObject: @"-i"];
      [a addObject: trim([inputField stringValue])];
    }
  if ([outputCheck state] == NSOnState)
    {
      if ([trim([outputField stringValue]) length] == 0)
        FAIL(@"Output file (-o) is empty.");
      [a addObject: @"-o"];
      [a addObject: trim([outputField stringValue])];
    }

  flags = [NSString stringWithFormat: @"%@%@%@%@%@%@",
    [progressCheck state] == NSOnState ? @"s" : @"",
    [verboseCheck state] == NSOnState ? @"v" : @"",
    m == BBModeNonDestructive ? @"n" : (m == BBModeWrite ? @"w" : @""),
    [forceCheck state] == NSOnState ? @"f" : @"",
    [bufferedCheck state] == NSOnState ? @"B" : @"",
    [exclusiveCheck state] == NSOnState ? @"X" : @""];
  if ([flags length])
    [a addObject: [@"-" stringByAppendingString: flags]];

  if (m == BBModeReadOnly && [pats count] > 1)
    FAIL(@"Read-only mode accepts only one test pattern.");
  e = [pats objectEnumerator];
  while ((p = [e nextObject]) != nil)
    {
      if ([p isEqual: @"random"])
        {
          if (m == BBModeReadOnly)
            FAIL(@"'random' cannot be used in read-only mode.");
        }
      else
        {
          const char *c = [p UTF8String];
          char *end;
          errno = 0;
          if (*c == '-' || (strtoul(c, &end, 0), errno != 0 || *end != '\0'))
            FAIL(([NSString stringWithFormat:
                    @"Invalid test pattern '%@' (use a number or 'random').",
                    p]));
        }
      [a addObject: @"-t"];
      [a addObject: p];
    }

  if ([dev length] == 0)
    FAIL(@"No device selected.");
  [a addObject: dev];

  haveFirst = [trim([firstField stringValue]) length] > 0;
  haveLast = [trim([lastField stringValue]) length] > 0;
  if (haveFirst && !parseULL([firstField stringValue], &first))
    FAIL(@"First block must be a whole number.");
  if (haveLast && !parseULL([lastField stringValue], &last))
    FAIL(@"Last block must be a whole number.");
  if (haveFirst && !haveLast)
    {
      /* badblocks needs last_block before first_block */
      if (deviceBytes / bs == 0)
        FAIL(@"Give a last block too (device size unknown).");
      last = deviceBytes / bs - 1;
      haveLast = YES;
    }
  if (haveLast && haveFirst && last < first)
    FAIL(@"Last block must not be smaller than first block.");
  if (haveLast)
    [a addObject: [NSString stringWithFormat: @"%llu", last]];
  if (haveFirst)
    [a addObject: [NSString stringWithFormat: @"%llu", first]];
#undef FAIL
  return a;
}

- (int) phasesForMode: (BBMode)m patterns: (NSUInteger)np
{
  if (m == BBModeWrite)
    return 2 * (np ? (int)np : 4);
  if (m == BBModeNonDestructive)
    return np ? (int)np : 1;
  return 1;
}

- (void) updateHelpTexts
{
  BBMode m = [self mode];
  NSString *h;
  unsigned long long bs = [self blockSize];

  switch (m)
    {
      case BBModeWrite:
        h = @"Writes patterns over every block and reads them back. "
            @"ALL DATA ON THE DEVICE IS DESTROYED. Never use on a device "
            @"with a file system you want to keep.";
        [modeHelp setTextColor: [NSColor redColor]];
        [patternHelp setStringValue: @"Numbers (0xaa, 85) or 'random'. "
          @"Empty = 0xaa 0x55 0xff 0x00. Each pattern is written, then "
          @"read and compared."];
        break;
      case BBModeNonDestructive:
        h = @"Saves each block, writes test patterns, verifies and "
            @"restores the original data. Slow. Device must not be mounted. "
            @"Stop cleanly so blocks get restored.";
        [modeHelp setTextColor: [NSColor darkGrayColor]];
        [patternHelp setStringValue: @"Numbers (0xaa, 85) or 'random'. "
          @"Empty = one random pattern."];
        break;
      default:
        h = @"Only reads the device. Safe to use, also on mounted file "
            @"systems, but finds only unreadable blocks.";
        [modeHelp setTextColor: [NSColor darkGrayColor]];
        [patternHelp setStringValue: @"Optional, a single number: verify "
          @"that every block contains this pattern (it must have been "
          @"written before, e.g. by a -w run)."];
        break;
    }
  [modeHelp setStringValue: h];

  if (deviceBytes > 0 && bs >= 512)
    [rangeInfo setStringValue: [NSString stringWithFormat:
      @"Device = %llu blocks of %llu bytes (0 to %llu). Empty = whole "
      @"device. Use the file system block size if the list is for "
      @"e2fsck/mke2fs -l.", deviceBytes / bs, bs,
      deviceBytes / bs ? deviceBytes / bs - 1 : 0]];
  else
    [rangeInfo setStringValue: @"Empty = whole device. Use the file system "
      @"block size if the list is for e2fsck/mke2fs -l."];
}

- (void) optionChanged: (id)sender
{
  BOOL idle = (task == nil);
  NSString *err = nil;
  NSArray *args;

  if (sender == deviceField || sender == nil)
    {
      [self inspectDevice];
      [self selectPopupForDevice];
    }
  [inputField setEnabled: idle && [inputCheck state] == NSOnState];
  [inputBrowse setEnabled: idle && [inputCheck state] == NSOnState];
  [outputField setEnabled: idle && [outputCheck state] == NSOnState];
  [outputBrowse setEnabled: idle && [outputCheck state] == NSOnState];
  [self updateHelpTexts];

  args = [self badblocksArgs: &err];
  if (args == nil)
    {
      [commandField setStringValue:
        [@"Invalid options: " stringByAppendingString: err]];
      [commandField setTextColor: [NSColor redColor]];
      return;
    }
  NSMutableString *s = [NSMutableString string];
  if ([rootCheck state] == NSOnState)
    [s appendString: @"pkexec "];
  [s appendString: shellQuote(trim([pathField stringValue]))];
  NSEnumerator *e = [args objectEnumerator];
  NSString *x;
  while ((x = [e nextObject]) != nil)
    [s appendFormat: @" %@", shellQuote(x)];
  [commandField setStringValue: s];
  [commandField setTextColor: [NSColor controlTextColor]];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  /* GNUstep's -stringValue returns the last committed value while a field
     is being edited; push the field editor's text into the cell first */
  [[n object] validateEditing];
  [self optionChanged: [n object]];
}

- (void) comboBoxSelectionDidChange: (NSNotification *)n
{
  /* the combo box's value is updated only after this notification */
  [self performSelector: @selector(optionChanged:) withObject: [n object]
             afterDelay: 0];
}

- (NSString *) runOpenPanelIn: (NSString *)dir
{
  NSOpenPanel *p = [NSOpenPanel openPanel];
  [p setCanChooseDirectories: NO];
  [p setAllowsMultipleSelection: NO];
  if ([p runModalForDirectory: dir file: nil types: nil] == NSOKButton)
    return [p filename];
  return nil;
}

- (void) browseDevice: (id)sender
{
  NSString *f = [self runOpenPanelIn: @"/dev"];
  if (f)
    {
      [deviceField setStringValue: f];
      [self optionChanged: deviceField];
    }
}

- (void) browseInput: (id)sender
{
  NSString *f = [self runOpenPanelIn: NSHomeDirectory()];
  if (f)
    {
      [inputField setStringValue: f];
      [self optionChanged: inputField];
    }
}

- (void) browseOutput: (id)sender
{
  NSSavePanel *p = [NSSavePanel savePanel];
  NSString *cur = trim([outputField stringValue]);
  NSString *dir = [cur length] ? [cur stringByDeletingLastPathComponent]
                               : NSHomeDirectory();
  NSString *file = [cur length] ? [cur lastPathComponent] : @"badblocks.txt";
  if ([p runModalForDirectory: dir file: file] == NSOKButton)
    {
      [outputField setStringValue: [p filename]];
      [self optionChanged: outputField];
    }
}

- (void) browseBadblocks: (id)sender
{
  NSString *f = [self runOpenPanelIn: @"/usr/sbin"];
  if (f)
    {
      [pathField setStringValue: f];
      [self optionChanged: pathField];
    }
}

- (void) setOptionsEnabled: (BOOL)en
{
  int i;
  NSControl *c[] = { devicePopup, refreshButton, deviceField, deviceBrowse,
                     blockSizeCombo, blocksAtOnceField, delayField,
                     firstField, lastField, patternField, passesField,
                     maxBadField, progressCheck, verboseCheck, bufferedCheck,
                     forceCheck, exclusiveCheck, inputCheck, outputCheck,
                     rootCheck, pathField, pathBrowse };
  for (i = 0; i < (int)(sizeof(c) / sizeof(c[0])); i++)
    [c[i] setEnabled: en];
  for (i = 0; i < 3; i++)
    [modeRadio[i] setEnabled: en];
  [startButton setEnabled: en];
  [stopButton setEnabled: !en];
  [stopButton setTitle: @"Stop"];
  [self optionChanged: nil];
}

/* ------------------------------------------------------------------ */
/* Log                                                                 */

- (void) appendLog: (NSString *)s color: (NSColor *)color
{
  NSDictionary *attr = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont userFixedPitchFontOfSize: 11], NSFontAttributeName,
    color ? color : [NSColor textColor], NSForegroundColorAttributeName, nil];
  NSAttributedString *as = [[[NSAttributedString alloc]
                              initWithString: s attributes: attr] autorelease];
  NSTextStorage *ts = [logView textStorage];
  [ts appendAttributedString: as];
  [logView scrollRangeToVisible: NSMakeRange([ts length], 0)];
}

- (void) clearLog: (id)sender
{
  [[logView textStorage] setAttributedString:
    [[[NSAttributedString alloc] initWithString: @""] autorelease]];
}

- (void) saveLog: (id)sender
{
  NSSavePanel *p = [NSSavePanel savePanel];
  if ([p runModalForDirectory: NSHomeDirectory() file: @"badblocks.log"]
      == NSOKButton)
    {
      if (![[[logView textStorage] string] writeToFile: [p filename]
                                            atomically: YES])
        NSRunAlertPanel(@"Save Log", @"Could not write %@.", @"OK", nil, nil,
                        [p filename]);
    }
}

/* One block number per line, the format e2fsck -l / mke2fs -l read. */
- (void) saveList: (id)sender
{
  NSSavePanel *p = [NSSavePanel savePanel];
  NSMutableString *s = [NSMutableString string];
  NSEnumerator *e;
  NSNumber *n;

  if ([badBlocks count] == 0
      && NSRunAlertPanel(@"Save List", @"The bad block list is empty. Save an "
                         @"empty file anyway?", @"Save", @"Cancel", nil)
         != NSAlertDefaultReturn)
    return;
  e = [[badBlocks sortedArrayUsingSelector: @selector(compare:)]
        objectEnumerator];
  while ((n = [e nextObject]) != nil)
    [s appendFormat: @"%llu\n", [n unsignedLongLongValue]];
  if ([p runModalForDirectory: NSHomeDirectory() file: @"badblocks.txt"]
      == NSOKButton)
    {
      if (![s writeToFile: [p filename] atomically: YES])
        NSRunAlertPanel(@"Save List", @"Could not write %@.", @"OK", nil, nil,
                        [p filename]);
      else
        [self appendLog: [NSString stringWithFormat:
          @"Saved %lu block numbers (block size %lu) to %@\n",
          (unsigned long)[badBlocks count], runBlockSize, [p filename]]
                  color: [NSColor darkGrayColor]];
    }
}

/* ------------------------------------------------------------------ */
/* Bad block table                                                     */

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return [badBlocks count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  NSString *ident = [c identifier];
  unsigned long long blk = [[badBlocks objectAtIndex: row]
                             unsignedLongLongValue];
  if ([ident isEqual: @"Bad block"])
    return [NSString stringWithFormat: @"%llu", blk];
  if ([ident isEqual: @"Byte offset"])
    return [NSString stringWithFormat: @"%llu", blk * runBlockSize];
  unsigned long pass = [[badPass objectAtIndex: row] unsignedLongValue];
  return pass ? [NSString stringWithFormat: @"%lu", pass] : @"-";
}

- (void) tableView: (NSTableView *)tv willDisplayCell: (id)cell
    forTableColumn: (NSTableColumn *)c row: (NSInteger)row
{
  if ([cell respondsToSelector: @selector(setTextColor:)])
    [cell setTextColor: [NSColor redColor]];
}

/* pass 0 = unknown (list read back from the -o file) */
- (void) addBadBlock: (unsigned long long)blk pass: (unsigned long)pass
{
  NSNumber *n = [NSNumber numberWithUnsignedLongLong: blk];
  if ([badSet containsObject: n])
    return;
  [badSet addObject: n];
  [badBlocks addObject: n];
  [badPass addObject: [NSNumber numberWithUnsignedLong: pass]];
  if (loggedBad < 200)
    [self appendLog: [NSString stringWithFormat: @"Bad block %llu\n", blk]
              color: [NSColor redColor]];
  else if (loggedBad == 200)
    [self appendLog: @"(more bad blocks are listed in the table only)\n"
              color: [NSColor redColor]];
  loggedBad++;
}

/* ------------------------------------------------------------------ */
/* Progress                                                            */

- (unsigned long) expectedPasses
{
  unsigned long e = passesWanted == 0 ? 1 : lastDirtyPass + passesWanted;
  if (e < passesDone + 1 && task != nil)
    e = passesDone + 1;
  return e;
}

- (double) passFraction
{
  double f = (phasesDone + phaseFrac) / (phasesPerPass > 0 ? phasesPerPass : 1);
  return f > 1 ? 1 : f;
}

- (double) overallFraction
{
  double f = (passesDone + [self passFraction]) / [self expectedPasses];
  return f > 1 ? 1 : f;
}

- (void) updateProgress
{
  double f = [self overallFraction];
  unsigned long errs = readErrs + writeErrs + corruptErrs;
  [overallBar setDoubleValue: f * 100.0];
  [phaseBar setDoubleValue: phaseFrac * 100.0];

  if (task != nil && !stopRequested)
    {
      [passLabel setStringValue: [NSString stringWithFormat:
        @"Pass %lu of %s%lu  -  %.1f%% overall", passesDone + 1,
        passesWanted ? "at least " : "", [self expectedPasses], f * 100.0]];
      if ([phaseName length] > 0)
        [phaseLabel setStringValue: [NSString stringWithFormat:
          @"Phase %d of %d: %@  -  %.2f%%",
          phasesDone + 1 > phasesPerPass ? phasesPerPass : phasesDone + 1,
          phasesPerPass, phaseName, phaseFrac * 100.0]];
    }

  [errorLabel setStringValue: [NSString stringWithFormat:
    @"Bad blocks: %lu   (read %lu / write %lu / corruption %lu)",
    (unsigned long)[badBlocks count], readErrs, writeErrs, corruptErrs]];
  [errorLabel setTextColor: ([badBlocks count] || errs)
                           ? [NSColor redColor] : [NSColor controlTextColor]];
}

- (void) tick: (NSTimer *)t
{
  double el = -[startDate timeIntervalSinceNow];
  double f = [self overallFraction];
  NSString *s = [NSString stringWithFormat: @"Elapsed %@", fmtTime(el)];
  if (task != nil && f > 0.001 && el > 3)
    s = [s stringByAppendingFormat: @"    Remaining %s~%@",
           passesWanted ? "at least " : "", fmtTime(el / f - el)];
  [timeLabel setStringValue: s];
}

/* ------------------------------------------------------------------ */
/* Output parsing                                                      */

/* "Label:  12.34% done, 0:05 elapsed. (0/0/0 errors)" */
- (void) parseStatus: (NSString *)s
{
  NSRange r = [s rangeOfString: @"% done"];
  NSRange c, er;
  double pct;

  if (r.location == NSNotFound)
    {
      /* label printed, numbers not yet (or already erased) */
      c = [s rangeOfString: @":" options: NSBackwardsSearch];
      if (c.location != NSNotFound && [trim([s substringFromIndex:
                                                c.location + 1]) length] == 0)
        {
          NSString *lbl = trim([s substringToIndex: c.location]);
          if ([lbl length] && ![lbl isEqual: phaseName])
            {
              [phaseName release];
              phaseName = [lbl retain];
            }
        }
      return;
    }
  c = [s rangeOfString: @":" options: NSBackwardsSearch
                 range: NSMakeRange(0, r.location)];
  if (c.location == NSNotFound)
    return;
  pct = [[s substringWithRange: NSMakeRange(c.location + 1,
                                            r.location - c.location - 1)]
          doubleValue];
  [phaseName release];
  phaseName = [trim([s substringToIndex: c.location]) retain];

  if (haveRange && rangeLast > rangeFirst)
    {
      /* badblocks reports position relative to block 0, not first_block */
      double pos = pct / 100.0 * rangeLast;
      phaseFrac = (pos - rangeFirst) / (double)(rangeLast - rangeFirst);
    }
  else
    phaseFrac = pct / 100.0;
  if (phaseFrac < 0) phaseFrac = 0;
  if (phaseFrac > 1) phaseFrac = 1;

  er = [s rangeOfString: @"(" options: 0
                  range: NSMakeRange(r.location, [s length] - r.location)];
  if (er.location != NSNotFound)
    sscanf([[s substringFromIndex: er.location] UTF8String], "(%lu/%lu/%lu",
           &readErrs, &writeErrs, &corruptErrs);
}

- (void) commitErrLine: (NSString *)raw
{
  NSString *line = trim(raw);
  unsigned long long a, b;
  unsigned long n, r, w, c;
  NSColor *col = [NSColor darkGrayColor];

  if ([line length] == 0)
    return;
  if (sscanf([line UTF8String], "Checking blocks %llu to %llu", &a, &b) == 2
      || sscanf([line UTF8String], "From block %llu to %llu", &a, &b) == 2)
    {
      rangeFirst = a;
      rangeLast = b;
      haveRange = YES;
    }
  else if (sscanf([line UTF8String],
                  "Pass completed, %lu bad blocks found. (%lu/%lu/%lu",
                  &n, &r, &w, &c) >= 1)
    {
      passesDone++;
      if (n > 0)
        lastDirtyPass = passesDone;
      if (sscanf([line UTF8String],
                 "Pass completed, %lu bad blocks found. (%lu/%lu/%lu",
                 &n, &r, &w, &c) == 4)
        {
          readErrs = r; writeErrs = w; corruptErrs = c;
        }
      phasesDone = 0;
      phaseFrac = 0;
      col = n ? [NSColor redColor] : okColor();
    }
  else if ([line hasSuffix: @"done"] && [line rangeOfString: @"% done"].location
             == NSNotFound && [line rangeOfString: @":"].location != NSNotFound)
    {
      phasesDone++;
      if (phasesDone > phasesPerPass)
        phasesPerPass = phasesDone;
      phaseFrac = 0;
      line = [[[line substringToIndex: [line length] - 4]
                stringByTrimmingCharactersInSet:
                  [NSCharacterSet whitespaceCharacterSet]]
               stringByAppendingString: @" done"];
      col = [NSColor textColor];
    }
  else if ([line rangeOfString: @"% done"].location != NSNotFound)
    {
      [self parseStatus: line];   /* status without trailing backspaces */
      return;
    }
  else if ([line hasPrefix: @"badblocks:"] || [line hasPrefix: @"Error"]
           || [line rangeOfString: @"error" options: NSCaseInsensitiveSearch]
                .location != NSNotFound
           || [line rangeOfString: @"not safe"].location != NSNotFound
           || [line rangeOfString: @"Invalid"].location != NSNotFound)
    col = [NSColor redColor];
  [self appendLog: [line stringByAppendingString: @"\n"] color: col];
}

- (void) commitOutLine: (NSString *)raw
{
  NSString *line = trim(raw);
  unsigned long long blk;
  if ([line length] == 0)
    return;
  if (parseULL(line, &blk))
    {
      [self addBadBlock: blk pass: passesDone + 1];
      [table reloadData];
    }
  else
    [self appendLog: [line stringByAppendingString: @"\n"] color: nil];
}

- (NSString *) lineFrom: (char *)buf length: (int)len
{
  return [[[NSString alloc] initWithBytes: buf length: len
                                 encoding: NSISOLatin1StringEncoding]
           autorelease];
}

- (void) feed: (NSData *)data isErr: (BOOL)isErr
{
  const unsigned char *p = [data bytes];
  NSUInteger len = [data length], i;
  char *buf = isErr ? errLine : outLine;
  int *bl = isErr ? &errLen : &outLen;
  BOOL prevBS = NO;

  for (i = 0; i < len; i++)
    {
      unsigned char ch = p[i];
      if (ch == '\b')
        {
          /* badblocks prints a status, then backspaces over it at once:
             look at the status before it is erased */
          if (!prevBS && isErr)
            [self parseStatus: [self lineFrom: buf length: *bl]];
          if (*bl > 0) (*bl)--;
          prevBS = YES;
          continue;
        }
      prevBS = NO;
      if (ch == '\n' || *bl >= (int)sizeof(outLine) - 1)
        {
          NSString *s = [self lineFrom: buf length: *bl];
          *bl = 0;
          if (isErr)
            [self commitErrLine: s];
          else
            [self commitOutLine: s];
        }
      else if (ch != '\r')
        buf[(*bl)++] = ch;
    }
  if (isErr && errLen > 0)
    [self parseStatus: [self lineFrom: errLine length: errLen]];
  [self updateProgress];
}

- (void) gotData: (NSNotification *)n
{
  NSFileHandle *fh = [n object];
  NSData *d = [[n userInfo] objectForKey: NSFileHandleNotificationDataItem];
  BOOL isErr = (fh == errHandle);
  if (d == nil || [d length] == 0)
    {
      if (isErr) errEOF = YES; else outEOF = YES;
      [[NSNotificationCenter defaultCenter]
        removeObserver: self name: NSFileHandleReadCompletionNotification
                object: fh];
      [self maybeFinish];
      return;
    }
  [self feed: d isErr: isErr];
  [fh readInBackgroundAndNotify];
}

/* ------------------------------------------------------------------ */
/* Running                                                             */

- (BOOL) confirmStart
{
  BBMode m = [self mode];
  NSString *dev = trim([deviceField stringValue]);

  if (m == BBModeWrite)
    {
      if (NSRunAlertPanel(@"Destructive write test",
            @"The write test (-w) OVERWRITES EVERY BLOCK of\n\n%@\n\n"
            @"All data on it will be permanently destroyed.%@",
            @"Cancel", @"Erase and Test", nil, dev,
            deviceBusy ? [NSString stringWithFormat:
              @"\n\nWARNING: the device is in use (%@)!", deviceBusy] : @"")
          != NSAlertAlternateReturn)
        return NO;
      if (deviceBusy && NSRunAlertPanel(@"Device in use",
            @"%@ is in use (%@). Writing to it will corrupt the running "
            @"system. Really continue?", @"Cancel", @"Continue", nil,
            dev, deviceBusy) != NSAlertAlternateReturn)
        return NO;
    }
  else if (m == BBModeNonDestructive && deviceBusy)
    {
      if (NSRunAlertPanel(@"Device in use",
            @"%@ is in use (%@). The non-destructive read-write test must "
            @"not be run on a mounted device; badblocks will refuse unless "
            @"-f is given. Continue?", @"Cancel", @"Continue", nil,
            dev, deviceBusy) != NSAlertAlternateReturn)
        return NO;
    }
  if ([forceCheck state] == NSOnState && m != BBModeReadOnly
      && NSRunAlertPanel(@"Force (-f)",
           @"-f makes badblocks write to the device even if it is mounted. "
           @"This can crash the system and destroy the file system. "
           @"Continue?", @"Cancel", @"Continue", nil)
         != NSAlertAlternateReturn)
    return NO;
  return YES;
}

- (void) resetRunState
{
  NSArray *pats = [self patterns];
  unsigned long long p = 0;
  outEOF = errEOF = taskEnded = stopRequested = forceStopped = NO;
  outLen = errLen = 0;
  runMode = [self mode];
  phasesPerPass = [self phasesForMode: runMode patterns: [pats count]];
  phasesDone = 0;
  phaseFrac = 0;
  [phaseName release];
  phaseName = [@"" retain];
  passesDone = lastDirtyPass = 0;
  parseULL([passesField stringValue], &p);
  passesWanted = (unsigned long)p;
  haveRange = NO;
  rangeFirst = rangeLast = 0;
  readErrs = writeErrs = corruptErrs = 0;
  loggedBad = 0;
  runBlockSize = (unsigned long)[self blockSize];
  [runOutputFile release];
  runOutputFile = [outputCheck state] == NSOnState
    ? [trim([outputField stringValue]) retain] : nil;
  [badBlocks removeAllObjects];
  [badPass removeAllObjects];
  [badSet removeAllObjects];
  [table reloadData];
}

- (void) start: (id)sender
{
  NSString *err = nil;
  NSArray *args;

  [window endEditingFor: nil];       /* commit a field still being edited */
  [self optionChanged: nil];
  args = [self badblocksArgs: &err];
  NSString *path = trim([pathField stringValue]);
  NSFileManager *fm = [NSFileManager defaultManager];
  NSMutableArray *ta;

  if (args == nil)
    {
      NSRunAlertPanel(@"BadBlocks", @"%@", @"OK", nil, nil, err);
      return;
    }
  if (![fm isExecutableFileAtPath: path])
    {
      NSRunAlertPanel(@"BadBlocks", @"%@ is not an executable file.",
                      @"OK", nil, nil, path);
      return;
    }
  runAsRoot = ([rootCheck state] == NSOnState);
  if (runAsRoot && ![fm isExecutableFileAtPath: PKEXEC])
    {
      NSRunAlertPanel(@"BadBlocks", @"pkexec was not found at %@.",
                      @"OK", nil, nil, PKEXEC);
      return;
    }
  if (!runAsRoot && deviceIsBlock
      && access([trim([deviceField stringValue]) fileSystemRepresentation],
                [self mode] == BBModeReadOnly ? R_OK : R_OK | W_OK) != 0
      && NSRunAlertPanel(@"BadBlocks", @"You do not have permission to "
           @"access this device. Enable \"Run as root via pkexec\"?",
           @"Run as Root", @"Try Anyway", nil) == NSAlertDefaultReturn)
    {
      [rootCheck setState: NSOnState];
      [self optionChanged: rootCheck];
      runAsRoot = YES;
    }
  if (![self confirmStart])
    return;
  if ([progressCheck state] != NSOnState)
    [self appendLog: @"Note: without -s there is no progress display.\n"
              color: [NSColor orangeColor]];

  /* sh -c WRAPPER sh [stdbuf -oL] badblocks args...
     stdbuf makes the bad block list on stdout arrive line by line */
  ta = [NSMutableArray arrayWithObjects: @"-c", kWrapper, @"sh", nil];
  if ([fm isExecutableFileAtPath: STDBUF])
    [ta addObjectsFromArray:
      [NSArray arrayWithObjects: STDBUF, @"-oL", nil]];
  [ta addObject: path];
  [ta addObjectsFromArray: args];

  NSPipe *outPipe = [NSPipe pipe], *errPipe = [NSPipe pipe];
  stdinPipe = [[NSPipe pipe] retain];
  task = [NSTask new];
  if (runAsRoot)
    {
      [ta insertObject: SHELL atIndex: 0];
      [task setLaunchPath: PKEXEC];
    }
  else
    [task setLaunchPath: SHELL];
  [task setArguments: ta];
  [task setStandardOutput: outPipe];
  [task setStandardError: errPipe];
  [task setStandardInput: stdinPipe];

  outHandle = [[outPipe fileHandleForReading] retain];
  errHandle = [[errPipe fileHandleForReading] retain];
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  [nc addObserver: self selector: @selector(gotData:)
             name: NSFileHandleReadCompletionNotification object: outHandle];
  [nc addObserver: self selector: @selector(gotData:)
             name: NSFileHandleReadCompletionNotification object: errHandle];
  [nc addObserver: self selector: @selector(taskEnded:)
             name: NSTaskDidTerminateNotification object: task];

  [self resetRunState];
  [overallBar setDoubleValue: 0];
  [phaseBar setDoubleValue: 0];
  [passLabel setTextColor: [NSColor controlTextColor]];
  [passLabel setStringValue: runAsRoot ? @"Waiting for authorization..."
                                       : @"Starting..."];
  [phaseLabel setStringValue: @""];
  [infoLabel setStringValue: @""];
  [self appendLog: [NSString stringWithFormat: @"$ %@\n",
                             [commandField stringValue]]
            color: [NSColor blueColor]];
  NS_DURING
    {
      [task launch];
    }
  NS_HANDLER
    {
      [self appendLog: [NSString stringWithFormat: @"Launch failed: %@\n",
                                 [localException reason]]
                color: [NSColor redColor]];
      [nc removeObserver: self
                    name: NSFileHandleReadCompletionNotification object: nil];
      [nc removeObserver: self
                    name: NSTaskDidTerminateNotification object: nil];
      [outHandle release]; outHandle = nil;
      [errHandle release]; errHandle = nil;
      [stdinPipe release]; stdinPipe = nil;
      [task release]; task = nil;
      [passLabel setStringValue: @"Idle"];
      return;
    }
  NS_ENDHANDLER

  [outHandle readInBackgroundAndNotify];
  [errHandle readInBackgroundAndNotify];
  [startDate release];
  startDate = [[NSDate date] retain];
  timer = [[NSTimer scheduledTimerWithTimeInterval: 0.5 target: self
                                          selector: @selector(tick:)
                                          userInfo: nil repeats: YES] retain];
  [self setOptionsEnabled: NO];
  [self tick: nil];
  [self updateProgress];
}

- (void) stop: (id)sender
{
  if (task == nil)
    return;
  if (!stopRequested)
    {
      stopRequested = YES;
      [self appendLog: @"\n[Stopping...]\n" color: [NSColor orangeColor]];
      [passLabel setStringValue: runMode == BBModeNonDestructive
        ? @"Stopping (restoring original data)..." : @"Stopping..."];
      [self requestStop];
      [stopButton setTitle: @"Force Stop"];
      return;
    }
  if (runMode == BBModeNonDestructive
      && NSRunAlertPanel(@"Force Stop",
           @"badblocks may still be restoring the original contents of the "
           @"blocks it was testing. Forcing it to stop now can leave "
           @"corrupted data behind. Force stop anyway?",
           @"Keep Waiting", @"Force Stop", nil) != NSAlertAlternateReturn)
    return;
  /* close everything: the child dies of SIGPIPE on its next output */
  forceStopped = YES;
  [self appendLog: @"[Force stop: detaching from badblocks]\n"
            color: [NSColor redColor]];
  [[stdinPipe fileHandleForWriting] closeFile];
  if ([task isRunning])
    [task terminate];
  [[NSNotificationCenter defaultCenter]
    removeObserver: self name: NSFileHandleReadCompletionNotification
            object: nil];
  [outHandle closeFile];
  [errHandle closeFile];
  outEOF = errEOF = YES;
  taskEnded = YES;
  [self maybeFinish];
}

- (void) taskEnded: (NSNotification *)n
{
  taskEnded = YES;
  [self maybeFinish];
}

/* With -o the list goes to a file instead of stdout: load it afterwards. */
- (void) loadOutputFile
{
  NSString *s = [NSString stringWithContentsOfFile: runOutputFile];
  NSEnumerator *e;
  NSString *line;
  unsigned long long blk;

  if (s == nil)
    {
      [self appendLog: [NSString stringWithFormat:
        @"Could not read the bad block list from %@\n", runOutputFile]
                color: [NSColor orangeColor]];
      return;
    }
  e = [[s componentsSeparatedByString: @"\n"] objectEnumerator];
  while ((line = [e nextObject]) != nil)
    if (parseULL(line, &blk))
      [self addBadBlock: blk pass: 0];
  [self appendLog: [NSString stringWithFormat:
    @"Bad block list written to %@\n", runOutputFile]
            color: [NSColor darkGrayColor]];
}

- (void) maybeFinish
{
  if (!(taskEnded && outEOF && errEOF) || task == nil)
    return;

  int st = forceStopped ? -1 : [task terminationStatus];
  int reason = forceStopped ? 0 : [task terminationReason];
  unsigned long nbad;
  NSString *msg;
  NSColor *col = [NSColor redColor];
  BOOL completed = NO;

  if (outLen > 0)
    [self commitOutLine: [self lineFrom: outLine length: outLen]];
  if (errLen > 0)
    {
      NSString *s = trim([self lineFrom: errLine length: errLen]);
      if ([s length] && [s rangeOfString: @"% done"].location == NSNotFound)
        [self appendLog: [s stringByAppendingString: @"\n"] color: nil];
    }
  outLen = errLen = 0;
  if (runOutputFile != nil && !forceStopped)
    [self loadOutputFile];
  nbad = [badBlocks count];

  if (forceStopped)
    msg = @"Force stopped. badblocks may still be running.";
  else if (stopRequested)
    {
      msg = [NSString stringWithFormat: @"Stopped by user. %lu bad block%s "
                      @"found so far.", nbad, nbad == 1 ? "" : "s"];
      if (nbad == 0)
        col = [NSColor orangeColor];
    }
  else if (reason == NSTaskTerminationReasonUncaughtSignal)
    msg = [NSString stringWithFormat: @"badblocks was killed by signal %d.",
                    st];
  else if (runAsRoot && (st == 126 || st == 127))
    msg = @"Authorization failed or was dismissed (pkexec).";
  else if (st >= 128)
    msg = [NSString stringWithFormat: @"badblocks was killed by signal %d.",
                    st - 128];
  else if (st != 0)
    msg = [NSString stringWithFormat: @"badblocks failed (exit status %d), "
                    @"see the log.", st];
  else if (nbad > 0 || readErrs + writeErrs + corruptErrs > 0)
    {
      completed = YES;
      msg = [NSString stringWithFormat: @"FAILED - %lu bad block%s found "
                      @"(read %lu / write %lu / corruption %lu errors).",
                      nbad, nbad == 1 ? "" : "s",
                      readErrs, writeErrs, corruptErrs];
    }
  else
    {
      completed = YES;
      msg = @"PASSED - no bad blocks found.";
      col = okColor();
    }
  if (completed)
    {
      [overallBar setDoubleValue: 100];
      [infoLabel setStringValue: [NSString stringWithFormat:
        @"%lu pass%s, block size %lu", passesDone,
        passesDone == 1 ? "" : "es", runBlockSize]];
    }

  [self appendLog: [NSString stringWithFormat: @"\n== %@ ==\n\n", msg]
            color: col];
  [passLabel setStringValue: msg];
  [passLabel setTextColor: col];
  [phaseLabel setStringValue: @""];
  phaseFrac = 0;

  [timer invalidate];
  [timer release]; timer = nil;
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [[stdinPipe fileHandleForWriting] closeFile];
  [stdinPipe release]; stdinPipe = nil;
  [outHandle release]; outHandle = nil;
  [errHandle release]; errHandle = nil;
  [task release]; task = nil;
  [self tick: nil];
  [self setOptionsEnabled: YES];
  [self updateProgress];
  [table reloadData];
}

@end
