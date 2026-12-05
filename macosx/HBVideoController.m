/*  HBVideoController.m $

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import "HBVideoController.h"

#import "HBEncodeSizeEstimator.h"
#import "HBPreviewGenerator.h"
#import "HBPreviewViewController.h"
#import "HBPreferencesKeys.h"

@import HandBrakeKit;

static void *HBVideoControllerContext = &HBVideoControllerContext;
static void *HBVideoControllerRangeContext = &HBVideoControllerRangeContext;
static void *HBVideoControllerPreviewContext = &HBVideoControllerPreviewContext;

static NSString *HBTimeString(NSTimeInterval time)
{
    int total = MAX(0, (int)round(time));
    return [NSString stringWithFormat:@"%02d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60];
}

static NSTextField *HBLabel(NSString *title)
{
    NSTextField *label = [NSTextField labelWithString:title];
    label.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    label.controlSize = NSControlSizeSmall;
    [label setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
    return label;
}

static NSButton *HBButton(NSString *title, id target, SEL action)
{
    NSButton *button = [NSButton buttonWithTitle:title target:target action:action];
    button.controlSize = NSControlSizeSmall;
    button.bezelStyle = NSBezelStyleRounded;
    return button;
}

@interface HBVideoController ()

@property (nonatomic, strong) NSPopUpButton *encoderPopUp;
@property (nonatomic, strong) NSSlider *qualitySlider;
@property (nonatomic, strong) NSTextField *qualityValueLabel;
@property (nonatomic, strong) NSTextField *sizeEstimateLabel;

@property (nonatomic, strong) HBPreviewViewController *previewViewController;
@property (nonatomic, strong) NSSlider *previewPositionSlider;
@property (nonatomic, strong) NSTextField *previewTimeLabel;

@property (nonatomic, strong) NSTextField *rangeDurationLabel;
@property (nonatomic, strong) NSButton *setInButton;
@property (nonatomic, strong) NSButton *setOutButton;
@property (nonatomic, strong) NSButton *fullVideoButton;

@property (nonatomic, strong, nullable) HBEncodeSizeEstimator *sizeEstimator;

@end

@implementation HBVideoController

- (instancetype)init
{
    self = [super initWithNibName:nil bundle:nil];
    if (self)
    {
        _previewViewController = [[HBPreviewViewController alloc] init];

        // Observe the x264 slider granularity, to update the slider when the pref is changed.
        [[NSUserDefaultsController sharedUserDefaultsController] addObserver:self
                                                                  forKeyPath:@"values.HBx264CqSliderFractional"
                                                                     options:NSKeyValueObservingOptionNew | NSKeyValueObservingOptionInitial
                                                                     context:HBVideoControllerContext];

        // Observe the video properties to update the UI.
        [self addObserver:self forKeyPath:@"video.encoder" options:NSKeyValueObservingOptionInitial context:HBVideoControllerContext];
        [self addObserver:self forKeyPath:@"video.quality" options:NSKeyValueObservingOptionInitial context:HBVideoControllerContext];

        // Keep the preview slider in sync when the preview is changed with the mouse wheel or the HUD.
        [self.previewViewController addObserver:self
                                     forKeyPath:@"selectedIndex"
                                        options:NSKeyValueObservingOptionNew
                                        context:HBVideoControllerPreviewContext];

        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(rangeDidChange:)
                                                   name:HBRangeChangedNotification
                                                 object:nil];

        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(previewSettingsDidChange:)
                                                   name:HBPictureChangedNotification
                                                 object:nil];

        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(previewSettingsDidChange:)
                                                   name:HBFiltersChangedNotification
                                                 object:nil];
    }

    return self;
}

- (void)dealloc
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self];

    [self.previewViewController removeObserver:self forKeyPath:@"selectedIndex" context:HBVideoControllerPreviewContext];
    [self removeObserver:self forKeyPath:@"video.encoder" context:HBVideoControllerContext];
    [self removeObserver:self forKeyPath:@"video.quality" context:HBVideoControllerContext];
    [NSUserDefaultsController.sharedUserDefaultsController removeObserver:self forKeyPath:@"values.HBx264CqSliderFractional" context:HBVideoControllerContext];
    [NSNotificationCenter.defaultCenter removeObserver:self];

    if (self.job)
    {
        [self.job.range removeObserver:self forKeyPath:@"type" context:HBVideoControllerRangeContext];
        [self.job.range removeObserver:self forKeyPath:@"frameStart" context:HBVideoControllerRangeContext];
        [self.job.range removeObserver:self forKeyPath:@"frameStop" context:HBVideoControllerRangeContext];
    }

    [self cancelSizeEstimate];
}

- (void)loadView
{
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 839, 377)];
    view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

    self.encoderPopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.encoderPopUp.controlSize = NSControlSizeSmall;
    [self.encoderPopUp setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *encoderRow = [NSStackView stackViewWithViews:@[HBLabel(NSLocalizedString(@"Video Encoder:", @"Video -> Encoder label")), self.encoderPopUp]];
    encoderRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    encoderRow.alignment = NSLayoutAttributeCenterY;
    encoderRow.spacing = 8;

    self.qualitySlider = [[NSSlider alloc] initWithFrame:NSZeroRect];
    self.qualitySlider.controlSize = NSControlSizeSmall;
    self.qualitySlider.continuous = YES;
    [self.qualitySlider setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.qualitySlider.accessibilityLabel = NSLocalizedString(@"Quality", @"Video -> Quality slider");

    self.qualityValueLabel = HBLabel(@"");
    self.qualityValueLabel.font = [NSFont monospacedDigitSystemFontOfSize:NSFont.smallSystemFontSize weight:NSFontWeightRegular];

    NSStackView *qualityRow = [NSStackView stackViewWithViews:@[HBLabel(NSLocalizedString(@"Quality:", @"Video -> Quality label")), self.qualitySlider, self.qualityValueLabel]];
    qualityRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    qualityRow.alignment = NSLayoutAttributeCenterY;
    qualityRow.spacing = 8;

    self.sizeEstimateLabel = HBLabel(NSLocalizedString(@"Estimated size: —", @"Video -> Estimated size"));
    self.sizeEstimateLabel.textColor = NSColor.secondaryLabelColor;

    [self addChildViewController:self.previewViewController];
    self.previewViewController.view.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewViewController.view.wantsLayer = YES;

    self.previewPositionSlider = [[NSSlider alloc] initWithFrame:NSZeroRect];
    self.previewPositionSlider.controlSize = NSControlSizeSmall;
    self.previewPositionSlider.continuous = YES;
    self.previewPositionSlider.target = self;
    self.previewPositionSlider.action = @selector(previewPositionChanged:);
    [self.previewPositionSlider setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.previewPositionSlider.accessibilityLabel = NSLocalizedString(@"Preview position", @"Video -> Preview position slider");

    self.previewTimeLabel = HBLabel(@"—");
    self.previewTimeLabel.font = [NSFont monospacedDigitSystemFontOfSize:NSFont.smallSystemFontSize weight:NSFontWeightRegular];

    NSStackView *previewRow = [NSStackView stackViewWithViews:@[HBLabel(NSLocalizedString(@"Preview:", @"Video -> Preview label")), self.previewPositionSlider, self.previewTimeLabel]];
    previewRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    previewRow.alignment = NSLayoutAttributeCenterY;
    previewRow.spacing = 8;

    self.setInButton = HBButton(NSLocalizedString(@"Set In", @"Video -> Set range start"), self, @selector(setRangeStart:));
    self.setOutButton = HBButton(NSLocalizedString(@"Set Out", @"Video -> Set range end"), self, @selector(setRangeEnd:));
    self.fullVideoButton = HBButton(NSLocalizedString(@"Full Video", @"Video -> Reset range"), self, @selector(resetRange:));

    self.rangeDurationLabel = HBLabel(NSLocalizedString(@"Duration: —", @"Video -> Range duration"));
    self.rangeDurationLabel.font = [NSFont monospacedDigitSystemFontOfSize:NSFont.smallSystemFontSize weight:NSFontWeightRegular];

    NSStackView *rangeRow = [NSStackView stackViewWithViews:@[HBLabel(NSLocalizedString(@"Range:", @"Video -> Range label")),
                                                             self.setInButton, self.setOutButton, self.fullVideoButton,
                                                             self.rangeDurationLabel]];
    rangeRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    rangeRow.alignment = NSLayoutAttributeCenterY;
    rangeRow.spacing = 6;

    NSStackView *stack = [NSStackView stackViewWithViews:@[encoderRow, qualityRow, self.sizeEstimateLabel,
                                                           self.previewViewController.view, previewRow, rangeRow]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    [view addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:view.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:view.trailingAnchor constant:-20],
        [stack.topAnchor constraintEqualToAnchor:view.topAnchor constant:20],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:view.bottomAnchor constant:-20],
        [encoderRow.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [qualityRow.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [self.previewViewController.view.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [self.previewViewController.view.heightAnchor constraintEqualToConstant:170],
        [previewRow.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [rangeRow.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [self.encoderPopUp.widthAnchor constraintGreaterThanOrEqualToConstant:240],
        [self.qualitySlider.widthAnchor constraintGreaterThanOrEqualToConstant:240],
        [self.qualityValueLabel.widthAnchor constraintGreaterThanOrEqualToConstant:70],
        [self.previewPositionSlider.widthAnchor constraintGreaterThanOrEqualToConstant:240],
        [self.previewTimeLabel.widthAnchor constraintGreaterThanOrEqualToConstant:120],
    ]];

    [self.encoderPopUp bind:NSContentBinding
                   toObject:self
                withKeyPath:@"video.encoders"
                    options:nil];

    [self.encoderPopUp bind:NSSelectedValueBinding
                   toObject:self
                withKeyPath:@"video.encoder"
                    options:@{NSValueTransformerBindingOption: [HBVideoEncoderTransformer new]}];

    [self.qualitySlider bind:NSEnabledBinding
                    toObject:self
                 withKeyPath:@"video.isConstantQualitySupported"
                     options:nil];

    self.view = view;

    [self setupQualitySlider];
    [self updateQualityValueLabel];
    [self updateRangeDurationLabel];
    [self updateRangeControls];
    [self updatePreviewConfiguration];
}

- (void)setVideo:(HBVideo *)video
{
    _video = video;

    if (video && video.isConstantQualitySupported)
    {
        video.qualityType = HBVideoQualityTypeConstantQuality;
    }

    [self setupQualitySlider];
    [self updateQualityValueLabel];
    [self scheduleSizeEstimate];
}

- (void)setJob:(HBJob *)job
{
    if (self.job)
    {
        [self.job.range removeObserver:self forKeyPath:@"type" context:HBVideoControllerRangeContext];
        [self.job.range removeObserver:self forKeyPath:@"frameStart" context:HBVideoControllerRangeContext];
        [self.job.range removeObserver:self forKeyPath:@"frameStop" context:HBVideoControllerRangeContext];
    }

    _job = job;

    if (job)
    {
        [job.range addObserver:self forKeyPath:@"type" options:0 context:HBVideoControllerRangeContext];
        [job.range addObserver:self forKeyPath:@"frameStart" options:0 context:HBVideoControllerRangeContext];
        [job.range addObserver:self forKeyPath:@"frameStop" options:0 context:HBVideoControllerRangeContext];
    }

    self.video = job.video;

    [self updateRangeDurationLabel];
    [self updateRangeControls];

    if (job == nil)
    {
        [self cancelSizeEstimate];
        self.generator = nil;
        self.sizeEstimateLabel.stringValue = NSLocalizedString(@"Estimated size: —", @"Video -> Estimated size");
        [self updatePreviewConfiguration];
    }
    else
    {
        [self updatePreviewConfiguration];
        [self scheduleSizeEstimate];
    }
}

- (void)setGenerator:(HBPreviewGenerator *)generator
{
    if (_generator == generator)
    {
        return;
    }

    _generator = generator;
    self.previewViewController.generator = generator;

    [self updatePreviewConfiguration];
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
    else if (context == HBVideoControllerRangeContext)
    {
        if ([keyPath isEqualToString:@"type"] ||
            [keyPath isEqualToString:@"frameStart"] ||
            [keyPath isEqualToString:@"frameStop"])
        {
            [self updateRangeDurationLabel];
            [self scheduleSizeEstimate];
        }
    }
    else if (context == HBVideoControllerPreviewContext)
    {
        if ([keyPath isEqualToString:@"selectedIndex"])
        {
            NSInteger index = self.previewViewController.selectedIndex;
            self.previewPositionSlider.doubleValue = index;
            [self updatePreviewTimeLabel];
        }
    }
    else
    {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

#pragma mark - Quality

/*
 * Use this method to setup the quality slider for cq/rf values depending on
 * the video encoder selected.
 */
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

    if (granularity < 1.0f)
    {
        // Encoders that allow fractional CQ values often have a low granularity
        // which makes the slider hard to use, so use a value from preferences.
        granularity = 1.0f / [NSUserDefaults.standardUserDefaults integerForKey:HBCqSliderFractional];
    }

    self.qualitySlider.minValue = minValue;
    self.qualitySlider.maxValue = maxValue;

    // Replace the slider transformer with a new one,
    // configured with the new max/min/direction values.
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
    [tooltip appendString:NSLocalizedString(@"Constant Quality varies bitrate to ensure visual quality remains relatively consistent throughout the video.\n\nAdjust the quality slider to the right to increase quality or to the left to decrease quality, in small increments of plus or minus 1-2.", "Video -> Quality slider tooltip")];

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
        self.qualitySlider.accessibilityValueDescription = self.qualityValueLabel.stringValue;
    }
    else
    {
        self.qualityValueLabel.stringValue = @"";
        self.qualitySlider.accessibilityValueDescription = @"";
    }
}

