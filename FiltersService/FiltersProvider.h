/* FiltersProvider.h - GNUstep Services provider for the Debian "filters"
 * text filters (chef, pirate, b1ff, ...).
 *
 * Copyright (C) 2026 Alex Myczko
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

@interface FiltersProvider : NSObject
{
  NSDictionary	*filters;	/* command name -> menu title */
  NSString	*filterDir;	/* where the filter programs live */
  NSTimeInterval timeout;	/* seconds before a filter is killed */
  NSDate	*lastUse;
}

/** Filters advertised in the bundle's NSServices, keyed by command name.
 * Only these commands can ever be run (the whitelist). */
- (NSDictionary *) filters;

/** Runs filter `name' on `text'. Returns nil and sets *error on failure. */
- (NSString *) runFilter: (NSString *)name
		 onText: (NSString *)text
		  error: (NSString **)error;

/** The NSMessage handler named in Info-gnustep.plist. */
- (void) filterText: (NSPasteboard *)pboard
	   userData: (NSString *)userData
	      error: (NSString **)error;

- (NSDate *) lastUse;
@end
