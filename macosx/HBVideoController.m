/*  HBVideoController.m $

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <math.h>
#import "HBVideoController.h"

#import "HBEncodeSizeEstimator.h"
#import "HBFramePreviewProvider.h"
#import "HBCardView.h"
#import "HBModernSlider.h"
#import "HBPreviewGenerator.h"
#import "HBPreviewView.h"
#import "HBTimelineView.h"
#import "HBPreferencesKeys.h"
#import "HBAudioPopoverViewController.h"
#import "HBSubtitlesPopoverViewController.h"
#import "HBMorePopoverViewController.h"

@import HandBrakeKit;

#include "handbrake/handbrake.h"

static void *HBVideoControllerContext = &HBVideoControllerContext;

static NSString *HBTimeStringFromSeconds(NSTimeInterval time)
{
    int total = MAX(0, (int)round(time));
    return [NSString stringWithFormat:@"%02d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60];
}

static NSTextField *HBLabel(NSString *title, CGFloat size, NSFontWeight weight)
{
    NSTextField *label = [NSTextField labelWithString:title];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.controlSize = NSControlSizeSmall;
    [label setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
    return label;
}

static NSTextField *HBNumberLabel(NSString *title)
{
    NSTextField *label = HBLabel(title, NSFont.smallSystemFontSize, NSFontWeightRegular);
    label.font = [NSFont monospacedDigitSystemFontOfSize:NSFont.smallSystemFontSize weight:NSFontWeightRegular];
    return label;
}

static NSButton *HBButton(NSString *title, id target, SEL action)
{
    NSButton *button = [NSButton buttonWithTitle:title target:target action:action];
    button.controlSize = NSControlSizeSmall;
    button.bezelStyle = NSBezelStyleRounded;
    return button;
}

static NSView *HBSpacer(void)
{
    NSView *spacer = [[NSView alloc] initWithFrame:NSZeroRect];
    [spacer setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    [spacer setContentCompressionResistancePriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    return spacer;
}

@interface HBVideoController () <HBTimelineViewDelegate, NSTextFieldDelegate, NSPopoverDelegate>

@property (nonatomic, strong) NSPopUpButton *encoderPopUp;
@property (nonatomic, strong) NSPopUpButton *formatPopUp;
@property (nonatomic, strong) HBModernSlider *qualitySlider;
@property (nonatomic, strong) NSTextField *qualityValueLabel;
@property (nonatomic, strong) NSTextField *qualityDescriptorLabel;
@property (nonatomic, strong) NSTextField *sizeEstimateLabel;
@property (nonatomic) double qualityMinValue;
@property (nonatomic) double qualityMaxValue;
@property (nonatomic) int qualityDirection;

@property (nonatomic, strong) NSTextField *audioSummaryLabel;
@property (nonatomic, strong) NSButton *audioEditButton;
@property (nonatomic, strong, nullable) NSPopover *audioPopover;
@property (nonatomic, strong, nullable) HBAudioPopoverViewController *audioPopoverController;

@property (nonatomic, strong) NSTextField *subtitlesSummaryLabel;
@property (nonatomic, strong) NSButton *subtitlesEditButton;
@property (nonatomic, strong, nullable) NSPopover *subtitlesPopover;
@property (nonatomic, strong, nullable) HBSubtitlesPopoverViewController *subtitlesPopoverController;

@property (nonatomic, strong) NSButton *webOptimizedCheckBox;
@property (nonatomic, strong) NSButton *moreButton;
@property (nonatomic, strong, nullable) NSPopover *morePopover;
@property (nonatomic, strong, nullable) HBMorePopoverViewController *morePopoverController;

@property (nonatomic, strong) HBPreviewView *previewView;
@property (nonatomic, strong) NSTextField *previewTimeLabel;

@property (nonatomic, strong) HBTimelineView *timelineView;
@property (nonatomic, strong) NSTextField *inField;
@property (nonatomic, strong) NSTextField *outField;
@property (nonatomic, strong) NSTextField *inTimeLabel;
@property (nonatomic, strong) NSTextField *outTimeLabel;
@property (nonatomic, strong) NSTextField *rangeDurationLabel;

@property (nonatomic, strong) NSButton *resetButton;

@property (nonatomic, strong, nullable) HBFramePreviewProvider *previewProvider;
@property (nonatomic, strong, nullable) HBEncodeSizeEstimator *sizeEstimator;
@property (nonatomic) NSInteger pendingPreviewFrame;

@end

@implementation HBVideoController

- (instancetype)init
{
    self = [super initWithNibName:nil bundle:nil];
    if (self)
    {
        // Observe the x264 slider granularity, to update the slider when the pref is changed.
        [[NSUserDefaultsController sharedUserDefaultsController] addObserver:self
                                                                  forKeyPath:@"values.HBx264CqSliderFractional"
                                                                     options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionInitial
                                                                     context:HBVideoControllerContext];

        // Observe the video properties to update the UI.
        [self addObserver:self forKeyPath:@"video.encoder" options:NSKeyValueObservingOptionInitial context:HBVideoControllerContext];
        [self addObserver:self forKeyPath:@"video.quality" options:NSKeyValueObservingOptionInitial context:HBVideoControllerContext];

        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(rangeDidChange:)
                                                   name:HBRangeChangedNotification
                                                 object:nil];
    }

    return self;
}

- (void)dealloc
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self];

    [self removeJobObservers];
    [self closePopovers];

    [self removeObserver:self forKeyPath:@"video.encoder" context:HBVideoControllerContext];
    [self removeObserver:self forKeyPath:@"video.quality" context:HBVideoControllerContext];
    [NSUserDefaultsController.sharedUserDefaultsController removeObserver:self forKeyPath:@"values.HBx264CqSliderFractional" context:HBVideoControllerContext];
    [NSNotificationCenter.defaultCenter removeObserver:self];

    [self.previewProvider invalidate];
    [self cancelSizeEstimate];
}

- (void)loadView
{
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 839, 404)];
    view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

    NSStackView *mainStack = [[NSStackView alloc] init];
    mainStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    mainStack.alignment = NSLayoutAttributeLeading;
    mainStack.spacing = 8;
    mainStack.translatesAutoresizingMaskIntoConstraints = NO;
    [view addSubview:mainStack];

    HBCardView *videoCard = [self buildVideoCard];
    HBCardView *previewCard = [self buildPreviewCard];
    HBCardView *timelineCard = [self buildTimelineCard];

    [previewCard setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationVertical];

    [mainStack addArrangedSubview:videoCard];
    [mainStack addArrangedSubview:previewCard];
    [mainStack addArrangedSubview:timelineCard];

    [NSLayoutConstraint activateConstraints:@[
        [mainStack.leadingAnchor constraintEqualToAnchor:view.leadingAnchor constant:16],
        [mainStack.trailingAnchor constraintEqualToAnchor:view.trailingAnchor constant:-16],
        [mainStack.topAnchor constraintEqualToAnchor:view.topAnchor constant:16],
        [mainStack.bottomAnchor constraintEqualToAnchor:view.bottomAnchor constant:-16],
        [videoCard.widthAnchor constraintEqualToAnchor:mainStack.widthAnchor],
        [previewCard.widthAnchor constraintEqualToAnchor:mainStack.widthAnchor],
        [timelineCard.widthAnchor constraintEqualToAnchor:mainStack.widthAnchor],
        [videoCard.heightAnchor constraintEqualToConstant:176],
        [previewCard.heightAnchor constraintGreaterThanOrEqualToConstant:96],
        [timelineCard.heightAnchor constraintEqualToConstant:116],
        [self.encoderPopUp.widthAnchor constraintGreaterThanOrEqualToConstant:240],
        [self.formatPopUp.widthAnchor constraintGreaterThanOrEqualToConstant:86],
        [self.qualitySlider.widthAnchor constraintGreaterThanOrEqualToConstant:300],
        [self.qualityValueLabel.widthAnchor constraintGreaterThanOrEqualToConstant:62],
        [self.qualityDescriptorLabel.widthAnchor constraintGreaterThanOrEqualToConstant:78],
        [self.timelineView.heightAnchor constraintEqualToConstant:66],
    ]];

    self.view = view;
    self.previewView.image = nil;

    [self setupQualitySlider];
    [self updateQualityValueLabel];
    [self updateRangeControls];
    [self updateTimelineFromRange];
    [self updatePreviewTimeLabel];
}

#pragma mark - UI construction

- (HBCardView *)buildVideoCard
{
    HBCardView *card = [[HBCardView alloc] initWithFrame:NSZeroRect];
    card.cornerRadius = 12;

    NSTextField *title = HBLabel(NSLocalizedString(@"ENCODE", @"Video card title"), 10, NSFontWeightSemibold);
    title.textColor = NSColor.secondaryLabelColor;

    self.sizeEstimateLabel = HBLabel(NSLocalizedString(@"Estimated size: —", @"Video -> Estimated size"), NSFont.smallSystemFontSize, NSFontWeightRegular);
    self.sizeEstimateLabel.textColor = NSColor.secondaryLabelColor;
    [self.sizeEstimateLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *headerRow = [NSStackView stackViewWithViews:@[title, HBSpacer(), self.sizeEstimateLabel]];
    headerRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    headerRow.alignment = NSLayoutAttributeCenterY;
    headerRow.spacing = 8;

    self.encoderPopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.encoderPopUp.controlSize = NSControlSizeRegular;
    self.encoderPopUp.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    self.encoderPopUp.target = self;
    self.encoderPopUp.action = @selector(encoderPopUpChanged:);
    [self.encoderPopUp setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.formatPopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.formatPopUp.controlSize = NSControlSizeSmall;
    self.formatPopUp.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    self.formatPopUp.target = self;
    self.formatPopUp.action = @selector(formatPopUpChanged:);
    [self.formatPopUp setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *encoderRow = [NSStackView stackViewWithViews:@[
        HBLabel(NSLocalizedString(@"Codec", @"Video -> Codec label"), 12, NSFontWeightMedium),
        self.encoderPopUp,
        HBLabel(NSLocalizedString(@"Format", @"Video -> Format label"), 12, NSFontWeightMedium),
        self.formatPopUp
    ]];
    encoderRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    encoderRow.alignment = NSLayoutAttributeCenterY;
    encoderRow.spacing = 10;

    self.qualitySlider = [[HBModernSlider alloc] initWithFrame:NSZeroRect];
    self.qualitySlider.controlSize = NSControlSizeSmall;
    self.qualitySlider.continuous = YES;
    [self.qualitySlider setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.qualitySlider.accessibilityLabel = NSLocalizedString(@"Quality", @"Video -> Quality slider");

    self.qualityValueLabel = HBNumberLabel(@"");
    self.qualityValueLabel.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightSemibold];

    self.qualityDescriptorLabel = HBLabel(@"", 10, NSFontWeightSemibold);
    [self.qualityDescriptorLabel setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *qualityRow = [NSStackView stackViewWithViews:@[HBLabel(NSLocalizedString(@"Quality", @"Video -> Quality label"), 12, NSFontWeightMedium), self.qualitySlider, self.qualityValueLabel, self.qualityDescriptorLabel]];
    qualityRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    qualityRow.alignment = NSLayoutAttributeCenterY;
    qualityRow.spacing = 10;

    self.audioSummaryLabel = HBLabel(@"", 11, NSFontWeightRegular);
    self.audioSummaryLabel.textColor = NSColor.secondaryLabelColor;
    self.audioSummaryLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.audioSummaryLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.audioEditButton = HBButton(NSLocalizedString(@"Edit", @"Audio summary edit button"), self, @selector(showAudioPopover:));
    [self.audioEditButton setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *audioRow = [NSStackView stackViewWithViews:@[
        HBLabel(NSLocalizedString(@"Audio", @"Video -> Audio label"), 12, NSFontWeightMedium),
        self.audioSummaryLabel,
        HBSpacer(),
        self.audioEditButton
    ]];
    audioRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    audioRow.alignment = NSLayoutAttributeCenterY;
    audioRow.spacing = 8;

    self.subtitlesSummaryLabel = HBLabel(@"", 11, NSFontWeightRegular);
    self.subtitlesSummaryLabel.textColor = NSColor.secondaryLabelColor;
    self.subtitlesSummaryLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.subtitlesSummaryLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.subtitlesEditButton = HBButton(NSLocalizedString(@"Edit", @"Subtitles summary edit button"), self, @selector(showSubtitlesPopover:));
    [self.subtitlesEditButton setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *subtitlesRow = [NSStackView stackViewWithViews:@[
        HBLabel(NSLocalizedString(@"Subtitles", @"Video -> Subtitles label"), 12, NSFontWeightMedium),
        self.subtitlesSummaryLabel,
        HBSpacer(),
        self.subtitlesEditButton
    ]];
    subtitlesRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    subtitlesRow.alignment = NSLayoutAttributeCenterY;
    subtitlesRow.spacing = 8;

    self.webOptimizedCheckBox = [NSButton checkboxWithTitle:NSLocalizedString(@"Web Optimized", @"Video -> Web optimized checkbox")
                                                     target:self
                                                     action:@selector(webOptimizedChanged:)];
    self.webOptimizedCheckBox.controlSize = NSControlSizeSmall;
    self.webOptimizedCheckBox.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    self.webOptimizedCheckBox.toolTip = NSLocalizedString(@"Move the movie index to the start of the file so it can begin playing before it is fully downloaded.",
                                                          @"Video -> Web optimized tooltip");

    self.moreButton = HBButton(NSLocalizedString(@"More…", @"Video -> More button"), self, @selector(showMorePopover:));
    [self.moreButton setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *footerRow = [NSStackView stackViewWithViews:@[
        self.webOptimizedCheckBox,
        HBSpacer(),
        self.moreButton
    ]];
    footerRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    footerRow.alignment = NSLayoutAttributeCenterY;
    footerRow.spacing = 8;

    NSStackView *content = [NSStackView stackViewWithViews:@[headerRow, encoderRow, qualityRow, audioRow, subtitlesRow, footerRow]];
    content.orientation = NSUserInterfaceLayoutOrientationVertical;
    content.alignment = NSLayoutAttributeLeading;
    content.spacing = 6;

    [card addSubview:content];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [content.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [content.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [content.topAnchor constraintEqualToAnchor:card.topAnchor constant:12],
        [content.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12],
        [headerRow.widthAnchor constraintEqualToAnchor:content.widthAnchor],
        [encoderRow.widthAnchor constraintEqualToAnchor:content.widthAnchor],
        [qualityRow.widthAnchor constraintEqualToAnchor:content.widthAnchor],
        [audioRow.widthAnchor constraintEqualToAnchor:content.widthAnchor],
        [subtitlesRow.widthAnchor constraintEqualToAnchor:content.widthAnchor],
        [footerRow.widthAnchor constraintEqualToAnchor:content.widthAnchor],
    ]];

    [self.qualitySlider bind:NSEnabledBinding
                    toObject:self
                 withKeyPath:@"video.isConstantQualitySupported"
                     options:nil];

    return card;
}

- (HBCardView *)buildPreviewCard
{
    HBCardView *card = [[HBCardView alloc] initWithFrame:NSZeroRect];
    card.cornerRadius = 12;
    card.cardBackgroundColor = NSColor.blackColor;
    card.cardBorderColor = [NSColor colorWithWhite:1 alpha:0.08];
    card.showsShadow = YES;

    self.previewView = [[HBPreviewView alloc] initWithFrame:NSZeroRect];
    self.previewView.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewView.showShadow = NO;
    self.previewView.showBorder = NO;
    self.previewView.fitToView = YES;
    self.previewView.wantsLayer = YES;
    self.previewView.layer.cornerRadius = 10;
    self.previewView.layer.masksToBounds = YES;

    [card addSubview:self.previewView];
    [NSLayoutConstraint activateConstraints:@[
        [self.previewView.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:3],
        [self.previewView.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-3],
        [self.previewView.topAnchor constraintEqualToAnchor:card.topAnchor constant:3],
        [self.previewView.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-3],
    ]];

    NSView *badge = [[NSView alloc] initWithFrame:NSZeroRect];
    badge.wantsLayer = YES;
    badge.layer.backgroundColor = [NSColor.blackColor colorWithAlphaComponent:0.62].CGColor;
    badge.layer.cornerRadius = 6;
    badge.translatesAutoresizingMaskIntoConstraints = NO;
    badge.layer.masksToBounds = YES;
    [card addSubview:badge];

    self.previewTimeLabel = HBNumberLabel(@"—");
    self.previewTimeLabel.textColor = NSColor.whiteColor;
    self.previewTimeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [badge addSubview:self.previewTimeLabel];

    [NSLayoutConstraint activateConstraints:@[
        [badge.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-12],
        [badge.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12],
        [self.previewTimeLabel.leadingAnchor constraintEqualToAnchor:badge.leadingAnchor constant:7],
        [self.previewTimeLabel.trailingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:-7],
        [self.previewTimeLabel.topAnchor constraintEqualToAnchor:badge.topAnchor constant:3],
        [self.previewTimeLabel.bottomAnchor constraintEqualToAnchor:badge.bottomAnchor constant:-3],
    ]];

    return card;
}

- (HBCardView *)buildTimelineCard
{
    HBCardView *card = [[HBCardView alloc] initWithFrame:NSZeroRect];
    card.cornerRadius = 12;

    self.timelineView = [[HBTimelineView alloc] initWithFrame:NSZeroRect];
    self.timelineView.translatesAutoresizingMaskIntoConstraints = NO;
    self.timelineView.delegate = self;

    self.inField = [self frameField];
    self.outField = [self frameField];
    self.inTimeLabel = HBNumberLabel(@"00:00:00");
    self.outTimeLabel = HBNumberLabel(@"00:00:00");
    self.rangeDurationLabel = HBNumberLabel(NSLocalizedString(@"Duration: 00:00:00", @"Video -> Range duration"));
    self.rangeDurationLabel.textColor = NSColor.secondaryLabelColor;

    self.resetButton = HBButton(NSLocalizedString(@"Reset", @"Video -> Reset range"), self, @selector(resetRange:));

    NSStackView *rangeRow = [NSStackView stackViewWithViews:@[
        HBLabel(NSLocalizedString(@"In", @"Video -> Range in label"), 11, NSFontWeightMedium),
        self.inField, self.inTimeLabel,
        HBLabel(NSLocalizedString(@"Out", @"Video -> Range out label"), 11, NSFontWeightMedium),
        self.outField, self.outTimeLabel,
        self.rangeDurationLabel, self.resetButton
    ]];
    rangeRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    rangeRow.alignment = NSLayoutAttributeCenterY;
    rangeRow.spacing = 7;

    NSStackView *content = [NSStackView stackViewWithViews:@[self.timelineView, rangeRow]];
    content.orientation = NSUserInterfaceLayoutOrientationVertical;
    content.alignment = NSLayoutAttributeLeading;
    content.spacing = 8;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:content];

    [NSLayoutConstraint activateConstraints:@[
        [content.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:12],
        [content.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-12],
        [content.topAnchor constraintEqualToAnchor:card.topAnchor constant:10],
        [content.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-10],
        [self.timelineView.widthAnchor constraintEqualToAnchor:content.widthAnchor],
        [rangeRow.widthAnchor constraintEqualToAnchor:content.widthAnchor],
        [self.inField.widthAnchor constraintEqualToConstant:54],
        [self.outField.widthAnchor constraintEqualToConstant:54],
    ]];

    return card;
}

- (NSTextField *)frameField
{
    NSTextField *field = [[NSTextField alloc] initWithFrame:NSZeroRect];
    field.controlSize = NSControlSizeSmall;
    field.alignment = NSTextAlignmentRight;
    field.font = [NSFont monospacedDigitSystemFontOfSize:NSFont.smallSystemFontSize weight:NSFontWeightRegular];
    field.delegate = self;
    field.target = self;
    field.action = @selector(rangeFieldChanged:);

    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    formatter.allowsFloats = NO;
    formatter.minimum = @0;
    formatter.maximum = @(INT_MAX);
    formatter.usesGroupingSeparator = NO;
    field.formatter = formatter;

    return field;
}

#pragma mark - KVO

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if (context == HBVideoControllerContext)
    {
        if ([keyPath isEqualToString:@"video.encoder"])
        {
            if (self.video.isConstantQualitySupported)
            {
                self.video.qualityType = HBVideoQualityTypeConstantQuality;
            }
            [self refreshVideoEncoderPopUp];
            [self setupQualitySlider];
            [self updateQualityValueLabel];
            [self scheduleSizeEstimate];
        }
        else if ([keyPath isEqualToString:@"video.quality"])
        {
            [self updateQualityValueLabel];
            [self scheduleSizeEstimate];
        }
        else if ([keyPath isEqualToString:@"values.HBx264CqSliderFractional"])
        {
            [self setupQualitySlider];
        }
    }
    else
    {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

#pragma mark - Video settings

- (void)setVideo:(HBVideo *)video
{
    _video = video;

    if (video && video.isConstantQualitySupported)
    {
        video.qualityType = HBVideoQualityTypeConstantQuality;
    }

    [self setupQualitySlider];
    [self updateQualityValueLabel];
    [self refreshVideoEncoderPopUp];
    [self scheduleSizeEstimate];
}

- (void)setJob:(HBJob *)job
{
    [self removeJobObservers];
    [self closePopovers];

    _job = job;
    [self addJobObservers];

    [self.previewProvider invalidate];
    self.previewProvider = nil;

    if (job)
    {
        [self convertRangeToFrames];
    }

    self.video = job.video;

    [self refreshFormatPopUp];
    [self refreshVideoEncoderPopUp];
    [self updateSummaries];
    [self updateRangeControls];
    [self updateTimelineFromRange];
    [self updatePreviewTimeLabel];

    self.formatPopUp.enabled = (job != nil);
    self.audioEditButton.enabled = (job != nil);
    self.subtitlesEditButton.enabled = (job != nil);
    self.moreButton.enabled = (job != nil);
    [self refreshWebOptimized];

    if (job == nil)
    {
        [self cancelSizeEstimate];
        self.generator = nil;
        self.sizeEstimateLabel.stringValue = NSLocalizedString(@"Estimated size: —", @"Video -> Estimated size");
        self.previewView.image = nil;
    }
    else
    {
        [self scheduleSizeEstimate];
        [self requestPreviewAtFrame:self.timelineView.previewFrame exact:YES];
    }
}

#pragma mark - Job notifications

- (void)addJobObservers
{
    if (self.job == nil)
    {
        return;
    }

    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(containerChanged:) name:HBContainerChangedNotification object:self.job];
    [center addObserver:self selector:@selector(audioEncoderChanged:) name:HBAudioEncoderChangedNotification object:self.job.audio];
}

- (void)removeJobObservers
{
    if (self.job == nil)
    {
        return;
    }

    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center removeObserver:self name:HBContainerChangedNotification object:self.job];
    [center removeObserver:self name:HBAudioEncoderChangedNotification object:self.job.audio];
}

- (void)containerChanged:(NSNotification *)notification
{
    [self refreshFormatPopUp];
    [self refreshVideoEncoderPopUp];
    [self refreshWebOptimized];
    [self updateSummaries];
    [self scheduleSizeEstimate];
}

- (void)audioEncoderChanged:(NSNotification *)notification
{
    [self updateAudioSummary];
    [self scheduleSizeEstimate];
}

#pragma mark - Format and encoder popups

- (void)refreshFormatPopUp
{
    if (self.job == nil)
    {
        [self.formatPopUp removeAllItems];
        self.formatPopUp.enabled = NO;
        return;
    }

    NSArray<NSString *> *titles = self.job.containers;
    if ([self.formatPopUp.itemTitles isEqualToArray:titles] == NO)
    {
        [self.formatPopUp removeAllItems];
        [self.formatPopUp addItemsWithTitles:titles];
    }

    NSString *name = [[HBContainerTransformer new] transformedValue:@(self.job.container)];
    if (name.length && [self.formatPopUp indexOfItemWithTitle:name] != -1)
    {
        [self.formatPopUp selectItemWithTitle:name];
    }
    else if (self.formatPopUp.numberOfItems > 0)
    {
        [self.formatPopUp selectItemAtIndex:0];
    }

    self.formatPopUp.enabled = (self.formatPopUp.numberOfItems > 0);
}

- (void)refreshVideoEncoderPopUp
{
    if (self.video == nil)
    {
        [self.encoderPopUp removeAllItems];
        self.encoderPopUp.enabled = NO;
        return;
    }

    NSArray<NSString *> *titles = self.video.encoders;
    if ([self.encoderPopUp.itemTitles isEqualToArray:titles] == NO)
    {
        [self.encoderPopUp removeAllItems];
        [self.encoderPopUp addItemsWithTitles:titles];
    }

    NSString *name = [[HBVideoEncoderTransformer new] transformedValue:@(self.video.encoder)];
    if (name.length && [self.encoderPopUp indexOfItemWithTitle:name] != -1)
    {
        [self.encoderPopUp selectItemWithTitle:name];
    }
    else if (self.encoderPopUp.numberOfItems > 0)
    {
        [self.encoderPopUp selectItemAtIndex:0];
    }

    self.encoderPopUp.enabled = (self.encoderPopUp.numberOfItems > 0);
}

- (IBAction)formatPopUpChanged:(id)sender
{
    if (self.job == nil)
    {
        return;
    }

    NSString *title = self.formatPopUp.titleOfSelectedItem;
    if (title == nil)
    {
        return;
    }

    NSNumber *container = [[HBContainerTransformer new] reverseTransformedValue:title];
    if (container != nil && container.intValue != self.job.container)
    {
        self.job.container = container.intValue;
    }

    [self refreshWebOptimized];
}

- (void)refreshWebOptimized
{
    BOOL mp4 = self.job != nil && (self.job.container & HB_MUX_MASK_MP4) != 0;

    self.webOptimizedCheckBox.enabled = mp4;
    self.webOptimizedCheckBox.state = (self.job != nil && self.job.optimize) ? NSControlStateValueOn : NSControlStateValueOff;
}

- (IBAction)webOptimizedChanged:(id)sender
{
    if (self.job == nil)
    {
        return;
    }

    self.job.optimize = self.webOptimizedCheckBox.state == NSControlStateValueOn;
}

- (IBAction)encoderPopUpChanged:(id)sender
{
    if (self.video == nil)
    {
        return;
    }

    NSString *title = self.encoderPopUp.titleOfSelectedItem;
    if (title == nil)
    {
        return;
    }

    int encoder = [[[HBVideoEncoderTransformer new] reverseTransformedValue:title] intValue];
    if (encoder != 0 && encoder != self.video.encoder)
    {
        self.video.encoder = encoder;
    }
}

- (void)setGenerator:(HBPreviewGenerator *)generator
{
    if (_generator == generator)
    {
        return;
    }

    _generator = generator;
    [self.previewProvider invalidate];
    self.previewProvider = nil;

    if (generator && self.job)
    {
        self.previewProvider = [[HBFramePreviewProvider alloc] initWithJob:self.job previewGenerator:generator];
        [self requestFilmstrip];
    }

    [self requestPreviewAtFrame:self.timelineView.previewFrame exact:YES];
}

- (void)setEstimatingSuspended:(BOOL)estimatingSuspended
{
    _estimatingSuspended = estimatingSuspended;

    if (estimatingSuspended)
    {
        [self cancelSizeEstimate];
        self.sizeEstimateLabel.stringValue = NSLocalizedString(@"Estimated size: paused", @"Video -> Estimated size paused");
    }
    else
    {
        [self scheduleSizeEstimate];
    }
}

#pragma mark - Quality

- (void)setupQualitySlider
{
    if (self.video == nil)
    {
        return;
    }

    int direction = 1;
    float minValue = 0, maxValue = 0, granularity = 0;
    [self.video qualityLimitsForEncoder:self.video.encoder low:&minValue high:&maxValue granularity:&granularity direction:&direction];

    if (maxValue <= minValue)
    {
        minValue = 0;
        maxValue = 1;
        granularity = 1;
    }

    self.qualityMinValue = minValue;
    self.qualityMaxValue = maxValue;
    self.qualityDirection = direction;

    if (granularity < 1.0f)
    {
        granularity = 1.0f / [NSUserDefaults.standardUserDefaults integerForKey:HBCqSliderFractional];
    }

    self.qualitySlider.minValue = minValue;
    self.qualitySlider.maxValue = maxValue;

    [self.qualitySlider unbind:NSValueBinding];
    HBQualityTransformer *transformer = [[HBQualityTransformer alloc] initWithReversedDirection:(direction != 0)
                                                                                          min:minValue
                                                                                          max:maxValue
                                                                                  granularity:granularity];
    [self.qualitySlider bind:NSValueBinding
                    toObject:self
                 withKeyPath:@"video.quality"
                     options:@{NSValueTransformerBindingOption: transformer}];

    NSMutableString *tooltip = [[NSMutableString alloc] init];
    [tooltip appendString:NSLocalizedString(@"Constant Quality varies bitrate to ensure visual quality remains relatively consistent throughout the video.\n\nDrag right for better quality, or left for a smaller file.", "Video -> Quality slider tooltip")];

    if (minValue != maxValue)
    {
        int defaultValue = self.video.defaultQualityValue;
        [tooltip appendString:@"\n\n"];
        [tooltip appendFormat:NSLocalizedString(@"Recommended values are %d-%d. Higher quality settings may produce extremely large files.", "Video -> Quality slider tooltip"),
         defaultValue - 2, defaultValue + 10];
    }

    self.qualitySlider.toolTip = [tooltip copy];
}

- (void)updateQualityValueLabel
{
    if (self.video)
    {
        self.qualityValueLabel.stringValue = [NSString stringWithFormat:@"%@ %.2f", self.video.constantQualityLabel, self.video.quality];

        double range = self.qualityMaxValue - self.qualityMinValue;
        double fraction = 0;
        if (range > 0)
        {
            if (self.qualityDirection != 0)
            {
                fraction = (self.qualityMaxValue - self.video.quality) / range;
            }
            else
            {
                fraction = (self.video.quality - self.qualityMinValue) / range;
            }
        }
        fraction = MAX(0, MIN(1, fraction));

        NSString *descriptor;
        if (fraction < 0.20)
        {
            descriptor = NSLocalizedString(@"Compact", @"Video -> Quality descriptor");
        }
        else if (fraction < 0.45)
        {
            descriptor = NSLocalizedString(@"Balanced", @"Video -> Quality descriptor");
        }
        else if (fraction < 0.75)
        {
            descriptor = NSLocalizedString(@"High", @"Video -> Quality descriptor");
        }
        else
        {
            descriptor = NSLocalizedString(@"Reference", @"Video -> Quality descriptor");
        }

        self.qualityDescriptorLabel.stringValue = descriptor;
        self.qualityDescriptorLabel.textColor = HBQualityColorForFraction(fraction);
        self.qualitySlider.accessibilityValueDescription = [NSString stringWithFormat:@"%@, %@", self.qualityValueLabel.stringValue, descriptor];
    }
    else
    {
        self.qualityValueLabel.stringValue = @"";
        self.qualityDescriptorLabel.stringValue = @"";
        self.qualityDescriptorLabel.textColor = NSColor.secondaryLabelColor;
        self.qualitySlider.accessibilityValueDescription = @"";
    }
}

#pragma mark - Range

- (void)convertRangeToFrames
{
    HBJob *job = self.job;
    if (job == nil)
    {
        return;
    }

    NSInteger maxFrame = MAX(0, job.title.frames - 1);
    double fps = job.title.fps > 0 ? job.title.fps : 30;

    if (job.range.type != HBRangeTypeFrames)
    {
        NSInteger start = (NSInteger)llround(job.range.startTimeSeconds * fps);
        NSInteger stop = (NSInteger)llround((job.range.startTimeSeconds + job.range.durationSeconds) * fps) - 1;
        start = MAX(0, MIN(start, maxFrame));
        stop = MAX(start, MIN(stop, maxFrame));
        job.range.type = HBRangeTypeFrames;
        job.range.frameStart = (int)start;
        job.range.frameStop = (int)stop;
    }
    else
    {
        job.range.frameStart = (int)MAX(0, MIN(job.range.frameStart, maxFrame));
        job.range.frameStop = (int)MAX(job.range.frameStart, MIN(job.range.frameStop, maxFrame));
    }
}

- (void)updateRangeControls
{
    BOOL enabled = self.job != nil;
    self.resetButton.enabled = enabled;
    self.inField.enabled = enabled;
    self.outField.enabled = enabled;
    self.timelineView.enabled = enabled;
}

- (void)updateTimelineFromRange
{
    if (self.job == nil)
    {
        self.timelineView.maxFrame = 1;
        self.timelineView.startFrame = 0;
        self.timelineView.stopFrame = 1;
        self.timelineView.previewFrame = 0;
        self.timelineView.framesPerSecond = 30;
        self.timelineView.thumbnails = nil;
        self.timelineView.chapterFrames = nil;
        self.inField.stringValue = @"0";
        self.outField.stringValue = @"0";
        self.inTimeLabel.stringValue = @"00:00:00";
        self.outTimeLabel.stringValue = @"00:00:00";
        self.rangeDurationLabel.stringValue = NSLocalizedString(@"Duration: 00:00:00", @"Video -> Range duration");
        return;
    }

    NSInteger maxFrame = MAX(0, self.job.title.frames - 1);
    self.timelineView.maxFrame = maxFrame;
    self.timelineView.framesPerSecond = self.job.title.fps > 0 ? self.job.title.fps : 30;
    self.timelineView.startFrame = self.job.range.frameStart;
    self.timelineView.stopFrame = self.job.range.frameStop;

    NSInteger preview = self.timelineView.previewFrame;
    if (preview < self.job.range.frameStart || preview > self.job.range.frameStop)
    {
        preview = self.job.range.frameStart;
    }
    self.timelineView.previewFrame = preview;

    NSMutableArray<NSNumber *> *chapterFrames = [NSMutableArray array];
    double fps = self.timelineView.framesPerSecond;
    for (HBChapter *chapter in self.job.title.chapters)
    {
        NSInteger frame = (NSInteger)llround(chapter.timestamp / 90000.0 * fps);
        if (frame > 0 && frame <= maxFrame)
        {
            [chapterFrames addObject:@(frame)];
        }
    }
    self.timelineView.chapterFrames = chapterFrames;

    [self updateRangeLabels];
    [self updatePreviewTimeLabel];
}

- (void)updateRangeLabels
{
    if (self.job == nil)
    {
        return;
    }

    self.inField.stringValue = [NSString stringWithFormat:@"%d", self.job.range.frameStart];
    self.outField.stringValue = [NSString stringWithFormat:@"%d", self.job.range.frameStop];

    double fps = self.timelineView.framesPerSecond;
    self.inTimeLabel.stringValue = HBTimeStringFromSeconds(self.job.range.frameStart / fps);
    self.outTimeLabel.stringValue = HBTimeStringFromSeconds(self.job.range.frameStop / fps);
    self.rangeDurationLabel.stringValue = [NSString stringWithFormat:NSLocalizedString(@"Duration: %@", @"Video -> Range duration"), self.job.range.duration];
}

- (void)applyRangeStart:(NSInteger)start stop:(NSInteger)stop
{
    if (self.job == nil)
    {
        return;
    }

    NSInteger maxFrame = self.timelineView.maxFrame;
    start = MAX(0, MIN(start, maxFrame));
    stop = MAX(start, MIN(stop, maxFrame));

    self.job.range.type = HBRangeTypeFrames;
    self.job.range.frameStart = (int)start;
    self.job.range.frameStop = (int)stop;

    self.timelineView.startFrame = start;
    self.timelineView.stopFrame = stop;

    if (self.timelineView.previewFrame < start || self.timelineView.previewFrame > stop)
    {
        self.timelineView.previewFrame = start;
    }

    [self updateRangeLabels];
    [self scheduleSizeEstimate];
}

- (IBAction)resetRange:(id)sender
{
    [self applyRangeStart:0 stop:self.timelineView.maxFrame];
    self.timelineView.previewFrame = 0;
    [self updatePreviewTimeLabel];
    [self requestPreviewAtFrame:0 exact:YES];
}

- (IBAction)rangeFieldChanged:(id)sender
{
    if (self.job == nil)
    {
        return;
    }

    NSInteger start = self.inField.integerValue;
    NSInteger stop = self.outField.integerValue;
    [self applyRangeStart:start stop:stop];
    [self updateTimelineFromRange];
    [self requestPreviewAtFrame:self.timelineView.previewFrame exact:YES];
}

- (void)controlTextDidEndEditing:(NSNotification *)obj
{
    [self rangeFieldChanged:obj.object];
}

- (void)rangeDidChange:(NSNotification *)notification
{
    [self updateTimelineFromRange];
    [self scheduleSizeEstimate];
}

#pragma mark - Timeline delegate

- (void)timelineViewDidChangeRange:(HBTimelineView *)timelineView
{
    [self applyRangeStart:timelineView.startFrame stop:timelineView.stopFrame];
}

- (void)timelineView:(HBTimelineView *)timelineView didRequestPreviewAtFrame:(NSInteger)frame
{
    [self updatePreviewTimeLabel];
    [self requestPreviewAtFrame:frame exact:NO];
}

- (void)timelineViewDidFinishScrubbing:(HBTimelineView *)timelineView
{
    [self requestPreviewAtFrame:timelineView.previewFrame exact:YES];
}

#pragma mark - Preview

- (void)requestPreviewAtFrame:(NSInteger)frame exact:(BOOL)exact
{
    if (self.previewProvider == nil)
    {
        return;
    }

    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(requestPendingPreview) object:nil];

    if (exact)
    {
        [self performPreviewRequestAtFrame:frame exact:YES];
    }
    else
    {
        self.pendingPreviewFrame = frame;
        [self performSelector:@selector(requestPendingPreview) withObject:nil afterDelay:0.06];
    }
}

- (void)requestPendingPreview
{
    [self performPreviewRequestAtFrame:self.pendingPreviewFrame exact:NO];
}

- (void)performPreviewRequestAtFrame:(NSInteger)frame exact:(BOOL)exact
{
    NSInteger requestedFrame = frame;
    __weak typeof(self) weakSelf = self;
    [self.previewProvider requestCGImageAtFrame:frame exact:exact completion:^(CGImageRef image) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf.timelineView.previewFrame != requestedFrame)
        {
            if (image)
            {
                CGImageRelease(image);
            }
            return;
        }

        if (image)
        {
            strongSelf.previewView.image = (__bridge id)image;
            CGImageRelease(image);
        }
        else
        {
            strongSelf.previewView.image = nil;
        }
    }];
}

- (void)requestFilmstrip
{
    if (self.previewProvider == nil || self.job == nil)
    {
        return;
    }

    NSInteger maxFrame = self.timelineView.maxFrame;
    NSMutableArray<NSNumber *> *frames = [NSMutableArray array];
    for (int i = 0; i < 8; i++)
    {
        NSInteger frame = maxFrame > 0 ? (NSInteger)llround(maxFrame * (i + 0.5) / 8.0) : 0;
        [frames addObject:@(frame)];
    }

    __weak typeof(self) weakSelf = self;
    [self.previewProvider requestThumbnailsAtFrames:frames completion:^(NSArray<NSImage *> *images) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil)
        {
            return;
        }
        strongSelf.timelineView.thumbnails = images;
    }];
}

- (void)updatePreviewTimeLabel
{
    double fps = self.timelineView.framesPerSecond > 0 ? self.timelineView.framesPerSecond : 30;
    double current = self.timelineView.previewFrame / fps;
    double total = self.timelineView.maxFrame / fps;
    self.previewTimeLabel.stringValue = [NSString stringWithFormat:@"%@ / %@", HBTimeStringFromSeconds(current), HBTimeStringFromSeconds(total)];
}

#pragma mark - Size estimation

- (void)scheduleSizeEstimate
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(startSizeEstimate) object:nil];

    [self.sizeEstimator cancel];
    self.sizeEstimator = nil;

    if (self.job == nil || self.estimatingSuspended)
    {
        return;
    }

    [self performSelector:@selector(startSizeEstimate) withObject:nil afterDelay:0.45];
}

- (void)startSizeEstimate
{
    if (self.job == nil || self.estimatingSuspended)
    {
        return;
    }

    [self cancelSizeEstimate];

    self.sizeEstimateLabel.stringValue = NSLocalizedString(@"Estimated size: estimating…", @"Video -> Estimating size");

    HBEncodeSizeEstimator *estimator = [[HBEncodeSizeEstimator alloc] initWithJob:self.job];
    self.sizeEstimator = estimator;

    __weak typeof(self) weakSelf = self;
    [estimator estimateWithCompletionHandler:^(unsigned long long bytes, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf.sizeEstimator != estimator)
        {
            return;
        }

        strongSelf.sizeEstimator = nil;

        if (error != nil || bytes == 0)
        {
            strongSelf.sizeEstimateLabel.stringValue = NSLocalizedString(@"Estimated size: —", @"Video -> Estimated size");
            strongSelf.sizeEstimateLabel.toolTip = error.localizedDescription;
            return;
        }

        NSByteCountFormatter *formatter = [[NSByteCountFormatter alloc] init];
        formatter.countStyle = NSByteCountFormatterCountStyleFile;
        formatter.allowedUnits = NSByteCountFormatterUseGB | NSByteCountFormatterUseMB;
        formatter.zeroPadsFractionDigits = NO;
        NSString *size = [formatter stringFromByteCount:(long long)bytes];

        strongSelf.sizeEstimateLabel.stringValue = [NSString stringWithFormat:NSLocalizedString(@"Estimated size: ~ %@", @"Video -> Estimated size value"), size];
        strongSelf.sizeEstimateLabel.toolTip = NSLocalizedString(@"Approximate size, based on a short sample encode with the current settings.", @"Video -> Estimated size tooltip");
    }];
}

- (void)cancelSizeEstimate
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(startSizeEstimate) object:nil];
    [self.sizeEstimator cancel];
    self.sizeEstimator = nil;
}

#pragma mark - Audio and subtitles summaries

- (void)updateSummaries
{
    [self updateAudioSummary];
    [self updateSubtitlesSummary];
}

- (void)updateAudioSummary
{
    self.audioSummaryLabel.stringValue = [self audioSummary];
}

- (void)updateSubtitlesSummary
{
    self.subtitlesSummaryLabel.stringValue = [self subtitlesSummary];
}

- (NSString *)audioSummary
{
    if (self.job == nil)
    {
        return @"—";
    }

    NSMutableArray<HBAudioTrack *> *tracks = [NSMutableArray array];
    for (HBAudioTrack *track in self.job.audio.tracks)
    {
        if (track.isEnabled)
        {
            [tracks addObject:track];
        }
    }

    if (tracks.count == 0)
    {
        return NSLocalizedString(@"None", @"Audio summary none");
    }

    HBAudioTrack *track = tracks.firstObject;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];

    NSString *encoder = [[HBEncoderTransformer new] transformedValue:@(track.encoder)];
    [parts addObject:encoder.length ? encoder : NSLocalizedString(@"Unknown", @"Audio summary unknown encoder")];

    if ((track.encoder & HB_ACODEC_PASS_FLAG) == 0)
    {
        NSString *mixdown = [[HBMixdownTransformer new] transformedValue:@(track.mixdown)];
        if (mixdown.length)
        {
            [parts addObject:mixdown];
        }

        if (track.bitRate > 0)
        {
            [parts addObject:[NSString stringWithFormat:@"%d kbps", track.bitRate]];
        }
        else if (track.quality >= 0)
        {
            [parts addObject:[NSString stringWithFormat:@"Q %.2f", track.quality]];
        }
    }

    NSString *summary = [parts componentsJoinedByString:@" "];

    if (tracks.count == 1)
    {
        summary = [summary stringByAppendingFormat:@" · %@ %lu",
                   NSLocalizedString(@"Track", @"Audio summary track label"),
                   (unsigned long)track.sourceTrackIdx];
    }
    else
    {
        summary = [summary stringByAppendingFormat:@" · %lu %@",
                   (unsigned long)tracks.count,
                   NSLocalizedString(@"tracks", @"Audio summary tracks label")];
    }

    return summary;
}

- (NSString *)subtitlesSummary
{
    if (self.job == nil)
    {
        return @"—";
    }

    NSMutableArray<HBSubtitlesTrack *> *tracks = [NSMutableArray array];
    for (HBSubtitlesTrack *track in self.job.subtitles.tracks)
    {
        if (track.isEnabled)
        {
            [tracks addObject:track];
        }
    }

    if (tracks.count == 0)
    {
        return NSLocalizedString(@"Off", @"Subtitles summary off");
    }

    HBSubtitlesTrack *track = tracks.firstObject;
    NSString *name = @"";
    if (track.sourceTrackIdx < self.job.subtitles.sourceTracks.count)
    {
        name = self.job.subtitles.sourceTracks[track.sourceTrackIdx].displayName;
    }

    if (track.sourceTrackIdx == 1)
    {
        name = NSLocalizedString(@"Foreign audio", @"Subtitles summary foreign audio");
    }

    if (track.burnedIn)
    {
        name = [name stringByAppendingFormat:@", %@", NSLocalizedString(@"burned in", @"Subtitles summary burned in")];
    }
    else if (track.forcedOnly)
    {
        name = [name stringByAppendingFormat:@", %@", NSLocalizedString(@"forced", @"Subtitles summary forced")];
    }

    if (tracks.count == 1)
    {
        return [name stringByAppendingFormat:@" · %@ %lu",
                NSLocalizedString(@"Track", @"Subtitles summary track label"),
                (unsigned long)track.sourceTrackIdx];
    }

    return [name stringByAppendingFormat:@" · +%lu", (unsigned long)(tracks.count - 1)];
}

#pragma mark - Popovers

- (void)closePopovers
{
    if (self.audioPopover.shown)
    {
        [self.audioPopover close];
    }
    self.audioPopover = nil;
    self.audioPopoverController = nil;

    if (self.subtitlesPopover.shown)
    {
        [self.subtitlesPopover close];
    }
    self.subtitlesPopover = nil;
    self.subtitlesPopoverController = nil;

    if (self.morePopover.shown)
    {
        [self.morePopover close];
    }
    self.morePopover = nil;
    self.morePopoverController = nil;
}

- (IBAction)showAudioPopover:(NSButton *)sender
{
    if (self.job == nil)
    {
        return;
    }

    if (self.audioPopover.shown)
    {
        [self.audioPopover close];
        return;
    }

    [self closePopovers];

    HBAudioPopoverViewController *controller = [[HBAudioPopoverViewController alloc] init];
    controller.audio = self.job.audio;

    __weak typeof(self) weakSelf = self;
    controller.onChange = ^{
        [weakSelf audioSettingsDidChange];
    };

    NSPopover *popover = [[NSPopover alloc] init];
    popover.contentViewController = controller;
    popover.behavior = NSPopoverBehaviorTransient;
    popover.delegate = self;

    self.audioPopoverController = controller;
    self.audioPopover = popover;

    [popover showRelativeToRect:sender.bounds ofView:sender preferredEdge:NSRectEdgeMinY];
}

- (IBAction)showSubtitlesPopover:(NSButton *)sender
{
    if (self.job == nil)
    {
        return;
    }

    if (self.subtitlesPopover.shown)
    {
        [self.subtitlesPopover close];
        return;
    }

    [self closePopovers];

    HBSubtitlesPopoverViewController *controller = [[HBSubtitlesPopoverViewController alloc] init];
    controller.subtitles = self.job.subtitles;

    __weak typeof(self) weakSelf = self;
    controller.onChange = ^{
        [weakSelf subtitlesSettingsDidChange];
    };

    NSPopover *popover = [[NSPopover alloc] init];
    popover.contentViewController = controller;
    popover.behavior = NSPopoverBehaviorTransient;
    popover.delegate = self;

    self.subtitlesPopoverController = controller;
    self.subtitlesPopover = popover;

    [popover showRelativeToRect:sender.bounds ofView:sender preferredEdge:NSRectEdgeMinY];
}

- (IBAction)showMorePopover:(NSButton *)sender
{
    if (self.job == nil)
    {
        return;
    }

    if (self.morePopover.shown)
    {
        [self.morePopover close];
        return;
    }

    [self closePopovers];

    HBMorePopoverViewController *controller = [[HBMorePopoverViewController alloc] init];
    controller.picture = self.job.picture;
    controller.filters = self.job.filters;

    __weak typeof(self) weakSelf = self;
    controller.onChange = ^{
        [weakSelf moreSettingsDidChange];
    };

    NSPopover *popover = [[NSPopover alloc] init];
    popover.contentViewController = controller;
    popover.behavior = NSPopoverBehaviorTransient;
    popover.delegate = self;

    self.morePopoverController = controller;
    self.morePopover = popover;

    [popover showRelativeToRect:sender.bounds ofView:sender preferredEdge:NSRectEdgeMinY];
}

- (void)audioSettingsDidChange
{
    [self updateAudioSummary];
    [self scheduleSizeEstimate];
}

- (void)subtitlesSettingsDidChange
{
    [self updateSubtitlesSummary];
    [self scheduleSizeEstimate];
}

- (void)moreSettingsDidChange
{
    [self scheduleSizeEstimate];
}

- (void)popoverDidClose:(NSNotification *)notification
{
    if (notification.object == self.audioPopover)
    {
        self.audioPopover = nil;
        self.audioPopoverController = nil;
    }
    else if (notification.object == self.subtitlesPopover)
    {
        self.subtitlesPopover = nil;
        self.subtitlesPopoverController = nil;
    }
    else if (notification.object == self.morePopover)
    {
        self.morePopover = nil;
        self.morePopoverController = nil;
    }
}

@end