#pragma mark - Preview

- (void)updatePreviewConfiguration
{
    NSUInteger count = self.generator.imagesCount;

    self.previewPositionSlider.minValue = 0;
    self.previewPositionSlider.maxValue = count > 1 ? count - 1 : 0;
    self.previewPositionSlider.enabled = count > 1;

    NSInteger index = 0;
    if (self.job && count > 0)
    {
        index = [self previewIndexForTime:self.job.range.startTimeSeconds];
    }

    self.previewViewController.selectedIndex = index;
    self.previewPositionSlider.doubleValue = index;
    [self.previewViewController update];
    [self updatePreviewTimeLabel];
}

- (IBAction)previewPositionChanged:(NSSlider *)sender
{
    self.previewViewController.selectedIndex = (NSInteger)round(sender.doubleValue);
    [self.previewViewController update];
    [self updatePreviewTimeLabel];
}

- (NSTimeInterval)titleDuration
{
    return self.job.title.duration;
}

- (NSTimeInterval)timeForPreviewIndex:(NSInteger)index
{
    NSUInteger count = self.generator.imagesCount;
    NSTimeInterval duration = self.titleDuration;

    if (count == 0 || duration <= 0)
    {
        return 0;
    }

    index = MAX(0, MIN(index, (NSInteger)count - 1));
    return ((index + 1.0) / (count + 1.0)) * duration;
}

