#import "StepSimulator.h"
#import "AntForestManager.h"
#import <objc/message.h>
#import <objc/runtime.h>

static NSString * const AFStepSimulatorEnabledKey = @"afStepSimulatorEnabled";
static NSString * const AFStepSimulatorMinKey = @"afStepSimulatorMin";
static NSString * const AFStepSimulatorMaxKey = @"afStepSimulatorMax";
static NSString * const AFStepSimulatorModeKey = @"afStepSimulatorMode";
static NSString * const AFStepSimulatorStartTimeKey = @"afStepSimulatorStartTime";
static NSString * const AFStepSimulatorLastStepKey = @"afStepSimulatorLastStep";
static NSString * const AFStepSimulatorLastStepDateKey = @"afStepSimulatorLastStepDate";
static NSString * const AFStepSimulatorDefaultStartTime = @"00:00";

static const uint32_t AFStepSimulatorFNVOffset = 2166136261u;
static const uint32_t AFStepSimulatorFNVPrime = 16777619u;

static NSInteger (*originalAPStepInfoNumberOfSteps)(id, SEL);
static id (*originalCMPedometerDataNumberOfSteps)(id, SEL);
static id (*originalHKStatisticsSumQuantity)(id, SEL);

@interface AFStepSimulator (Reporting)
- (void)reportReadFrom:(NSString *)api realStep:(NSInteger)realStep simulatedStep:(NSInteger)simulatedStep;
@end

static void stepSimulatorHookMarker(id self, SEL _cmd) {}

static NSInteger AFStepSimulatorValue(NSInteger realStep) {
    return [[AFStepSimulator shared] simulatedStepForRealStep:realStep];
}

static NSInteger stepSimulatorAPStepInfoNumberOfSteps(id self, SEL _cmd) {
    NSInteger realStep = originalAPStepInfoNumberOfSteps ? originalAPStepInfoNumberOfSteps(self, _cmd) : 0;
    AFStepSimulator *simulator = AFStepSimulator.shared;
    if (!simulator.effectivelyEnabled) return realStep;
    NSInteger simulated = AFStepSimulatorValue(realStep);
    [simulator reportReadFrom:@"APStepInfo.numberOfSteps" realStep:realStep simulatedStep:simulated];
    return simulated;
}

static id stepSimulatorCMPedometerDataNumberOfSteps(id self, SEL _cmd) {
    id realValue = originalCMPedometerDataNumberOfSteps ? originalCMPedometerDataNumberOfSteps(self, _cmd) : nil;
    AFStepSimulator *simulator = AFStepSimulator.shared;
    if (!simulator.effectivelyEnabled || ![realValue respondsToSelector:@selector(integerValue)]) return realValue;
    NSInteger realStep = [realValue integerValue];
    NSInteger simulated = AFStepSimulatorValue(realStep);
    [simulator reportReadFrom:@"CMPedometerData.numberOfSteps" realStep:realStep simulatedStep:simulated];
    return simulator.effectivelyEnabled ? @(simulated) : realValue;
}

static id stepSimulatorHKStatisticsSumQuantity(id self, SEL _cmd) {
    id realQuantity = originalHKStatisticsSumQuantity ? originalHKStatisticsSumQuantity(self, _cmd) : nil;
    AFStepSimulator *simulator = AFStepSimulator.shared;
    if (!simulator.effectivelyEnabled || ![realQuantity respondsToSelector:@selector(doubleValueForUnit:)]) return realQuantity;
    Class unitClass = NSClassFromString(@"HKUnit");
    Class quantityClass = NSClassFromString(@"HKQuantity");
    SEL countUnit = NSSelectorFromString(@"countUnit");
    SEL valueForUnit = NSSelectorFromString(@"doubleValueForUnit:");
    SEL quantityWithUnit = NSSelectorFromString(@"quantityWithUnit:doubleValue:");
    if (!unitClass || !quantityClass || ![unitClass respondsToSelector:countUnit] || ![quantityClass respondsToSelector:quantityWithUnit]) return realQuantity;
    id unit = ((id (*)(id, SEL))objc_msgSend)(unitClass, countUnit);
    if (!unit) return realQuantity;
    double realValue = ((double (*)(id, SEL, id))objc_msgSend)(realQuantity, valueForUnit, unit);
    NSInteger simulated = AFStepSimulatorValue((NSInteger)realValue);
    [simulator reportReadFrom:@"HKStatistics.sumQuantity" realStep:(NSInteger)realValue simulatedStep:simulated];
    return ((id (*)(id, SEL, id, double))objc_msgSend)(quantityClass, quantityWithUnit, unit, (double)simulated) ?: realQuantity;
}

