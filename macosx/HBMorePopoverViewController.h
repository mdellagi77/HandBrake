/*  HBMorePopoverViewController.h

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <Cocoa/Cocoa.h>

@class HBJob;

NS_ASSUME_NONNULL_BEGIN

/**
 *  A compact editor for the less common container, picture and filter
 *  settings, used by the main window's More popover.
 */
@interface HBMorePopoverViewController : NSViewController

@property (nonatomic, strong, nullable) HBJob *job;

/// Called after a change has been written to the job.
@property (nonatomic, copy, nullable) void (^onChange)(void);

@end

NS_ASSUME_NONNULL_END
