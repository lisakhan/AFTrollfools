#!/bin/sh
set -eu

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
header_file="$root_dir/antforest/AntForestManager.h"
source_file="$root_dir/antforest/AntForestManager.m"
step_header="$root_dir/antforest/StepSimulator.h"
step_file="$root_dir/antforest/StepSimulator.m"
entry_file="$root_dir/PortEntry.m"

echo "[1/6] Checking Global Master Switch (default OFF + gating)..."
grep -Fq 'enableGlobalAutomation' "$header_file"
grep -Fq 'setGlobalAutomationEnabled:(BOOL)enabled triggerImmediateScan:(BOOL)triggerScan' "$header_file"
grep -Fq 'userBoolForKey:@"enableGlobalAutomation" defaultValue:NO' "$source_file"
grep -Fq 'pauseAllAutomations' "$source_file"
grep -Fq '自动化总开关' "$entry_file"
grep -Fq 'toggleGlobalAutomation:' "$entry_file"
grep -Fq 'if (!manager.enableGlobalAutomation)' "$entry_file"
grep -Fq '总控 · 森林首页桥接已就绪（自动化总开关关闭，待手动开启）' "$entry_file"

echo "[2/6] Checking H5 Probe Switch (strict mutual exclusion + runtime capture)..."
grep -Fq 'enableProbeLogging' "$header_file"
grep -Fq 'return self.enableProbeLogging && !self.enableGlobalAutomation;' "$source_file"
grep -Fq 'if (enabled && self.enableGlobalAutomation)' "$source_file"
grep -Fq '开启自动化总开关时已自动关闭 H5 探针抓包' "$source_file"
grep -Fq '无法启用 H5 探针' "$entry_file"
grep -Fq 'installRuntimeProbeHooksOnce' "$entry_file"
grep -Fq '[H5-REQ]' "$entry_file"
grep -Fq '[H5-RES]' "$entry_file"
grep -Fq '[JS-H5]' "$entry_file"
grep -Fq '[DTRPC-REQ]' "$entry_file"
grep -Fq '[DTRPC-RES]' "$entry_file"
if grep -Fq '#if ENABLE_PROBE_LOGS' "$entry_file"; then
    echo "FAIL: Found legacy compile-time #if ENABLE_PROBE_LOGS gate in PortEntry.m"
    exit 1
fi
if grep -Fq '#if !ENABLE_PROBE_LOGS' "$entry_file"; then
    echo "FAIL: Found legacy compile-time #if !ENABLE_PROBE_LOGS gate in PortEntry.m"
    exit 1
fi

echo "[3/6] Checking Multi-Account NSUserDefaults Isolation & Forced Legacy Migration..."
grep -Fq 'af_u_%@_%@' "$source_file"
grep -Fq 'af_legacy_migrated_v1' "$source_file"
grep -Fq 'af_lastActiveUserId' "$source_file"
grep -Fq 'migrateLegacyFlatDataToUserId:' "$source_file"
grep -Fq 'switchToUserId:(NSString *)newUserId preservingBridge:' "$source_file"
grep -Fq 'resetInMemoryRuntimeStateForAccountSwitch' "$source_file"
grep -Fq 'loadProfileForUserId:' "$source_file"
grep -Fq 'AntForestProbe_%@.log' "$source_file"
grep -Fq 'AntForestAccountSwitched' "$source_file"
grep -Fq 'AntForestAccountSwitched' "$entry_file"
grep -Fq 'maskedActiveUserDisplay' "$entry_file"
grep -Fq 'activeUserIdDetector' "$header_file"
grep -Fq 'syncActiveUserIfNeeded' "$header_file"
grep -Fq 'detectCurrentAlipayNativeUserId' "$entry_file"
grep -Fq 'syncAccountFromResponsePayload' "$entry_file"
grep -Fq 'requestRefreshFriendListWithError:' "$source_file"
grep -Fq 'applyTotalRankPage:' "$source_file"
grep -Fq 'pruneFriendSelectionArray:' "$source_file"
grep -Fq 'portTriggerFriendListRefresh' "$entry_file"
# Ensure all 10 stateful panels observe AntForestAccountSwitched (including Interval & TaskInterval panels)
account_observer_count="$(grep -c 'AntForestAccountSwitched' "$entry_file")"
if [ "$account_observer_count" -lt 11 ]; then
    echo "FAIL: Expected at least 11 AntForestAccountSwitched observers in PortEntry.m (10 panels + leaf button), found $account_observer_count"
    exit 1
