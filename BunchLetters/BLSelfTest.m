/* Scripted self test - only built with "make selftest=yes".
 * Drives the real document / tool box / inspector code paths, saves an
 * RTFD, reopens it and logs results with the prefix "SELFTEST". */
#import <AppKit/AppKit.h>
#import "BLDocument.h"
#import "BLPagesView.h"
#import "BLStyles.h"
#import "BLToolBox.h"
#import "BLInspector.h"
#import "BLPreferences.h"
#import "BLPanels.h"
#import "BLFields.h"

@interface BLToolBox (SelfTest)
- (NSString *) promptFor: (NSString *)q default: (NSString *)d;
@end

static NSString *stage = @"";

@interface BLSelfTester : NSObject
@end

@implementation BLSelfTester

static void typeText(BLDocument *d, NSString *s)
{
  [[d textView] insertText: s];
}

static void selectParagraph(BLDocument *d, NSUInteger idx)
{
  NSString *s = [[d textStorage] string];
  NSUInteger loc = 0, i;
  for (i = 0; i < idx; i++)
    loc = NSMaxRange([s paragraphRangeForRange: NSMakeRange(loc, 0)]);
  [[[d pagesView] firstTextView] setSelectedRange: NSMakeRange(loc, 0)];
}

- (void) step1
{
  NSDocumentController *dc = [NSDocumentController sharedDocumentController];
  BLDocument *d;
  NSTextView *tv;
  int i;

  [dc newDocument: nil];
  d = [BLDocument currentDocument];
  NSLog(@"SELFTEST doc=%@ edited=%d", d, [d isDocumentEdited]);
  tv = [d textView];
  [[d window] makeFirstResponder: tv];

  typeText(d, @"PostScript\n");
  typeText(d, @"BunchLetters documents can include graphic objects to "
           @"create spectacular effects, for example the header of this "
           @"document.\n");
  typeText(d, @"Styles\n");
  typeText(d, @"Choose a paragraph style from the Style popup.\n");
  typeText(d, @"first bullet\nsecond bullet\n");
  typeText(d, @"A centred caption.\n");
  for (i = 0; i < 40; i++)
    typeText(d, [NSString stringWithFormat:
      @"Paragraph %d. Lorem ipsum dolor sit amet, consectetur adipiscing "
      @"elit, sed do eiusmod tempor incididunt ut labore et dolore magna "
      @"aliqua. Ut enim ad minim veniam, quis nostrud exercitation.\n", i]);

  selectParagraph(d, 0);  [d applyStyleNamed: @"Title"];
  selectParagraph(d, 2);  [d applyStyleNamed: @"Heading 1"];
  [tv setSelectedRange: NSMakeRange(0, 0)];
  selectParagraph(d, 4);
  {
    NSString *s = [[d textStorage] string];
    NSRange a = [s paragraphRangeForRange: [[d textView] selectedRange]];
    NSRange b = [s paragraphRangeForRange: NSMakeRange(NSMaxRange(a), 0)];
    [[d textView] setSelectedRange: NSMakeRange(a.location,
                                                NSMaxRange(b) - a.location - 1)];
  }
  [d applyStyleNamed: @"Bullet"];
  selectParagraph(d, 6);  [d applyStyleNamed: @"Caption"];
  selectParagraph(d, 3);  [d applyStyleNamed: @"Quotation"];

  NSLog(@"SELFTEST style of para0=%@ para2=%@ para4=%@",
        [BLStyles styleNameForAttributes:
                    [[d textStorage] attributesAtIndex: 0 effectiveRange: NULL]],
        [BLStyles styleNameForAttributes:
                    [[d textStorage] attributesAtIndex:
                       [[[d textStorage] string] rangeOfString: @"Styles"].location
                                        effectiveRange: NULL]],
        [BLStyles styleNameForAttributes:
                    [[d textStorage] attributesAtIndex:
                       [[[d textStorage] string] rangeOfString: @"first"].location
                                        effectiveRange: NULL]]);
  NSLog(@"SELFTEST pages=%lu", (unsigned long)[[d pagesView] pageCount]);

  /* tool box objects after the first paragraph */
  selectParagraph(d, 2);
  [[BLToolBox sharedToolBox] insertRule: nil];
  {
    /* insert stripe without the modal prompt: draw through a subclass */
    NSRange r = [[[d textStorage] string] rangeOfString: @"Paragraph 0."];
    [[d textView] setSelectedRange: NSMakeRange(r.location, 0)];
  }
  [[BLToolBox sharedToolBox] performSelector: @selector(insertStripe:)
                                  withObject: nil];
  [[BLToolBox sharedToolBox] insertDate: nil];

  /* page break before "Paragraph 0." and live page numbers at the end */
  {
    NSRange r = [[[d textStorage] string] rangeOfString: @"Paragraph 0."];
    NSUInteger loc;
    [[d textView] setSelectedRange: NSMakeRange(r.location, 0)];
    [d insertPageBreak];
    [[d pagesView] paginate];
    loc = [[[d textStorage] string] rangeOfString: @"Paragraph 0."].location;
    NSLog(@"SELFTEST 'Paragraph 0.' on page %lu (expect 2)",
          (unsigned long)[[d pagesView] pageOfCharacter: loc] + 1);
    [d goToCharacter: [[d textStorage] length]];
    typeText(d, @"This is page ");
    [d insertAttributedString: BLPageNumberString(BLNumArabic,
          BLFieldCurrentPage, [[d textView] typingAttributes])];
    typeText(d, @" of ");
    [d insertAttributedString: BLPageNumberString(BLNumUpperRoman,
          BLFieldPageCount, [[d textView] typingAttributes])];
    typeText(d, @".");
    [d setHeaderFooter: [NSDictionary dictionaryWithObjectsAndKeys:
       @"#t", @"Header", @"Page #p of #n", @"Footer",
       @"2", @"HeaderAlign", @"1", @"FooterAlign",
       @"YES", @"Show", @"NO", @"SkipFirst", @"YES", @"Mirror", nil]];
  }
  [[BLToolBox sharedToolBox] show];
  [[BLInspector sharedInspector] show];
  [tv scrollRangeToVisible: NSMakeRange(0, 0)];
  [[d pagesView] scrollToPage: 0];
  NSLog(@"SELFTEST pages after objects=%lu edited=%d",
        (unsigned long)[[d pagesView] pageCount], [d isDocumentEdited]);
  [self performSelector: @selector(step2:) withObject: d afterDelay: 1.0];
}

