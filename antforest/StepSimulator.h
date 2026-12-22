#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, AFStepSimulatorMode) {
    AFStepSimulatorModeDailyStable = 0,
    AFStepSimulatorModeRandomOnRead = 1,
};

@interface AFStepSimulator : NSObject

@property (nonatomic, readonly) BOOL enabled;
@property (nonatomic, readonly, getter=isSwitchEffectivelyEnabled) BOOL switchEffectivelyEnabled;
@property (nonatomic, readonly, getter=isStartTimeReached) BOOL startTimeReached;
@property (nonatomic, readonly, getter=isEffectivelyEnabled) BOOL effectivelyEnabled;
@property (nonatomic, readonly) NSInteger minStep;
@property (nonatomic, readonly) NSInteger maxStep;
@property (nonatomic, readonly) AFStepSimulatorMode mode;
@property (nonatomic, copy, readonly) NSString * _Nonnull startTime;
@property (nonatomic, readonly) NSInteger todayLastSimulatedStep;

+ (instancetype _Nonnull)shared;
+ (NSString * _Nonnull)normalizedStartTime:(NSString * _Nullable)startTime;
- (void)updateEnabled:(BOOL)enabled minStep:(NSInteger)minStep maxStep:(NSInteger)maxStep mode:(AFStepSimulatorMode)mode;
- (void)updateEnabled:(BOOL)enabled minStep:(NSInteger)minStep maxStep:(NSInteger)maxStep mode:(AFStepSimulatorMode)mode startTime:(NSString * _Nullable)startTime;
- (void)reloadSettings;
- (void)switchToUserId:(NSString * _Nullable)userId;
- (void)syncWithGlobalAutomationState;
- (NSInteger)simulatedStepForRealStep:(NSInteger)realStep;
- (void)installAvailableHooks;
- (NSString * _Nonnull)hookStatusText;

@end
