/*  HBAudioPopoverViewController.m

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import "HBAudioPopoverViewController.h"

@import HandBrakeKit;

#include "handbrake/handbrake.h"

@interface HBAudioPopoverViewController () <NSTextFieldDelegate>

@property (nonatomic, strong) NSPopUpButton *trackPopUp;
@property (nonatomic, strong) NSButton *addButton;
@property (nonatomic, strong) NSButton *removeButton;

@property (nonatomic, strong) NSTextField *emptyLabel;
@property (nonatomic, strong) NSPopUpButton *sourcePopUp;
@property (nonatomic, strong) NSPopUpButton *encoderPopUp;
@property (nonatomic, strong) NSPopUpButton *mixdownPopUp;
@property (nonatomic, strong) NSSegmentedControl *modeControl;
@property (nonatomic, strong) NSPopUpButton *bitratePopUp;
@property (nonatomic, strong) NSTextField *bitrateUnitLabel;
@property (nonatomic, strong) NSPopUpButton *qualityPopUp;
@property (nonatomic, strong) NSTextField *qualityUnitLabel;
@property (nonatomic, strong) NSTextField *passthruLabel;

@property (nonatomic, strong) NSStackView *modeRow;
@property (nonatomic, strong) NSStackView *bitrateRow;
@property (nonatomic, strong) NSStackView *qualityRow;
@property (nonatomic, strong) NSStackView *passthruRow;

@property (nonatomic) NSInteger selectedTrackIndex;
@property (nonatomic) BOOL reloading;

@end

@implementation HBAudioPopoverViewController

static NSTextField *HBAudioLabel(NSString *title, CGFloat size, NSFontWeight weight)
{
    NSTextField *label = [NSTextField labelWithString:title];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.controlSize = NSControlSizeSmall;
    [label setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
    return label;
}

static NSPopUpButton *HBAudioPopUp(void)
{
    NSPopUpButton *popUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    popUp.controlSize = NSControlSizeSmall;
    popUp.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    [popUp setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    return popUp;
}

static NSButton *HBAudioSmallButton(NSString *title, id target, SEL action)
{
    NSButton *button = [NSButton buttonWithTitle:title target:target action:action];
    button.controlSize = NSControlSizeSmall;
    button.bezelStyle = NSBezelStyleRounded;
    [button.widthAnchor constraintGreaterThanOrEqualToConstant:24].active = YES;
    return button;
}

- (instancetype)init
{
    self = [super initWithNibName:nil bundle:nil];
    if (self)
    {
        _selectedTrackIndex = -1;
    }
    return self;
}

- (void)setAudio:(HBAudio *)audio
{
    _audio = audio;

    if (self.isViewLoaded)
    {
        [self reloadUI];
    }
}

- (void)loadView
{
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 420, 210)];
    root.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

    NSStackView *stack = [[NSStackView alloc] init];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 8;
    stack.detachesHiddenViews = YES;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:stack];

    NSTextField *title = HBAudioLabel(NSLocalizedString(@"Audio", @"Audio popover title"), 13, NSFontWeightSemibold);

    self.trackPopUp = HBAudioPopUp();
    self.trackPopUp.target = self;
    self.trackPopUp.action = @selector(trackChanged:);
    [self.trackPopUp.widthAnchor constraintGreaterThanOrEqualToConstant:170].active = YES;

    self.addButton = HBAudioSmallButton(@"+", self, @selector(addTrack:));
    self.addButton.toolTip = NSLocalizedString(@"Add an audio track", @"Audio popover add button tooltip");
    self.removeButton = HBAudioSmallButton(@"−", self, @selector(removeTrack:));
    self.removeButton.toolTip = NSLocalizedString(@"Remove the selected audio track", @"Audio popover remove button tooltip");

    NSView *headerSpacer = [[NSView alloc] initWithFrame:NSZeroRect];
    [headerSpacer setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [headerSpacer setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *headerRow = [NSStackView stackViewWithViews:@[title, headerSpacer, self.trackPopUp, self.addButton, self.removeButton]];
    headerRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    headerRow.alignment = NSLayoutAttributeCenterY;
    headerRow.spacing = 7;
    [stack addArrangedSubview:headerRow];
    [headerRow.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;

    self.emptyLabel = HBAudioLabel(NSLocalizedString(@"No audio tracks in this source.", @"Audio popover empty label"), NSFont.smallSystemFontSize, NSFontWeightRegular);
    self.emptyLabel.textColor = NSColor.secondaryLabelColor;
    [stack addArrangedSubview:self.emptyLabel];

    self.sourcePopUp = HBAudioPopUp();
    self.sourcePopUp.target = self;
    self.sourcePopUp.action = @selector(sourceChanged:);
    [self rowWithTitle:NSLocalizedString(@"Source", @"Audio popover source label") control:self.sourcePopUp inStack:stack];

    self.encoderPopUp = HBAudioPopUp();
    self.encoderPopUp.target = self;
    self.encoderPopUp.action = @selector(encoderChanged:);
    [self rowWithTitle:NSLocalizedString(@"Encoder", @"Audio popover encoder label") control:self.encoderPopUp inStack:stack];

    self.mixdownPopUp = HBAudioPopUp();
    self.mixdownPopUp.target = self;
    self.mixdownPopUp.action = @selector(mixdownChanged:);
    [self rowWithTitle:NSLocalizedString(@"Mixdown", @"Audio popover mixdown label") control:self.mixdownPopUp inStack:stack];

    self.modeControl = [NSSegmentedControl segmentedControlWithLabels:@[NSLocalizedString(@"Bitrate", @"Audio popover bitrate mode"), NSLocalizedString(@"Quality", @"Audio popover quality mode")]
                                                        trackingMode:NSSegmentSwitchTrackingSelectOne
                                                              target:self
                                                              action:@selector(modeChanged:)];
    self.modeControl.controlSize = NSControlSizeSmall;
    self.modeRow = [self rowWithTitle:NSLocalizedString(@"Rate", @"Audio popover rate mode label") control:self.modeControl inStack:stack];
    [stack addArrangedSubview:self.modeRow];

    self.bitratePopUp = HBAudioPopUp();
    self.bitratePopUp.target = self;
    self.bitratePopUp.action = @selector(bitrateChanged:);
    [self.bitratePopUp.widthAnchor constraintGreaterThanOrEqualToConstant:110].active = YES;
    self.bitrateUnitLabel = HBAudioLabel(NSLocalizedString(@"kbps", @"Audio popover bitrate unit"), NSFont.smallSystemFontSize, NSFontWeightRegular);
    self.bitrateUnitLabel.textColor = NSColor.secondaryLabelColor;

    NSStackView *bitrateControls = [NSStackView stackViewWithViews:@[self.bitratePopUp, self.bitrateUnitLabel]];
    bitrateControls.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    bitrateControls.alignment = NSLayoutAttributeCenterY;
    bitrateControls.spacing = 6;
    self.bitrateRow = [self rowWithTitle:NSLocalizedString(@"Bitrate", @"Audio popover bitrate label") control:bitrateControls inStack:stack];
    [stack addArrangedSubview:self.bitrateRow];

    self.qualityPopUp = HBAudioPopUp();
    self.qualityPopUp.target = self;
    self.qualityPopUp.action = @selector(qualityChanged:);
    [self.qualityPopUp.widthAnchor constraintGreaterThanOrEqualToConstant:110].active = YES;
    self.qualityUnitLabel = HBAudioLabel(NSLocalizedString(@"quality", @"Audio popover quality unit"), NSFont.smallSystemFontSize, NSFontWeightRegular);
    self.qualityUnitLabel.textColor = NSColor.secondaryLabelColor;

    NSStackView *qualityControls = [NSStackView stackViewWithViews:@[self.qualityPopUp, self.qualityUnitLabel]];
    qualityControls.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    qualityControls.alignment = NSLayoutAttributeCenterY;
    qualityControls.spacing = 6;
    self.qualityRow = [self rowWithTitle:NSLocalizedString(@"Quality", @"Audio popover quality label") control:qualityControls inStack:stack];
    [stack addArrangedSubview:self.qualityRow];

    self.passthruLabel = HBAudioLabel(NSLocalizedString(@"Passthrough — encoded by the source track.", @"Audio popover passthrough label"), NSFont.smallSystemFontSize, NSFontWeightRegular);
    self.passthruLabel.textColor = NSColor.secondaryLabelColor;
    self.passthruRow = [self rowWithTitle:@"" control:self.passthruLabel inStack:stack];
    [stack addArrangedSubview:self.passthruRow];

    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:14],
        [stack.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-14],
        [stack.topAnchor constraintEqualToAnchor:root.topAnchor constant:14],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:root.bottomAnchor constant:-14],
    ]];

    self.view = root;
    self.preferredContentSize = NSMakeSize(420, 210);

    [self reloadUI];
}

- (NSStackView *)rowWithTitle:(NSString *)title control:(NSView *)control inStack:(NSStackView *)stack
{
    NSTextField *label = HBAudioLabel(title, NSFont.smallSystemFontSize, NSFontWeightRegular);
    label.textColor = NSColor.secondaryLabelColor;
    [label.widthAnchor constraintEqualToConstant:68].active = YES;

    NSStackView *row = [NSStackView stackViewWithViews:@[label, control]];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.alignment = NSLayoutAttributeCenterY;
    row.spacing = 8;
    [control setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [stack addArrangedSubview:row];
    [row.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
    return row;
}

- (void)viewWillAppear
{
    [super viewWillAppear];
    [self reloadUI];
}

#pragma mark - Model helpers

- (NSArray<NSNumber *> *)enabledTrackIndexes
{
    NSMutableArray<NSNumber *> *indexes = [NSMutableArray array];

    for (NSUInteger idx = 0; idx < self.audio.tracks.count; idx++)
    {
        if (self.audio.tracks[idx].isEnabled)
        {
            [indexes addObject:@(idx)];
        }
    }

    return indexes;
}

- (NSInteger)normalizedSelectedTrackIndex
{
    if (self.audio == nil)
    {
        return -1;
    }

    if (self.selectedTrackIndex >= 0 &&
        self.selectedTrackIndex < (NSInteger)self.audio.tracks.count &&
        self.audio.tracks[self.selectedTrackIndex].isEnabled)
    {
        return self.selectedTrackIndex;
    }

    for (NSUInteger idx = 0; idx < self.audio.tracks.count; idx++)
    {
        if (self.audio.tracks[idx].isEnabled)
        {
            return (NSInteger)idx;
        }
    }

    return -1;
}

- (nullable HBAudioTrack *)selectedTrack
{
    NSInteger idx = [self normalizedSelectedTrackIndex];
    return idx >= 0 ? self.audio.tracks[idx] : nil;
}

- (BOOL)hasUnusedSourceTrack
{
    if (self.audio == nil)
    {
        return NO;
    }

    NSMutableIndexSet *used = [NSMutableIndexSet indexSet];
    for (HBAudioTrack *track in self.audio.tracks)
    {
        if (track.isEnabled)
        {
            [used addIndex:track.sourceTrackIdx];
        }
    }

    for (NSUInteger idx = 1; idx < self.audio.sourceTracks.count; idx++)
    {
        if (![used containsIndex:idx])
        {
            return YES;
        }
    }

    return NO;
}

- (NSArray<NSString *> *)sourceTrackNames
{
    NSMutableArray<NSString *> *names = [NSMutableArray array];

    for (HBTitleAudioTrack *track in self.audio.sourceTracks)
    {
        if (track.title.length)
        {
            [names addObject:[NSString stringWithFormat:@"%@ - %@", track.displayName, track.title]];
        }
        else
        {
            [names addObject:track.displayName];
        }
    }

    return names;
}

- (void)selectItemWithRepresentedObject:(id)representedObject inPopUp:(NSPopUpButton *)popUp
{
    for (NSMenuItem *item in popUp.itemArray)
    {
        if (item.representedObject != nil && [item.representedObject isEqual:representedObject])
        {
            [popUp selectItem:item];
            return;
        }
    }

    if (popUp.numberOfItems > 0)
    {
        [popUp selectItemAtIndex:0];
    }
}

#pragma mark - UI

- (void)reloadUI
{
    if (self.reloading || self.isViewLoaded == NO)
    {
        return;
    }

    self.reloading = YES;

    NSArray<NSNumber *> *indexes = [self enabledTrackIndexes];
    NSInteger selectedIndex = [self normalizedSelectedTrackIndex];

    [self.trackPopUp removeAllItems];
    for (NSUInteger position = 0; position < indexes.count; position++)
    {
        HBAudioTrack *track = self.audio.tracks[indexes[position].unsignedIntegerValue];
        NSString *sourceName = @"";
        if (track.sourceTrackIdx < self.audio.sourceTracks.count)
        {
            sourceName = self.audio.sourceTracks[track.sourceTrackIdx].displayName;
        }

        NSString *title = [NSString stringWithFormat:NSLocalizedString(@"Track %lu — %@", @"Audio popover track title"),
                           (unsigned long)(position + 1), sourceName];
        [self.trackPopUp addItemWithTitle:title];
    }

    if (indexes.count == 0)
    {
        [self.trackPopUp addItemWithTitle:NSLocalizedString(@"No audio tracks", @"Audio popover no track item")];
        self.trackPopUp.enabled = NO;
    }
    else
    {
        self.trackPopUp.enabled = YES;
        NSUInteger position = [indexes indexOfObject:@(selectedIndex)];
        if (position != NSNotFound)
        {
            [self.trackPopUp selectItemAtIndex:position];
        }
    }

    self.emptyLabel.hidden = (indexes.count != 0);
    self.addButton.enabled = [self hasUnusedSourceTrack];
    self.removeButton.enabled = (selectedIndex >= 0);

    HBAudioTrack *track = selectedIndex >= 0 ? self.audio.tracks[selectedIndex] : nil;
    BOOL hasTrack = track != nil;

    self.sourcePopUp.enabled = hasTrack;
    self.encoderPopUp.enabled = hasTrack;
    self.mixdownPopUp.enabled = hasTrack;

    if (hasTrack == NO)
    {
        [self.sourcePopUp removeAllItems];
        [self.encoderPopUp removeAllItems];
        [self.mixdownPopUp removeAllItems];
        [self.bitratePopUp removeAllItems];
        [self.qualityPopUp removeAllItems];

        self.modeRow.hidden = YES;
        self.bitrateRow.hidden = YES;
        self.qualityRow.hidden = YES;
        self.passthruRow.hidden = YES;

        self.reloading = NO;
        return;
    }

    // Source
    [self.sourcePopUp removeAllItems];
    [self.sourcePopUp addItemsWithTitles:[self sourceTrackNames]];
    if (track.sourceTrackIdx < self.sourcePopUp.numberOfItems)
    {
        [self.sourcePopUp selectItemAtIndex:track.sourceTrackIdx];
    }

    // Encoder
    [self.encoderPopUp removeAllItems];
    [self.encoderPopUp addItemsWithTitles:track.encoders];
    NSString *encoderName = [[HBEncoderTransformer new] transformedValue:@(track.encoder)];
    if (encoderName != nil && [self.encoderPopUp indexOfItemWithTitle:encoderName] != -1)
    {
        [self.encoderPopUp selectItemWithTitle:encoderName];
    }
    else if (self.encoderPopUp.numberOfItems > 0)
    {
        [self.encoderPopUp selectItemAtIndex:0];
    }
    self.encoderPopUp.enabled = (self.encoderPopUp.numberOfItems > 0);

    // Mixdown
    [self.mixdownPopUp removeAllItems];
    NSArray<NSString *> *mixdowns = [[HBMixdownsTransformer new] transformedValue:track.mixdowns];
    [self.mixdownPopUp addItemsWithTitles:mixdowns];
    NSString *mixdownName = [[HBMixdownTransformer new] transformedValue:@(track.mixdown)];
    if (mixdownName != nil && [self.mixdownPopUp indexOfItemWithTitle:mixdownName] != -1)
    {
        [self.mixdownPopUp selectItemWithTitle:mixdownName];
    }
    else if (self.mixdownPopUp.numberOfItems > 0)
    {
        [self.mixdownPopUp selectItemAtIndex:0];
    }

    BOOL isPassthru = (track.encoder & HB_ACODEC_PASS_FLAG) != 0;
    self.mixdownPopUp.enabled = !isPassthru && self.mixdownPopUp.numberOfItems > 0;

    // Bitrate / quality
    NSArray<NSNumber *> *bitRates = track.bitRates;
    NSArray<NSNumber *> *qualities = track.qualities;
    BOOL hasBitrate = bitRates.count > 0;
    BOOL hasQuality = qualities.count > 0;
    BOOL qualityMode = (track.mode == HBAudioEncoderModeQuality);

    self.modeRow.hidden = !(hasBitrate && hasQuality);
    self.modeControl.enabled = hasBitrate && hasQuality;
    if (hasBitrate && hasQuality)
    {
        self.modeControl.selectedSegment = qualityMode ? 1 : 0;
    }

    self.bitrateRow.hidden = !hasBitrate || (hasQuality && qualityMode);
    self.qualityRow.hidden = !hasQuality || (hasBitrate && !qualityMode);
    self.passthruRow.hidden = hasBitrate || hasQuality;

    [self.bitratePopUp removeAllItems];
    if (hasBitrate)
    {
        BOOL foundCurrent = NO;
        for (NSNumber *rate in bitRates)
        {
            [self.bitratePopUp addItemWithTitle:[NSString stringWithFormat:@"%d", rate.intValue]];
            self.bitratePopUp.lastItem.representedObject = rate;
            if (track.bitRate == rate.intValue)
            {
                foundCurrent = YES;
            }
        }

        if (!foundCurrent && track.bitRate > 0)
        {
            [self.bitratePopUp addItemWithTitle:[NSString stringWithFormat:@"%d", track.bitRate]];
            self.bitratePopUp.lastItem.representedObject = @(track.bitRate);
        }

        [self selectItemWithRepresentedObject:@(track.bitRate) inPopUp:self.bitratePopUp];
        self.bitratePopUp.enabled = YES;
    }
    else
    {
        self.bitratePopUp.enabled = NO;
    }

    [self.qualityPopUp removeAllItems];
    if (hasQuality)
    {
        BOOL foundCurrent = NO;
        for (NSNumber *quality in qualities)
        {
            [self.qualityPopUp addItemWithTitle:[NSString stringWithFormat:@"%.2f", quality.doubleValue]];
            self.qualityPopUp.lastItem.representedObject = quality;
            if (fabs(track.quality - quality.doubleValue) < 0.001)
            {
                foundCurrent = YES;
            }
        }

        if (!foundCurrent && track.quality >= 0)
        {
            [self.qualityPopUp addItemWithTitle:[NSString stringWithFormat:@"%.2f", track.quality]];
            self.qualityPopUp.lastItem.representedObject = @(track.quality);
        }

        [self selectItemWithRepresentedObject:@(track.quality) inPopUp:self.qualityPopUp];
        self.qualityPopUp.enabled = YES;
    }
    else
    {
        self.qualityPopUp.enabled = NO;
    }

    self.reloading = NO;
}

- (void)notifyChange
{
    if (self.onChange)
    {
        self.onChange();
    }
}

#pragma mark - Actions

- (IBAction)trackChanged:(id)sender
{
    NSArray<NSNumber *> *indexes = [self enabledTrackIndexes];
    NSInteger position = self.trackPopUp.indexOfSelectedItem;

    if (position >= 0 && position < (NSInteger)indexes.count)
    {
        self.selectedTrackIndex = indexes[position].integerValue;
    }

    [self reloadUI];
}

- (IBAction)addTrack:(id)sender
{
    if (self.audio == nil)
    {
        return;
    }

    NSMutableIndexSet *used = [NSMutableIndexSet indexSet];
    for (HBAudioTrack *track in self.audio.tracks)
    {
        if (track.isEnabled)
        {
            [used addIndex:track.sourceTrackIdx];
        }
    }

    for (NSUInteger idx = 1; idx < self.audio.sourceTracks.count; idx++)
    {
        if (![used containsIndex:idx])
        {
            HBAudioTrack *track = [self.audio addTrackForSourceTrackAtIndex:idx];
            if (track)
            {
                self.selectedTrackIndex = (NSInteger)[self.audio.tracks indexOfObject:track];
            }
            break;
        }
    }

    [self reloadUI];
    [self notifyChange];
}

- (IBAction)removeTrack:(id)sender
{
    HBAudioTrack *track = [self selectedTrack];
    if (track == nil)
    {
        return;
    }

    NSUInteger index = [self.audio.tracks indexOfObject:track];
    if (index != NSNotFound)
    {
        [self.audio removeObjectFromTracksAtIndex:index];
    }

    if ([self enabledTrackIndexes].count == 0)
    {
        [self.audio removeAll];
    }

    self.selectedTrackIndex = -1;
    [self reloadUI];
    [self notifyChange];
}

- (IBAction)sourceChanged:(id)sender
{
    HBAudioTrack *track = [self selectedTrack];
    NSInteger index = self.sourcePopUp.indexOfSelectedItem;

    if (track == nil || index < 0)
    {
        return;
    }

    track.sourceTrackIdx = (NSUInteger)index;

    if (track.sourceTrackIdx == 0)
    {
        self.selectedTrackIndex = -1;
    }

    [self reloadUI];
    [self notifyChange];
}

- (IBAction)encoderChanged:(id)sender
{
    HBAudioTrack *track = [self selectedTrack];
    NSString *title = self.encoderPopUp.titleOfSelectedItem;

    if (track == nil || title == nil)
    {
        return;
    }

    int encoder = [[[HBEncoderTransformer new] reverseTransformedValue:title] intValue];
    if (encoder != 0)
    {
        track.encoder = encoder;
    }

    [self reloadUI];
    [self notifyChange];
}

- (IBAction)mixdownChanged:(id)sender
{
    HBAudioTrack *track = [self selectedTrack];
    NSString *title = self.mixdownPopUp.titleOfSelectedItem;

    if (track == nil || title == nil)
    {
        return;
    }

    NSNumber *mixdown = [[HBMixdownTransformer new] reverseTransformedValue:title];
    if (mixdown != nil)
    {
        track.mixdown = mixdown.intValue;
    }

    [self reloadUI];
    [self notifyChange];
}

- (IBAction)modeChanged:(id)sender
{
    HBAudioTrack *track = [self selectedTrack];
    if (track == nil)
    {
        return;
    }

    BOOL qualityMode = self.modeControl.selectedSegment == 1;

    if (qualityMode)
    {
        double quality = track.quality;
        if (quality < 0)
        {
            quality = hb_audio_quality_get_default(track.encoder);
        }
        track.quality = quality;
    }
    else
    {
        int bitRate = track.bitRate;
        if (bitRate <= 0)
        {
            NSArray<NSNumber *> *bitRates = track.bitRates;
            if (bitRates.count > 0)
            {
                bitRate = bitRates[bitRates.count / 2].intValue;
            }
        }
        track.bitRate = bitRate;
    }

    [self reloadUI];
    [self notifyChange];
}

- (IBAction)bitrateChanged:(id)sender
{
    HBAudioTrack *track = [self selectedTrack];
    NSNumber *rate = self.bitratePopUp.selectedItem.representedObject;

    if (track != nil && rate != nil)
    {
        track.bitRate = rate.intValue;
    }

    [self reloadUI];
    [self notifyChange];
}

- (IBAction)qualityChanged:(id)sender
{
    HBAudioTrack *track = [self selectedTrack];
    NSNumber *quality = self.qualityPopUp.selectedItem.representedObject;

    if (track != nil && quality != nil)
    {
        track.quality = quality.doubleValue;
    }

    [self reloadUI];
    [self notifyChange];
}

@end
