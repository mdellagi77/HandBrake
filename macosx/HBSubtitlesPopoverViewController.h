/*  HBSubtitlesPopoverViewController.h

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <Cocoa/Cocoa.h>

@class HBSubtitles;

NS_ASSUME_NONNULL_BEGIN

/**
 *  A compact subtitles editor used by the main window's Subtitles summary row.
 */
@interface HBSubtitlesPopoverViewController : NSViewController

@property (nonatomic, strong, nullable) HBSubtitles *subtitles;

/// Called after a change has been written to the subtitles model.
@property (nonatomic, copy, nullable) void (^onChange)(void);

@end

NS_ASSUME_NONNULL_END