@interface AFStepSimulator ()
@property (nonatomic) BOOL enabled;
@property (nonatomic) NSInteger minStep;
@property (nonatomic) NSInteger maxStep;
@property (nonatomic) AFStepSimulatorMode mode;
@property (nonatomic, copy) NSString *startTime;
@property (nonatomic) NSInteger lastSimulatedStep;
@property (nonatomic, copy) NSString *lastSimulatedDate;
@property (nonatomic) NSInteger lastReportedSimulatedStep;
@property (nonatomic, strong) NSMutableSet<NSString *> *hookedAPIs;
@property (nonatomic, strong) NSMutableSet<NSString *> *reportedAPIs;
- (void)reportReadFrom:(NSString *)api realStep:(NSInteger)realStep simulatedStep:(NSInteger)simulatedStep;
@end

@implementation AFStepSimulator

+ (instancetype)shared {
    static AFStepSimulator *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ instance = [[self alloc] initPrivate]; });
    return instance;
}

+ (NSString *)normalizedStartTime:(NSString *)startTime {
    if (![startTime isKindOfClass:NSString.class]) return AFStepSimulatorDefaultStartTime;
    NSString *trimmed = [startTime stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSArray<NSString *> *parts = [trimmed componentsSeparatedByString:@":"];
    if (parts.count != 2 || parts[0].length == 0 || parts[1].length == 0) return AFStepSimulatorDefaultStartTime;
    NSCharacterSet *nonDigits = [NSCharacterSet decimalDigitCharacterSet].invertedSet;
    if ([parts[0] rangeOfCharacterFromSet:nonDigits].location != NSNotFound ||
        [parts[1] rangeOfCharacterFromSet:nonDigits].location != NSNotFound) {
        return AFStepSimulatorDefaultStartTime;
    }
    NSInteger hour = parts[0].integerValue;
    NSInteger minute = parts[1].integerValue;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return AFStepSimulatorDefaultStartTime;
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)hour, (long)minute];
}

+ (NSInteger)minutesOfDayFromTimeString:(NSString *)timeString {
    NSString *normalized = [self normalizedStartTime:timeString];
    NSArray<NSString *> *parts = [normalized componentsSeparatedByString:@":"];
    if (parts.count != 2) return 0;
    return parts[0].integerValue * 60 + parts[1].integerValue;
}

- (NSString *)currentDayString {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"yyyy-MM-dd";
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.timeZone = NSTimeZone.localTimeZone;
    return [formatter stringFromDate:NSDate.date];
}

- (instancetype)init { return [AFStepSimulator shared]; }

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        _hookedAPIs = NSMutableSet.set;
        _reportedAPIs = NSMutableSet.set;
        _startTime = AFStepSimulatorDefaultStartTime;
        [self reloadSettings];
    }
    return self;
}

- (void)reloadSettings {
    @synchronized (self) {
        AntForestManager *manager = [AntForestManager sharedInstance];
        _enabled = [manager userBoolForKey:AFStepSimulatorEnabledKey defaultValue:NO];
        NSInteger savedMin = [manager userIntegerForKey:AFStepSimulatorMinKey defaultValue:8000];
        NSInteger savedMax = [manager userIntegerForKey:AFStepSimulatorMaxKey defaultValue:10000];
        _minStep = (savedMin >= 1 && savedMin <= 1000000) ? savedMin : 8000;
        _maxStep = (savedMax >= _minStep && savedMax <= 1000000) ? savedMax : MAX(_minStep, 10000);
        _mode = (AFStepSimulatorMode)[manager userIntegerForKey:AFStepSimulatorModeKey defaultValue:0];
        _startTime = [AFStepSimulator normalizedStartTime:[manager userStringForKey:AFStepSimulatorStartTimeKey]];

        NSString *today = [self currentDayString];
        NSString *savedDate = [manager userStringForKey:AFStepSimulatorLastStepDateKey];
        NSInteger savedLastStep = [manager userIntegerForKey:AFStepSimulatorLastStepKey defaultValue:0];
        if ([savedDate isEqualToString:today] && savedLastStep > 0) {
            _lastSimulatedDate = today;
            _lastSimulatedStep = savedLastStep;
        } else {
            _lastSimulatedDate = nil;
            _lastSimulatedStep = 0;
        }
        _lastReportedSimulatedStep = 0;
        [_reportedAPIs removeAllObjects];
    }
}