- (NSInteger)previewIndexForTime:(NSTimeInterval)time
{
    NSUInteger count = self.generator.imagesCount;
    NSTimeInterval duration = self.titleDuration;

    if (count == 0 || duration <= 0)
    {
        return 0;
    }

    NSInteger index = lround((time / duration) * (count + 1.0) - 1.0);
    return MAX(0, MIN(index, (NSInteger)count - 1));
}

- (void)updatePreviewTimeLabel
{
    if (self.job == nil || self.generator == nil || self.generator.imagesCount == 0)
    {
        self.previewTimeLabel.stringValue = @"—";
        return;
    }

    NSTimeInterval current = [self timeForPreviewIndex:self.previewViewController.selectedIndex];
    NSTimeInterval duration = self.titleDuration;
    self.previewTimeLabel.stringValue = [NSString stringWithFormat:@"%@ / %@", HBTimeString(current), HBTimeString(duration)];
}

#pragma mark - Range

- (void)rangeDidChange:(NSNotification *)notification
{
    [self updateRangeDurationLabel];
    [self scheduleSizeEstimate];
}

- (void)previewSettingsDidChange:(NSNotification *)notification
{
    [self.previewViewController update];
}

- (void)updateRangeDurationLabel
{
    if (self.job)
    {
        self.rangeDurationLabel.stringValue = [NSString stringWithFormat:NSLocalizedString(@"Duration: %@", @"Video -> Range duration"), self.job.range.duration];
    }
    else
    {
        self.rangeDurationLabel.stringValue = NSLocalizedString(@"Duration: —", @"Video -> Range duration");
    }
}

