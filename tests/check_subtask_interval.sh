#!/bin/sh
set -eu

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
header_file="$root_dir/antforest/AntForestManager.h"
source_file="$root_dir/antforest/AntForestManager.m"
entry_file="$root_dir/PortEntry.m"

echo "[1/4] Checking subTaskIntervalSeconds declaration & per-account persistence..."
grep -Fq 'subTaskIntervalSeconds' "$header_file"
grep -Fq 'nextSubTaskDelayWithExtraMin:' "$header_file"
grep -Fq '@"subTaskIntervalSeconds"' "$source_file"
grep -Fq 'userIntegerForKey:@"subTaskIntervalSeconds" defaultValue:3' "$source_file"
grep -Fq 'arc4random_uniform(801)' "$source_file"

echo "[2/4] Checking all 4 subtask engines wire nextSubTaskDelayWithExtraMin:..."
delay_call_count="$(grep -c 'nextSubTaskDelayWithExtraMin:' "$source_file")"
if [ "$delay_call_count" -lt 9 ]; then
    echo "FAIL: Expected at least 9 occurrences of nextSubTaskDelayWithExtraMin: in AntForestManager.m, found $delay_call_count"
    exit 1
fi

echo "[3/4] Checking serial timeout scaling for large subtask intervals..."
grep -Fq 'scaledSerialTimeout:' "$source_file"
timeout_scale_count="$(grep -c 'scaledSerialTimeout:' "$source_file")"
if [ "$timeout_scale_count" -lt 15 ]; then
    echo "FAIL: Expected at least 15 occurrences of scaledSerialTimeout: in AntForestManager.m, found $timeout_scale_count"
    exit 1
fi

echo "[4/4] Checking UI dual-slider panel & clamping (3~20s)..."
grep -Fq 'subTaskSlider' "$entry_file"
grep -Fq 'subSlider.minimumValue = 3; subSlider.maximumValue = 20;' "$entry_file"
grep -Fq 'setUserInteger:subSec forKey:@"subTaskIntervalSeconds"' "$entry_file"
grep -Fq '子任务执行间隔' "$entry_file"

echo "✅ All Sub-Task Interval (3~20s + jitter) & Timeout Scaling checks passed!"