- (BOOL)isSwitchEffectivelyEnabled {
    return self.enabled && [AntForestManager sharedInstance].enableGlobalAutomation;
}

- (BOOL)isStartTimeReached {
    NSInteger startMinutes = [AFStepSimulator minutesOfDayFromTimeString:self.startTime];
    if (startMinutes <= 0) return YES;
    NSCalendar *calendar = [NSCalendar autoupdatingCurrentCalendar];
    NSDateComponents *comps = [calendar components:(NSCalendarUnitHour | NSCalendarUnitMinute) fromDate:NSDate.date];
    NSInteger nowMinutes = comps.hour * 60 + comps.minute;
    return nowMinutes >= startMinutes;
}

- (BOOL)isEffectivelyEnabled {
    return self.switchEffectivelyEnabled && self.startTimeReached;
}

- (NSInteger)todayLastSimulatedStep {
    @synchronized (self) {
        NSString *today = [self currentDayString];
        if (![self.lastSimulatedDate isEqualToString:today]) {
            return 0;
        }
        return self.lastSimulatedStep;
    }
}

- (void)recordSimulatedStepLocked:(NSInteger)step forDay:(NSString *)today {
    if (step <= 0 || !today.length) return;
    if (self.lastSimulatedStep == step && [self.lastSimulatedDate isEqualToString:today]) return;
    self.lastSimulatedStep = step;
    self.lastSimulatedDate = today;
    AntForestManager *manager = [AntForestManager sharedInstance];
    [manager setUserInteger:step forKey:AFStepSimulatorLastStepKey];
    [manager setUserObject:today forKey:AFStepSimulatorLastStepDateKey];
}

- (void)syncWithGlobalAutomationState {
    @synchronized (self) {
        self.lastReportedSimulatedStep = 0;
        [self.reportedAPIs removeAllObjects];
    }
    BOOL globalEnabled = [AntForestManager sharedInstance].enableGlobalAutomation;
    NSLog(@"[AntForestStepSim] global=%d sub=%d startTime=%@ reached=%d effective=%d", globalEnabled, self.enabled, self.startTime, self.startTimeReached, self.effectivelyEnabled);
    if (self.switchEffectivelyEnabled) {
        [self installAvailableHooks];
    }
}

- (void)switchToUserId:(NSString *)userId {
    (void)userId;
    [self reloadSettings];
    if (self.switchEffectivelyEnabled) {
        [self installAvailableHooks];
    }
}

- (void)updateEnabled:(BOOL)enabled minStep:(NSInteger)minStep maxStep:(NSInteger)maxStep mode:(AFStepSimulatorMode)mode {
    [self updateEnabled:enabled minStep:minStep maxStep:maxStep mode:mode startTime:self.startTime];
}

- (void)updateEnabled:(BOOL)enabled minStep:(NSInteger)minStep maxStep:(NSInteger)maxStep mode:(AFStepSimulatorMode)mode startTime:(NSString *)startTime {
    NSString *normalizedStart = [AFStepSimulator normalizedStartTime:startTime];
    @synchronized (self) {
        self.enabled = enabled;
        self.minStep = minStep;
        self.maxStep = maxStep;
        self.mode = mode;
        self.startTime = normalizedStart;
        self.lastReportedSimulatedStep = 0;
        [self.reportedAPIs removeAllObjects];
    }
    AntForestManager *manager = [AntForestManager sharedInstance];
    [manager setUserBool:enabled forKey:AFStepSimulatorEnabledKey];
    [manager setUserInteger:minStep forKey:AFStepSimulatorMinKey];
    [manager setUserInteger:maxStep forKey:AFStepSimulatorMaxKey];
    [manager setUserInteger:mode forKey:AFStepSimulatorModeKey];
    [manager setUserObject:normalizedStart forKey:AFStepSimulatorStartTimeKey];
    NSLog(@"[AntForestStepSim] %@ (global=%d startTime=%@ reached=%d effective=%d) mode=%ld range=%ld-%ld", enabled ? @"enabled" : @"disabled", manager.enableGlobalAutomation, normalizedStart, self.startTimeReached, self.effectivelyEnabled, (long)mode, (long)minStep, (long)maxStep);
    [self installAvailableHooks];
}