- (void)updateRangeControls
{
    BOOL enabled = self.job != nil;
    self.setInButton.enabled = enabled;
    self.setOutButton.enabled = enabled;
    self.fullVideoButton.enabled = enabled;
}

- (IBAction)setRangeStart:(id)sender
{
    if (self.job == nil)
    {
        return;
    }

    int seconds = (int)round([self timeForPreviewIndex:self.previewViewController.selectedIndex]);
    self.job.range.type = HBRangeTypeSeconds;
    self.job.range.secondsStart = seconds;

    if (self.job.range.secondsStop <= seconds)
    {
        self.job.range.secondsStop = MIN(self.job.title.duration, seconds + 1);
    }

    [self updateRangeDurationLabel];
    [self scheduleSizeEstimate];
}

- (IBAction)setRangeEnd:(id)sender
{
    if (self.job == nil)
    {
        return;
    }

    int seconds = (int)round([self timeForPreviewIndex:self.previewViewController.selectedIndex]);
    self.job.range.type = HBRangeTypeSeconds;
    self.job.range.secondsStop = seconds;

    if (self.job.range.secondsStart >= seconds)
    {
        self.job.range.secondsStart = MAX(0, seconds - 1);
    }

    [self updateRangeDurationLabel];
    [self scheduleSizeEstimate];
}

