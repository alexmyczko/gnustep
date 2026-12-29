/* FileSystemTools.app - a GNUstep front end for in-place file system
 * conversion: ntfs2btrfs(8), btrfs-convert(8) and fstransform(8).
 *
 * The selected tool is run as root through pkexec(1).  Its output is fed
 * through a small line emulator (carriage returns overwrite the status
 * line instead of flooding the log) and scanned for "NN.N%" or "[a/b]"
 * progress to drive the progress bar.  stdin is a pipe so interactive
 * questions (fstransform) can be answered from the input field.
 */
#import "AppController.h"
#include <string.h>
#include <stdio.h>
#include <signal.h>
#include <errno.h>
#include <unistd.h>
#include <sys/stat.h>

#define PKEXEC @"/usr/bin/pkexec"

static const char *kToolNames[FSToolCount] =
  { "ntfs2btrfs", "btrfs-convert", "fstransform" };
static const char *kToolPackages[FSToolCount] =
  { "ntfs2btrfs", "btrfs-progs", "fstransform" };
static NSString *kFSTTested = @"ext2 ext3 ext4 reiserfs jfs xfs";

static NSString *fmtTime(double s)
{
  long t = (long)(s + 0.5);
  return [NSString stringWithFormat: @"%02ld:%02ld:%02ld",
                   t / 3600, (t / 60) % 60, t % 60];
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

static NSString *str(id o)
{
  return [o isKindOfClass: [NSString class]] ? o : @"";
}

static NSString *trimmed(NSTextField *f)
{
  return [[f stringValue] stringByTrimmingCharactersInSet:
    [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

@implementation AppController

- (BOOL) usePkexec
{
  return geteuid() != 0 && [rootCheck state] == NSOnState;
}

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

- (NSPopUpButton *) popup: (NSArray *)items frame: (NSRect)r in: (NSView *)v
{
  NSPopUpButton *p = [[[NSPopUpButton alloc] initWithFrame: r pullsDown: NO]
                       autorelease];
  [p addItemsWithTitles: items];
  [p setTarget: self];
  [p setAction: @selector(optionChanged:)];
  [v addSubview: p];
  return p;
}

- (NSBox *) box: (NSString *)title frame: (NSRect)r in: (NSView *)v
{
  NSBox *b = [[[NSBox alloc] initWithFrame: r] autorelease];
  [b setTitle: title];
  [b setContentViewMargins: NSMakeSize(6, 4)];
  [v addSubview: b];
  [b sizeToFit];
  [b setFrame: r];
  return b;
}

- (NSTextField *) note: (NSString *)text frame: (NSRect)r in: (NSView *)v
{
  NSTextField *f = [self label: text frame: r in: v];
  [[f cell] setWraps: YES];
  [f setFont: [NSFont systemFontOfSize: 11]];
  [f setTextColor: [NSColor darkGrayColor]];
  return f;
}

/* ------------------------------------------------------------------ */
/* Tool lookup                                                          */

- (NSString *) findTool: (const char *)name
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSMutableArray *dirs = [NSMutableArray array];
  NSString *p = [[[NSProcessInfo processInfo] environment]
                  objectForKey: @"PATH"];
  if (p != nil)
    [dirs addObjectsFromArray: [p componentsSeparatedByString: @":"]];
  [dirs addObjectsFromArray: [NSArray arrayWithObjects: @"/usr/local/sbin",
    @"/usr/local/bin", @"/usr/sbin", @"/usr/bin", @"/sbin", @"/bin", nil]];
  NSEnumerator *e = [dirs objectEnumerator];
  NSString *d;
  while ((d = [e nextObject]) != nil)
    {
      if ([d length] == 0)
        continue;
      NSString *c = [d stringByAppendingPathComponent:
                         [NSString stringWithUTF8String: name]];
      if ([fm isExecutableFileAtPath: c])
        return c;
    }
  return nil;
}

- (void) locateTools
{
  int t;
  for (t = 0; t < FSToolCount; t++)
    {
      [toolPath[t] release];
      toolPath[t] = [[self findTool: kToolNames[t]] retain];
      if (toolPath[t] != nil)
        {
          [toolStatus[t] setStringValue:
            [NSString stringWithFormat: @"Found: %@", toolPath[t]]];
          [toolStatus[t] setTextColor: [NSColor colorWithCalibratedRed: 0
                                          green: 0.45 blue: 0 alpha: 1]];
        }
      else
        {
          [toolStatus[t] setStringValue:
            [NSString stringWithFormat: @"%s not installed (apt install %s)",
                      kToolNames[t], kToolPackages[t]]];
          [toolStatus[t] setTextColor: [NSColor redColor]];
        }
    }
}

/* ------------------------------------------------------------------ */
/* Setup                                                               */

- (void) setupMenu
{
  NSMenu *menu = [[[NSMenu alloc] initWithTitle: @"FileSystemTools"]
                   autorelease];
  NSMenu *edit = [[[NSMenu alloc] initWithTitle: @"Edit"] autorelease];
  [menu addItemWithTitle: @"Info..."
                  action: @selector(orderFrontStandardInfoPanel:)
           keyEquivalent: @""];
  NSMenuItem *ei = [menu addItemWithTitle: @"Edit" action: NULL
                            keyEquivalent: @""];
  [edit addItemWithTitle: @"Cut" action: @selector(cut:) keyEquivalent: @"x"];
  [edit addItemWithTitle: @"Copy" action: @selector(copy:) keyEquivalent: @"c"];
  [edit addItemWithTitle: @"Paste" action: @selector(paste:)
           keyEquivalent: @"v"];
  [edit addItemWithTitle: @"Select All" action: @selector(selectAll:)
           keyEquivalent: @"a"];
  [menu setSubmenu: edit forItem: ei];
  [menu addItemWithTitle: @"Refresh Devices"
                  action: @selector(refreshDevices:)
           keyEquivalent: @"r"];
  [menu addItemWithTitle: @"Save Log..."
                  action: @selector(saveLog:)
           keyEquivalent: @"s"];
  [menu addItemWithTitle: @"Hide" action: @selector(hide:) keyEquivalent: @"h"];
  [menu addItemWithTitle: @"Quit" action: @selector(terminate:)
           keyEquivalent: @"q"];
  [NSApp setMainMenu: menu];
}

/* Common first rows of a tool tab: device field + tool status. */
- (NSView *) tabForTool: (FSTool)t title: (NSString *)title
                   size: (NSSize)sz
{
  NSTabViewItem *item = [[[NSTabViewItem alloc]
                           initWithIdentifier: (id)[NSNumber numberWithInt: t]]
                          autorelease];
  [item setLabel: title];
  NSView *v = [[[NSView alloc] initWithFrame:
                 NSMakeRect(0, 0, sz.width, sz.height)] autorelease];
  [item setView: v];
  [tabView addTabViewItem: item];

  float y = sz.height - 34;
  [self label: @"Device:" frame: NSMakeRect(8, y, 90, 22) in: v];
  deviceField[t] = [self field: @"" frame: NSMakeRect(100, y, 220, 22) in: v];
  [self button: @"Use Selected" frame: NSMakeRect(326, y - 1, 104, 24)
        action: @selector(useSelected:) in: v];
  [self button: @"Browse..." frame: NSMakeRect(434, y - 1, 84, 24)
        action: @selector(browseDevice:) in: v];
  toolStatus[t] = [self label: @"" frame: NSMakeRect(528, y, sz.width - 536, 22)
                           in: v];
  [toolStatus[t] setFont: [NSFont systemFontOfSize: 11]];
  return v;
}

#define ROW(n) (sz.height - 34 - (n) * 30)

- (void) buildNTFS2BtrfsTab: (NSSize)sz
{
  NSView *v = [self tabForTool: FSToolNTFS2Btrfs title: @"NTFS → Btrfs"
                          size: sz];
  [self label: @"Operation:" frame: NSMakeRect(8, ROW(1), 90, 22) in: v];
  n2bMode = [self popup: [NSArray arrayWithObjects:
                           @"Convert NTFS to Btrfs",
                           @"Roll back to original NTFS (-r)", nil]
                  frame: NSMakeRect(100, ROW(1) - 1, 300, 24) in: v];

  [self label: @"Compression:" frame: NSMakeRect(8, ROW(2), 90, 22) in: v];
  n2bCompress = [self popup: [NSArray arrayWithObjects:
                               @"zstd (default)", @"lzo", @"zlib", @"none", nil]
                      frame: NSMakeRect(100, ROW(2) - 1, 160, 24) in: v];
  [self label: @"Checksum:" frame: NSMakeRect(280, ROW(2), 80, 22) in: v];
  n2bHash = [self popup: [NSArray arrayWithObjects:
                           @"crc32c (default)", @"xxhash", @"sha256",
                           @"blake2", nil]
                  frame: NSMakeRect(362, ROW(2) - 1, 160, 24) in: v];

  n2bNoDatasum = [self check: @"Skip checksums for existing data (-d / "
                              @"--no-datasum; also disables recompression)"
                       frame: NSMakeRect(8, ROW(3), 600, 22) in: v];

  [self note: @"Converts an UNMOUNTED NTFS volume to Btrfs in place. The "
              @"original file system is kept as a reflinked image in the "
              @"'image' subvolume (image/ntfs.img) so it can be rolled back "
              @"later, as long as no balance has moved the data. Delete that "
              @"subvolume once you are happy to reclaim the space. "
              @"Compression only applies to files compressed on NTFS."
       frame: NSMakeRect(8, 8, sz.width - 16, ROW(3) - 14) in: v];
}

- (void) buildBtrfsConvertTab: (NSSize)sz
{
  NSView *v = [self tabForTool: FSToolBtrfsConvert
                         title: @"ext2/3/4, ReiserFS → Btrfs"
                          size: sz];
  [self label: @"Operation:" frame: NSMakeRect(8, ROW(1), 90, 22) in: v];
  bcMode = [self popup: [NSArray arrayWithObjects:
                          @"Convert ext2/3/4 / ReiserFS to Btrfs",
                          @"Roll back to original file system (-r)", nil]
                 frame: NSMakeRect(100, ROW(1) - 1, 300, 24) in: v];

  [self label: @"Checksum:" frame: NSMakeRect(8, ROW(2), 90, 22) in: v];
  bcCsum = [self popup: [NSArray arrayWithObjects:
                          @"default (crc32c)", @"crc32c", @"xxhash",
                          @"sha256", @"blake2", nil]
                 frame: NSMakeRect(100, ROW(2) - 1, 160, 24) in: v];
  [self label: @"Node size:" frame: NSMakeRect(280, ROW(2), 80, 22) in: v];
  bcNodesize = [self field: @"" frame: NSMakeRect(362, ROW(2), 100, 22) in: v];
  [self note: @"bytes, e.g. 16384 (blank = default)"
       frame: NSMakeRect(468, ROW(2), 250, 22) in: v];

  [self label: @"Label:" frame: NSMakeRect(8, ROW(3), 90, 22) in: v];
  bcLabel = [self field: @"" frame: NSMakeRect(100, ROW(3), 220, 22) in: v];
  bcCopyLabel = [self check: @"Copy label from source file system (-L)"
                      frame: NSMakeRect(330, ROW(3), 320, 22) in: v];

  [self label: @"UUID:" frame: NSMakeRect(8, ROW(4), 90, 22) in: v];
  bcUUID = [self popup: [NSArray arrayWithObjects:
                          @"default", @"new", @"copy", @"custom:", nil]
                 frame: NSMakeRect(100, ROW(4) - 1, 110, 24) in: v];
  bcUUIDField = [self field: @"" frame: NSMakeRect(214, ROW(4), 290, 22) in: v];
  [self label: @"Features (-O):" frame: NSMakeRect(514, ROW(4), 100, 22) in: v];
  bcFeatures = [self field: @"" frame: NSMakeRect(616, ROW(4), 180, 22) in: v];

  bcNoDatasum = [self check: @"No data checksum (-d)"
                      frame: NSMakeRect(8, ROW(5), 180, 22) in: v];
  bcNoXattr = [self check: @"Ignore xattrs/ACLs (-i)"
                    frame: NSMakeRect(196, ROW(5), 190, 22) in: v];
  bcNoInline = [self check: @"No inline small files (-n)"
                     frame: NSMakeRect(394, ROW(5), 200, 22) in: v];
  bcProgress = [self check: @"Show progress (-p)"
                     frame: NSMakeRect(602, ROW(5), 160, 22) in: v];
  [bcProgress setState: NSOnState];

  [self note: @"Converts an UNMOUNTED ext2/ext3/ext4 or ReiserFS file system "
              @"to Btrfs in place. The original metadata is kept in the "
              @"'ext2_saved' (or 'reiserfs_saved') subvolume for rollback; "
              @"delete it to make the conversion permanent."
       frame: NSMakeRect(8, 8, sz.width - 16, ROW(5) - 14) in: v];
}

- (void) buildFSTransformTab: (NSSize)sz
{
  NSView *v = [self tabForTool: FSToolFSTransform
                         title: @"Any → Any (fstransform)"
                          size: sz];
  [self label: @"Target FS:" frame: NSMakeRect(8, ROW(1), 90, 22) in: v];
  ftTarget = [[[NSComboBox alloc]
                initWithFrame: NSMakeRect(100, ROW(1), 140, 24)] autorelease];
  [ftTarget addItemsWithObjectValues: [NSArray arrayWithObjects:
    @"ext4", @"ext3", @"ext2", @"xfs", @"jfs", @"reiserfs", @"btrfs",
    @"f2fs", @"ntfs", nil]];
  [ftTarget setStringValue: @"ext4"];
  [ftTarget setTarget: self];
  [ftTarget setAction: @selector(optionChanged:)];
  [ftTarget setDelegate: self];
  [v addSubview: ftTarget];
  [self label: @"Current FS override:" frame: NSMakeRect(260, ROW(1), 140, 22)
           in: v];
  ftCurrent = [self field: @"" frame: NSMakeRect(402, ROW(1), 100, 22) in: v];
  [self note: @"blank = autodetect (required for ntfs)"
       frame: NSMakeRect(508, ROW(1), 280, 22) in: v];

  [self label: @"New size:" frame: NSMakeRect(8, ROW(2), 90, 22) in: v];
  ftNewSize = [self field: @"" frame: NSMakeRect(100, ROW(2), 140, 22) in: v];
  [self label: @"mkfs options:" frame: NSMakeRect(260, ROW(2), 140, 22) in: v];
  ftMkfsOpts = [self field: @"" frame: NSMakeRect(402, ROW(2), 200, 22) in: v];
  [self note: @"blank = '-q'" frame: NSMakeRect(608, ROW(2), 180, 22) in: v];

  [self label: @"fsck old opts:" frame: NSMakeRect(8, ROW(3), 90, 22) in: v];
  ftFsckSrc = [self field: @"" frame: NSMakeRect(100, ROW(3), 140, 22) in: v];
  [self label: @"fsck new opts:" frame: NSMakeRect(260, ROW(3), 140, 22) in: v];
  ftFsckDst = [self field: @"" frame: NSMakeRect(402, ROW(3), 200, 22) in: v];
  [self note: @"blank = '-p -f'" frame: NSMakeRect(608, ROW(3), 180, 22) in: v];

  [self label: @"Loop file:" frame: NSMakeRect(8, ROW(4), 90, 22) in: v];
  ftLoopFile = [self field: @"" frame: NSMakeRect(100, ROW(4), 300, 22) in: v];
  [self label: @"Questions:" frame: NSMakeRect(420, ROW(4), 80, 22) in: v];
  ftQuestions = [self popup: [NSArray arrayWithObjects:
                               @"on-error (default)", @"yes", @"no", nil]
                      frame: NSMakeRect(502, ROW(4) - 1, 160, 24) in: v];

  ftForce = [self check: @"Force untested file systems (DANGEROUS)"
                  frame: NSMakeRect(8, ROW(5), 300, 22) in: v];
  ftReversible = [self check: @"Reversible (create zero-file)"
                       frame: NSMakeRect(316, ROW(5), 230, 22) in: v];
  ftShowTime = [self check: @"Show time"
                     frame: NSMakeRect(554, ROW(5), 120, 22) in: v];
  [ftShowTime setState: NSOnState];

  ftHint = [self note: @"" frame: NSMakeRect(8, 8, sz.width - 16, ROW(5) - 14)
                   in: v];
}

- (void) buildWindow
{
  NSRect wr = NSMakeRect(100, 100, 920, 830);
  window = [[NSWindow alloc] initWithContentRect: wr
                                       styleMask: NSTitledWindowMask
                                                | NSClosableWindowMask
                                                | NSMiniaturizableWindowMask
                                                | NSResizableWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [window setTitle: @"File System Tools"];
  /* keep at least ~60px of log visible */
  [window setContentMinSize: NSMakeSize(920, 830 - 186 + 60)];
  NSView *cv = [window contentView];
  NSBox *b; NSView *v; int i;

  /* ---- Block devices --------------------------------------------- */
  b = [self box: @"Block Devices" frame: NSMakeRect(10, 650, 900, 170) in: cv];
  [b setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
  v = [b contentView];
  NSSize bs = [v frame].size;
  NSScrollView *sv = [[[NSScrollView alloc]
                        initWithFrame: NSMakeRect(0, 30, bs.width,
                                                  bs.height - 30)] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  deviceTable = [[[NSTableView alloc]
                   initWithFrame: [[sv contentView] bounds]] autorelease];
  NSArray *cols = [NSArray arrayWithObjects:
    @"path", @"size", @"type", @"fstype", @"label", @"mountpoint", @"model",
    nil];
  NSArray *heads = [NSArray arrayWithObjects:
    @"Device", @"Size", @"Type", @"File System", @"Label", @"Mounted at",
    @"Model", nil];
  float widths[] = { 210, 64, 46, 90, 120, 180, 150 };
  for (i = 0; i < 7; i++)
    {
      NSTableColumn *c = [[[NSTableColumn alloc]
                            initWithIdentifier: [cols objectAtIndex: i]]
                           autorelease];
      [[c headerCell] setStringValue: [heads objectAtIndex: i]];
      [c setWidth: widths[i]];
      [c setEditable: NO];
      [deviceTable addTableColumn: c];
    }
  [deviceTable setDataSource: self];
  [deviceTable setDelegate: self];
  [deviceTable setTarget: self];
  [deviceTable setAction: @selector(deviceClicked:)];
  [deviceTable setDoubleAction: @selector(deviceDoubleClicked:)];
  [deviceTable setAllowsEmptySelection: YES];
  [sv setDocumentView: deviceTable];
  [v addSubview: sv];
  refreshButton = [self button: @"Refresh" frame: NSMakeRect(0, 2, 90, 24)
                        action: @selector(refreshDevices:) in: v];
  showAllCheck = [self check: @"Show loop / zram / rom devices"
                       frame: NSMakeRect(100, 3, 260, 22) in: v];
  [showAllCheck setAction: @selector(refreshDevices:)];
  [[self note: @"Click a device to use it; double-click to also pick the "
               @"matching tool."
        frame: NSMakeRect(370, 3, bs.width - 370, 22) in: v]
    setAutoresizingMask: NSViewMaxXMargin];

  /* ---- Tool tabs -------------------------------------------------- */
  tabView = [[[NSTabView alloc]
               initWithFrame: NSMakeRect(10, 350, 900, 295)] autorelease];
  [tabView setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
  [tabView setDelegate: self];
  [cv addSubview: tabView];
  NSSize ts = [tabView contentRect].size;
  [self buildNTFS2BtrfsTab: ts];
  [self buildBtrfsConvertTab: ts];
  [self buildFSTransformTab: ts];

  /* ---- Command preview & buttons ---------------------------------- */
  [[self label: @"Command:" frame: NSMakeRect(10, 318, 70, 22) in: cv]
    setAutoresizingMask: NSViewMinYMargin];
  commandField = [self label: @"" frame: NSMakeRect(80, 318, 830, 22) in: cv];
  [commandField setSelectable: YES];
  [commandField setBezeled: YES];
  [commandField setDrawsBackground: YES];
  [commandField setBackgroundColor: [NSColor controlBackgroundColor]];
  [commandField setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];

  startButton = [self button: @"Start..." frame: NSMakeRect(10, 284, 100, 26)
                      action: @selector(start:) in: cv];
  abortButton = [self button: @"Abort" frame: NSMakeRect(116, 284, 100, 26)
                      action: @selector(abort:) in: cv];
  [abortButton setEnabled: NO];
  clearButton = [self button: @"Clear Log" frame: NSMakeRect(222, 284, 100, 26)
                      action: @selector(clearLog:) in: cv];
  saveButton = [self button: @"Save Log..." frame: NSMakeRect(328, 284, 100, 26)
                     action: @selector(saveLog:) in: cv];
  [startButton setAutoresizingMask: NSViewMinYMargin];
  [abortButton setAutoresizingMask: NSViewMinYMargin];
  [clearButton setAutoresizingMask: NSViewMinYMargin];
  [saveButton setAutoresizingMask: NSViewMinYMargin];
  rootCheck = [self check: @"Run as root via pkexec"
                    frame: NSMakeRect(440, 286, 190, 22) in: cv];
  [rootCheck setState: NSOnState];
  [rootCheck setAutoresizingMask: NSViewMinYMargin];
  if (geteuid() == 0)
    {
      [rootCheck setTitle: @"Running as root"];
      [rootCheck setEnabled: NO];
    }
  timeLabel = [self label: @"" frame: NSMakeRect(640, 286, 270, 22) in: cv];
  [timeLabel setAlignment: NSRightTextAlignment];
  /* pinned to the right edge; width-sizable would go negative when the
     window is transiently configured narrower than its min size */
  [timeLabel setAutoresizingMask: NSViewMinYMargin | NSViewMinXMargin];

  /* ---- Progress --------------------------------------------------- */
  statusLabel = [self label: @"Idle" frame: NSMakeRect(10, 256, 900, 22) in: cv];
  [statusLabel setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
  progressBar = [[[NSProgressIndicator alloc]
                   initWithFrame: NSMakeRect(10, 236, 900, 18)] autorelease];
  [progressBar setIndeterminate: NO];
  [progressBar setMinValue: 0];
  [progressBar setMaxValue: 100];
  [progressBar setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
  [cv addSubview: progressBar];

  /* ---- Log -------------------------------------------------------- */
  sv = [[[NSScrollView alloc]
          initWithFrame: NSMakeRect(10, 44, 900, 186)] autorelease];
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

  /* ---- stdin ------------------------------------------------------ */
  [self label: @"Answer:" frame: NSMakeRect(10, 12, 60, 22) in: cv];
  inputField = [self field: @"" frame: NSMakeRect(72, 12, 738, 22) in: cv];
  [inputField setTarget: self];
  [inputField setAction: @selector(sendInput:)];
  [inputField setAutoresizingMask: NSViewWidthSizable];
  sendButton = [self button: @"Send" frame: NSMakeRect(816, 11, 94, 24)
                     action: @selector(sendInput:) in: cv];
  [sendButton setAutoresizingMask: NSViewMinXMargin];
  [inputField setEnabled: NO];
  [sendButton setEnabled: NO];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  devices = [NSMutableArray new];
  blkidCache = [NSMutableDictionary new];
  [self setupMenu];
  [self buildWindow];
  [self locateTools];
  [self refreshDevices: nil];
  [self optionChanged: nil];
  [window center];
  {
    /* Shrink to fit small screens; the log view absorbs the difference. */
    NSScreen *scr = [window screen] ? [window screen] : [NSScreen mainScreen];
    NSRect vis = [scr visibleFrame];
    NSRect f = [window frame];
    if (NSHeight(f) > NSHeight(vis))
      {
        f.size.height = NSHeight(vis);
        f.origin.y = NSMinY(vis);
      }
    else if (NSMaxY(f) > NSMaxY(vis))
      f.origin.y = NSMaxY(vis) - NSHeight(f);
    if (NSMinX(f) < NSMinX(vis))
      f.origin.x = NSMinX(vis);
    [window setFrame: f display: NO];
  }
  [window makeKeyAndOrderFront: nil];
  [self appendLog: @"File System Tools - in-place file system conversion.\n"
                   @"WARNING: these operations rewrite the device in place. "
                   @"A power cut, bug or full disk can destroy your data. "
                   @"Back up first.\n\n"
            color: [NSColor darkGrayColor]];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)sender
{
  return YES;
}

- (NSApplicationTerminateReply) applicationShouldTerminate: (NSApplication *)sender
{
  if (task != nil && [task isRunning])
    {
      NSRunAlertPanel(@"Conversion in progress",
        @"A conversion is still running. Quitting now would interrupt it "
        @"and could leave the device unusable. Wait for it to finish, or "
        @"use Abort first.", @"OK", nil, nil);
      return NSTerminateCancel;
    }
  return NSTerminateNow;
}

/* ------------------------------------------------------------------ */
/* Device list                                                          */

- (void) refreshDevices: (id)sender
{
  NSString *lsblk = [self findTool: "lsblk"];
  NSString *keep = nil;
  NSInteger sel = [deviceTable selectedRow];
  if (sel >= 0 && sel < (NSInteger)[devices count])
    keep = [[[devices objectAtIndex: sel] objectForKey: @"path"] retain];
  [devices removeAllObjects];
  if (lsblk != nil)
    {
      NSTask *t = [[NSTask new] autorelease];
      NSPipe *p = [NSPipe pipe];
      [t setLaunchPath: lsblk];
      [t setArguments: [NSArray arrayWithObjects: @"-J", @"-l", @"-o",
        @"PATH,NAME,PKNAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINT,MODEL", nil]];
      [t setStandardOutput: p];
      [t setStandardError: [NSFileHandle fileHandleWithNullDevice]];
      NSData *d = nil;
      NS_DURING
        {
          [t launch];
          d = [[p fileHandleForReading] readDataToEndOfFile];
          [t waitUntilExit];
        }
      NS_HANDLER
        d = nil;
      NS_ENDHANDLER
      id json = d ? [NSJSONSerialization JSONObjectWithData: d options: 0
                                                      error: NULL] : nil;
      NSArray *list = [json isKindOfClass: [NSDictionary class]]
        ? [json objectForKey: @"blockdevices"] : nil;
      BOOL all = ([showAllCheck state] == NSOnState);
      NSEnumerator *e = [list objectEnumerator];
      NSDictionary *dev;
      while ((dev = [e nextObject]) != nil)
        {
          NSString *type = str([dev objectForKey: @"type"]);
          if (!all && ([type isEqual: @"loop"] || [type isEqual: @"rom"]
                       || [[dev objectForKey: @"name"] hasPrefix: @"zram"]))
            continue;
          NSMutableDictionary *m = [NSMutableDictionary dictionary];
          NSEnumerator *ke = [dev keyEnumerator];
          NSString *k;
          while ((k = [ke nextObject]) != nil)
            [m setObject: [str([dev objectForKey: k])
                           stringByTrimmingCharactersInSet:
                             [NSCharacterSet whitespaceCharacterSet]]
                  forKey: k];
          [devices addObject: m];
        }
    }
  [deviceTable reloadData];
  [deviceTable deselectAll: nil];
  if (keep != nil)
    {
      NSUInteger i;
      for (i = 0; i < [devices count]; i++)
        if ([[[devices objectAtIndex: i] objectForKey: @"path"]
              isEqual: keep])
          [deviceTable selectRow: i byExtendingSelection: NO];
      [keep release];
    }
  [self optionChanged: nil];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return [devices count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  if (row < 0 || row >= (NSInteger)[devices count])
    return @"";
  return [[devices objectAtIndex: row] objectForKey: [c identifier]];
}

- (NSDictionary *) infoForDevice: (NSString *)path
{
  if ([path length] == 0)
    return nil;
  NSString *real = [path stringByResolvingSymlinksInPath];
  NSEnumerator *e = [devices objectEnumerator];
  NSDictionary *d;
  while ((d = [e nextObject]) != nil)
    {
      NSString *p = [d objectForKey: @"path"];
      if ([p isEqual: path] || [p isEqual: real]
          || [[p stringByResolvingSymlinksInPath] isEqual: real])
        return d;
    }
  return nil;
}

- (BOOL) deviceHasChildren: (NSDictionary *)info
{
  NSString *name = [info objectForKey: @"name"];
  NSEnumerator *e = [devices objectEnumerator];
  NSDictionary *d;
  while ((d = [e nextObject]) != nil)
    if ([[d objectForKey: @"pkname"] isEqual: name])
      return YES;
  return NO;
}

/* Mount point of path according to /proc/self/mounts, or nil. */
- (NSString *) mountPointOf: (NSString *)path
{
  struct stat want, st;
  if (stat([path fileSystemRepresentation], &want) != 0)
    return nil;
  NSString *m = [NSString stringWithContentsOfFile: @"/proc/self/mounts"];
  NSEnumerator *e = [[m componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  while ((line = [e nextObject]) != nil)
    {
      NSArray *f = [line componentsSeparatedByString: @" "];
      if ([f count] < 2)
        continue;
      NSString *src = [f objectAtIndex: 0];
      if (![src hasPrefix: @"/"])
        continue;
      if (stat([src fileSystemRepresentation], &st) != 0)
        continue;
      BOOL same = S_ISBLK(want.st_mode)
        ? (S_ISBLK(st.st_mode) && st.st_rdev == want.st_rdev)
        : (st.st_dev == want.st_dev && st.st_ino == want.st_ino);
      if (same)
        return [[f objectAtIndex: 1]
                 stringByReplacingOccurrencesOfString: @"\\040"
                                           withString: @" "];
    }
  return nil;
}

/* File system type: from lsblk for devices, from blkid for image files. */
- (NSString *) fsTypeOf: (NSString *)path
{
  NSDictionary *info = [self infoForDevice: path];
  struct stat st;
  if (info != nil)
    return [info objectForKey: @"fstype"];
  if ([path length] == 0 || stat([path fileSystemRepresentation], &st) != 0
      || !S_ISREG(st.st_mode))
    return nil;
  NSString *key = [NSString stringWithFormat: @"%@:%ld:%lld", path,
                            (long)st.st_mtime, (long long)st.st_size];
  NSString *fs = [blkidCache objectForKey: key];
  if (fs != nil)
    return fs;
  NSString *blkid = [self findTool: "blkid"];
  fs = @"";
  if (blkid != nil)
    {
      NSTask *t = [[NSTask new] autorelease];
      NSPipe *p = [NSPipe pipe];
      [t setLaunchPath: blkid];
      [t setArguments: [NSArray arrayWithObjects: @"-p", @"-o", @"value",
                                @"-s", @"TYPE", path, nil]];
      [t setStandardOutput: p];
      [t setStandardError: [NSFileHandle fileHandleWithNullDevice]];
      NS_DURING
        {
          [t launch];
          NSData *d = [[p fileHandleForReading] readDataToEndOfFile];
          [t waitUntilExit];
          fs = [[[[NSString alloc] initWithData: d
                                       encoding: NSUTF8StringEncoding]
                  autorelease] stringByTrimmingCharactersInSet:
                    [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        }
      NS_HANDLER
        fs = @"";
      NS_ENDHANDLER
    }
  [blkidCache setObject: fs forKey: key];
  return fs;
}

- (void) setDeviceFromRow: (NSInteger)row
{
  if (row < 0 || row >= (NSInteger)[devices count])
    return;
  NSDictionary *d = [devices objectAtIndex: row];
  int t;
  for (t = 0; t < FSToolCount; t++)
    [deviceField[t] setStringValue: [d objectForKey: @"path"]];
  if ([[d objectForKey: @"fstype"] isEqual: @"ntfs"])
    [ftCurrent setStringValue: @"ntfs"];
  else if ([trimmed(ftCurrent) isEqual: @"ntfs"])
    [ftCurrent setStringValue: @""];
  [self optionChanged: nil];
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
  if (task == nil)
    [self setDeviceFromRow: [deviceTable selectedRow]];
}

- (void) deviceClicked: (id)sender
{
  if (task == nil && [deviceTable selectedRow] >= 0)
    [self setDeviceFromRow: [deviceTable selectedRow]];
}

- (void) deviceDoubleClicked: (id)sender
{
  NSInteger row = [deviceTable clickedRow];
  if (row < 0)
    row = [deviceTable selectedRow];
  if (task != nil || row < 0 || row >= (NSInteger)[devices count])
    return;
  [self setDeviceFromRow: row];
  NSString *fs = [[devices objectAtIndex: row] objectForKey: @"fstype"];
  if ([fs isEqual: @"ntfs"])
    [tabView selectTabViewItemAtIndex: FSToolNTFS2Btrfs];
  else if ([fs hasPrefix: @"ext"] || [fs isEqual: @"reiserfs"])
    [tabView selectTabViewItemAtIndex: FSToolBtrfsConvert];
  else if ([fs length] > 0)
    [tabView selectTabViewItemAtIndex: FSToolFSTransform];
}

- (void) useSelected: (id)sender
{
  NSInteger row = [deviceTable selectedRow];
  if (row < 0)
    {
      NSRunAlertPanel(@"No device selected",
                      @"Select a device in the Block Devices list first.",
                      @"OK", nil, nil);
      return;
    }
  [self setDeviceFromRow: row];
}

- (void) browseDevice: (id)sender
{
  NSOpenPanel *p = [NSOpenPanel openPanel];
  [p setTitle: @"Choose device or image file"];
  [p setCanChooseFiles: YES];
  [p setCanChooseDirectories: NO];
  [p setAllowsMultipleSelection: NO];
  if ([p runModalForDirectory: @"/dev" file: nil types: nil] == NSOKButton)
    {
      int t = [self currentTool];
      [deviceField[t] setStringValue: [p filename]];
      [self optionChanged: nil];
    }
}

/* ------------------------------------------------------------------ */
/* Options -> command line                                              */

- (FSTool) currentTool
{
  NSTabViewItem *it = [tabView selectedTabViewItem];
  return it ? (FSTool)[[it identifier] intValue] : FSToolNTFS2Btrfs;
}

- (NSString *) sourceFSTypeFor: (FSTool)t
{
  if (t == FSToolFSTransform && [trimmed(ftCurrent) length] > 0)
    return trimmed(ftCurrent);
  return [self fsTypeOf: trimmed(deviceField[t])];
}

/* Returns the argument list (without the tool path) or nil and *err. */
- (NSArray *) argumentsFor: (FSTool)t error: (NSString **)err
{
  NSMutableArray *a = [NSMutableArray array];
  NSString *dev = trimmed(deviceField[t]);
  *err = nil;
  if ([dev length] == 0)
    {
      *err = @"choose a device";
      return nil;
    }

  if (t == FSToolNTFS2Btrfs)
    {
      static const char *comp[] = { "zstd", "lzo", "zlib", "none" };
      static const char *hash[] = { "crc32c", "xxhash", "sha256", "blake2" };
      if ([n2bMode indexOfSelectedItem] == 1)
        [a addObject: @"-r"];
      else
        {
          NSInteger c = [n2bCompress indexOfSelectedItem];
          NSInteger h = [n2bHash indexOfSelectedItem];
          if (c > 0 && [n2bNoDatasum state] != NSOnState)
            [a addObjectsFromArray: [NSArray arrayWithObjects: @"-c",
              [NSString stringWithUTF8String: comp[c]], nil]];
          if (h > 0)
            [a addObjectsFromArray: [NSArray arrayWithObjects: @"-h",
              [NSString stringWithUTF8String: hash[h]], nil]];
          if ([n2bNoDatasum state] == NSOnState)
            [a addObject: @"-d"];
        }
      [a addObject: dev];
    }
  else if (t == FSToolBtrfsConvert)
    {
      if ([bcMode indexOfSelectedItem] == 1)
        [a addObject: @"-r"];
      else
        {
          NSInteger c = [bcCsum indexOfSelectedItem];
          NSString *ns = trimmed(bcNodesize);
          NSString *lab = [bcLabel stringValue];
          NSString *feat = trimmed(bcFeatures);
          if (c > 0)
            [a addObjectsFromArray: [NSArray arrayWithObjects: @"--csum",
              [[bcCsum titleOfSelectedItem] lowercaseString], nil]];
          if ([ns length] > 0)
            {
              unsigned long v = strtoul([ns UTF8String], NULL, 0);
              if (v < 4096 || v > 65536 || (v & (v - 1)) != 0)
                {
                  *err = @"node size must be a power of two between 4096 "
                         @"and 65536";
                  return nil;
                }
              [a addObjectsFromArray: [NSArray arrayWithObjects: @"-N", ns,
                                                                 nil]];
            }
          if ([bcCopyLabel state] == NSOnState)
            [a addObject: @"-L"];
          else if ([lab length] > 0)
            [a addObjectsFromArray: [NSArray arrayWithObjects: @"-l", lab,
                                                               nil]];
          switch ([bcUUID indexOfSelectedItem])
            {
              case 1: [a addObjectsFromArray: [NSArray arrayWithObjects:
                        @"--uuid", @"new", nil]]; break;
              case 2: [a addObjectsFromArray: [NSArray arrayWithObjects:
                        @"--uuid", @"copy", nil]]; break;
              case 3:
                if ([trimmed(bcUUIDField) length] == 0)
                  {
                    *err = @"enter a custom UUID";
                    return nil;
                  }
                [a addObjectsFromArray: [NSArray arrayWithObjects:
                  @"--uuid", trimmed(bcUUIDField), nil]];
                break;
              default: break;
            }
          if ([feat length] > 0)
            [a addObjectsFromArray: [NSArray arrayWithObjects: @"-O", feat,
                                                               nil]];
          if ([bcNoDatasum state] == NSOnState) [a addObject: @"-d"];
          if ([bcNoXattr state] == NSOnState) [a addObject: @"-i"];
          if ([bcNoInline state] == NSOnState) [a addObject: @"-n"];
          [a addObject: [bcProgress state] == NSOnState ? @"-p"
                                                        : @"--no-progress"];
        }
      [a addObject: dev];
    }
  else
    {
      NSString *target = [[ftTarget stringValue] stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      NSString *s;
      if ([target length] == 0)
        {
          *err = @"choose a target file system";
          return nil;
        }
#define FT_OPT(field, name) \
      if ([(s = trimmed(field)) length] > 0) \
        [a addObject: [NSString stringWithFormat: @"--" name "=%@", s]];
      FT_OPT(ftCurrent, "current-fstype")
      FT_OPT(ftNewSize, "new-size")
      FT_OPT(ftMkfsOpts, "opts-mkfs")
      FT_OPT(ftFsckSrc, "opts-fsck-source")
      FT_OPT(ftFsckDst, "opts-fsck-target")
      FT_OPT(ftLoopFile, "loop-file")
#undef FT_OPT
      if ([ftQuestions indexOfSelectedItem] == 1)
        [a addObject: @"--questions=yes"];
      else if ([ftQuestions indexOfSelectedItem] == 2)
        [a addObject: @"--questions=no"];
      if ([ftForce state] == NSOnState)
        [a addObject: @"--force-untested-file-systems"];
      if ([ftReversible state] == NSOnState)
        [a addObject: @"--reversible=yes"];
      if ([ftShowTime state] != NSOnState)
        [a addObject: @"--show-time=no"];
      [a addObject: dev];
      [a addObject: target];

      /* fstransform refuses untested file systems unless forced */
      NSArray *tested = [kFSTTested componentsSeparatedByString: @" "];
      NSString *src = [self sourceFSTypeFor: t];
      if ([ftForce state] != NSOnState)
        {
          if (![tested containsObject: target])
            {
              *err = [NSString stringWithFormat: @"target '%@' is not tested "
                @"by fstransform; tick 'Force untested file systems'", target];
              return nil;
            }
          if ([src length] > 0 && ![tested containsObject: src])
            {
              *err = [NSString stringWithFormat: @"source '%@' is not tested "
                @"by fstransform; tick 'Force untested file systems'", src];
              return nil;
            }
        }
    }
  return a;
}

- (NSString *) commandLineFor: (FSTool)t args: (NSArray *)args
{
  NSMutableString *s = [NSMutableString string];
  if ([self usePkexec])
    [s appendString: @"pkexec "];
  [s appendString: shellQuote(toolPath[t] ? toolPath[t]
                   : [NSString stringWithUTF8String: kToolNames[t]])];
  NSEnumerator *e = [args objectEnumerator];
  NSString *a;
  while ((a = [e nextObject]) != nil)
    [s appendFormat: @" %@", shellQuote(a)];
  return s;
}

- (void) updateFSTransformHint
{
  NSString *src = [self sourceFSTypeFor: FSToolFSTransform];
  NSString *target = [ftTarget stringValue];
  NSMutableString *h = [NSMutableString stringWithFormat:
    @"Converts between arbitrary file systems by creating a loop file "
    @"inside the existing file system, formatting it as the target type, "
    @"moving all files into it and finally remapping its blocks onto the "
    @"device. The device is mounted during the process (fstransform "
    @"mounts it if needed). The source must have enough free space and "
    @"the process can take hours. Tested types: %@.", kFSTTested];
  if ([src length] > 0)
    [h appendFormat: @"  Detected source: %@ → %@.", src, target];
  if ([src isEqual: @"ntfs"])
    [h appendString: @" NTFS needs ntfs-3g, --current-fstype=ntfs and Force."];
  [ftHint setStringValue: h];
}

- (void) optionChanged: (id)sender
{
  BOOL rb;
  rb = ([n2bMode indexOfSelectedItem] == 1);
  [n2bCompress setEnabled: !rb && [n2bNoDatasum state] != NSOnState];
  [n2bHash setEnabled: !rb];
  [n2bNoDatasum setEnabled: !rb];

  rb = ([bcMode indexOfSelectedItem] == 1);
  [bcCsum setEnabled: !rb];
  [bcNodesize setEnabled: !rb];
  [bcCopyLabel setEnabled: !rb];
  [bcLabel setEnabled: !rb && [bcCopyLabel state] != NSOnState];
  [bcUUID setEnabled: !rb];
  [bcUUIDField setEnabled: !rb && [bcUUID indexOfSelectedItem] == 3];
  [bcFeatures setEnabled: !rb];
  [bcNoDatasum setEnabled: !rb];
  [bcNoXattr setEnabled: !rb];
  [bcNoInline setEnabled: !rb];
  [bcProgress setEnabled: !rb];

  [self updateFSTransformHint];

  if (task != nil)
    return;
  FSTool t = [self currentTool];
  NSString *err;
  NSArray *args = [self argumentsFor: t error: &err];
  if (args == nil)
    {
      [commandField setStringValue: [NSString stringWithFormat: @"(%@)", err]];
      [commandField setTextColor: [NSColor grayColor]];
    }
  else
    {
      [commandField setStringValue: [self commandLineFor: t args: args]];
      [commandField setTextColor: [NSColor textColor]];
    }
  [startButton setEnabled: (args != nil && toolPath[t] != nil)];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  if ([n object] != inputField)
    [self optionChanged: [n object]];
}

- (void) comboBoxSelectionDidChange: (NSNotification *)n
{
  /* the combo's string value is updated after this notification */
  [self performSelector: @selector(optionChanged:) withObject: nil
             afterDelay: 0];
}

- (void) tabView: (NSTabView *)tv didSelectTabViewItem: (NSTabViewItem *)item
{
  [self optionChanged: nil];
}

/* ------------------------------------------------------------------ */
/* Log                                                                 */

- (void) appendLog: (NSString *)s color: (NSColor *)color
{
  NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont userFixedPitchFontOfSize: 11], NSFontAttributeName,
    color ? color : [NSColor textColor], NSForegroundColorAttributeName, nil];
  NSAttributedString *as = [[[NSAttributedString alloc]
                              initWithString: s attributes: attrs]
                             autorelease];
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
  [p setTitle: @"Save Log"];
  if ([p runModalForDirectory: NSHomeDirectory()
                         file: @"filesystemtools.log"] == NSOKButton)
    {
      if (![[[logView textStorage] string] writeToFile: [p filename]
                                            atomically: YES])
        NSRunAlertPanel(@"Save Log", @"Could not write %@.", @"OK", nil, nil,
                        [p filename]);
    }
}

/* ------------------------------------------------------------------ */
/* Output parsing                                                       */

- (void) parseProgress: (const char *)s
{
  double pct = -1;
  const char *p;
  /* last "NN.N%" */
  for (p = s; (p = strchr(p, '%')) != NULL; p++)
    {
      const char *q = p;
      while (q > s && (q[-1] == '.' || (q[-1] >= '0' && q[-1] <= '9')))
        q--;
      if (q < p)
        {
          double v = strtod(q, NULL);
          if (v >= 0 && v <= 100)
            pct = v;
        }
    }
  /* "[ a / b ]" as printed by btrfs-convert */
  if (pct < 0)
    for (p = s; (p = strchr(p, '[')) != NULL; p++)
      {
        unsigned long long a, b; char c = 0;
        if (sscanf(p, "[ %llu / %llu %c", &a, &b, &c) == 3 && c == ']'
            && b > 0 && a <= b)
          pct = 100.0 * a / b;
      }
  if (pct >= 0)
    {
      [progressBar setIndeterminate: NO];
      [progressBar stopAnimation: nil];
      [progressBar setDoubleValue: pct];
    }
}

- (NSColor *) colorForLine: (NSString *)l
{
  NSString *lc = [l lowercaseString];
  if ([lc rangeOfString: @"error"].length || [lc rangeOfString: @"failed"].length
      || [lc rangeOfString: @"fatal"].length
      || [lc rangeOfString: @"cannot"].length)
    return [NSColor redColor];
  if ([lc rangeOfString: @"warn"].length)
    return [NSColor colorWithCalibratedRed: 0.8 green: 0.4 blue: 0 alpha: 1];
  return nil;
}

- (NSString *) stringFromBytes: (const char *)b length: (int)n
{
  NSString *s = [[[NSString alloc] initWithBytes: b length: n
                                        encoding: NSUTF8StringEncoding]
                  autorelease];
  if (s == nil)
    s = [[[NSString alloc] initWithBytes: b length: n
                                encoding: NSISOLatin1StringEncoding]
          autorelease];
  return s;
}

/* Emit a completed line (newline) or a progress update (carriage return). */
- (void) emit: (char *)buf length: (int)n final: (BOOL)nl stream: (int)k
{
  buf[n] = 0;
  NSString *s = [self stringFromBytes: buf length: n];
  if (!nl)
    {
      if (n > 0)
        ASSIGN(lastProgress[k], s);
    }
  else if (n == 0 && lastProgress[k] != nil)
    s = [[lastProgress[k] retain] autorelease]; /* keep final progress */
  if (nl)
    DESTROY(lastProgress[k]);
  NSString *t = [s stringByTrimmingCharactersInSet:
    [NSCharacterSet whitespaceCharacterSet]];
  if ([t length] > 0)
    {
      [statusLabel setStringValue: t];
      [self parseProgress: buf];
    }
  if (nl)
    [self appendLog: [s stringByAppendingString: @"\n"]
              color: [self colorForLine: s]];
}

- (void) feed: (NSData *)d buffer: (char *)line length: (int *)len
        stream: (int)k
{
  const unsigned char *p = [d bytes];
  NSUInteger i, n = [d length];
  for (i = 0; i < n; i++)
    {
      unsigned char c = p[i];
      if (c == '\n')
        {
          [self emit: line length: *len final: YES stream: k];
          *len = 0;
        }
      else if (c == '\r')
        {
          if (i + 1 < n && p[i + 1] == '\n')
            continue;               /* CRLF: handled by the '\n' */
          [self emit: line length: *len final: NO stream: k];
          *len = 0;
        }
      else if (c == '\b')
        {
          if (*len > 0)
            (*len)--;
        }
      else if (c == 0x1b)           /* skip simple CSI escape sequences */
        {
          if (i + 1 < n && p[i + 1] == '[')
            {
              i += 2;
              while (i < n && !(p[i] >= 0x40 && p[i] <= 0x7e))
                i++;
            }
        }
      else if (c >= 0x20 || c == '\t')
        {
          if (*len < 16380)
            line[(*len)++] = c;
        }
    }
  /* A pending partial line that looks like a prompt: show it now. */
  if (*len > 0)
    {
      int k = *len;
      while (k > 0 && line[k - 1] == ' ')
        k--;
      if (k > 0 && (line[k - 1] == ':' || line[k - 1] == '?'))
        {
          line[*len] = 0;
          NSString *s = [self stringFromBytes: line length: *len];
          [self appendLog: s color: [NSColor blueColor]];
          [self appendLog: @"\n" color: nil];
          [statusLabel setStringValue: [@"Waiting for answer: "
                                         stringByAppendingString: s]];
          *len = 0;
          [window makeFirstResponder: inputField];
        }
    }
}

- (void) gotData: (NSNotification *)n
{
  NSFileHandle *fh = [n object];
  NSData *d = [[n userInfo] objectForKey: NSFileHandleNotificationDataItem];
  BOOL isOut = (fh == outHandle);
  if ([d length] == 0)
    {
      if (isOut)
        {
          if (outLen > 0 || lastProgress[0])
            [self emit: outLine length: outLen final: YES stream: 0];
          outLen = 0;
          outEOF = YES;
        }
      else
        {
          if (errLen > 0 || lastProgress[1])
            [self emit: errLine length: errLen final: YES stream: 1];
          errLen = 0;
          errEOF = YES;
        }
      [[NSNotificationCenter defaultCenter]
        removeObserver: self name: NSFileHandleReadCompletionNotification
                object: fh];
      [self maybeFinish];
      return;
    }
  if (isOut)
    [self feed: d buffer: outLine length: &outLen stream: 0];
  else
    [self feed: d buffer: errLine length: &errLen stream: 1];
  [fh readInBackgroundAndNotify];
}

- (void) sendInput: (id)sender
{
  if (inHandle == nil || task == nil)
    return;
  NSString *s = [inputField stringValue];
  NS_DURING
    {
      [inHandle writeData: [[s stringByAppendingString: @"\n"]
                             dataUsingEncoding: NSUTF8StringEncoding]];
      [self appendLog: [NSString stringWithFormat: @"> %@\n", s]
                color: [NSColor blueColor]];
    }
  NS_HANDLER
    [self appendLog: @"[could not write to the process]\n"
              color: [NSColor redColor]];
  NS_ENDHANDLER
  [inputField setStringValue: @""];
}

/* ------------------------------------------------------------------ */
/* Running                                                             */

- (void) setControlsIn: (NSView *)v enabled: (BOOL)on
{
  NSEnumerator *e = [[v subviews] objectEnumerator];
  NSView *s;
  while ((s = [e nextObject]) != nil)
    {
      if ([s isKindOfClass: [NSControl class]]
          && !([s isKindOfClass: [NSTextField class]]
               && ![(NSTextField *)s isEditable]))
        [(NSControl *)s setEnabled: on];
      [self setControlsIn: s enabled: on];
    }
}

- (void) setRunning: (BOOL)running
{
  NSEnumerator *e = [[tabView tabViewItems] objectEnumerator];
  NSTabViewItem *it;
  while ((it = [e nextObject]) != nil)
    [self setControlsIn: [it view] enabled: !running];
  [startButton setEnabled: !running];
  [abortButton setEnabled: running];
  [abortButton setTitle: @"Abort"];
  [refreshButton setEnabled: !running];
  [rootCheck setEnabled: !running && geteuid() != 0];
  [inputField setEnabled: running];
  [sendButton setEnabled: running];
  if (!running)
    [self optionChanged: nil];
}

- (BOOL) confirmStart: (FSTool)t args: (NSArray *)args
{
  NSString *dev = trimmed(deviceField[t]);
  NSFileManager *fm = [NSFileManager defaultManager];
  NSDictionary *info = [self infoForDevice: dev];
  NSString *fs = [self fsTypeOf: dev];
  BOOL rollback = (t == FSToolNTFS2Btrfs && [n2bMode indexOfSelectedItem] == 1)
    || (t == FSToolBtrfsConvert && [bcMode indexOfSelectedItem] == 1);
  struct stat st;

  if (toolPath[t] == nil)
    {
      NSRunAlertPanel(@"Tool missing", @"%s is not installed. Install the "
                      @"'%s' package.", @"OK", nil, nil, kToolNames[t],
                      kToolPackages[t]);
      return NO;
    }
  if ([self usePkexec] && ![fm isExecutableFileAtPath: PKEXEC])
    {
      NSRunAlertPanel(@"pkexec missing", @"%@ was not found; install "
                      @"polkit or run this application as root.", @"OK",
                      nil, nil, PKEXEC);
      return NO;
    }
  if (stat([dev fileSystemRepresentation], &st) != 0)
    {
      NSRunAlertPanel(@"Device not found", @"%@ does not exist.", @"OK",
                      nil, nil, dev);
      return NO;
    }
  if (!S_ISBLK(st.st_mode) && !S_ISREG(st.st_mode))
    {
      NSRunAlertPanel(@"Not a device", @"%@ is neither a block device nor "
                      @"an image file.", @"OK", nil, nil, dev);
      return NO;
    }

  NSString *mp = [self mountPointOf: dev];
  if (mp == nil && [[info objectForKey: @"mountpoint"] length] > 0)
    mp = [info objectForKey: @"mountpoint"];
  if (mp != nil && t != FSToolFSTransform)
    {
      NSRunAlertPanel(@"Device is mounted",
        @"%@ is mounted at %@.\n\n%s requires the file system to be "
        @"unmounted. Unmount it first (e.g. 'umount %@').", @"OK", nil, nil,
        dev, mp, kToolNames[t], dev);
      return NO;
    }
  if ([mp isEqual: @"/"])
    {
      NSRunAlertPanel(@"Root file system",
        @"%@ is the running system's root file system. Converting it in "
        @"place from the running system is not supported here; boot a live "
        @"system instead.", @"OK", nil, nil, dev);
      return NO;
    }

  if (info != nil && [[info objectForKey: @"type"] isEqual: @"disk"]
      && [self deviceHasChildren: info]
      && NSRunAlertPanel(@"Whole disk selected",
           @"%@ is a whole disk that contains partitions. You almost "
           @"certainly want to convert a partition (e.g. %@1) instead. "
           @"Continue anyway?", @"Cancel", @"Continue", nil, dev, dev)
         != NSAlertAlternateReturn)
    return NO;

  /* file system type sanity check */
  NSString *expect = nil;
  BOOL ok = YES;
  if (t == FSToolNTFS2Btrfs)
    {
      expect = rollback ? @"btrfs" : @"ntfs";
      ok = [fs isEqual: expect];
    }
  else if (t == FSToolBtrfsConvert)
    {
      expect = rollback ? @"btrfs" : @"ext2, ext3, ext4 or reiserfs";
      ok = rollback ? [fs isEqual: @"btrfs"]
        : ([fs isEqual: @"ext2"] || [fs isEqual: @"ext3"]
           || [fs isEqual: @"ext4"] || [fs isEqual: @"reiserfs"]);
    }
  else
    {
      NSString *target = [ftTarget stringValue];
      if ([fs isEqual: target]
          && NSRunAlertPanel(@"Same file system",
               @"%@ already contains %@. Continue anyway?", @"Cancel",
               @"Continue", nil, dev, fs) != NSAlertAlternateReturn)
        return NO;
    }
  if (expect != nil && !ok
      && NSRunAlertPanel(@"Unexpected file system",
           @"%@ appears to contain '%@', but %s %@ expects %@.\n\n"
           @"Continue anyway?", @"Cancel", @"Continue", nil, dev,
           [fs length] ? fs : @"unknown", kToolNames[t],
           rollback ? @"rollback" : @"conversion", expect)
         != NSAlertAlternateReturn)
    return NO;

  NSString *what = rollback
    ? @"ROLL BACK the conversion. Everything written since converting "
      @"will be lost."
    : (t == FSToolFSTransform
       ? [NSString stringWithFormat: @"TRANSFORM the file system to %@. "
           @"This can take many hours; do not interrupt it.",
           [ftTarget stringValue]]
       : @"CONVERT the file system to Btrfs in place.");
  return NSRunCriticalAlertPanel(@"Modify device in place?",
    @"This will %@\n\nDevice: %@ %@ %@\n\nMake sure you have a backup "
    @"and stable power. Command:\n%@",
    @"Cancel", rollback ? @"Roll Back" : @"Convert", nil,
    what, dev, [info objectForKey: @"size"] ?: @"",
    [fs length] ? [NSString stringWithFormat: @"(%@)", fs] : @"",
    [self commandLineFor: t args: args]) == NSAlertAlternateReturn;
}

- (void) start: (id)sender
{
  if (task != nil)
    return;
  FSTool t = [self currentTool];
  NSString *err;
  NSArray *args = [self argumentsFor: t error: &err];
  if (args == nil)
    {
      NSRunAlertPanel(@"Incomplete options", @"Cannot start: %@.", @"OK",
                      nil, nil, err);
      return;
    }
  [self refreshDevices: nil];
  if (![self confirmStart: t args: args])
    return;

  NSPipe *outPipe = [NSPipe pipe], *errPipe = [NSPipe pipe];
  NSPipe *inPipe = [NSPipe pipe];
  viaPkexec = [self usePkexec];
  task = [NSTask new];
  if (viaPkexec)
    {
      /* pkexec execs the tool directly, so the task's pid is the tool's. */
      NSMutableArray *a = [NSMutableArray arrayWithObject: toolPath[t]];
      [a addObjectsFromArray: args];
      [task setLaunchPath: PKEXEC];
      [task setArguments: a];
    }
  else
    {
      [task setLaunchPath: toolPath[t]];
      [task setArguments: args];
    }
  [task setStandardOutput: outPipe];
  [task setStandardError: errPipe];
  [task setStandardInput: inPipe];
  outHandle = [[outPipe fileHandleForReading] retain];
  errHandle = [[errPipe fileHandleForReading] retain];
  inHandle = [[inPipe fileHandleForWriting] retain];
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  [nc addObserver: self selector: @selector(gotData:)
             name: NSFileHandleReadCompletionNotification object: outHandle];
  [nc addObserver: self selector: @selector(gotData:)
             name: NSFileHandleReadCompletionNotification object: errHandle];
  [nc addObserver: self selector: @selector(taskEnded:)
             name: NSTaskDidTerminateNotification object: task];

  outEOF = errEOF = taskEnded = abortRequested = NO;
  outLen = errLen = 0;
  DESTROY(lastProgress[0]);
  DESTROY(lastProgress[1]);
  runningTool = t;
  [runningDevice release];
  runningDevice = [trimmed(deviceField[t]) retain];
  [progressBar setDoubleValue: 0];
  [progressBar setIndeterminate: YES];
  [progressBar startAnimation: nil];
  [statusLabel setStringValue: viaPkexec ? @"Waiting for authorization..."
                                         : @"Starting..."];
  [self appendLog: [NSString stringWithFormat: @"$ %@\n",
                             [self commandLineFor: t args: args]]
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
      [nc removeObserver: self];
      [outHandle release]; outHandle = nil;
      [errHandle release]; errHandle = nil;
      [inHandle release]; inHandle = nil;
      [task release]; task = nil;
      [progressBar stopAnimation: nil];
      [progressBar setIndeterminate: NO];
      [statusLabel setStringValue: @"Idle"];
      return;
    }
  NS_ENDHANDLER
  childPid = [task processIdentifier];
  [outHandle readInBackgroundAndNotify];
  [errHandle readInBackgroundAndNotify];
  [startDate release];
  startDate = [[NSDate date] retain];
  timer = [[NSTimer scheduledTimerWithTimeInterval: 1.0 target: self
                                          selector: @selector(tick:)
                                          userInfo: nil repeats: YES] retain];
  [self setRunning: YES];
  [self tick: nil];
}

- (void) tick: (NSTimer *)tm
{
  if (startDate == nil)
    return;
  [timeLabel setStringValue: [NSString stringWithFormat: @"Elapsed %@",
    fmtTime(-[startDate timeIntervalSinceNow])]];
}

- (void) abort: (id)sender
{
  if (task == nil || ![task isRunning])
    return;
  BOOL force = abortRequested;
  if (NSRunCriticalAlertPanel(force ? @"Force kill?" : @"Abort conversion?",
        force
        ? @"Send SIGKILL to %s? The tool gets no chance to clean up. The "
          @"device may be left in an inconsistent state."
        : @"Send an interrupt (SIGINT, like Ctrl+C) to %s?\n\nInterrupting "
          @"a conversion can leave the device in an inconsistent state. "
          @"fstransform tries to clean up; ntfs2btrfs and btrfs-convert "
          @"usually leave the original file system intact if stopped "
          @"before the final superblock is written, but there are no "
          @"guarantees.",
        @"Keep Running", force ? @"Kill" : @"Interrupt", nil,
        kToolNames[runningTool]) != NSAlertAlternateReturn)
    return;

  int sig = force ? SIGKILL : SIGINT;
  abortRequested = YES;
  [abortButton setTitle: @"Force Kill"];
  [self appendLog: [NSString stringWithFormat: @"\n[Sending %s to pid %d]\n",
                             force ? "SIGKILL" : "SIGINT", childPid]
            color: [NSColor orangeColor]];
  if (kill(childPid, sig) == 0)
    return;
  if (errno == EPERM && viaPkexec)
    {
      /* the tool runs as root: ask polkit to signal it for us */
      NSTask *k = [[NSTask new] autorelease];
      [k setLaunchPath: PKEXEC];
      [k setArguments: [NSArray arrayWithObjects: @"/bin/kill",
        force ? @"-KILL" : @"-INT",
        [NSString stringWithFormat: @"%d", childPid], nil]];
      NS_DURING
        [k launch];
      NS_HANDLER
        [self appendLog: @"[could not run pkexec kill]\n"
                  color: [NSColor redColor]];
      NS_ENDHANDLER
    }
  else
    [self appendLog: [NSString stringWithFormat: @"[kill failed: %s]\n",
                               strerror(errno)]
              color: [NSColor redColor]];
}

- (void) taskEnded: (NSNotification *)n
{
  taskEnded = YES;
  [self maybeFinish];
}

- (void) maybeFinish
{
  if (!(taskEnded && outEOF && errEOF) || task == nil)
    return;
  int st = [task terminationStatus];
  NSTaskTerminationReason reason = [task terminationReason];
  NSString *msg;
  NSColor *col = [NSColor redColor];

  [timer invalidate];
  [timer release]; timer = nil;
  [progressBar stopAnimation: nil];
  [progressBar setIndeterminate: NO];

  if (reason == NSTaskTerminationReasonUncaughtSignal)
    msg = [NSString stringWithFormat: @"%s was terminated by signal %d.",
                    kToolNames[runningTool], st];
  else if (viaPkexec && (st == 126 || st == 127) && startDate != nil
           && -[startDate timeIntervalSinceNow] < 120
           && [progressBar doubleValue] == 0)
    msg = [NSString stringWithFormat: @"Authorization failed or was "
                    @"dismissed (pkexec exit %d), or the tool could not "
                    @"be run.", st];
  else if (st == 0)
    {
      msg = [NSString stringWithFormat: @"%s finished successfully.",
                      kToolNames[runningTool]];
      col = [NSColor colorWithCalibratedRed: 0 green: 0.5 blue: 0 alpha: 1];
      [progressBar setDoubleValue: 100];
    }
  else
    msg = [NSString stringWithFormat: @"%s failed with exit status %d.",
                    kToolNames[runningTool], st];
  if (abortRequested)
    msg = [msg stringByAppendingString: @" (aborted by user)"];

  [self appendLog: [NSString stringWithFormat: @"\n[%@ Elapsed %@]\n\n", msg,
                             fmtTime(-[startDate timeIntervalSinceNow])]
            color: col];
  [statusLabel setStringValue: msg];

  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [inHandle closeFile];
  [inHandle release]; inHandle = nil;
  [outHandle release]; outHandle = nil;
  [errHandle release]; errHandle = nil;
  [task release]; task = nil;
  [startDate release]; startDate = nil;
  [self setRunning: NO];
  [self refreshDevices: nil];
  if (st == 0 && reason == NSTaskTerminationReasonExit)
    NSRunAlertPanel(@"Done", @"%@", @"OK", nil, nil, msg);
}

@end