- (NSInteger)simulatedStepForRealStep:(NSInteger)realStep {
    if (!self.effectivelyEnabled || self.minStep < 1 || self.maxStep < self.minStep || self.maxStep > 1000000) return realStep;
    @synchronized (self) {
        NSString *today = [self currentDayString];
        if (![self.lastSimulatedDate isEqualToString:today]) {
            self.lastSimulatedDate = today;
            self.lastSimulatedStep = 0;
            self.lastReportedSimulatedStep = 0;
        }
        // 同日首次刷步后锁定，当日后续读取固定返回同一数值
        if (self.lastSimulatedStep >= self.minStep && self.lastSimulatedStep <= self.maxStep) {
            return self.lastSimulatedStep;
        }

        uint32_t range = (uint32_t)(self.maxStep - self.minStep + 1);
        NSInteger generated = self.minStep;
        if (self.mode == AFStepSimulatorModeRandomOnRead) {
            generated = self.minStep + (NSInteger)arc4random_uniform(range);
        } else {
            NSString *seed = [NSString stringWithFormat:@"%@|%ld|%ld", today, (long)self.minStep, (long)self.maxStep];
            uint32_t hash = AFStepSimulatorFNVOffset;
            for (const unsigned char *p = (const unsigned char *)seed.UTF8String; p && *p; p++) { hash ^= *p; hash *= AFStepSimulatorFNVPrime; }
            generated = self.minStep + (NSInteger)(hash % range);
        }
        [self recordSimulatedStepLocked:generated forDay:today];
        return generated;
    }
}

- (BOOL)installHookForClass:(Class)cls selector:(SEL)selector replacement:(IMP)replacement original:(IMP *)original name:(NSString *)name {
    if (!cls || !class_getInstanceMethod(cls, selector)) return NO;
    SEL marker = NSSelectorFromString([@"afStepSimulatorHook_" stringByAppendingString:[name stringByReplacingOccurrencesOfString:@"." withString:@"_"]]);
    if (!class_addMethod(cls, marker, (IMP)stepSimulatorHookMarker, "v@:")) return YES;
    Method method = class_getInstanceMethod(cls, selector);
    *original = method_setImplementation(method, replacement);
    [self.hookedAPIs addObject:name];
    NSLog(@"[AntForestStepSim] hooked %@", name);
    return YES;
}

- (void)installAvailableHooks {
    @synchronized (self) {
        [self installHookForClass:NSClassFromString(@"APStepInfo") selector:@selector(numberOfSteps) replacement:(IMP)stepSimulatorAPStepInfoNumberOfSteps original:(IMP *)&originalAPStepInfoNumberOfSteps name:@"APStepInfo.numberOfSteps"];
        [self installHookForClass:NSClassFromString(@"CMPedometerData") selector:@selector(numberOfSteps) replacement:(IMP)stepSimulatorCMPedometerDataNumberOfSteps original:(IMP *)&originalCMPedometerDataNumberOfSteps name:@"CMPedometerData.numberOfSteps"];
        [self installHookForClass:NSClassFromString(@"HKStatistics") selector:@selector(sumQuantity) replacement:(IMP)stepSimulatorHKStatisticsSumQuantity original:(IMP *)&originalHKStatisticsSumQuantity name:@"HKStatistics.sumQuantity"];
    }
}

- (void)reportReadFrom:(NSString *)api realStep:(NSInteger)realStep simulatedStep:(NSInteger)simulatedStep {
    if (!self.effectivelyEnabled) return;
    @synchronized (self) {
        BOOL isNewAPI = ![self.reportedAPIs containsObject:api];
        BOOL isNewSimulatedValue = (simulatedStep != self.lastReportedSimulatedStep);
        if (!isNewAPI && !isNewSimulatedValue) return;
        [self.reportedAPIs addObject:api];
        NSLog(@"[AntForestStepSim] hit %@ real=%ld simulated=%ld", api, (long)realStep, (long)simulatedStep);
        if (isNewSimulatedValue) {
            self.lastReportedSimulatedStep = simulatedStep;
            if (realStep != simulatedStep) {
                [[AntForestManager sharedInstance] recordStage:[NSString stringWithFormat:@"步数模拟 · 真实 %ld 步 → 模拟 %ld 步", (long)realStep, (long)simulatedStep]];
            }
        }
    }
}

- (NSString *)hookStatusText {
    if (!self.hookedAPIs.count) return @"等待支付宝计步接口加载";
    return [NSString stringWithFormat:@"已挂钩：%@", [[self.hookedAPIs.allObjects sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@"、"]];
}

@end
