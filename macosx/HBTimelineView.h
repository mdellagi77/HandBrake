/*  HBTimelineView.h

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@class HBTimelineView;

@protocol HBTimelineViewDelegate <NSObject>
- (void)timelineViewDidChangeRange:(HBTimelineView *)timelineView;
- (void)timelineView:(HBTimelineView *)timelineView didRequestPreviewAtFrame:(NSInteger)frame;
- (void)timelineViewDidFinishScrubbing:(HBTimelineView *)timelineView;
@end

@interface HBTimelineView : NSView

@property (nonatomic, weak, nullable) id<HBTimelineViewDelegate> delegate;

@property (nonatomic) NSInteger maxFrame;
@property (nonatomic) NSInteger startFrame;
@property (nonatomic) NSInteger stopFrame;

/// Frame currently shown in the preview. It is not drawn permanently.
@property (nonatomic) NSInteger previewFrame;

@property (nonatomic, getter=isEnabled) BOOL enabled;

@property (nonatomic) double framesPerSecond;
@property (nonatomic, copy, nullable) NSArray<NSImage *> *thumbnails;
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *chapterFrames;

@end

NS_ASSUME_NONNULL_END