- (void) step2: (BLDocument *)d
{
  NSString *path = @"/tmp/bltest/selftest.rtfd";
  BOOL ok;
  [[NSFileManager defaultManager] removeFileAtPath: path handler: nil];
  {
    NSTextStorage *ts = [d textStorage];
    NSUInteger at = [[ts string] rangeOfString: @"Paragraph 0."].location;
    NSLog(@"SELFTEST before save: font at 'Paragraph 0.' = %@",
          [[ts attribute: NSFontAttributeName atIndex: at effectiveRange: NULL]
            fontName]);
  }
  ok = [d saveToURL: [NSURL fileURLWithPath: path] ofType: @"RTFD"
     forSaveOperation: NSSaveAsOperation error: NULL];
  NSLog(@"SELFTEST saved=%d edited=%d title=%@", ok, [d isDocumentEdited],
        [[d window] title]);
  [self performSelector: @selector(step3:) withObject: path afterDelay: 0.5];
}

- (void) step3: (NSString *)path
{
  NSDocumentController *dc = [NSDocumentController sharedDocumentController];
  BLDocument *d2;
  NSUInteger atts = 0, i;
  NSTextStorage *ts;

  [[BLDocument currentDocument] close];
  d2 = [dc openDocumentWithContentsOfFile: path display: YES];
  ts = [d2 textStorage];
  for (i = 0; i < [ts length]; i++)
    if ([ts attribute: NSAttachmentAttributeName atIndex: i
       effectiveRange: NULL] != nil)
      atts++;
  {
    NSUInteger breaks = 0, fields = 0;
    for (i = 0; i < [ts length]; i++)
      {
        id c = [[ts attribute: NSAttachmentAttributeName atIndex: i
                effectiveRange: NULL] attachmentCell];
        if ([c isKindOfClass: [BLPageBreakCell class]]) breaks++;
        if ([c isKindOfClass: [BLPageNumberCell class]]) fields++;
      }
    NSLog(@"SELFTEST reopened breaks=%lu fields=%lu footer=%@ "
          @"'Paragraph 0.' page=%lu", (unsigned long)breaks,
          (unsigned long)fields, [[d2 headerFooter] objectForKey: @"Footer"],
          (unsigned long)[[d2 pagesView] pageOfCharacter:
             [[ts string] rangeOfString: @"Paragraph 0."].location] + 1);
  }
  NSLog(@"SELFTEST after reopen: font at 'Paragraph 0.' = %@",
        [[ts attribute: NSFontAttributeName
               atIndex: [[ts string] rangeOfString: @"Paragraph 0."].location
        effectiveRange: NULL] fontName]);
  NSLog(@"SELFTEST reopened=%@ len=%lu attachments=%lu pages=%lu edited=%d "
        @"para0style=%@",
        d2, (unsigned long)[ts length], (unsigned long)atts,
        (unsigned long)[[d2 pagesView] pageCount], [d2 isDocumentEdited],
        [ts length] ? [BLStyles styleNameForAttributes:
                         [ts attributesAtIndex: 0 effectiveRange: NULL]]
                    : @"-");
  [[BLInspector sharedInspector] refresh];
  [[d2 pagesView] scrollToPage: 0];
  [self performSelector: @selector(step4:) withObject: nil afterDelay: 1.0];
}

