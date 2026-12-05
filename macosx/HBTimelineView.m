/*  HBTimelineView.m

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <math.h>
#import "HBTimelineView.h"

#define HANDLE_WIDTH 16.0
#define HANDLE_INSET 3.0

static NSColor *HBTimelineYellowColor(void)
{
    if (@available(macOS 10.14, *))
    {
        return NSColor.systemYellowColor;
    }
    return [NSColor colorWithCalibratedRed:1.0 green:0.8 blue:0.0 alpha:1.0];
}

typedef NS_ENUM(NSInteger, HBTimelineDragMode) {
    HBTimelineDragModeNone,
    HBTimelineDragModePreview,
    HBTimelineDragModeStart,
    HBTimelineDragModeStop,
};

@interface HBTimelineView ()

@property (nonatomic) HBTimelineDragMode dragMode;
@property (nonatomic) BOOL showsPreviewLine;

@end

@implementation HBTimelineView

- (instancetype)initWithFrame:(NSRect)frameRect
{
    self = [super initWithFrame:frameRect];
    if (self)
    {
        [self setUp];
    }
    return self;
}

- (nullable instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self)
    {
        [self setUp];
    }
    return self;
}

- (void)setUp
{
    self.wantsLayer = YES;
    self.layer.cornerRadius = 10;
    _maxFrame = 1;
    _startFrame = 0;
    _stopFrame = 1;
    _previewFrame = 0;
    _framesPerSecond = 30;
    _enabled = YES;
}

- (BOOL)acceptsFirstResponder
{
    return YES;
}

- (BOOL)becomeFirstResponder
{
    self.needsDisplay = YES;
    return YES;
}

- (BOOL)resignFirstResponder
{
    self.needsDisplay = YES;
    return YES;
}

#pragma mark - Properties

- (void)setMaxFrame:(NSInteger)maxFrame
{
    _maxFrame = MAX(1, maxFrame);
    [self clampValues];
}

- (void)setStartFrame:(NSInteger)startFrame
{
    _startFrame = startFrame;
    [self clampValues];
}

- (void)setStopFrame:(NSInteger)stopFrame
{
    _stopFrame = stopFrame;
    [self clampValues];
}

- (void)setPreviewFrame:(NSInteger)previewFrame
{
    _previewFrame = previewFrame;
    [self clampValues];
}

- (void)setThumbnails:(NSArray<NSImage *> *)thumbnails
{
    _thumbnails = [thumbnails copy];
    self.needsDisplay = YES;
}

- (void)setChapterFrames:(NSArray<NSNumber *> *)chapterFrames
{
    _chapterFrames = [chapterFrames copy];
    self.needsDisplay = YES;
}

- (void)clampValues
{
    _startFrame = MAX(0, MIN(_startFrame, _maxFrame));
    _stopFrame = MAX(0, MIN(_stopFrame, _maxFrame));

    if (_stopFrame < _startFrame)
    {
        _stopFrame = _startFrame;
    }

    _previewFrame = MAX(0, MIN(_previewFrame, _maxFrame));
    self.needsDisplay = YES;
}

- (BOOL)isTrimmed
{
    return self.startFrame > 0 || self.stopFrame < self.maxFrame;
}

#pragma mark - Geometry

- (NSRect)filmstripRect
{
    return NSMakeRect(8, 4, MAX(1, NSWidth(self.bounds) - 16), MAX(1, NSHeight(self.bounds) - 8));
}

- (CGFloat)xForFrame:(NSInteger)frame
{
    if (self.maxFrame <= 0)
    {
        return NSMinX(self.filmstripRect);
    }
    double fraction = MAX(0, MIN(1, frame / (double)self.maxFrame));
    return NSMinX(self.filmstripRect) + fraction * NSWidth(self.filmstripRect);
}

- (NSInteger)frameForX:(CGFloat)x
{
    CGFloat width = NSWidth(self.filmstripRect);
    if (width <= 0)
    {
        return 0;
    }
    double fraction = (x - NSMinX(self.filmstripRect)) / width;
    fraction = MAX(0, MIN(1, fraction));
    return (NSInteger)llround(fraction * self.maxFrame);
}

#pragma mark - Drawing

- (void)drawRect:(NSRect)dirtyRect
{
    [super drawRect:dirtyRect];

    NSRect filmstrip = self.filmstripRect;
    CGFloat startX = [self xForFrame:self.startFrame];
    CGFloat stopX = [self xForFrame:self.stopFrame];

    [self drawFilmstripInRect:filmstrip];

    // Chapter ticks.
    for (NSNumber *chapter in self.chapterFrames)
    {
        CGFloat x = [self xForFrame:chapter.integerValue];
        NSBezierPath *tick = [NSBezierPath bezierPath];
        [tick moveToPoint:NSMakePoint(x, NSMinY(filmstrip))];
        [tick lineToPoint:NSMakePoint(x, NSMaxY(filmstrip))];
        tick.lineWidth = 1;
        [[NSColor.whiteColor colorWithAlphaComponent:0.35] setStroke];
        [tick stroke];
    }

    // Transient preview line.
    if (self.showsPreviewLine)
    {
        CGFloat previewX = [self xForFrame:self.previewFrame];
        NSBezierPath *line = [NSBezierPath bezierPath];
        [line moveToPoint:NSMakePoint(previewX, NSMinY(filmstrip) - 2)];
        [line lineToPoint:NSMakePoint(previewX, NSMaxY(filmstrip) + 2)];
        line.lineWidth = 1.5;
        [[NSColor.whiteColor colorWithAlphaComponent:0.9] setStroke];
        [line stroke];
    }

    [self drawHandleAtX:startX direction:-1];
    [self drawHandleAtX:stopX direction:1];
}

- (void)drawFilmstripInRect:(NSRect)rect
{
    NSBezierPath *clip = [NSBezierPath bezierPathWithRoundedRect:rect xRadius:8 yRadius:8];
    [NSGraphicsContext saveGraphicsState];
    [clip addClip];

    [[NSColor colorWithWhite:0.08 alpha:1] setFill];
    NSRectFill(rect);

    NSUInteger count = self.thumbnails.count;
    if (count > 0)
    {
        CGFloat slotWidth = rect.size.width / count;
        for (NSUInteger i = 0; i < count; i++)
        {
            NSImage *image = self.thumbnails[i];
            NSRect slot = NSMakeRect(NSMinX(rect) + i * slotWidth, NSMinY(rect), slotWidth, rect.size.height);
            [image drawInRect:slot fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
        }
    }

    CGFloat startX = [self xForFrame:self.startFrame];
    CGFloat stopX = [self xForFrame:self.stopFrame];
    CGFloat minX = NSMinX(rect);
    CGFloat maxX = NSMaxX(rect);

    [[NSColor colorWithWhite:0 alpha:0.58] setFill];
    if (startX > minX)
    {
        NSRectFill(NSMakeRect(minX, NSMinY(rect), startX - minX, rect.size.height));
    }
    if (stopX < maxX)
    {
        NSRectFill(NSMakeRect(stopX, NSMinY(rect), maxX - stopX, rect.size.height));
    }

    if (self.isTrimmed)
    {
        NSRect selection = NSMakeRect(startX, NSMinY(rect) + 1, MAX(1, stopX - startX), rect.size.height - 2);
        NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:selection xRadius:7 yRadius:7];
        outline.lineWidth = 3;
        [HBTimelineYellowColor() setStroke];
        [outline stroke];
    }

    [NSGraphicsContext restoreGraphicsState];
}

- (void)drawHandleAtX:(CGFloat)x direction:(NSInteger)direction
{
    NSRect filmstrip = self.filmstripRect;
    CGFloat height = NSHeight(filmstrip) + 8;
    NSRect handleRect = NSMakeRect(x - HANDLE_WIDTH / 2,
                                   NSMidY(filmstrip) - height / 2,
                                   HANDLE_WIDTH,
                                   height);

    NSBezierPath *shadow = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(handleRect, 0, -1)
                                                           xRadius:5
                                                           yRadius:5];
    [[NSColor.blackColor colorWithAlphaComponent:0.28] setFill];
    [shadow fill];

    NSBezierPath *handle = [NSBezierPath bezierPathWithRoundedRect:handleRect xRadius:5 yRadius:5];
    [[NSColor.whiteColor colorWithAlphaComponent:0.96] setFill];
    [handle fill];

    [[NSColor.blackColor colorWithAlphaComponent:0.12] setStroke];
    handle.lineWidth = 1;
    [handle stroke];

    // Draw a chevron pointing outwards, Photos-style.
    CGFloat cx = NSMidX(handleRect);
    CGFloat cy = NSMidY(handleRect);
    CGFloat arrow = 3.5;
    NSBezierPath *chevron = [NSBezierPath bezierPath];
    if (direction < 0)
    {
        [chevron moveToPoint:NSMakePoint(cx + arrow, cy - arrow)];
        [chevron lineToPoint:NSMakePoint(cx - arrow, cy)];
        [chevron lineToPoint:NSMakePoint(cx + arrow, cy + arrow)];
    }
    else
    {
        [chevron moveToPoint:NSMakePoint(cx - arrow, cy - arrow)];
        [chevron lineToPoint:NSMakePoint(cx + arrow, cy)];
        [chevron lineToPoint:NSMakePoint(cx - arrow, cy + arrow)];
    }
    chevron.lineWidth = 1.8;
    chevron.lineCapStyle = NSLineCapStyleRound;
    chevron.lineJoinStyle = NSLineJoinStyleRound;
    [[NSColor.blackColor colorWithAlphaComponent:0.62] setStroke];
    [chevron stroke];
}

#pragma mark - Mouse

- (void)mouseDown:(NSEvent *)event
{
    if (!self.enabled)
    {
        return;
    }

    [self.window makeFirstResponder:self];

    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    CGFloat startX = [self xForFrame:self.startFrame];
    CGFloat stopX = [self xForFrame:self.stopFrame];
    NSRect filmstrip = self.filmstripRect;

    if (fabs(point.x - startX) <= HANDLE_WIDTH / 2 + 3 && NSPointInRect(point, NSInsetRect(filmstrip, -8, -8)))
    {
        self.dragMode = HBTimelineDragModeStart;
    }
    else if (fabs(point.x - stopX) <= HANDLE_WIDTH / 2 + 3 && NSPointInRect(point, NSInsetRect(filmstrip, -8, -8)))
    {
        self.dragMode = HBTimelineDragModeStop;
    }
    else if (point.x >= startX && point.x <= stopX)
    {
        self.dragMode = HBTimelineDragModePreview;
        self.showsPreviewLine = YES;
    }
    else
    {
        self.dragMode = HBTimelineDragModeNone;
        return;
    }

    [self updateDragForPoint:point];
}

- (void)mouseDragged:(NSEvent *)event
{
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    [self updateDragForPoint:point];
}

- (void)mouseUp:(NSEvent *)event
{
    self.dragMode = HBTimelineDragModeNone;
    self.showsPreviewLine = NO;
    self.needsDisplay = YES;
    [self.delegate timelineViewDidFinishScrubbing:self];
}

- (void)updateDragForPoint:(NSPoint)point
{
    NSInteger frame = [self frameForX:point.x];

    if (self.dragMode == HBTimelineDragModeStart)
    {
        self.startFrame = MIN(frame, self.stopFrame);
        self.previewFrame = self.startFrame;
        [self.delegate timelineViewDidChangeRange:self];
        [self.delegate timelineView:self didRequestPreviewAtFrame:self.previewFrame];
    }
    else if (self.dragMode == HBTimelineDragModeStop)
    {
        self.stopFrame = MAX(frame, self.startFrame);
        self.previewFrame = self.stopFrame;
        [self.delegate timelineViewDidChangeRange:self];
        [self.delegate timelineView:self didRequestPreviewAtFrame:self.previewFrame];
    }
    else if (self.dragMode == HBTimelineDragModePreview)
    {
        self.previewFrame = MAX(self.startFrame, MIN(frame, self.stopFrame));
        self.showsPreviewLine = YES;
        [self.delegate timelineView:self didRequestPreviewAtFrame:self.previewFrame];
    }
}

#pragma mark - Keyboard

- (void)keyDown:(NSEvent *)event
{
    if (!self.enabled)
    {
        [super keyDown:event];
        return;
    }

    NSInteger step = 1;
    if (event.modifierFlags & NSEventModifierFlagShift)
    {
        step = MAX(1, (NSInteger)llround(self.framesPerSecond));
    }

    NSInteger frame = self.previewFrame;
    switch (event.keyCode)
    {
        case 123: // left
            frame -= step;
            break;
        case 124: // right
            frame += step;
            break;
        case 115: // home
            frame = self.startFrame;
            break;
        case 119: // end
            frame = self.stopFrame;
            break;
        default:
            [super keyDown:event];
            return;
    }

    self.previewFrame = MAX(self.startFrame, MIN(frame, self.stopFrame));
    self.showsPreviewLine = YES;
    [self.delegate timelineView:self didRequestPreviewAtFrame:self.previewFrame];
    [self.delegate timelineViewDidFinishScrubbing:self];
}

#pragma mark - Accessibility

- (BOOL)isAccessibilityElement
{
    return YES;
}

- (NSString *)accessibilityLabel
{
    return NSLocalizedString(@"Video range", @"Timeline -> accessibility label");
}

- (NSString *)accessibilityValue
{
    return [NSString stringWithFormat:NSLocalizedString(@"Frames %ld to %ld of %ld", @"Timeline -> accessibility value"),
            (long)self.startFrame, (long)self.stopFrame, (long)self.maxFrame];
}

- (id)accessibilityMinValue
{
    return @0;
}

- (id)accessibilityMaxValue
{
    return @(self.maxFrame);
}

- (BOOL)accessibilityPerformIncrement
{
    self.stopFrame = MIN(self.maxFrame, self.stopFrame + 1);
    [self.delegate timelineViewDidChangeRange:self];
    return YES;
}

- (BOOL)accessibilityPerformDecrement
{
    self.stopFrame = MAX(self.startFrame, self.stopFrame - 1);
    [self.delegate timelineViewDidChangeRange:self];
    return YES;
}

@end
