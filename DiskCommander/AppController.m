/* DiskCommander.app - a GNUstep port of the "DISK COMMANDER" menu script.
 *
 * Mapping of the original iselect menu entries:
 *
 *   slct    Select disk                 -> "Disk" popup             [DISK]
 *   crea    cfdisk $d                   -> Create Partitions...  (terminal)
 *   s-pt    Select partition            -> "Partition" popup        [PART]
 *   c-fs    Create filesystem on $pt    -> Create Filesystem...
 *   read    partprobe                   -> Re-read Partition Tables
 *   m-slct  Select multiple disks       -> RAID member table        [MDSK]
 *   c-raid  Create RAID                 -> Create RAID... (mdadm --create)
 *   mkfs    List mkfs.* + whatis        -> List Filesystems
 *   mnts    /etc/fstab | column -t      -> Mount Points
 *   info    disktype / file -s $d*      -> Disk Information
 *   lvm2    lvmdiskscan pvs vgs lvs     -> LVM2 Information
 *   md      /proc/mdstat, mdadm --detail-> MD RAID Information
 *   bbro    screen badblocks -sv        -> Read-Only Check   (job table)
 *   bbrw    screen badblocks -nsv       -> Read-Write Check  (job table)
 *   (text)  fstransform / btrfs-convert / ntfs2btrfs / defrag
 *                                       -> Convert popup (terminal)
 *   exit                                -> Quit
 *
 * All commands run with the privileges of the application itself.
 */
#import "AppController.h"
#import "DCJob.h"
#include <unistd.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>

#define SHELL  @"/bin/sh"

#define WIN_W 1180
#define WIN_H 720
#define LEFT_W 440

/* ------------------------------------------------------------------ */
/* small helpers                                                       */

static NSString *trim(NSString *s)
{
  return [s stringByTrimmingCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *readSys(NSString *path)
{
  NSString *s = [NSString stringWithContentsOfFile: path];
  if (s == nil)
    return nil;
  s = trim(s);
  return [s length] ? s : nil;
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
  return [NSString stringWithFormat: i ? @"%.1f %s" : @"%.0f %s", v, u[i]];
}

/* single-quote for /bin/sh */
static NSString *shq(NSString *s)
{
  return [NSString stringWithFormat: @"'%@'",
            [s stringByReplacingOccurrencesOfString: @"'"
                                         withString: @"'\\''"]];
}

static BOOL isRoot(void)
{
  return geteuid() == 0;
}

static NSColor *grayText(void)
{
  return [NSColor darkGrayColor];
}

static NSColor *okColor(void)
{
  return [NSColor colorWithCalibratedRed: 0 green: 0.5 blue: 0 alpha: 1];
}

/* filesystem specific mkfs options: force flag(s), label option */
static void mkfsOptions(NSString *fs, NSArray **force, NSString **labelOpt)
{
  *force = [NSArray array];
  *labelOpt = @"-L";
  if ([fs hasPrefix: @"ext"])
    *force = [NSArray arrayWithObject: @"-F"];
  else if ([fs isEqual: @"xfs"] || [fs isEqual: @"btrfs"]
           || [fs isEqual: @"nilfs2"])
    *force = [NSArray arrayWithObject: @"-f"];
  else if ([fs isEqual: @"f2fs"])
    {
      *force = [NSArray arrayWithObject: @"-f"];
      *labelOpt = @"-l";
    }
  else if ([fs isEqual: @"jfs"])
    *force = [NSArray arrayWithObject: @"-q"];
  else if ([fs isEqual: @"reiserfs"])
    {
      *force = [NSArray arrayWithObjects: @"-f", @"-f", nil];
      *labelOpt = @"-l";
    }
  else if ([fs isEqual: @"ntfs"])
    *force = [NSArray arrayWithObject: @"-Q"];          /* quick format */
  else if ([fs isEqual: @"vfat"] || [fs isEqual: @"fat"]
           || [fs isEqual: @"msdos"])
    *labelOpt = @"-n";
  else if ([fs isEqual: @"minix"] || [fs isEqual: @"bfs"]
           || [fs isEqual: @"cramfs"])
    *labelOpt = nil;
}

@interface AppController (Private)
- (void) updateSelection;
- (void) updateJobCounts;
@end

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
  [f setFont: [NSFont systemFontOfSize: 10]];
  [f setTextColor: grayText()];
  return f;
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

- (NSPopUpButton *) popup: (NSRect)r action: (SEL)a in: (NSView *)v
{
  NSPopUpButton *p = [[[NSPopUpButton alloc] initWithFrame: r pullsDown: NO]
                       autorelease];
  [p setTarget: self];
  [p setAction: a];
  [v addSubview: p];
  return p;
}

/* A titled box hanging from `top` (distance from the top of the window's
 * content area) in the left column.  Returns the box; controls go into its
 * content view, laid out with -at:: */
- (NSBox *) box: (NSString *)title top: (float)top height: (float)h
{
  NSView *cv = [window contentView];
  NSRect r = NSMakeRect(8, [cv frame].size.height - top - h, LEFT_W, h);
  NSBox *b = [[[NSBox alloc] initWithFrame: r] autorelease];
  [b setTitle: title];
  [b setContentViewMargins: NSMakeSize(6, 4)];
  [cv addSubview: b];
  [b sizeToFit];
  [b setFrame: r];
  [b setAutoresizingMask: NSViewMinYMargin | NSViewMaxXMargin];
  return b;
}

/* rect inside a box content view, measured from its top edge */
- (NSRect) in: (NSBox *)b x: (float)x top: (float)t w: (float)w h: (float)h
{
  float ch = [[b contentView] frame].size.height;
  return NSMakeRect(x, ch - t - h, w, h);
}

/* ------------------------------------------------------------------ */
/* tools                                                               */

- (NSString *) findTool: (NSString *)name
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSMutableArray *dirs = [NSMutableArray array];
  NSString *path = [[[NSProcessInfo processInfo] environment]
                     objectForKey: @"PATH"];
  NSEnumerator *e;
  NSString *d;

  if (path)
    [dirs addObjectsFromArray: [path componentsSeparatedByString: @":"]];
  [dirs addObjectsFromArray: [NSArray arrayWithObjects: @"/usr/local/sbin",
          @"/usr/local/bin", @"/usr/sbin", @"/usr/bin", @"/sbin", @"/bin",
          nil]];
  e = [dirs objectEnumerator];
  while ((d = [e nextObject]) != nil)
    {
      NSString *p = [d stringByAppendingPathComponent: name];
      if ([d length] && [fm isExecutableFileAtPath: p])
        return p;
    }
  return nil;
}

- (NSString *) tool: (NSString *)name
{
  return [tools objectForKey: name];
}

- (void) findTools
{
  NSArray *names = [NSArray arrayWithObjects:
    @"cfdisk", @"partprobe", @"pvs", @"lvs", @"vgs", @"lvmdiskscan",
    @"disktype", @"file", @"badblocks", @"mdadm", @"whatis", @"stdbuf",
    @"fstransform", @"btrfs-convert", @"ntfs2btrfs",
    @"e4defrag", @"xfs_fsr", @"btrfs",
    @"x-terminal-emulator", @"xterm", nil];
  NSEnumerator *e = [names objectEnumerator];
  NSString *n;

  [tools removeAllObjects];
  while ((n = [e nextObject]) != nil)
    {
      NSString *p = [self findTool: n];
      if (p)
        [tools setObject: p forKey: n];
    }
}

- (NSString *) terminal
{
  NSString *t = [self tool: @"x-terminal-emulator"];
  return t ? t : [self tool: @"xterm"];
}

/* ------------------------------------------------------------------ */
/* device discovery (sysfs)                                            */

/* "maj:min" -> NSDictionary {where, mnt, fstype} for mounted devices */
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
          if ([w count] < 3 || ![[w objectAtIndex: 0] hasPrefix: @"/"])
            continue;
          if (stat([[w objectAtIndex: 0] fileSystemRepresentation], &st) != 0
              || !S_ISBLK(st.st_mode))
            continue;
          NSString *key = [NSString stringWithFormat: @"%u:%u",
                                    major(st.st_rdev), minor(st.st_rdev)];
          if ([m objectForKey: key] != nil)
            continue;
          if (fi == 0)
            {
              NSString *mnt = [[w objectAtIndex: 1]
                                stringByReplacingOccurrencesOfString: @"\\040"
                                                          withString: @" "];
              [m setObject: [NSDictionary dictionaryWithObjectsAndKeys:
                   [@"mounted at " stringByAppendingString: mnt], @"where",
                   mnt, @"mnt", [w objectAtIndex: 2], @"fstype", nil]
                    forKey: key];
            }
          else
            [m setObject: [NSDictionary dictionaryWithObject: @"active swap"
                                                      forKey: @"where"]
                  forKey: key];
        }
    }
  return m;
}

/* Why the device at sysfs dir `sys` is in use, or nil. */
- (NSString *) busyReason: (NSString *)sys mounts: (NSDictionary *)mounts
                    depth: (int)depth
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSString *dev = readSys([sys stringByAppendingPathComponent: @"dev"]);
  NSDictionary *md;
  NSEnumerator *e;
  NSString *n, *r;

  if (depth > 8)
    return nil;
  if (dev != nil && (md = [mounts objectForKey: dev]) != nil)
    return [md objectForKey: @"where"];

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