static void place(NSString *title, CGFloat x, CGFloat top)
{
  NSEnumerator *e = [[NSApp windows] objectEnumerator];
  NSWindow *w;
  while ((w = [e nextObject]) != nil)
    if ([[w title] hasPrefix: title])
      {
        [w setHidesOnDeactivate: NO];
        [w setFrameTopLeftPoint: NSMakePoint(x, top)];
        [w orderFrontRegardless];
      }
}

/* batch 1 of panel screenshots */
- (void) step4: (id)x
{
  BLPanels *p = [BLPanels sharedPanels];
  [[[BLInspector sharedInspector] panel] orderOut: nil];
  [p showHeaderFooter: NO];
  [p showPageNumber];
  [p showDateTime];
  place(@"Header & Footer", 830, 990);
  place(@"Page number", 830, 700);
  place(@"Date / Time", 1000, 400);
  NSLog(@"SELFTEST batch1");
  [self performSelector: @selector(step5:) withObject: nil afterDelay: 3.0];
}

/* batch 2 */
- (void) step5: (id)x
{
  BLPanels *p = [BLPanels sharedPanels];
  NSEnumerator *e = [[NSApp windows] objectEnumerator];
  NSWindow *w;
  while ((w = [e nextObject]) != nil)
    if ([w isKindOfClass: [NSPanel class]] && [w isVisible]
        && ![w isKindOfClass: NSClassFromString(@"NSMenuPanel")])
      [w orderOut: nil];
  [p showDocumentLayout];
  [p showStyles: YES];
  [[BLInspector sharedInspector] showTab: @"tabs"];
  place(@"Document Layout", 830, 990);
  place(@"Change Style", 830, 650);
  place(@"Inspector", 1140 - 330, 300);
  NSLog(@"SELFTEST batch2");
  [self performSelector: @selector(step6:) withObject: nil afterDelay: 3.0];
}

static void menuAction(SEL a, int tag)
{
  NSMenuItem *it = [[[NSMenuItem alloc] initWithTitle: @"t" action: a
                                         keyEquivalent: @""] autorelease];
  [it setTag: tag];
  [NSApp sendAction: a to: nil from: it];
}

