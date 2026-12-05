/*  HBFramePreviewProvider.m

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import <math.h>
#import <objc/runtime.h>
#import "HBFramePreviewProvider.h"

#import "HBPreviewGenerator.h"

@import AVFoundation;
@import HandBrakeKit;

static char HBImageCGImageKey;

/**
 *  A tiny Objective-C wrapper so a CGImage can be kept alive through an
 *  associated object. CGImageRef is not an Objective-C object, so retaining
 *  it directly with objc_setAssociatedObject corrupts its reference count.
 */
@interface HBCGImageWrapper : NSObject
@property (nonatomic, readonly) CGImageRef image;
- (instancetype)initWithImage:(CGImageRef)image;
@end

@implementation HBCGImageWrapper

- (instancetype)initWithImage:(CGImageRef)image
{
    self = [super init];
    if (self)
    {
        _image = CGImageRetain(image);
    }
    return self;
}

- (void)dealloc
{
    if (_image)
    {
        CGImageRelease(_image);
    }
}

@end

static NSImage *HBImageFromCGImage(CGImageRef image)
{
    if (image == NULL)
    {
        return nil;
    }

    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:image];
    if (rep == nil)
    {
        return nil;
    }

    NSImage *nsImage = [[NSImage alloc] initWithSize:NSMakeSize(rep.pixelsWide, rep.pixelsHigh)];
    [nsImage addRepresentation:rep];

    // NSBitmapImageRep can reference the CGImage without retaining it. Keep the
    // CGImage alive for as long as the NSImage exists. Wrap it in an ObjC object
    // so the associated object machinery can retain and release it safely.
    HBCGImageWrapper *wrapper = [[HBCGImageWrapper alloc] initWithImage:image];
    objc_setAssociatedObject(nsImage, &HBImageCGImageKey, wrapper, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    return nsImage;
}

@interface HBFramePreviewProvider ()

@property (nonatomic, strong) HBJob *job;
@property (nonatomic, weak, nullable) HBPreviewGenerator *previewGenerator;

@property (nonatomic, strong, nullable) AVAsset *asset;
@property (nonatomic, strong, nullable) AVAssetImageGenerator *imageGenerator;

@property (nonatomic) NSUInteger generation;

@end

@implementation HBFramePreviewProvider

- (instancetype)initWithJob:(HBJob *)job previewGenerator:(HBPreviewGenerator *)previewGenerator
{
    self = [super init];
    if (self)
    {
        _job = job;
        _previewGenerator = previewGenerator;

        NSURL *url = job.title.url;
        if (url.isFileURL)
        {
            _asset = [AVURLAsset URLAssetWithURL:url options:@{AVURLAssetPreferPreciseDurationAndTimingKey: @YES}];
            _imageGenerator = [[AVAssetImageGenerator alloc] initWithAsset:_asset];
            _imageGenerator.appliesPreferredTrackTransform = YES;
            _imageGenerator.maximumSize = CGSizeMake(1920, 1080);
        }
    }
    return self;
}

- (double)framesPerSecond
{
    double fps = self.job.title.fps;
    return fps > 0 ? fps : 30;
}

- (void)requestCGImageAtFrame:(NSInteger)frame exact:(BOOL)exact completion:(void (^)(CGImageRef _Nullable image))completion
{
    NSUInteger generation = ++self.generation;

    if (self.imageGenerator)
    {
        [self.imageGenerator cancelAllCGImageGeneration];

        double fps = [self framesPerSecond];
        CMTime time = CMTimeMakeWithSeconds(frame / fps, 90000);
        self.imageGenerator.requestedTimeToleranceBefore = exact ? kCMTimeZero : CMTimeMake(1, MAX(1, (int32_t)llround(fps)));
        self.imageGenerator.requestedTimeToleranceAfter = self.imageGenerator.requestedTimeToleranceBefore;

        __weak typeof(self) weakSelf = self;
        [self.imageGenerator generateCGImagesAsynchronouslyForTimes:@[[NSValue valueWithCMTime:time]]
                                                  completionHandler:^(CMTime requestedTime, CGImageRef _Nullable image, CMTime actualTime, AVAssetImageGeneratorResult result, NSError * _Nullable error) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf == nil || strongSelf.generation != generation)
            {
                if (image)
                {
                    CGImageRelease(image);
                }
                return;
            }

            if (result == AVAssetImageGeneratorSucceeded && image)
            {
                // The generator owns the image only for the duration of this
                // callback, so retain it until the main-queue consumer is done.
                CGImageRetain(image);
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(image);
                });
            }
            else
            {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion([strongSelf copyFallbackImageForFrame:frame]);
                });
            }
        }];
    }
    else
    {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion([self copyFallbackImageForFrame:frame]);
        });
    }
}