- (NSString *) titleFor: (NSDictionary *)d
{
  NSString *model = [d objectForKey: @"model"];
  NSString *busy = [d objectForKey: @"busy"];
  return [NSString stringWithFormat: @"%@%@  -  %@%@%@%@",
    [[d objectForKey: @"kind"] isEqual: @"part"] ? @"  " : @"",
    [d objectForKey: @"path"],
    fmtBytes([[d objectForKey: @"bytes"] unsignedLongLongValue]),
    model ? @"  " : @"", model ? model : @"",
    busy ? @"  [in use]" : @""];
}

- (NSDictionary *) entryForPath: (NSString *)p in: (NSArray *)list
{
  NSEnumerator *e = [list objectEnumerator];
  NSDictionary *d;
  while ((d = [e nextObject]) != nil)
    if ([[d objectForKey: @"path"] isEqual: p])
      return d;
  return nil;
}

- (NSDictionary *) selectedDisk
{
  NSInteger i = [diskPopup indexOfSelectedItem];
  return (i > 0 && i - 1 < (NSInteger)[disks count])
    ? [disks objectAtIndex: i - 1] : nil;
}

- (NSDictionary *) selectedPart
{
  NSInteger i = [partPopup indexOfSelectedItem];
  return (i > 0 && i - 1 < (NSInteger)[parts count])
    ? [parts objectAtIndex: i - 1] : nil;
}

- (void) fillPopup: (NSPopUpButton *)p from: (NSArray *)list
              none: (NSString *)none keep: (NSString *)keep
{
  NSEnumerator *e = [list objectEnumerator];
  NSDictionary *d;
  NSInteger i = 1, sel = 0;

  [p removeAllItems];
  [p addItemWithTitle: none];
  while ((d = [e nextObject]) != nil)
    {
      [p addItemWithTitle: [d objectForKey: @"title"]];
      if (keep && [[d objectForKey: @"path"] isEqual: keep])
        sel = i;
      i++;
    }
  [p selectItemAtIndex: sel];
}

- (void) scanDevices: (id)sender
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSDictionary *mounts = [self mountedDevices];
  NSArray *names = [[fm directoryContentsAtPath: @"/sys/class/block"]
                     sortedArrayUsingSelector: @selector(compare:)];
  NSString *keepDisk = [[self selectedDisk] objectForKey: @"path"];
  NSString *keepPart = [[self selectedPart] objectForKey: @"path"];
  NSMutableArray *all = [NSMutableArray array];
  NSEnumerator *e = [names objectEnumerator];
  NSString *name;
  NSDictionary *d;
  int pass;

  while ((name = [e nextObject]) != nil)
    {
      NSString *sys = [@"/sys/class/block" stringByAppendingPathComponent: name];
      NSString *sz = readSys([sys stringByAppendingPathComponent: @"size"]);
      unsigned long long sectors = sz ? strtoull([sz UTF8String], NULL, 10) : 0;
      NSString *path, *dm, *model, *busy, *kind, *parent = @"", *devno;
      NSDictionary *mnt;
      NSMutableDictionary *ent;

      if (sectors == 0 || [name hasPrefix: @"ram"] || [name hasPrefix: @"loop"]
          || [name hasPrefix: @"zram"] || [name hasPrefix: @"sr"]
          || [name hasPrefix: @"fd"])
        continue;
      dm = readSys([sys stringByAppendingPathComponent: @"dm/name"]);
      if ([fm fileExistsAtPath: [sys stringByAppendingPathComponent:
                                       @"partition"]])
        {
          kind = @"part";
          parent = [[[sys stringByResolvingSymlinksInPath]
                      stringByDeletingLastPathComponent] lastPathComponent];
        }
      else if (dm)
        kind = @"dm";
      else if ([name hasPrefix: @"md"])
        kind = @"md";
      else
        kind = @"disk";
      path = dm ? [@"/dev/mapper" stringByAppendingPathComponent: dm]
                : [@"/dev" stringByAppendingPathComponent: name];
      if (![fm fileExistsAtPath: path])
        path = [@"/dev" stringByAppendingPathComponent: name];
      model = readSys([sys stringByAppendingPathComponent: @"device/model"]);
      if (model == nil)
        model = readSys([sys stringByAppendingPathComponent: @"device/name"]);
      if (model == nil && [kind isEqual: @"md"])
        model = readSys([sys stringByAppendingPathComponent: @"md/level"]);
      busy = [self busyReason: sys mounts: mounts depth: 0];
      devno = readSys([sys stringByAppendingPathComponent: @"dev"]);
      mnt = devno ? [mounts objectForKey: devno] : nil;

      ent = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        path, @"path", name, @"name", kind, @"kind", parent, @"parent",
        [NSNumber numberWithUnsignedLongLong: sectors * 512], @"bytes", nil];
      if (model) [ent setObject: model forKey: @"model"];
      if (busy) [ent setObject: busy forKey: @"busy"];
      if ([mnt objectForKey: @"mnt"])
        {
          [ent setObject: [mnt objectForKey: @"mnt"] forKey: @"mnt"];
          [ent setObject: [mnt objectForKey: @"fstype"] forKey: @"fstype"];
        }
      [ent setObject: [self titleFor: ent] forKey: @"title"];
      [all addObject: ent];
    }

  [disks removeAllObjects];
  [parts removeAllObjects];
  [members removeAllObjects];
  /* [DISK]: whole disks first, then md arrays (like ls /dev/sd? /dev/md*) */
  for (pass = 0; pass < 2; pass++)
    {
      e = [all objectEnumerator];
      while ((d = [e nextObject]) != nil)
        if ([[d objectForKey: @"kind"] isEqual: pass ? @"md" : @"disk"])
          [disks addObject: d];
    }
  /* [PART]: partitions, then md arrays and device-mapper (LVM) volumes */
  for (pass = 0; pass < 3; pass++)
    {
      NSString *k = pass == 0 ? @"part" : pass == 1 ? @"md" : @"dm";
      e = [all objectEnumerator];
      while ((d = [e nextObject]) != nil)
        if ([[d objectForKey: @"kind"] isEqual: k])
          [parts addObject: d];
    }
  /* [MDSK]: each whole disk followed by its partitions */
  e = [all objectEnumerator];
  while ((d = [e nextObject]) != nil)
    if ([[d objectForKey: @"kind"] isEqual: @"disk"])
      {
        NSEnumerator *pe = [all objectEnumerator];
        NSDictionary *p;
        [members addObject: d];
        while ((p = [pe nextObject]) != nil)
          if ([[p objectForKey: @"kind"] isEqual: @"part"]
              && [[p objectForKey: @"parent"] isEqual: [d objectForKey: @"name"]])
            [members addObject: p];
      }
  {
    NSMutableSet *still = [NSMutableSet set];
    e = [members objectEnumerator];
    while ((d = [e nextObject]) != nil)
      if ([checkedMembers containsObject: [d objectForKey: @"path"]])
        [still addObject: [d objectForKey: @"path"]];
    [checkedMembers setSet: still];
  }

  [self fillPopup: diskPopup from: disks none: @"No disk selected"
             keep: keepDisk];
  [self fillPopup: partPopup from: parts none: @"No partition selected"
             keep: keepPart];
  [memberTable reloadData];
  [self updateSelection];
  if (sender != nil)
    [statusLabel setStringValue: [NSString stringWithFormat:
       @"Found %lu disk(s), %lu partition/volume(s).",
       (unsigned long)[disks count], (unsigned long)[parts count]]];
}

/* ------------------------------------------------------------------ */
/* selection state ([DISK] [PART] [MDSK] substitutions)                */

- (NSString *) nextMD
{
  NSFileManager *fm = [NSFileManager defaultManager];
  int i;
  for (i = 0; i < 128; i++)
    if (![fm fileExistsAtPath: [NSString stringWithFormat:
                                 @"/sys/class/block/md%d", i]]
        && ![fm fileExistsAtPath: [NSString stringWithFormat: @"/dev/md%d", i]])
      break;
  return [NSString stringWithFormat: @"/dev/md%d", i];
}

- (NSArray *) checkedMemberPaths
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [members objectEnumerator];
  NSDictionary *d;
  while ((d = [e nextObject]) != nil)
    if ([checkedMembers containsObject: [d objectForKey: @"path"]])
      [a addObject: [d objectForKey: @"path"]];
  return a;
}

- (int) minDevicesForLevel: (NSString *)l
{
  if ([l isEqual: @"6"]) return 4;
  if ([l isEqual: @"4"] || [l isEqual: @"5"]) return 3;
  return 2;
}