fi
# Ensure myUserId never returns @"default"
grep -Fq '![self.activeProfileUserId isEqualToString:@"default"]' "$source_file"
# Ensure PortEntry.m no longer writes per-user keys directly to flat NSUserDefaults
if grep -En 'standardUserDefaults.*(enableAuto|enableSelf|enableBackground|enableScheduled|enableWater|waterReminder|waterEnergyId|waterFriendIds|waterScheduledTimes|scheduledCollectTimes|backgroundIntervalMinutes|rewardTaskStartTime|energyRainGrantFriends|manorHireFriendIds|logRecord|todayCollectedEnergy|totalCollectedEnergy)' "$entry_file"; then
    echo "FAIL: PortEntry.m has direct standardUserDefaults access for user-bound key"
    exit 1
fi

echo "[4/6] Checking Strict Single-Track Serial Scheduler & Configurable Wait Interval..."
grep -Fq 'enqueueSerialTaskWithId:(NSString *)taskId' "$source_file"
grep -Fq 'afProcessNextSerialTask' "$source_file"
grep -Fq 'afPollCurrentSerialTaskWithToken:' "$source_file"
grep -Fq 'enqueueFullAutomationCycleWithRush:(BOOL)isRush' "$source_file"
grep -Fq 'enqueueLaunchWateringThenCycle' "$source_file"
grep -Fq 'enqueueScheduledWatering' "$source_file"
grep -Fq 'enqueuePageTaskWithId:(NSString *)taskId' "$source_file"
grep -Fq 'userIntegerForKey:@"taskIntervalSeconds" defaultValue:8' "$source_file"
grep -Fq 'AntForestTaskIntervalPanel' "$entry_file"
grep -Fq 'slider.minimumValue = 3; slider.maximumValue = 60;' "$entry_file"
grep -Fq '间隔 %lds' "$entry_file"

echo "[5/6] Checking Step Simulator Global Master Switch Gating & Per-User Reload..."
grep -Fq 'effectivelyEnabled' "$step_header"
grep -Fq 'syncWithGlobalAutomationState' "$step_header"
grep -Fq 'return self.enabled && [AntForestManager sharedInstance].enableGlobalAutomation;' "$step_file"
grep -Fq 'if (!simulator.effectivelyEnabled) return realStep;' "$step_file"
grep -Fq 'if (!simulator.effectivelyEnabled || ![realValue respondsToSelector:@selector(integerValue)]) return realValue;' "$step_file"
grep -Fq 'if (!simulator.effectivelyEnabled || ![realQuantity respondsToSelector:@selector(doubleValueForUnit:)]) return realQuantity;' "$step_file"
grep -Fq 'if (!self.effectivelyEnabled || self.minStep < 1' "$step_file"
grep -Fq 'if (!self.effectivelyEnabled) return;' "$step_file"
if grep -Fq 'if (!self.enabled)' "$step_file" || grep -Fq 'if (!simulator.enabled' "$step_file" || grep -Fq 'simulator.enabled ?' "$step_file"; then
    echo "FAIL: StepSimulator.m must gate runtime hooks and reporting on effectivelyEnabled (enableGlobalAutomation)"
    exit 1
fi
grep -Fq '[[AFStepSimulator shared] syncWithGlobalAutomationState];' "$source_file"
grep -Fq '已关闭 · 全部自动化静默（含步数模拟）' "$entry_file"
if grep -Fq '步数模拟独立' "$entry_file"; then
    echo "FAIL: PortEntry.m still describes step simulator as independent of global switch"
    exit 1
fi
grep -Fq 'switchToUserId:' "$step_file"
grep -Fq 'userBoolForKey:' "$step_file"
grep -Fq 'setUserBool:' "$step_file"

echo "[6/6] Checking Legacy Jailbreak Files Removed..."
for legacy_path in \
    "antforest/antforest.mm" \
    "antforest/antforest-Prefix.pch" \
    "antforest/Package" \
    "Packages" \
    "antforest.xcodeproj" \
    "LatestBuild" \
    "begin.wav" \
    "blank.caf" \
    "eg.jpg" \
    "antforest/DebugTool/BgRun.h" \
    "antforest/DebugTool/BgRun.m" \
    "antforest/DebugTool/beginwav.h" \
    "antforest/DebugTool/blankcaf.h" \
    "antforest/DebugTool/XMLReader.h" \
    "antforest/DebugTool/XMLReader.m" \
    "antforest/Headers/DFClientDelegate" \
    "antforest/Headers/H5RPCCaller" \
    "antforest/Headers/H5WebViewController"
do
    if [ -e "$root_dir/$legacy_path" ] || [ -L "$root_dir/$legacy_path" ]; then
        echo "FAIL: Legacy jailbreak artifact still exists: $legacy_path"
        exit 1
    fi
done

echo "✅ All Global Switch, H5 Probe Mutual Exclusion, Multi-Account, Serial Scheduler & Cleanup checks passed!"
