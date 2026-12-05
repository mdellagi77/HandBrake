/*  HBAudioPopoverViewController.h

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <Cocoa/Cocoa.h>

@class HBAudio;

NS_ASSUME_NONNULL_BEGIN

/**
 *  A compact audio editor used by the main window's Audio summary row.
 */
@interface HBAudioPopoverViewController : NSViewController

@property (nonatomic, strong, nullable) HBAudio *audio;

/// Called after a change has been written to the audio model.
@property (nonatomic, copy, nullable) void (^onChange)(void);

@end

NS_ASSUME_NONNULL_END