- (void) updateSelection
{
  NSDictionary *d = [self selectedDisk], *p = [self selectedPart];
  NSArray *m = [self checkedMemberPaths];
  NSString *t;

  [diskBox setTitle: d ? [NSString stringWithFormat: @"Disk  [%@]",
                            [d objectForKey: @"path"]] : @"Disk"];
  if (d == nil)
    [diskInfo setStringValue: @"Select the disk to operate on."];
  else
    [diskInfo setStringValue: [NSString stringWithFormat: @"%@%@%@",
       fmtBytes([[d objectForKey: @"bytes"] unsignedLongLongValue]),
       [d objectForKey: @"model"]
         ? [@", " stringByAppendingString: [d objectForKey: @"model"]] : @"",
       [d objectForKey: @"busy"]
         ? [@" - in use: " stringByAppendingString: [d objectForKey: @"busy"]]
         : @" - not in use"]];
  [diskInfo setToolTip: [diskInfo stringValue]];
  [creaButton setEnabled: d != nil && [self tool: @"cfdisk"] && [self terminal]];
  [infoButton setEnabled: d != nil
                          && ([self tool: @"disktype"] || [self tool: @"file"])];
  [bbroButton setEnabled: d != nil && [self tool: @"badblocks"] != nil];
  [bbrwButton setEnabled: d != nil && [self tool: @"badblocks"] != nil];

  [partBox setTitle: p ? [NSString stringWithFormat:
                            @"Partition / Filesystem  [%@]",
                            [p objectForKey: @"path"]]
                        : @"Partition / Filesystem"];
  if (p == nil)
    [partInfo setStringValue: @"Select the partition to operate on."];
  else
    [partInfo setStringValue: [NSString stringWithFormat: @"%@%@%@",
       fmtBytes([[p objectForKey: @"bytes"] unsignedLongLongValue]),
       [p objectForKey: @"fstype"]
         ? [@", " stringByAppendingString: [p objectForKey: @"fstype"]] : @"",
       [p objectForKey: @"busy"]
         ? [@" - in use: " stringByAppendingString: [p objectForKey: @"busy"]]
         : @" - not in use"]];
  [partInfo setToolTip: [partInfo stringValue]];
  [mkfsButton setEnabled: p != nil && [fsPopup numberOfItems] > 0];
  [convButton setEnabled: p != nil && [[convPopup selectedItem] isEnabled]
                          && [self terminal] != nil];

  t = [m componentsJoinedByString: @" "];
  [raidBox setTitle: [m count] ? [NSString stringWithFormat:
                                    @"RAID (Linux MD)  [%@]", t]
                                : @"RAID (Linux MD)"];
  {
    NSString *lvl = [levelPopup titleOfSelectedItem];
    int need = [self minDevicesForLevel: lvl];
    if ([m count] < (NSUInteger)need)
      [mdskInfo setStringValue: [NSString stringWithFormat:
         @"%lu selected - RAID %@ needs at least %d devices.",
         (unsigned long)[m count], lvl, need]];
    else
      [mdskInfo setStringValue: [NSString stringWithFormat:
         @"%lu devices selected for RAID %@.", (unsigned long)[m count], lvl]];
    [raidButton setEnabled: [m count] >= (NSUInteger)need
                            && [self tool: @"mdadm"] != nil];
  }
  [self updateJobCounts];
}

- (void) selectionChanged: (id)sender
{
  [self updateSelection];
}

/* ------------------------------------------------------------------ */
/* window                                                              */

- (void) setupMenu
{
  NSMenu *menu = [[[NSMenu alloc] initWithTitle: @"DiskCommander"]
                   autorelease];
  [menu addItemWithTitle: @"Info..."
                  action: @selector(orderFrontStandardInfoPanel:)
           keyEquivalent: @""];
  [menu addItemWithTitle: @"Refresh Devices"
                  action: @selector(scanDevices:) keyEquivalent: @"r"];
  [menu addItemWithTitle: @"Clear Console"
                  action: @selector(clearConsole:) keyEquivalent: @"k"];
  [menu addItemWithTitle: @"Save Console..."
                  action: @selector(saveConsole:) keyEquivalent: @"s"];
  [menu addItemWithTitle: @"Hide" action: @selector(hide:) keyEquivalent: @"h"];
  [menu addItemWithTitle: @"Quit" action: @selector(terminate:)
           keyEquivalent: @"q"];
  [NSApp setMainMenu: menu];
}

- (NSTableColumn *) column: (NSString *)ident title: (NSString *)t
                     width: (float)w table: (NSTableView *)tv
{
  NSTableColumn *c = [[[NSTableColumn alloc] initWithIdentifier: ident]
                       autorelease];
  [[c headerCell] setStringValue: t];
  [c setWidth: w];
  [c setEditable: NO];
  [tv addTableColumn: c];
  return c;
}

- (void) buildLeftColumn
{
  NSBox *b;
  float top = 8;
  NSView *v;

  /* --- Disk ------------------------------------------------------- */
  b = diskBox = [self box: @"Disk" top: top height: 112];
  v = [b contentView];
  diskPopup = [self popup: [self in: b x: 0 top: 2 w: 340 h: 24]
                   action: @selector(selectionChanged:) in: v];
  [self button: @"Refresh" frame: [self in: b x: 346 top: 2 w: 80 h: 24]
        action: @selector(scanDevices:) in: v];
  diskInfo = [self note: @"" frame: [self in: b x: 2 top: 30 w: 424 h: 16]
                     in: v];
  creaButton = [self button: @"Create Partitions..."
                      frame: [self in: b x: 0 top: 52 w: 140 h: 24]
                     action: @selector(createPartitions:) in: v];
  infoButton = [self button: @"Disk Information"
                      frame: [self in: b x: 144 top: 52 w: 130 h: 24]
                     action: @selector(diskInformation:) in: v];
  readButton = [self button: @"Re-read Partitions"
                      frame: [self in: b x: 278 top: 52 w: 148 h: 24]
                     action: @selector(rereadPartitions:) in: v];
  top += 112 + 6;

  /* --- Partition / filesystem -------------------------------------- */
  b = partBox = [self box: @"Partition / Filesystem" top: top height: 144];
  v = [b contentView];
  partPopup = [self popup: [self in: b x: 0 top: 2 w: 426 h: 24]
                   action: @selector(selectionChanged:) in: v];
  partInfo = [self note: @"" frame: [self in: b x: 2 top: 30 w: 424 h: 16]
                     in: v];
  [self label: @"Type:" frame: [self in: b x: 0 top: 54 w: 36 h: 20] in: v];
  fsPopup = [self popup: [self in: b x: 36 top: 52 w: 90 h: 24]
                 action: @selector(selectionChanged:) in: v];
  [self label: @"Label:" frame: [self in: b x: 132 top: 54 w: 40 h: 20] in: v];
  labelField = [[[NSTextField alloc] initWithFrame:
                   [self in: b x: 172 top: 52 w: 110 h: 24]] autorelease];
  [v addSubview: labelField];
  mkfsButton = [self button: @"Create Filesystem..."
                      frame: [self in: b x: 288 top: 52 w: 138 h: 24]
                     action: @selector(createFilesystem:) in: v];
  [self label: @"Convert:" frame: [self in: b x: 0 top: 86 w: 56 h: 20] in: v];
  convPopup = [self popup: [self in: b x: 56 top: 84 w: 270 h: 24]
                   action: @selector(selectionChanged:) in: v];
  convButton = [self button: @"Run..."
                      frame: [self in: b x: 332 top: 84 w: 94 h: 24]
                     action: @selector(convertFilesystem:) in: v];
  top += 144 + 6;

  /* --- RAID --------------------------------------------------------- */
  b = raidBox = [self box: @"RAID (Linux MD)" top: top height: 196];
  v = [b contentView];
  {
    NSScrollView *sv = [[[NSScrollView alloc] initWithFrame:
                           [self in: b x: 0 top: 2 w: 426 h: 104]]
                         autorelease];
    NSTableColumn *c;
    NSButtonCell *bc = [[NSButtonCell new] autorelease];

    memberTable = [[[NSTableView alloc] initWithFrame:
                      NSMakeRect(0, 0, 410, 104)] autorelease];
    c = [self column: @"use" title: @"" width: 22 table: memberTable];
    [bc setButtonType: NSSwitchButton];
    [bc setTitle: @""];
    [c setDataCell: bc];
    [c setEditable: YES];
    [self column: @"title" title: @"Select multiple disks / partitions"
           width: 380 table: memberTable];
    [memberTable setDataSource: self];
    [memberTable setDelegate: self];
    [sv setDocumentView: memberTable];
    [sv setHasVerticalScroller: YES];
    [sv setBorderType: NSBezelBorder];
    [v addSubview: sv];
  }
  [self label: @"Level:" frame: [self in: b x: 0 top: 114 w: 40 h: 20] in: v];
  levelPopup = [self popup: [self in: b x: 40 top: 112 w: 64 h: 24]
                    action: @selector(selectionChanged:) in: v];
  [levelPopup addItemsWithTitles: [NSArray arrayWithObjects:
                @"0", @"1", @"4", @"5", @"6", @"10", nil]];
  [levelPopup selectItemWithTitle: @"1"];
  [self label: @"Device:" frame: [self in: b x: 112 top: 114 w: 48 h: 20]
           in: v];
  mdField = [[[NSTextField alloc] initWithFrame:
                [self in: b x: 160 top: 112 w: 120 h: 24]] autorelease];
  [mdField setStringValue: [self nextMD]];
  [v addSubview: mdField];
  raidButton = [self button: @"Create RAID..."
                      frame: [self in: b x: 288 top: 112 w: 138 h: 24]
                     action: @selector(createRaid:) in: v];
  mdskInfo = [self note: @"" frame: [self in: b x: 2 top: 142 w: 424 h: 16]
                     in: v];
  top += 196 + 6;

  /* --- badblocks ----------------------------------------------------- */
  b = bbBox = [self box: @"Surface Check (badblocks)" top: top height: 80];
  v = [b contentView];
  bbroButton = [self button: @"Read-Only Check"
                      frame: [self in: b x: 0 top: 2 w: 210 h: 24]
                     action: @selector(badblocksRO:) in: v];
  bbrwButton = [self button: @"Read-Write Check"
                      frame: [self in: b x: 216 top: 2 w: 210 h: 24]
                     action: @selector(badblocksRW:) in: v];
  jobCountLabel = [self note: @"" frame: [self in: b x: 2 top: 30 w: 424 h: 16]
                          in: v];
  top += 80 + 6;

  /* --- Information --------------------------------------------------- */
  b = [self box: @"Information" top: top height: 88];
  v = [b contentView];
  mkfsListButton = [self button: @"Available Filesystems"
                          frame: [self in: b x: 0 top: 2 w: 210 h: 24]
                         action: @selector(listFilesystems:) in: v];
  mntsButton = [self button: @"Mount Points (/etc/fstab)"
                      frame: [self in: b x: 216 top: 2 w: 210 h: 24]
                     action: @selector(listMounts:) in: v];
  lvmButton = [self button: @"LVM2 (Logical Volumes)"
                     frame: [self in: b x: 0 top: 30 w: 210 h: 24]
                    action: @selector(lvmInformation:) in: v];
  mdButton = [self button: @"MD (Multi Disk) Arrays"
                    frame: [self in: b x: 216 top: 30 w: 210 h: 24]
                   action: @selector(mdInformation:) in: v];
}

