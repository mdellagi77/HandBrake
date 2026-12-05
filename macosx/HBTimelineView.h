/*  HBTimelineView.h

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@class HBTimelineView;

@protocol HBTimelineViewDelegate <NSObject>
- (void)timelineViewDidChangeRange:(HBTimelineView *)timelineView;
- (void)timelineView:(HBTimelineView *)timelineView didChangePlayheadToFrame:(NSInteger)frame;
- (void)timelineViewDidFinishScrubbing:(HBTimelineView *)timelineView;
@end

@interface HBTimelineView : NSView

@property (nonatomic, weak, nullable) id<HBTimelineViewDelegate> delegate;

@property (nonatomic) NSInteger maxFrame;
@property (nonatomic) NSInteger startFrame;
@property (nonatomic) NSInteger stopFrame;
@property (nonatomic) NSInteger playheadFrame;
@property (nonatomic, getter=isEnabled) BOOL enabled;

@property (nonatomic) double framesPerSecond;
@property (nonatomic, copy, nullable) NSArray<NSImage *> *thumbnails;
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *chapterFrames;

@end

NS_ASSUME_NONNULL_END