/* Display toggles and Go to */
- (void) step6: (id)x
{
  BLDocument *d = [BLDocument currentDocument];
  NSEnumerator *e = [[NSApp windows] objectEnumerator];
  NSWindow *w;
  const char *names[] = { "start of text", "end of text", "start of page",
                          "next page", "", "start of paragraph",
                          "next paragraph", "start of line", "end of line",
                          "next line", "start of word", "next word" };
  int tags[] = { 0, 3, 3, 2, 1, 5, 6, 7, 8, 9, 10, 11 };
  int i;

  while ((w = [e nextObject]) != nil)
    if ([w isKindOfClass: [NSPanel class]] && [w isVisible]
        && ![w isKindOfClass: NSClassFromString(@"NSMenuPanel")])
      [w orderOut: nil];
  [[d window] makeKeyAndOrderFront: nil];
  for (i = 0; i < 12; i++)
    {
      menuAction(@selector(goTo:), tags[i]);
      NSLog(@"SELFTEST goTo %-18s -> %lu page %lu", names[tags[i]],
            (unsigned long)[[d textView] selectedRange].location,
            (unsigned long)[[d pagesView] pageOfCharacter:
                              [[d textView] selectedRange].location] + 1);
    }
  menuAction(@selector(toggleFormattingBar:), 0);
  menuAction(@selector(toggleRulerDisplay:), 0);
  menuAction(@selector(toggleMarkers:), 0);
  menuAction(@selector(toggleHeaderFooter:), 0);
  menuAction(@selector(changeIndent:), 1);
  NSLog(@"SELFTEST toggles bar=%d ruler=%d markers=%d hf=%d indent=%g",
        [d isFormattingBarVisible], [d isRulerVisible], [d areMarkersVisible],
        [d isHeaderFooterVisible],
        [[[[d textStorage] attributesAtIndex: [[d textView] selectedRange].location
           effectiveRange: NULL] objectForKey: NSParagraphStyleAttributeName]
          headIndent]);
  NSLog(@"SELFTEST batch3");
}

@end

/* insertStripe/insertBanner prompt for text - answer automatically */
@implementation BLToolBox (SelfTestPrompt)
- (NSString *) promptFor: (NSString *)q default: (NSString *)d
{
  return d;
}
@end

void BLRunSelfTest(void)
{
  static BLSelfTester *t;
  t = [BLSelfTester new];
  [t performSelector: @selector(step1) withObject: nil afterDelay: 0.5];
  (void)stage;
}

/* ---------------------------------------------------------------- */
/* format round trips (-BLFormatTest YES): Markdown, ASCII, ODT, DOCX,
 * DOC; logs "FMTTEST" lines and writes the files to /tmp/bltest/fmt */
#import "BLFormats.h"

@interface BLFormatTester : NSObject
@end

@implementation BLFormatTester