- (void) buildRightColumn
{
  NSView *cv = [window contentView];
  float H = [cv frame].size.height, W = [cv frame].size.width;
  float x = LEFT_W + 16, w = W - x - 8;
  NSScrollView *sv;
  NSButton *b;
  NSTextField *l;

  /* top row: status + console buttons */
  statusLabel = [self label: @"" frame: NSMakeRect(x, H - 30, w - 180, 20)
                         in: cv];
  [statusLabel setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  b = [self button: @"Clear" frame: NSMakeRect(x + w - 172, H - 32, 80, 24)
            action: @selector(clearConsole:) in: cv];
  [b setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
  b = [self button: @"Save..." frame: NSMakeRect(x + w - 86, H - 32, 86, 24)
            action: @selector(saveConsole:) in: cv];
  [b setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

  /* console */
  sv = [[[NSScrollView alloc] initWithFrame:
           NSMakeRect(x, 228, w, H - 228 - 40)] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  console = [[[NSTextView alloc] initWithFrame:
                NSMakeRect(0, 0, w - 24, H - 228 - 64)] autorelease];
  [console setMinSize: NSMakeSize(w - 24, 0)];
  [console setEditable: NO];
  [console setRichText: YES];
  [console setFont: [NSFont userFixedPitchFontOfSize: 11]];
  [console setHorizontallyResizable: YES];
  [console setVerticallyResizable: YES];
  [console setMaxSize: NSMakeSize(1e7, 1e7)];
  [console setAutoresizingMask: NSViewWidthSizable];
  [sv setDocumentView: console];
  [[console textContainer] setWidthTracksTextView: NO];
  [[console textContainer] setContainerSize: NSMakeSize(1e7, 1e7)];
  [cv addSubview: sv];

  /* jobs */
  l = [self label: @"Surface check jobs" frame: NSMakeRect(x, 202, 300, 20)
               in: cv];
  [l setAutoresizingMask: NSViewMaxYMargin];
  sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(x, 40, w, 160)]
         autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
  jobTable = [[[NSTableView alloc] initWithFrame:
                 NSMakeRect(0, 0, w - 20, 160)] autorelease];
  [self column: @"device" title: @"Device" width: 110 table: jobTable];
  [self column: @"mode" title: @"Mode" width: 40 table: jobTable];
  [self column: @"status" title: @"Status" width: 120 table: jobTable];
  [self column: @"progress" title: @"Progress" width: 210 table: jobTable];
  [self column: @"errors" title: @"R/W/C errors" width: 80 table: jobTable];
  [self column: @"bad" title: @"Bad" width: 50 table: jobTable];
  [self column: @"elapsed" title: @"Elapsed" width: 70 table: jobTable];
  [jobTable setDataSource: self];
  [jobTable setDelegate: self];
  [jobTable setDoubleAction: @selector(showJobLog:)];
  [jobTable setTarget: self];
  [sv setDocumentView: jobTable];
  [cv addSubview: sv];

  jobStopButton = [self button: @"Stop" frame: NSMakeRect(x, 8, 90, 24)
                        action: @selector(stopJob:) in: cv];
  jobLogButton = [self button: @"Show Log" frame: NSMakeRect(x + 96, 8, 90, 24)
                       action: @selector(showJobLog:) in: cv];
  jobClearButton = [self button: @"Remove Finished"
                          frame: NSMakeRect(x + 192, 8, 130, 24)
                         action: @selector(removeFinishedJobs:) in: cv];
  [jobStopButton setAutoresizingMask: NSViewMaxYMargin];
  [jobLogButton setAutoresizingMask: NSViewMaxYMargin];
  [jobClearButton setAutoresizingMask: NSViewMaxYMargin];
}

- (void) fillFilesystemPopups
{
  NSMutableArray *fs = [NSMutableArray array];
  NSArray *conv;
  NSEnumerator *e;
  NSArray *it;
  NSArray *dirs = [NSArray arrayWithObjects: @"/usr/local/sbin", @"/usr/sbin",
                           @"/sbin", @"/usr/bin", @"/bin", nil];

  e = [dirs objectEnumerator];
  NSString *d;
  while ((d = [e nextObject]) != nil)
    {
      NSEnumerator *fe = [[[NSFileManager defaultManager]
                            directoryContentsAtPath: d] objectEnumerator];
      NSString *f;
      while ((f = [fe nextObject]) != nil)
        if ([f hasPrefix: @"mkfs."] && ![fs containsObject: [f substringFromIndex: 5]]
            && [[NSFileManager defaultManager] isExecutableFileAtPath:
                 [d stringByAppendingPathComponent: f]])
          {
            [fs addObject: [f substringFromIndex: 5]];
            [tools setObject: [d stringByAppendingPathComponent: f] forKey: f];
          }
    }
  [fs sortUsingSelector: @selector(compare:)];
  [fsPopup removeAllItems];
  [fsPopup addItemsWithTitles: fs];
  if ([fs containsObject: @"ext4"])
    [fsPopup selectItemWithTitle: @"ext4"];

  /* converters: title, tool */
  conv = [NSArray arrayWithObjects:
    [NSArray arrayWithObjects: @"fstransform to ext4", @"fstransform", @"ext4", nil],
    [NSArray arrayWithObjects: @"fstransform to ext3", @"fstransform", @"ext3", nil],
    [NSArray arrayWithObjects: @"fstransform to ext2", @"fstransform", @"ext2", nil],
    [NSArray arrayWithObjects: @"fstransform to xfs", @"fstransform", @"xfs", nil],
    [NSArray arrayWithObjects: @"fstransform to jfs", @"fstransform", @"jfs", nil],
    [NSArray arrayWithObjects: @"fstransform to reiserfs", @"fstransform",
             @"reiserfs", nil],
    [NSArray arrayWithObjects: @"btrfs-convert: ext2/3/4 to btrfs",
             @"btrfs-convert", nil],
    [NSArray arrayWithObjects: @"ntfs2btrfs: ntfs to btrfs", @"ntfs2btrfs", nil],
    [NSArray arrayWithObjects: @"Defragment (mounted ext4/xfs/btrfs)",
             @"defrag", nil],
    nil];
  [convPopup removeAllItems];
  [convPopup setAutoenablesItems: NO];
  e = [conv objectEnumerator];
  while ((it = [e nextObject]) != nil)
    {
      NSString *t = [it objectAtIndex: 1];
      BOOL have = [t isEqual: @"defrag"]
        ? ([self tool: @"e4defrag"] || [self tool: @"xfs_fsr"]
           || [self tool: @"btrfs"])
        : [self tool: t] != nil;
      [convPopup addItemWithTitle: have ? [it objectAtIndex: 0]
                    : [[it objectAtIndex: 0] stringByAppendingString:
                                               @" (not installed)"]];
      [[convPopup lastItem] setRepresentedObject: it];
      [[convPopup lastItem] setEnabled: have];
    }
}

- (void) buildWindow
{
  NSRect wr = NSMakeRect(60, 60, WIN_W, WIN_H);
  NSScreen *scr = [NSScreen mainScreen];
  if (scr != nil)
    {
      NSRect vf = [scr visibleFrame];
      if (wr.size.width > vf.size.width - 20)
        wr.size.width = vf.size.width - 20;
      if (wr.size.width < 900)
        wr.size.width = 900;
    }
  window = [[NSWindow alloc] initWithContentRect: wr
                                       styleMask: NSTitledWindowMask
                                                | NSClosableWindowMask
                                                | NSMiniaturizableWindowMask
                                                | NSResizableWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [window setTitle: @"Disk Commander"];
  [window setContentMinSize: NSMakeSize(900, WIN_H)];

  /* Lay out at the designed size first; the views compute their geometry
   * from the content view, so a tiny restored frame would give negative
   * widths.  Restore the saved frame afterwards and let autoresizing do
   * the rest. */
  [self buildLeftColumn];
  [self buildRightColumn];
  [window setFrameAutosaveName: @"DiskCommanderMain"];

  {
    NSRect fr = [window frame];
    NSRect min = [window frameRectForContentRect:
                   NSMakeRect(0, 0, 900, WIN_H)];
    if (fr.size.width < min.size.width || fr.size.height < min.size.height)
      {
        float top = NSMaxY(fr);
        fr.size.width = MAX(fr.size.width, min.size.width);
        fr.size.height = MAX(fr.size.height, min.size.height);
        fr.origin.y = top - fr.size.height;
        if (scr != nil)
          {
            NSRect vf = [scr visibleFrame];
            if (NSMaxX(fr) > NSMaxX(vf))
              fr.origin.x = MAX(NSMinX(vf), NSMaxX(vf) - fr.size.width);
            if (fr.origin.y < NSMinY(vf))
              fr.origin.y = NSMinY(vf);
          }
        [window setFrame: fr display: NO];
      }
  }
}

/* ------------------------------------------------------------------ */
/* application                                                         */

- (id) init
{
  if ((self = [super init]) != nil)
    {
      tools = [NSMutableDictionary new];
      disks = [NSMutableArray new];
      parts = [NSMutableArray new];
      members = [NSMutableArray new];
      checkedMembers = [NSMutableSet new];
      jobs = [NSMutableArray new];
      terminals = [NSMutableArray new];
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [jobTimer invalidate];
  [tools release];
  [disks release];
  [parts release];
  [members release];
  [checkedMembers release];
  [jobs release];
  [terminals release];
  [cmdTask release];
  [cmdHandle release];
  [window release];
  [super dealloc];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  NSArray *need = [NSArray arrayWithObjects: @"cfdisk", @"partprobe", @"pvs",
    @"lvs", @"vgs", @"lvmdiskscan", @"disktype", @"file", @"badblocks",
    @"mdadm", @"whatis", nil];
  NSMutableArray *missing = [NSMutableArray array];
  NSEnumerator *e;
  NSString *t;

  [self setupMenu];
  [self findTools];
  [self buildWindow];
  [self fillFilesystemPopups];
  [self scanDevices: nil];

  [readButton setEnabled: [self tool: @"partprobe"] != nil];
  [lvmButton setEnabled: [self tool: @"pvs"] != nil];
  [mkfsListButton setEnabled: [fsPopup numberOfItems] > 0];

  [self appendConsole: @"DISK COMMANDER\n\n" color: [NSColor blueColor]];
  e = [need objectEnumerator];
  while ((t = [e nextObject]) != nil)
    if ([self tool: t] == nil)
      [missing addObject: t];
  if ([self terminal] == nil)
    [missing addObject: @"xterm (or x-terminal-emulator)"];
  if ([missing count])
    {
      [self appendConsole: [NSString stringWithFormat:
           @"%@ not found, please install it.  The matching functions are "
           @"disabled.\n\n", [missing componentsJoinedByString: @", "]]
                    color: [NSColor redColor]];
    }
  if (!isRoot())
    [self appendConsole: @"Not running as root: commands that need root "
                         @"privileges will fail.\n\n"
                  color: grayText()];
  [statusLabel setStringValue: @"Ready."];
  [window makeKeyAndOrderFront: self];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)sender
{
  return YES;
}

- (NSUInteger) runningJobs: (int)rw
{
  NSEnumerator *e = [jobs objectEnumerator];
  DCJob *j;
  NSUInteger n = 0;
  while ((j = [e nextObject]) != nil)
    if ([j isRunning] && (rw < 0 || [j isReadWrite] == (rw == 1)))
      n++;
  return n;
}

- (NSApplicationTerminateReply) applicationShouldTerminate: (NSApplication *)s
{
  NSUInteger n = [self runningJobs: -1];
  if (n && NSRunAlertPanel(@"Disk Commander",
             @"%lu surface check(s) still running. Quitting stops them "
             @"(a read-write check restores the block it is working on).",
             @"Stop and Quit", @"Cancel", nil, (unsigned long)n)
           != NSAlertDefaultReturn)
    return NSTerminateCancel;
  return NSTerminateNow;
}

- (void) applicationWillTerminate: (NSNotification *)n
{
  [jobs makeObjectsPerformSelector: @selector(stop)];
}

/* ------------------------------------------------------------------ */
/* console                                                             */

- (void) appendConsole: (NSString *)s color: (NSColor *)c
{
  NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont userFixedPitchFontOfSize: 11], NSFontAttributeName,
    c ? c : [NSColor textColor], NSForegroundColorAttributeName, nil];
  NSAttributedString *as = [[[NSAttributedString alloc]
                              initWithString: s attributes: a] autorelease];
  NSTextStorage *ts = [console textStorage];
  [ts appendAttributedString: as];
  [console scrollRangeToVisible: NSMakeRange([ts length], 0)];
}

- (void) clearConsole: (id)sender
{
  [[console textStorage] setAttributedString:
    [[[NSAttributedString alloc] initWithString: @""] autorelease]];
}

- (void) saveConsole: (id)sender
{
  NSSavePanel *p = [NSSavePanel savePanel];
  if ([p runModalForDirectory: NSHomeDirectory()
                         file: @"diskcommander.log"] == NSOKButton)
    if (![[[console textStorage] string] writeToFile: [p filename]
                                          atomically: YES])
      NSRunAlertPanel(@"Disk Commander", @"Could not write %@.", @"OK",
                      nil, nil, [p filename]);
}

/* ------------------------------------------------------------------ */
/* running console commands                                            */

- (BOOL) busy
{
  if (cmdTask == nil)
    return NO;
  NSRunAlertPanel(@"Disk Commander", @"Another command is still running. "
                  @"Wait for it to finish first.", @"OK", nil, nil);
  return YES;
}

/* Run argv (argv[0] absolute) with stdout+stderr going to the console.
 * `done` (optional) receives the exit status as an NSNumber. */
- (BOOL) run: (NSArray *)argv title: (NSString *)title
        done: (SEL)done
{
  NSPipe *pipe = [NSPipe pipe];
  NSMutableArray *a = [NSMutableArray arrayWithArray: argv];
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

  if ([self busy])
    return NO;
  cmdTask = [NSTask new];
  [cmdTask setLaunchPath: [a objectAtIndex: 0]];
  [a removeObjectAtIndex: 0];
  [cmdTask setArguments: a];
  [cmdTask setStandardOutput: pipe];
  [cmdTask setStandardError: pipe];
  [cmdTask setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
  cmdHandle = [[pipe fileHandleForReading] retain];
  cmdEOF = cmdEnded = NO;
  cmdDone = done;

  [self appendConsole: [NSString stringWithFormat: @"%@ %@\n",
                          isRoot() ? @"#" : @"$", title]
                color: [NSColor blueColor]];
  [nc addObserver: self selector: @selector(cmdData:)
             name: NSFileHandleReadCompletionNotification object: cmdHandle];
  [nc addObserver: self selector: @selector(cmdEnded:)
             name: NSTaskDidTerminateNotification object: cmdTask];
  NS_DURING
    [cmdTask launch];
  NS_HANDLER
    {
      [self appendConsole: [NSString stringWithFormat: @"Launch failed: %@\n\n",
                              [localException reason]]
                    color: [NSColor redColor]];
      [nc removeObserver: self name: NSFileHandleReadCompletionNotification
                  object: cmdHandle];
      [nc removeObserver: self name: NSTaskDidTerminateNotification
                  object: cmdTask];
      DESTROY(cmdTask);
      DESTROY(cmdHandle);
      NS_VALUERETURN(NO, BOOL);
    }
  NS_ENDHANDLER
  [statusLabel setStringValue: [@"Running " stringByAppendingString:
                                 [[title componentsSeparatedByString: @" "]
                                   objectAtIndex: 0]]];
  [cmdHandle readInBackgroundAndNotify];
  return YES;
}

/* convenience: one command with a readable title */
- (BOOL) run: (NSArray *)argv done: (SEL)done
{
  NSMutableArray *t = [NSMutableArray arrayWithArray: argv];
  [t replaceObjectAtIndex: 0 withObject:
       [[argv objectAtIndex: 0] lastPathComponent]];
  return [self run: argv
             title: [t componentsJoinedByString: @" "] done: done];
}

- (void) cmdFinish
{
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  int rc;
  SEL done = cmdDone;

  if (!cmdEOF || !cmdEnded)
    return;
  [nc removeObserver: self name: NSFileHandleReadCompletionNotification
              object: cmdHandle];
  [nc removeObserver: self name: NSTaskDidTerminateNotification
              object: cmdTask];
  rc = [cmdTask terminationStatus];
  if (rc != 0)
    [self appendConsole: [NSString stringWithFormat: @"[exit status %d]\n\n",
                            rc]
                  color: [NSColor redColor]];
  else
    [self appendConsole: @"\n" color: nil];
  [statusLabel setStringValue: rc ? @"Command failed." : @"Done."];
  DESTROY(cmdTask);
  DESTROY(cmdHandle);
  cmdDone = NULL;
  if (done)
    [self performSelector: done withObject: [NSNumber numberWithInt: rc]];
}

- (void) cmdData: (NSNotification *)n
{
  NSData *d = [[n userInfo] objectForKey: NSFileHandleNotificationDataItem];
  NSString *s;
  if ([d length] == 0)
    {
      cmdEOF = YES;
      [self cmdFinish];
      return;
    }
  s = [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding]
        autorelease];
  if (s == nil)
    s = [[[NSString alloc] initWithData: d encoding: NSISOLatin1StringEncoding]
          autorelease];
  [self appendConsole: s color: nil];
  [cmdHandle readInBackgroundAndNotify];
}

- (void) cmdEnded: (NSNotification *)n
{
  cmdEnded = YES;
  [self cmdFinish];
}

- (void) rescanAfter: (NSNumber *)rc
{
  [self scanDevices: nil];
  [mdField setStringValue: [self nextMD]];
}

/* ------------------------------------------------------------------ */
/* commands in a terminal window (cfdisk, converters)                  */

- (void) runInTerminal: (NSArray *)argv title: (NSString *)t
{
  NSString *term = [self terminal];
  NSMutableArray *a;
  NSTask *tk;
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  /* keep the window open so the user can read the result */
  NSString *script = @"\"$@\"; s=$?; echo; echo \"[finished, exit status $s] "
                     @"- press Enter to close\"; read x";

  if (term == nil)
    {
      NSRunAlertPanel(@"Disk Commander", @"No terminal emulator (xterm or "
                      @"x-terminal-emulator) was found.", @"OK", nil, nil);
      return;
    }
  a = [NSMutableArray arrayWithObjects: @"-T", t, @"-e", SHELL, @"-c", script,
                      @"sh", nil];
  [a addObjectsFromArray: argv];
  tk = [[NSTask new] autorelease];
  [tk setLaunchPath: term];
  [tk setArguments: a];
  [nc addObserver: self selector: @selector(terminalEnded:)
             name: NSTaskDidTerminateNotification object: tk];
  NS_DURING
    {
      [tk launch];
      [terminals addObject: tk];
      [self appendConsole: [NSString stringWithFormat:
                              @"%@ %@   (in a terminal window)\n\n",
                              isRoot() ? @"#" : @"$", t]
                    color: [NSColor blueColor]];
    }
  NS_HANDLER
    {
      [nc removeObserver: self name: NSTaskDidTerminateNotification object: tk];
      [self appendConsole: [NSString stringWithFormat: @"Launch failed: %@\n\n",
                              [localException reason]]
                    color: [NSColor redColor]];
    }
  NS_ENDHANDLER
}

- (void) terminalEnded: (NSNotification *)n
{
  [[NSNotificationCenter defaultCenter]
    removeObserver: self name: NSTaskDidTerminateNotification
            object: [n object]];
  [terminals removeObject: [n object]];
  [self scanDevices: nil];
  [statusLabel setStringValue: @"Terminal closed; devices rescanned."];
}

/* ------------------------------------------------------------------ */
/* actions                                                             */

- (NSDictionary *) requireDisk
{
  NSDictionary *d = [self selectedDisk];
  if (d == nil)
    NSRunAlertPanel(@"Disk Commander", @"Select disk first.", @"OK", nil, nil);
  return d;
}

- (NSDictionary *) requirePart
{
  NSDictionary *p = [self selectedPart];
  if (p == nil)
    NSRunAlertPanel(@"Disk Commander", @"Select partition first.", @"OK",
                    nil, nil);
  return p;
}

/* crea: cfdisk ${d} */
- (void) createPartitions: (id)sender
{
  NSDictionary *d = [self requireDisk];
  NSString *dev = [d objectForKey: @"path"];
  if (d == nil)
    return;
  if ([d objectForKey: @"busy"]
      && NSRunAlertPanel(@"Disk Commander", @"%@ is in use (%@). The kernel "
           @"may not pick up partition changes until it is no longer used.",
           @"Continue", @"Cancel", nil, dev, [d objectForKey: @"busy"])
         != NSAlertDefaultReturn)
    return;
  [self runInTerminal: [NSArray arrayWithObjects: [self tool: @"cfdisk"], dev,
                                nil]
                title: [@"cfdisk " stringByAppendingString: dev]];
}

/* read: partprobe */
- (void) rereadPartitions: (id)sender
{
  [self run: [NSArray arrayWithObject: [self tool: @"partprobe"]]
       done: @selector(rescanAfter:)];
}

/* info: disktype ${d}*; file -s ${d}* */
- (void) diskInformation: (id)sender
{
  NSDictionary *d = [self requireDisk], *p;
  NSMutableArray *devs = [NSMutableArray array];
  NSMutableArray *cmds = [NSMutableArray array];
  NSMutableArray *a;
  NSEnumerator *e;

  if (d == nil)
    return;
  [devs addObject: [d objectForKey: @"path"]];
  e = [parts objectEnumerator];
  while ((p = [e nextObject]) != nil)
    if ([[p objectForKey: @"parent"] isEqual: [d objectForKey: @"name"]])
      [devs addObject: [p objectForKey: @"path"]];
  if ([self tool: @"disktype"])
    [cmds addObject: [shq([self tool: @"disktype"])
                       stringByAppendingString: @" \"$@\""]];
  if ([self tool: @"file"])
    [cmds addObject: [shq([self tool: @"file"])
                       stringByAppendingString: @" -s \"$@\""]];
  a = [NSMutableArray arrayWithObjects: SHELL, @"-c",
                      [cmds componentsJoinedByString: @"; echo; "], @"sh", nil];
  [a addObjectsFromArray: devs];
  [self run: a
      title: [NSString stringWithFormat: @"disktype %@*; file -s %@*",
                [d objectForKey: @"path"], [d objectForKey: @"path"]]
       done: NULL];
}

/* lvm2: lvmdiskscan; pvs; vgs; lvs */
- (void) lvmInformation: (id)sender
{
  NSMutableArray *cmds = [NSMutableArray array];
  NSEnumerator *e = [[NSArray arrayWithObjects: @"lvmdiskscan", @"pvs",
                              @"vgs", @"lvs", nil] objectEnumerator];
  NSString *t;
  while ((t = [e nextObject]) != nil)
    if ([self tool: t])
      [cmds addObject: shq([self tool: t])];
  [self run: [NSArray arrayWithObjects: SHELL, @"-c",
                [cmds componentsJoinedByString: @"; echo; "], nil]
       title: @"lvmdiskscan; pvs; vgs; lvs" done: NULL];
}

/* md: cat /proc/mdstat; mdadm --detail */
- (void) mdInformation: (id)sender
{
  NSString *mdstat = [NSString stringWithContentsOfFile: @"/proc/mdstat"];
  NSDictionary *d = [self selectedDisk];
  NSMutableArray *arrays = [NSMutableArray array];
  NSEnumerator *e;
  NSDictionary *x;

  [self appendConsole: @"$ cat /proc/mdstat\n" color: [NSColor blueColor]];
  if (mdstat == nil)
    {
      [self appendConsole: @"No MD found.\n\n" color: nil];
      return;
    }
  [self appendConsole: [NSString stringWithFormat: @"MD found.\n\n%@\n",
                          mdstat]
                color: nil];
  if ([[d objectForKey: @"kind"] isEqual: @"md"])
    [arrays addObject: [d objectForKey: @"path"]];
  else
    {
      e = [disks objectEnumerator];
      while ((x = [e nextObject]) != nil)
        if ([[x objectForKey: @"kind"] isEqual: @"md"])
          [arrays addObject: [x objectForKey: @"path"]];
    }
  if ([arrays count] == 0)
    {
      [self appendConsole: @"No active arrays.\n\n" color: grayText()];
      return;
    }
  if ([self tool: @"mdadm"] == nil)
    {
      [self appendConsole: @"mdadm not found, please install it.\n\n"
                    color: [NSColor redColor]];
      return;
    }
  [self run: [[NSArray arrayWithObjects: [self tool: @"mdadm"], @"--detail",
                       nil] arrayByAddingObjectsFromArray: arrays]
       done: NULL];
}

/* mkfs: list mkfs.* with whatis */
- (void) listFilesystems: (id)sender
{
  NSMutableArray *a = [NSMutableArray array];
  NSInteger i;

  if ([self tool: @"whatis"] == nil)
    {
      [self appendConsole: @"$ ls mkfs.*\n" color: [NSColor blueColor]];
      for (i = 0; i < [fsPopup numberOfItems]; i++)
        [self appendConsole: [NSString stringWithFormat: @"mkfs.%@\n",
                                [fsPopup itemTitleAtIndex: i]]
                      color: nil];
      [self appendConsole: @"\n" color: nil];
      return;
    }
  [a addObject: [self tool: @"whatis"]];
  for (i = 0; i < [fsPopup numberOfItems]; i++)
    [a addObject: [@"mkfs." stringByAppendingString:
                      [fsPopup itemTitleAtIndex: i]]];
  [self run: a title: @"whatis mkfs.*" done: NULL];
}

/* mnts: grep -v ^# /etc/fstab | column -t */
- (void) listMounts: (id)sender
{
  NSString *s = [NSString stringWithContentsOfFile: @"/etc/fstab"];
  NSMutableArray *rows = [NSMutableArray array];
  NSMutableArray *widths = [NSMutableArray array];
  NSMutableString *out = [NSMutableString string];
  NSEnumerator *e;
  NSString *line;
  NSArray *r;
  NSUInteger i;

  [self appendConsole: @"$ grep -v ^# /etc/fstab | column -t\n"
                color: [NSColor blueColor]];
  if (s == nil)
    {
      [self appendConsole: @"Cannot read /etc/fstab.\n\n"
                    color: [NSColor redColor]];
      return;
    }
  e = [[s componentsSeparatedByString: @"\n"] objectEnumerator];
  while ((line = [e nextObject]) != nil)
    {
      NSMutableArray *f = [NSMutableArray array];
      NSEnumerator *fe;
      NSString *w;
      if ([line hasPrefix: @"#"] || [trim(line) length] == 0)
        continue;
      fe = [[[line stringByReplacingOccurrencesOfString: @"\t" withString: @" "]
              componentsSeparatedByString: @" "] objectEnumerator];
      while ((w = [fe nextObject]) != nil)
        if ([w length])
          [f addObject: w];
      for (i = 0; i < [f count]; i++)
        {
          NSUInteger l = [[f objectAtIndex: i] length];
          if (i >= [widths count])
            [widths addObject: [NSNumber numberWithUnsignedInteger: l]];
          else if (l > [[widths objectAtIndex: i] unsignedIntegerValue])
            [widths replaceObjectAtIndex: i withObject:
                      [NSNumber numberWithUnsignedInteger: l]];
        }
      [rows addObject: f];
    }
  e = [rows objectEnumerator];
  while ((r = [e nextObject]) != nil)
    {
      for (i = 0; i < [r count]; i++)
        {
          NSString *w = [r objectAtIndex: i];
          if (i + 1 == [r count])
            [out appendString: w];
          else
            [out appendString: [w stringByPaddingToLength:
                   [[widths objectAtIndex: i] unsignedIntegerValue] + 2
                                               withString: @" "
                                          startingAtIndex: 0]];
        }
      [out appendString: @"\n"];
    }
  [out appendString: @"\n"];
  [self appendConsole: out color: nil];
}

/* c-fs: mkfs.TYPE on [PART] */
- (void) createFilesystem: (id)sender
{
  NSDictionary *p = [self requirePart];
  NSString *fs = [fsPopup titleOfSelectedItem];
  NSString *label = trim([labelField stringValue]);
  NSString *dev = [p objectForKey: @"path"];
  NSMutableArray *a;
  NSArray *force;
  NSString *labelOpt;

  if (p == nil || fs == nil)
    return;
  if ([p objectForKey: @"busy"])
    {
      NSRunAlertPanel(@"Disk Commander", @"%@ is in use (%@). Unmount it "
                      @"first.", @"OK", nil, nil, dev,
                      [p objectForKey: @"busy"]);
      return;
    }
  if (NSRunAlertPanel(@"Create Filesystem",
        @"Create a new %@ filesystem on %@ (%@)?\n\nALL DATA ON %@ WILL BE "
        @"LOST.", @"Cancel", @"Erase and Format", nil, fs, dev,
        fmtBytes([[p objectForKey: @"bytes"] unsignedLongLongValue]), dev)
      != NSAlertAlternateReturn)
    return;
  mkfsOptions(fs, &force, &labelOpt);
  a = [NSMutableArray arrayWithObject:
         [self tool: [@"mkfs." stringByAppendingString: fs]]];
  [a addObjectsFromArray: force];
  if ([label length] && labelOpt)
    [a addObjectsFromArray: [NSArray arrayWithObjects: labelOpt, label, nil]];
  else if ([label length])
    [self appendConsole: [NSString stringWithFormat: @"(mkfs.%@ has no label "
                            @"option; label ignored)\n", fs]
                  color: grayText()];
  [a addObject: dev];
  [self run: a done: @selector(rescanAfter:)];
}

/* c-raid: mdadm --create with [MDSK] */
- (void) createRaid: (id)sender
{
  NSArray *m = [self checkedMemberPaths];
  NSString *lvl = [levelPopup titleOfSelectedItem];
  NSString *md = trim([mdField stringValue]);
  NSMutableArray *a;
  NSEnumerator *e;
  NSString *p;

  if ([m count] < (NSUInteger)[self minDevicesForLevel: lvl])
    return;
  if (![md hasPrefix: @"/dev/md"] || [md length] < 8)
    {
      NSRunAlertPanel(@"Disk Commander", @"The array device must be "
                      @"/dev/mdN or /dev/md/NAME.", @"OK", nil, nil);
      return;
    }
  if ([[NSFileManager defaultManager] fileExistsAtPath: md])
    {
      NSRunAlertPanel(@"Disk Commander", @"%@ already exists.", @"OK", nil,
                      nil, md);
      return;
    }
  e = [m objectEnumerator];
  while ((p = [e nextObject]) != nil)
    {
      NSDictionary *d = [self entryForPath: p in: members];
      if ([d objectForKey: @"busy"])
        {
          NSRunAlertPanel(@"Disk Commander", @"%@ is in use (%@).", @"OK",
                          nil, nil, p, [d objectForKey: @"busy"]);
          return;
        }
    }
  if (NSRunAlertPanel(@"Create RAID",
        @"Create RAID %@ array %@ from:\n\n%@\n\nALL DATA ON THESE DEVICES "
        @"WILL BE LOST.", @"Cancel", @"Create Array", nil, lvl, md,
        [m componentsJoinedByString: @"\n"]) != NSAlertAlternateReturn)
    return;
  a = [NSMutableArray arrayWithObjects: [self tool: @"mdadm"], @"--create",
         md, [@"--level=" stringByAppendingString: lvl],
         [NSString stringWithFormat: @"--raid-devices=%lu",
                   (unsigned long)[m count]], @"--run", nil];
  [a addObjectsFromArray: m];
  [self run: a done: @selector(raidCreated:)];
}

- (void) raidCreated: (NSNumber *)rc
{
  if ([rc intValue] == 0)
    {
      [checkedMembers removeAllObjects];
      [self appendConsole: @"To assemble the array at boot, add the output of "
         @"\"mdadm --detail --scan\" to /etc/mdadm/mdadm.conf and run "
         @"update-initramfs -u.\n\n" color: grayText()];
    }
  [self rescanAfter: rc];
}

/* fstransform / btrfs-convert / ntfs2btrfs / defrag on [PART] */
- (void) convertFilesystem: (id)sender
{
  NSDictionary *p = [self requirePart];
  NSArray *it = [[convPopup selectedItem] representedObject];
  NSString *tool = [it objectAtIndex: 1];
  NSString *dev = [p objectForKey: @"path"];
  NSArray *argv;

  if (p == nil || it == nil)
    return;
  if ([tool isEqual: @"defrag"])
    {
      NSString *fs = [p objectForKey: @"fstype"], *mnt = [p objectForKey: @"mnt"];
      if (mnt == nil)
        {
          NSRunAlertPanel(@"Disk Commander", @"Online defragmentation needs "
                          @"%@ to be mounted.", @"OK", nil, nil, dev);
          return;
        }
      if ([fs isEqual: @"ext4"] && [self tool: @"e4defrag"])
        argv = [NSArray arrayWithObjects: [self tool: @"e4defrag"], dev, nil];
      else if ([fs isEqual: @"xfs"] && [self tool: @"xfs_fsr"])
        argv = [NSArray arrayWithObjects: [self tool: @"xfs_fsr"], @"-v", mnt,
                        nil];
      else if ([fs isEqual: @"btrfs"] && [self tool: @"btrfs"])
        argv = [NSArray arrayWithObjects: [self tool: @"btrfs"], @"filesystem",
                        @"defragment", @"-r", @"-v", mnt, nil];
      else
        {
          NSRunAlertPanel(@"Disk Commander", @"No defragmenter available for "
                          @"%@ (%@).", @"OK", nil, nil, dev, fs);
          return;
        }
      if (NSRunAlertPanel(@"Defragment", @"Defragment the %@ filesystem on "
                          @"%@ (mounted at %@)?", @"Defragment", @"Cancel",
                          nil, fs, dev, mnt) != NSAlertDefaultReturn)
        return;
    }
  else
    {
      if (![tool isEqual: @"fstransform"] && [p objectForKey: @"busy"])
        {
          NSRunAlertPanel(@"Disk Commander", @"%@ is in use (%@). Unmount it "
                          @"first.", @"OK", nil, nil, dev,
                          [p objectForKey: @"busy"]);
          return;
        }
      if (NSRunAlertPanel(@"Convert Filesystem",
            @"Run \"%@\" on %@?\n\nIn-place conversion can lose data if it is "
            @"interrupted. Make sure you have a backup.",
            @"Cancel", @"Convert", nil, [convPopup titleOfSelectedItem], dev)
          != NSAlertAlternateReturn)
        return;
      if ([tool isEqual: @"fstransform"])
        argv = [NSArray arrayWithObjects: [self tool: tool], dev,
                        [it objectAtIndex: 2], nil];
      else
        argv = [NSArray arrayWithObjects: [self tool: tool], dev, nil];
    }
  [self runInTerminal: argv
                title: [NSString stringWithFormat: @"%@ %@",
                          [[argv objectAtIndex: 0] lastPathComponent], dev]];
}

/* bbro / bbrw: badblocks -sv / -nsv on [DISK] */
- (void) startBadblocks: (BOOL)rw
{
  NSDictionary *d = [self requireDisk];
  NSString *dev = [d objectForKey: @"path"];
  NSEnumerator *e;
  DCJob *j;
  NSString *err = nil;

  if (d == nil)
    return;
  e = [jobs objectEnumerator];
  while ((j = [e nextObject]) != nil)
    if ([j isRunning] && [[j device] isEqual: dev])
      {
        NSRunAlertPanel(@"Disk Commander", @"A check is already running on "
                        @"%@.", @"OK", nil, nil, dev);
        return;
      }
  if (rw)
    {
      if ([d objectForKey: @"busy"])
        {
          NSRunAlertPanel(@"Disk Commander", @"%@ is in use (%@). A "
                          @"read-write check needs the disk to be unused.",
                          @"OK", nil, nil, dev, [d objectForKey: @"busy"]);
          return;
        }
      if (NSRunAlertPanel(@"Read-Write Check",
            @"Run a non-destructive read-write check (badblocks -nsv) on %@?"
            @"\n\nEvery block is overwritten with test patterns and then "
            @"restored. A crash or power loss during the check can corrupt "
            @"data. This takes a long time.", @"Cancel", @"Start Check", nil,
            dev) != NSAlertAlternateReturn)
        return;
    }
  else if (NSRunAlertPanel(@"Read-Only Check",
             @"Run a read-only check (badblocks -sv) on %@?", @"Start Check",
             @"Cancel", nil, dev) != NSAlertDefaultReturn)
    return;

  j = [[[DCJob alloc] initWithDevice: dev readWrite: rw
                           badblocks: [self tool: @"badblocks"]
                            delegate: self] autorelease];
  [jobs addObject: j];
  if (![j launch: &err])
    [self appendConsole: [NSString stringWithFormat: @"Launch failed: %@\n\n",
                            err]
                  color: [NSColor redColor]];
  else
    [self appendConsole: [NSString stringWithFormat:
                            @"%@ %@   (job started)\n\n", isRoot() ? @"#" : @"$",
                            [j commandLine]]
                  color: [NSColor blueColor]];
  if (jobTimer == nil)
    jobTimer = [NSTimer scheduledTimerWithTimeInterval: 1 target: self
                          selector: @selector(jobTick:) userInfo: nil
                           repeats: YES];
  [jobTable reloadData];
  [jobTable selectRow: [jobs count] - 1 byExtendingSelection: NO];
  [self updateJobCounts];
}

- (void) badblocksRO: (id)sender { [self startBadblocks: NO]; }
- (void) badblocksRW: (id)sender { [self startBadblocks: YES]; }

/* ------------------------------------------------------------------ */
/* jobs                                                                */

- (void) updateJobCounts
{
  NSUInteger ro = [self runningJobs: 0], rw = [self runningJobs: 1];
  [jobCountLabel setStringValue: [NSString stringWithFormat:
     @"Running checks:  RO %lu   RW %lu", (unsigned long)ro,
     (unsigned long)rw]];
  [bbBox setTitle: [NSString stringWithFormat:
     @"Surface Check (badblocks)  [RO %lu] [RW %lu]", (unsigned long)ro,
     (unsigned long)rw]];
  [jobStopButton setEnabled: [jobTable selectedRow] >= 0
     && [[jobs objectAtIndex: [jobTable selectedRow]] isRunning]];
  [jobLogButton setEnabled: [jobTable selectedRow] >= 0];
  [jobClearButton setEnabled: [jobs count] > ro + rw];
}

- (void) jobTick: (NSTimer *)t
{
  [jobTable reloadData];
  if ([self runningJobs: -1] == 0)
    {
      [jobTimer invalidate];
      jobTimer = nil;
    }
}

- (void) jobChanged: (DCJob *)job
{
  [jobTable reloadData];
  [self updateJobCounts];
}

- (void) jobFinished: (DCJob *)job
{
  NSColor *c = [[job status] hasPrefix: @"Done - OK"] ? okColor()
                                                       : [NSColor redColor];
  [self appendConsole: [NSString stringWithFormat:
                          @"%@ check of %@ finished: %@, %lu bad block(s), "
                          @"%@.\n\n", [job mode], [job device], [job status],
                          [job badCount], [job elapsed]]
                color: c];
  [jobTable reloadData];
  [self updateJobCounts];
}

- (DCJob *) selectedJob
{
  NSInteger r = [jobTable selectedRow];
  return (r >= 0 && r < (NSInteger)[jobs count]) ? [jobs objectAtIndex: r]
                                                 : nil;
}

- (void) stopJob: (id)sender
{
  DCJob *j = [self selectedJob];
  if (j && [j isRunning]
      && NSRunAlertPanel(@"Disk Commander", @"Stop the %@ check of %@?",
                         @"Stop", @"Cancel", nil, [j mode], [j device])
         == NSAlertDefaultReturn)
    [j stop];
}

- (void) showJobLog: (id)sender
{
  DCJob *j = [self selectedJob];
  if (j == nil)
    return;
  [self appendConsole: [NSString stringWithFormat: @"--- log of %@ check on "
                          @"%@ ---\n", [j mode], [j device]]
                color: [NSColor blueColor]];
  [self appendConsole: [j log] color: nil];
  if ([j isRunning])
    [self appendConsole: [NSString stringWithFormat: @"(running: %@)\n",
                            [j progress]]
                  color: grayText()];
  [self appendConsole: @"\n" color: nil];
}

- (void) removeFinishedJobs: (id)sender
{
  NSMutableArray *keep = [NSMutableArray array];
  NSEnumerator *e = [jobs objectEnumerator];
  DCJob *j;
  while ((j = [e nextObject]) != nil)
    if ([j isRunning])
      [keep addObject: j];
  [jobs setArray: keep];
  [jobTable deselectAll: nil];
  [jobTable reloadData];
  [self updateJobCounts];
}

/* ------------------------------------------------------------------ */
/* table views                                                         */

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return tv == memberTable ? [members count] : [jobs count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  NSString *ident = [c identifier];
  if (tv == memberTable)
    {
      NSDictionary *d = [members objectAtIndex: row];
      if ([ident isEqual: @"use"])
        return [NSNumber numberWithBool:
                  [checkedMembers containsObject: [d objectForKey: @"path"]]];
      return [d objectForKey: @"title"];
    }
  else
    {
      DCJob *j = [jobs objectAtIndex: row];
      if ([ident isEqual: @"device"]) return [j device];
      if ([ident isEqual: @"mode"]) return [j mode];
      if ([ident isEqual: @"status"]) return [j status];
      if ([ident isEqual: @"progress"]) return [j progress];
      if ([ident isEqual: @"errors"]) return [j errors];
      if ([ident isEqual: @"bad"])
        return [NSString stringWithFormat: @"%lu", [j badCount]];
      return [j elapsed];
    }
}

- (void) tableView: (NSTableView *)tv setObjectValue: (id)v
    forTableColumn: (NSTableColumn *)c row: (NSInteger)row
{
  NSString *p;
  if (tv != memberTable || ![[c identifier] isEqual: @"use"])
    return;
  p = [[members objectAtIndex: row] objectForKey: @"path"];
  if ([v boolValue])
    [checkedMembers addObject: p];
  else
    [checkedMembers removeObject: p];
  [self updateSelection];
}

- (BOOL) tableView: (NSTableView *)tv shouldEditTableColumn: (NSTableColumn *)c
               row: (NSInteger)row
{
  return tv == memberTable && [[c identifier] isEqual: @"use"];
}

- (void) tableView: (NSTableView *)tv willDisplayCell: (id)cell
    forTableColumn: (NSTableColumn *)c row: (NSInteger)row
{
  if (tv == memberTable && ![[c identifier] isEqual: @"use"])
    [cell setTextColor: [[members objectAtIndex: row] objectForKey: @"busy"]
                          ? grayText() : [NSColor controlTextColor]];
  else if (tv == jobTable && [[c identifier] isEqual: @"status"])
    {
      NSString *s = [(DCJob *)[jobs objectAtIndex: row] status];
      [cell setTextColor: [s hasPrefix: @"Done - OK"] ? okColor()
         : ([s hasPrefix: @"Done"] || [s hasPrefix: @"Fail"]
            || [s hasPrefix: @"Not"] || [s hasPrefix: @"Killed"])
           ? [NSColor redColor] : [NSColor controlTextColor]];
    }
  else if ([cell respondsToSelector: @selector(setTextColor:)])
    [cell setTextColor: [NSColor controlTextColor]];
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
  if ([n object] == jobTable)
    [self updateJobCounts];
}
@end
