/*  HBEncodeSizeEstimator.m

 This file is part of the HandBrake source code.
 Homepage: <http://handbrake.fr/>.
 It may be used under the terms of the GNU General Public License. */

#import "HBEncodeSizeEstimator.h"
#import <unistd.h>
#import "HBPreferencesKeys.h"
#import "HBJob+HBAdditions.h"

@import HandBrakeKit;

static const NSTimeInterval HBSizeEstimateSampleDuration = 4.0;

@interface HBEncodeSizeEstimator ()

@property (nonatomic, readonly, strong) HBJob *job;

@property (nonatomic, strong, nullable) HBCore *core;
@property (nonatomic, strong, nullable) NSURL *sampleURL;
@property (nonatomic, copy, nullable) HBEncodeSizeEstimatorCompletion completionHandler;
@property (nonatomic) NSUInteger generation;

@end

@implementation HBEncodeSizeEstimator

- (instancetype)init
{
    @throw nil;
}

- (instancetype)initWithJob:(HBJob *)job
{
    self = [super init];
    if (self)
    {
        _job = job;
    }
    return self;
}

- (void)estimateWithCompletionHandler:(HBEncodeSizeEstimatorCompletion)handler
{
    [self cancel];

    NSUInteger generation = ++self.generation;
    self.completionHandler = handler;

    NSTimeInterval rangeDuration = self.job.range.durationSeconds;
    if (rangeDuration < 1 || self.job.title.duration <= 0)
    {
        [self finishWithBytes:0 error:[NSError errorWithDomain:@"HBEncodeSizeEstimatorError"
                                                          code:1
                                                      userInfo:@{NSLocalizedDescriptionKey: @"The selected range is too short to estimate."}]];
        return;
    }

    NSTimeInterval sampleDuration = MIN(HBSizeEstimateSampleDuration, rangeDuration);
    NSTimeInterval sampleStart = self.job.range.startTimeSeconds + MAX(0, (rangeDuration - sampleDuration) / 2.0);
    int start = (int)floor(sampleStart);
    int stop = (int)ceil(sampleStart + sampleDuration);

    if (stop <= start)
    {
        stop = start + 1;
    }
    if (stop > self.job.title.duration)
    {
        stop = self.job.title.duration;
        start = MAX(0, stop - (int)ceil(sampleDuration));
    }
    if (stop <= start)
    {
        [self finishWithBytes:0 error:[NSError errorWithDomain:@"HBEncodeSizeEstimatorError"
                                                          code:2
                                                      userInfo:@{NSLocalizedDescriptionKey: @"The selected range is too short to estimate."}]];
        return;
    }

    NSString *extension = self.job.automaticExt;
    if (extension.length == 0)
    {
        extension = @"mp4";
    }

    NSURL *directory = [HBUtilities.appSupportURL URLByAppendingPathComponent:@"SizeEstimates" isDirectory:YES];
    if (![NSFileManager.defaultManager createDirectoryAtURL:directory
                                withIntermediateDirectories:YES
                                                 attributes:nil
                                                      error:NULL])
    {
        [self finishWithBytes:0 error:[NSError errorWithDomain:@"HBEncodeSizeEstimatorError"
                                                          code:3
                                                      userInfo:@{NSLocalizedDescriptionKey: @"Could not create the temporary directory."}]];
        return;
    }

    NSURL *sampleURL = [directory URLByAppendingPathComponent:[NSString stringWithFormat:@"estimate_%d.%@", getpid(), extension]];
    [NSFileManager.defaultManager removeItemAtURL:sampleURL error:NULL];
    self.sampleURL = sampleURL;

    HBJob *sampleJob = [self.job copy];
    sampleJob.title = self.job.title;
    sampleJob.destinationFolderURL = directory;
    sampleJob.destinationFileName = sampleURL.lastPathComponent;
    sampleJob.range.type = HBRangeTypeSeconds;
    sampleJob.range.secondsStart = start;
    sampleJob.range.secondsStop = stop;
    sampleJob.video.multiPass = NO;

    if ([NSUserDefaults.standardUserDefaults boolForKey:HBUseHardwareDecoder])
    {
        sampleJob.hwDecodeUsage = HBJobHardwareDecoderUsageFullPathOnly;

        if ([NSUserDefaults.standardUserDefaults boolForKey:HBAlwaysUseHardwareDecoder])
        {
            sampleJob.hwDecodeUsage = HBJobHardwareDecoderUsageAlways;
        }
    }
    else
    {
        sampleJob.hwDecodeUsage = HBJobHardwareDecoderUsageNone;
    }

    NSInteger level = [NSUserDefaults.standardUserDefaults integerForKey:HBLoggingLevel];
    self.core = [[HBCore alloc] initWithLogLevel:level name:@"SizeEstimateCore"];
    self.core.automaticallyPreventSleep = NO;

    double sampleSeconds = stop - start;
    double targetSeconds = rangeDuration;

    __weak typeof(self) weakSelf = self;
    [self.core encodeJob:sampleJob
         progressHandler:^(HBState state, HBProgress progress, NSString *info) {}
       completionHandler:^(HBCoreResult result) {
           __strong typeof(weakSelf) strongSelf = weakSelf;
           if (strongSelf == nil)
           {
               return;
           }

           if (strongSelf.generation != generation)
           {
               [NSFileManager.defaultManager removeItemAtURL:sampleURL error:NULL];
               return;
           }

           strongSelf.core = nil;

           if (result.code != HBCoreResultCodeDone)
           {
               [strongSelf cleanupSample];
               [strongSelf finishWithBytes:0 error:[NSError errorWithDomain:@"HBEncodeSizeEstimatorError"
                                                                 code:4
                                                             userInfo:@{NSLocalizedDescriptionKey: @"The size estimate sample could not be encoded."}]];
               return;
           }

           NSError *error = nil;
           NSDictionary<NSFileAttributeKey, id> *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:strongSelf.sampleURL.path error:&error];
           unsigned long long sampleBytes = [attributes[NSFileSize] unsignedLongLongValue];

           [strongSelf cleanupSample];

           if (sampleBytes == 0 || sampleSeconds <= 0)
           {
               [strongSelf finishWithBytes:0 error:error ?: [NSError errorWithDomain:@"HBEncodeSizeEstimatorError"
                                                                           code:5
                                                                       userInfo:@{NSLocalizedDescriptionKey: @"The size estimate sample is empty."}]];
               return;
           }

           unsigned long long estimate = (unsigned long long)(sampleBytes * (targetSeconds / sampleSeconds));
           [strongSelf finishWithBytes:estimate error:nil];
       }];
}

- (void)cancel
{
    self.generation++;
    self.completionHandler = nil;

    if (self.core)
    {
        [self.core cancelEncode];
        self.core = nil;
    }

    [self cleanupSample];
}

- (void)cleanupSample
{
    if (self.sampleURL)
    {
        [NSFileManager.defaultManager removeItemAtURL:self.sampleURL error:NULL];
        self.sampleURL = nil;
    }
}

- (void)finishWithBytes:(unsigned long long)bytes error:(nullable NSError *)error
{
    HBEncodeSizeEstimatorCompletion handler = self.completionHandler;
    self.completionHandler = nil;

    if (handler)
    {
        dispatch_async(dispatch_get_main_queue(), ^{
            handler(bytes, error);
        });
    }
}

- (void)dealloc
{
    [self cancel];
}

@end