static NSString *styleList(NSTextStorage *ts)
{
  NSMutableArray *a = [NSMutableArray array];
  NSString *s = [ts string];
  NSUInteger loc = 0;
  while (loc < [s length])
    {
      NSRange pr = [s paragraphRangeForRange: NSMakeRange(loc, 0)];
      NSString *t = [[s substringWithRange: pr]
                      stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      [a addObject: [NSString stringWithFormat: @"%@:%@",
        [BLStyles styleNameForAttributes:
          [ts attributesAtIndex: pr.location effectiveRange: NULL]],
        [t length] > 18 ? [t substringToIndex: 18] : t]];
      loc = NSMaxRange(pr);
    }
  return [a componentsJoinedByString: @" | "];
}

static NSUInteger countBreaks(NSTextStorage *ts)
{
  NSUInteger i, n = 0;
  for (i = 0; i < [ts length]; i++)
    if ([[[ts attribute: NSAttachmentAttributeName atIndex: i
             effectiveRange: NULL] attachmentCell]
          isKindOfClass: [BLPageBreakCell class]])
      n++;
  return n;
}

- (void) run
{
  NSDocumentController *dc = [NSDocumentController sharedDocumentController];
  NSString *dir = @"/tmp/bltest/fmt";
  NSString *md = @"Report Title\n============\n\n"
    @"# Intro\n\nSome **bold**, *italic*, ***both***, `code`, ~~gone~~, "
    @"<u>under</u>, H<sub>2</sub>O and a [link](http://gnustep.org). "
    @"Literal \\*stars\\* and 5 * 3 and snake_case.\n\n"
    @"## Lists\n\n- one\n- two with **bold**\n\n1. first\n2. second\n\n"
    @"> A quotation\n> over two lines.\n\n"
    @"```\nint main(void)\n{\n  return 0;\n}\n```\n\n"
    @"<div style=\"page-break-after: always;\"></div>\n\n"
    @"### After the break\n\n* * *\n\nÜmlauts – “quotes” … café\n";
  NSArray *types = [NSArray arrayWithObjects: @"Markdown", @"ODT", @"DOCX",
                            @"ASCII", @"RTF", @"DOC", nil];
  NSArray *exts = [NSArray arrayWithObjects: @"md", @"odt", @"docx",
                           @"txt", @"rtf", @"doc", nil];
  BLDocument *d;
  NSUInteger i;

  [[NSFileManager defaultManager] createDirectoryAtPath: dir
     withIntermediateDirectories: YES attributes: nil error: NULL];
  [md writeToFile: [dir stringByAppendingPathComponent: @"in.md"]
       atomically: NO encoding: NSUTF8StringEncoding error: NULL];
  d = [dc openDocumentWithContentsOfFile:
            [dir stringByAppendingPathComponent: @"in.md"] display: YES];
  NSLog(@"FMTTEST md-in styles: %@", styleList([d textStorage]));
  NSLog(@"FMTTEST md-in breaks=%lu pages=%lu",
        (unsigned long)countBreaks([d textStorage]),
        (unsigned long)[[d pagesView] pageCount]);
  NSLog(@"FMTTEST md-out:\n%@",
        BLMarkdownFromAttributedString([d textStorage]));

  for (i = 0; i < [types count]; i++)
    {
      NSString *p = [dir stringByAppendingPathComponent:
        [@"out" stringByAppendingPathExtension: [exts objectAtIndex: i]]];
      NSDate *t0 = [NSDate date];
      BOOL ok = [d saveToURL: [NSURL fileURLWithPath: p]
                      ofType: [types objectAtIndex: i]
            forSaveOperation: NSSaveToOperation error: NULL];
      BLDocument *d2;
      NSLog(@"FMTTEST save %@ ok=%d size=%lu (%.1fs)",
            [types objectAtIndex: i], ok,
            (unsigned long)[[[NSFileManager defaultManager]
                               fileAttributesAtPath: p traverseLink: NO]
                              fileSize], -[t0 timeIntervalSinceNow]);
      if (!ok)
        continue;
      t0 = [NSDate date];
      d2 = [dc openDocumentWithContentsOfFile: p display: YES];
      NSLog(@"FMTTEST open %@ type=%@ len=%lu breaks=%lu (%.1fs) styles: %@",
            [exts objectAtIndex: i], [d2 fileType],
            (unsigned long)[[d2 textStorage] length],
            (unsigned long)countBreaks([d2 textStorage]),
            -[t0 timeIntervalSinceNow],
            d2 ? styleList([d2 textStorage]) : @"FAILED");
      [d2 close];
    }
  /* RTF as Word / LibreOffice write it: \uN with fallback, \page */
  {
    NSString *p = [dir stringByAppendingPathComponent: @"word.rtf"];
    NSString *rtf = @"{\\rtf1\\ansi\\ansicpg1252\\uc1"
      @"{\\fonttbl{\\f0\\froman Times;}}\\f0 {\\stylesheet{\\s1\\pagebb Heading;}}"
      @"\\pard caf\\u233\\'e9 \\u8220\\'93q\\u8221\\'94 \\u8364?5\\par "
      @"\\pard first page\\par\\page\\pard second\\par"
      @"\\pard\\pagebb third\\par}";
    BLDocument *d3;
    [rtf writeToFile: p atomically: NO encoding: NSASCIIStringEncoding
               error: NULL];
    d3 = [dc openDocumentWithContentsOfFile: p display: YES];
    NSLog(@"FMTTEST word.rtf breaks=%lu pages=%lu text=%@",
          (unsigned long)countBreaks([d3 textStorage]),
          (unsigned long)[[d3 pagesView] pageCount],
          [BLPlainString([d3 textStorage])
            stringByReplacingOccurrencesOfString: @"\f" withString: @"<FF>"]);
  }
  NSLog(@"FMTTEST done");
  [NSApp terminate: nil];
}
@end

void BLRunFormatTest(void)
{
  static BLFormatTester *t;
  t = [BLFormatTester new];
  [t performSelector: @selector(run) withObject: nil afterDelay: 0.5];
}
