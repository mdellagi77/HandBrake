/*  HBCardView.h

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/**
 *  A simple rounded container used to group controls.
 */
@interface HBCardView : NSView

@property (nonatomic) CGFloat cornerRadius;
@property (nonatomic, strong, nullable) NSColor *cardBackgroundColor;
@property (nonatomic, strong, nullable) NSColor *cardBorderColor;
@property (nonatomic) CGFloat cardBorderWidth;
@property (nonatomic) BOOL showsShadow;

@end

NS_ASSUME_NONNULL_END
