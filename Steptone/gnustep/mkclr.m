/* steptone-mkclr: build a GNUstep NSColorList (.clr) from steptone.csv
 *
 * usage: steptone-mkclr steptone.csv Steptone.clr
 * The list name is the output file name without extension.
 * SPDX-License-Identifier: CC0-1.0
 */
#import <Foundation/Foundation.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSColorList.h>

int main(int argc, const char **argv)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  if (argc != 3)
    {
      fprintf(stderr, "usage: %s steptone.csv Steptone.clr\n", argv[0]);
      return 2;
    }
  NSString *src = [NSString stringWithUTF8String: argv[1]];
  NSString *dst = [NSString stringWithUTF8String: argv[2]];
  NSString *text = [NSString stringWithContentsOfFile: src
                                             encoding: NSUTF8StringEncoding
                                                error: NULL];
  if (text == nil)
    {
      fprintf(stderr, "cannot read %s\n", argv[1]);
      return 1;
    }

  NSString *listName = [[dst lastPathComponent] stringByDeletingPathExtension];
  NSColorList *list = [[NSColorList alloc] initWithName: listName];
  NSUInteger count = 0;
  BOOL header = YES;

  for (NSString *line in [text componentsSeparatedByString: @"\n"])
    {
      if ([line length] == 0)
        continue;
      if (header)
        {
          header = NO;
          continue;
        }
      /* code,name,hex,... -- names never contain commas */
      NSArray *f = [line componentsSeparatedByString: @","];
      if ([f count] < 3 || [[f objectAtIndex: 2] length] != 7)
        {
          fprintf(stderr, "bad line: %s\n", [line UTF8String]);
          return 1;
        }
      unsigned int v = 0;
      [[NSScanner scannerWithString: [[f objectAtIndex: 2] substringFromIndex: 1]]
        scanHexInt: &v];
      NSColor *c = [NSColor colorWithCalibratedRed: ((v >> 16) & 0xff) / 255.0
                                             green: ((v >> 8) & 0xff) / 255.0
                                              blue: (v & 0xff) / 255.0
                                             alpha: 1.0];
      /* key "1246 Misty Teal": sorts by code, readable in the picker */
      NSString *key = [NSString stringWithFormat: @"%@ %@",
                         [f objectAtIndex: 0], [f objectAtIndex: 1]];
      [list setColor: c forKey: key];
      count++;
    }

  if (![list writeToFile: dst])
    {
      fprintf(stderr, "cannot write %s\n", argv[2]);
      return 1;
    }
  printf("wrote %lu colours to %s (list \"%s\")\n",
         (unsigned long)count, argv[2], [listName UTF8String]);
  [pool release];
  return 0;
}
