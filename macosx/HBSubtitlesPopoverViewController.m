/*  HBSubtitlesPopoverViewController.m

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import "HBSubtitlesPopoverViewController.h"

@import HandBrakeKit;

#include "handbrake/handbrake.h"

@interface HBSubtitlesPopoverViewController ()

@property (nonatomic, strong) NSPopUpButton *trackPopUp;
@property (nonatomic, strong) NSButton *addButton;
@property (nonatomic, strong) NSButton *removeButton;
@property (nonatomic, strong) NSButton *importButton;

@property (nonatomic, strong) NSTextField *emptyLabel;
@property (nonatomic, strong) NSPopUpButton *sourcePopUp;
@property (nonatomic, strong) NSButton *burnCheck;
@property (nonatomic, strong) NSButton *forcedCheck;
@property (nonatomic, strong) NSButton *defaultCheck;
@property (nonatomic, strong) NSTextField *trackInfoLabel;

@property (nonatomic) NSInteger selectedTrackIndex;
@property (nonatomic, strong) NSMutableArray<HBSecurityAccessToken *> *fileTokens;
@property (nonatomic) BOOL reloading;

@end

@implementation HBSubtitlesPopoverViewController

static NSTextField *HBSubtitleLabel(NSString *title, CGFloat size, NSFontWeight weight)
{
    NSTextField *label = [NSTextField labelWithString:title];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.controlSize = NSControlSizeSmall;
    [label setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
    return label;
}

static NSPopUpButton *HBSubtitlePopUp(void)
{
    NSPopUpButton *popUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    popUp.controlSize = NSControlSizeSmall;
    popUp.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    [popUp setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    return popUp;
}

static NSButton *HBSubtitleSmallButton(NSString *title, id target, SEL action)
{
    NSButton *button = [NSButton buttonWithTitle:title target:target action:action];
    button.controlSize = NSControlSizeSmall;
    button.bezelStyle = NSBezelStyleRounded;
    [button.widthAnchor constraintGreaterThanOrEqualToConstant:24].active = YES;
    return button;
}

static NSButton *HBSubtitleCheckBox(NSString *title, id target, SEL action)
{
    NSButton *button = [NSButton checkboxWithTitle:title target:target action:action];
    button.controlSize = NSControlSizeSmall;
    button.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    return button;
}

- (instancetype)init
{
    self = [super initWithNibName:nil bundle:nil];
    if (self)
    {
        _selectedTrackIndex = -1;
        _fileTokens = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)setSubtitles:(HBSubtitles *)subtitles
{
    _subtitles = subtitles;

    if (self.isViewLoaded)
    {
        [self reloadUI];
    }
}

- (void)loadView
{
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 430, 170)];
    root.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

    NSStackView *stack = [[NSStackView alloc] init];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 8;
    stack.detachesHiddenViews = YES;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:stack];

    NSTextField *title = HBSubtitleLabel(NSLocalizedString(@"Subtitles", @"Subtitles popover title"), 13, NSFontWeightSemibold);

    self.trackPopUp = HBSubtitlePopUp();
    self.trackPopUp.target = self;
    self.trackPopUp.action = @selector(trackChanged:);
    [self.trackPopUp.widthAnchor constraintGreaterThanOrEqualToConstant:155].active = YES;

    self.addButton = HBSubtitleSmallButton(@"+", self, @selector(addTrack:));
    self.addButton.toolTip = NSLocalizedString(@"Add a subtitle track", @"Subtitles popover add button tooltip");
    self.removeButton = HBSubtitleSmallButton(@"−", self, @selector(removeTrack:));
    self.removeButton.toolTip = NSLocalizedString(@"Remove the selected subtitle track", @"Subtitles popover remove button tooltip");
    self.importButton = HBSubtitleSmallButton(NSLocalizedString(@"Import…", @"Subtitles popover import button"), self, @selector(importSubtitles:));
    self.importButton.toolTip = NSLocalizedString(@"Import an external subtitle file", @"Subtitles popover import button tooltip");

    NSView *headerSpacer = [[NSView alloc] initWithFrame:NSZeroRect];
    [headerSpacer setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [headerSpacer setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *headerRow = [NSStackView stackViewWithViews:@[title, headerSpacer, self.trackPopUp, self.addButton, self.removeButton, self.importButton]];
    headerRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    headerRow.alignment = NSLayoutAttributeCenterY;
    headerRow.spacing = 7;
    [stack addArrangedSubview:headerRow];
    [headerRow.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;

    self.emptyLabel = HBSubtitleLabel(NSLocalizedString(@"Subtitles are off.", @"Subtitles popover empty label"), NSFont.smallSystemFontSize, NSFontWeightRegular);
    self.emptyLabel.textColor = NSColor.secondaryLabelColor;
    [stack addArrangedSubview:self.emptyLabel];

    self.sourcePopUp = HBSubtitlePopUp();
    self.sourcePopUp.target = self;
    self.sourcePopUp.action = @selector(sourceChanged:);
    [self rowWithTitle:NSLocalizedString(@"Source", @"Subtitles popover source label") control:self.sourcePopUp inStack:stack];

    self.burnCheck = HBSubtitleCheckBox(NSLocalizedString(@"Burn in", @"Subtitles popover burn in"), self, @selector(burnChanged:));
    self.forcedCheck = HBSubtitleCheckBox(NSLocalizedString(@"Forced only", @"Subtitles popover forced only"), self, @selector(forcedChanged:));
    self.defaultCheck = HBSubtitleCheckBox(NSLocalizedString(@"Default", @"Subtitles popover default"), self, @selector(defaultChanged:));

    NSStackView *options = [NSStackView stackViewWithViews:@[self.burnCheck, self.forcedCheck, self.defaultCheck]];
    options.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    options.alignment = NSLayoutAttributeCenterY;
    options.spacing = 10;
    [self rowWithTitle:NSLocalizedString(@"Options", @"Subtitles popover options label") control:options inStack:stack];

    self.trackInfoLabel = HBSubtitleLabel(@"", NSFont.smallSystemFontSize, NSFontWeightRegular);
    self.trackInfoLabel.textColor = NSColor.secondaryLabelColor;
    self.trackInfoLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.trackInfoLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [stack addArrangedSubview:self.trackInfoLabel];
    [self.trackInfoLabel.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;

    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:14],
        [stack.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-14],
        [stack.topAnchor constraintEqualToAnchor:root.topAnchor constant:14],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:root.bottomAnchor constant:-14],
    ]];

    self.view = root;
    self.preferredContentSize = NSMakeSize(430, 170);

    [self reloadUI];
}

- (NSStackView *)rowWithTitle:(NSString *)title control:(NSView *)control inStack:(NSStackView *)stack
{
    NSTextField *label = HBSubtitleLabel(title, NSFont.smallSystemFontSize, NSFontWeightRegular);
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

    for (NSUInteger idx = 0; idx < self.subtitles.tracks.count; idx++)
    {
        if (self.subtitles.tracks[idx].isEnabled)
        {
            [indexes addObject:@(idx)];
        }
    }

    return indexes;
}

- (NSInteger)normalizedSelectedTrackIndex
{
    if (self.subtitles == nil)
    {
        return -1;
    }

    if (self.selectedTrackIndex >= 0 &&
        self.selectedTrackIndex < (NSInteger)self.subtitles.tracks.count &&
        self.subtitles.tracks[self.selectedTrackIndex].isEnabled)
    {
        return self.selectedTrackIndex;
    }

    for (NSUInteger idx = 0; idx < self.subtitles.tracks.count; idx++)
    {
        if (self.subtitles.tracks[idx].isEnabled)
        {
            return (NSInteger)idx;
        }
    }

    return -1;
}

- (nullable HBSubtitlesTrack *)selectedTrack
{
    NSInteger idx = [self normalizedSelectedTrackIndex];
    return idx >= 0 ? self.subtitles.tracks[idx] : nil;
}

- (BOOL)hasUnusedSourceTrack
{
    if (self.subtitles == nil)
    {
        return NO;
    }

    NSMutableIndexSet *used = [NSMutableIndexSet indexSet];
    for (HBSubtitlesTrack *track in self.subtitles.tracks)
    {
        if (track.isEnabled)
        {
            [used addIndex:track.sourceTrackIdx];
        }
    }

    for (NSUInteger idx = 1; idx < self.subtitles.sourceTracks.count; idx++)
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

    for (HBTitleSubtitlesTrack *track in self.subtitles.sourceTracks)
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

- (NSString *)displayNameForTrack:(HBSubtitlesTrack *)track
{
    if (track.sourceTrackIdx < self.subtitles.sourceTracks.count)
    {
        return self.subtitles.sourceTracks[track.sourceTrackIdx].displayName;
    }
    return @"";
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
        HBSubtitlesTrack *track = self.subtitles.tracks[indexes[position].unsignedIntegerValue];
        NSString *trackTitle = [NSString stringWithFormat:NSLocalizedString(@"Track %lu — %@", @"Subtitles popover track title"),
                                (unsigned long)(position + 1), [self displayNameForTrack:track]];
        [self.trackPopUp addItemWithTitle:trackTitle];
    }

    if (indexes.count == 0)
    {
        [self.trackPopUp addItemWithTitle:NSLocalizedString(@"Off", @"Subtitles popover off item")];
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

    HBSubtitlesTrack *track = selectedIndex >= 0 ? self.subtitles.tracks[selectedIndex] : nil;
    BOOL hasTrack = track != nil;

    self.sourcePopUp.enabled = hasTrack;
    self.burnCheck.enabled = NO;
    self.forcedCheck.enabled = NO;
    self.defaultCheck.enabled = NO;
    self.burnCheck.state = NSControlStateValueOff;
    self.forcedCheck.state = NSControlStateValueOff;
    self.defaultCheck.state = NSControlStateValueOff;

    if (hasTrack == NO)
    {
        [self.sourcePopUp removeAllItems];
        self.trackInfoLabel.stringValue = @"";
        self.reloading = NO;
        return;
    }

    [self.sourcePopUp removeAllItems];
    [self.sourcePopUp addItemsWithTitles:[self sourceTrackNames]];
    if (track.sourceTrackIdx < self.sourcePopUp.numberOfItems)
    {
        [self.sourcePopUp selectItemAtIndex:track.sourceTrackIdx];
    }

    self.burnCheck.state = track.burnedIn ? NSControlStateValueOn : NSControlStateValueOff;
    self.forcedCheck.state = track.forcedOnly ? NSControlStateValueOn : NSControlStateValueOff;
    self.defaultCheck.state = track.def ? NSControlStateValueOn : NSControlStateValueOff;

    self.burnCheck.enabled = hb_subtitle_can_burn(track.type) != 0;
    self.forcedCheck.enabled = track.isForcedSupported;
    self.defaultCheck.enabled = !track.burnedIn;

    NSMutableArray<NSString *> *info = [NSMutableArray array];
    if (track.isExternal)
    {
        [info addObject:NSLocalizedString(@"External file", @"Subtitles popover external file")];
    }
    if (track.canPassthru)
    {
        [info addObject:NSLocalizedString(@"Passthrough", @"Subtitles popover passthrough")];
    }
    else
    {
        [info addObject:NSLocalizedString(@"Burned in", @"Subtitles popover burned in")];
    }
    self.trackInfoLabel.stringValue = [info componentsJoinedByString:@" · "];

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
    if (self.subtitles == nil)
    {
        return;
    }

    NSMutableIndexSet *used = [NSMutableIndexSet indexSet];
    for (HBSubtitlesTrack *track in self.subtitles.tracks)
    {
        if (track.isEnabled)
        {
            [used addIndex:track.sourceTrackIdx];
        }
    }

    for (NSUInteger idx = 1; idx < self.subtitles.sourceTracks.count; idx++)
    {
        if (![used containsIndex:idx])
        {
            HBSubtitlesTrack *track = [self.subtitles addTrackForSourceTrackAtIndex:idx];
            if (track)
            {
                self.selectedTrackIndex = (NSInteger)[self.subtitles.tracks indexOfObject:track];
            }
            break;
        }
    }

    [self reloadUI];
    [self notifyChange];
}

- (IBAction)removeTrack:(id)sender
{
    HBSubtitlesTrack *track = [self selectedTrack];
    if (track == nil)
    {
        return;
    }

    NSUInteger index = [self.subtitles.tracks indexOfObject:track];
    if (index != NSNotFound)
    {
        [self.subtitles removeObjectFromTracksAtIndex:index];
    }

    if ([self enabledTrackIndexes].count == 0)
    {
        [self.subtitles removeAll];
    }

    self.selectedTrackIndex = -1;
    [self reloadUI];
    [self notifyChange];
}

- (IBAction)sourceChanged:(id)sender
{
    HBSubtitlesTrack *track = [self selectedTrack];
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

- (IBAction)burnChanged:(id)sender
{
    HBSubtitlesTrack *track = [self selectedTrack];
    if (track == nil)
    {
        return;
    }

    track.burnedIn = self.burnCheck.state == NSControlStateValueOn;
    [self reloadUI];
    [self notifyChange];
}

- (IBAction)forcedChanged:(id)sender
{
    HBSubtitlesTrack *track = [self selectedTrack];
    if (track == nil)
    {
        return;
    }

    track.forcedOnly = self.forcedCheck.state == NSControlStateValueOn;
    [self reloadUI];
    [self notifyChange];
}

- (IBAction)defaultChanged:(id)sender
{
    HBSubtitlesTrack *track = [self selectedTrack];
    if (track == nil)
    {
        return;
    }

    track.def = self.defaultCheck.state == NSControlStateValueOn;
    [self reloadUI];
    [self notifyChange];
}

- (IBAction)importSubtitles:(id)sender
{
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowsMultipleSelection = YES;
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.allowedFileTypes = HBUtilities.supportedExtensions;

    NSURL *directory = [NSUserDefaults.standardUserDefaults URLForKey:@"LastExternalSubImportDirectoryURL"];
    if (directory != nil)
    {
        panel.directoryURL = directory;
    }

    __weak typeof(self) weakSelf = self;
    [panel beginWithCompletionHandler:^(NSInteger result)
    {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil || result != NSModalResponseOK)
        {
            return;
        }

        for (NSURL *fileURL in panel.URLs)
        {
            [strongSelf.fileTokens addObject:[HBSecurityAccessToken tokenWithAlreadyAccessedObject:fileURL]];
            [NSUserDefaults.standardUserDefaults setURL:fileURL.URLByDeletingLastPathComponent
                                                 forKey:@"LastExternalSubImportDirectoryURL"];
            [strongSelf.subtitles addExternalSourceTrackFromURL:fileURL addImmediately:YES];
        }

        // Select the most recently inserted external track.
        for (NSInteger idx = (NSInteger)strongSelf.subtitles.tracks.count - 1; idx >= 0; idx--)
        {
            if (strongSelf.subtitles.tracks[idx].isEnabled)
            {
                strongSelf.selectedTrackIndex = idx;
                break;
            }
        }

        [strongSelf reloadUI];
        [strongSelf notifyChange];
    }];
}

@end