- (nullable CGImageRef)copyFallbackImageForFrame:(NSInteger)frame CF_RETURNS_RETAINED
{
    HBPreviewGenerator *generator = self.previewGenerator;
    NSUInteger count = generator.imagesCount;
    if (count == 0)
    {
        return NULL;
    }

    double duration = self.job.title.duration;
    double fps = [self framesPerSecond];
    double time = frame / fps;

    NSInteger index = 0;
    if (duration > 0)
    {
        index = (NSInteger)llround((time / duration) * (count + 1.0) - 1.0);
    }
    index = MAX(0, MIN(index, (NSInteger)count - 1));

    return [generator copyImageAtIndex:index shouldCache:YES];
}

- (void)requestThumbnailsAtFrames:(NSArray<NSNumber *> *)frames completion:(void (^)(NSArray<NSImage *> *images))completion
{
    if (frames.count == 0)
    {
        completion(@[]);
        return;
    }

    if (self.imageGenerator)
    {
        AVAssetImageGenerator *generator = [[AVAssetImageGenerator alloc] initWithAsset:self.asset];
        generator.appliesPreferredTrackTransform = YES;
        generator.maximumSize = CGSizeMake(320, 180);
        generator.requestedTimeToleranceBefore = CMTimeMake(1, 2);
        generator.requestedTimeToleranceAfter = CMTimeMake(1, 2);

        double fps = [self framesPerSecond];
        NSMutableArray<NSValue *> *times = [NSMutableArray arrayWithCapacity:frames.count];
        for (NSNumber *frame in frames)
        {
            [times addObject:[NSValue valueWithCMTime:CMTimeMakeWithSeconds(frame.doubleValue / fps, 90000)]];
        }

        NSMutableDictionary<NSNumber *, NSImage *> *images = [NSMutableDictionary dictionary];
        __block NSUInteger received = 0;
        NSUInteger expected = frames.count;
        __block AVAssetImageGenerator *retainedGenerator = generator;

        [generator generateCGImagesAsynchronouslyForTimes:times
                                       completionHandler:^(CMTime requestedTime, CGImageRef _Nullable image, CMTime actualTime, AVAssetImageGeneratorResult result, NSError * _Nullable error) {
            (void)retainedGenerator;
            NSImage *nsImage = nil;
            if (result == AVAssetImageGeneratorSucceeded && image)
            {
                // The generator owns the image for the duration of this
                // callback. HBImageFromCGImage retains it for the NSImage.
                nsImage = HBImageFromCGImage(image);
            }

            NSUInteger index = [times indexOfObjectPassingTest:^BOOL(NSValue *obj, NSUInteger idx, BOOL *stop) {
                return CMTimeCompare(obj.CMTimeValue, requestedTime) == 0;
            }];

            BOOL finished = NO;
            @synchronized (images)
            {
                if (index != NSNotFound && nsImage)
                {
                    images[@(index)] = nsImage;
                }

                received++;
                if (received >= expected)
                {
                    finished = YES;
                }
            }

            if (finished)
            {
                NSMutableArray<NSImage *> *ordered = [NSMutableArray arrayWithCapacity:expected];
                for (NSUInteger i = 0; i < expected; i++)
                {
                    [ordered addObject:images[@(i)] ?: [NSImage imageNamed:@"ColorBars"]];
                }
                retainedGenerator = nil;
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(ordered);
                });
            }
        }];
    }
    else
    {
        NSMutableArray<NSImage *> *images = [NSMutableArray arrayWithCapacity:frames.count];
        for (NSNumber *frame in frames)
        {
            CGImageRef image = [self copyFallbackImageForFrame:frame.integerValue];
            NSImage *nsImage = HBImageFromCGImage(image);
            if (image)
            {
                CGImageRelease(image);
            }
            [images addObject:nsImage ?: [NSImage imageNamed:@"ColorBars"]];
        }
        completion(images);
    }
}

- (void)invalidate
{
    self.generation++;
    [self.imageGenerator cancelAllCGImageGeneration];
    self.imageGenerator = nil;
    self.asset = nil;
    self.previewGenerator = nil;
}

@end