- (IBAction)resetRange:(id)sender
{
    if (self.job == nil)
    {
        return;
    }

    self.job.range.type = HBRangeTypeSeconds;
    self.job.range.secondsStart = 0;
    self.job.range.secondsStop = self.job.title.duration;

    [self updateRangeDurationLabel];
    [self scheduleSizeEstimate];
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
        __strong typeof(self) self = weakSelf;
        if (self == nil || self.sizeEstimator != estimator)
        {
            return;
        }

        self.sizeEstimator = nil;

        if (error != nil || bytes == 0)
        {
            self.sizeEstimateLabel.stringValue = NSLocalizedString(@"Estimated size: —", @"Video -> Estimated size");
            self.sizeEstimateLabel.toolTip = error.localizedDescription;
            return;
        }

        NSByteCountFormatter *formatter = [[NSByteCountFormatter alloc] init];
        formatter.countStyle = NSByteCountFormatterCountStyleFile;
        formatter.allowedUnits = NSByteCountFormatterUseGB | NSByteCountFormatterUseMB;
        formatter.zeroPadsFractionDigits = NO;
        NSString *size = [formatter stringFromByteCount:(long long)bytes];

        self.sizeEstimateLabel.stringValue = [NSString stringWithFormat:NSLocalizedString(@"Estimated size: ~ %@", @"Video -> Estimated size value"), size];
        self.sizeEstimateLabel.toolTip = NSLocalizedString(@"Approximate size, based on a short sample encode with the current settings.", @"Video -> Estimated size tooltip");
    }];
}

- (void)cancelSizeEstimate
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(startSizeEstimate) object:nil];
    [self.sizeEstimator cancel];
    self.sizeEstimator = nil;
}

@end
