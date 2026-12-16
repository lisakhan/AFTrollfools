#!/bin/sh
set -eu

root_dir="$(cd "$(dirname "$0")/.." && pwd)"
header_file="$root_dir/antforest/AntForestManager.h"
source_file="$root_dir/antforest/AntForestManager.m"
entry_file="$root_dir/PortEntry.m"

echo "[1/3] Checking AntForestManager.h watering bubble separation declarations..."
grep -Fq 'enableCollectWateringBubbles' "$header_file"
grep -Fq 'collectBubbles:(NSString*)uid bubblesId:(NSString*)bids isWateringGift:(BOOL)isWateringGift' "$header_file"

echo "[2/3] Checking AntForestManager.m watering bubble filtering & default-OFF gating..."
grep -Fq 'afStringIndicatesFriendWatering' "$source_file"
grep -Fq 'afIsFriendWateringBubble' "$source_file"
grep -Fq 'userBoolForKey:@"enableCollectWateringBubbles" defaultValue:NO' "$source_file"
grep -Fq '@"enableCollectWateringBubbles"' "$source_file"
grep -Fq 'sSkippedWateringBids' "$source_file"
grep -Fq 'BOOL needQueryMyHome = (self.enableSelfCollect || self.enableCollectWateringBubbles)' "$source_file"
grep -Fq 'if (isWateringGift)' "$source_file"
grep -Fq 'if (!self.enableCollectWateringBubbles)' "$source_file"
grep -Fq '已跳过好友浇水能量球' "$source_file"
grep -Fq '收取好友浇水能量球' "$source_file"
grep -Fq 'isAnimalWatering' "$source_file"
grep -Fq 'collectBubbles:targetUid bubblesId:bid isWateringGift:YES' "$source_file"
grep -Fq 'collectBubbles:bUserId bubblesId:bid isWateringGift:NO' "$source_file"

echo "[3/3] Checking PortEntry.m UI toggle & copy..."
grep -Fq 'collectWateringSwitch' "$entry_file"
grep -Fq 'toggleCollectWateringBubbles:' "$entry_file"
grep -Fq '收取好友浇水能量' "$entry_file"
grep -Fq '自动窃取好友成熟能量（不含好友浇水球）' "$entry_file"
grep -Fq '优先收取本人森林产生的成熟能量（不含好友浇水球）' "$entry_file"
grep -Fq '收取好友浇水球=%@' "$entry_file"
if grep -En 'standardUserDefaults.*enableCollectWateringBubbles' "$entry_file"; then
    echo "FAIL: PortEntry.m has direct standardUserDefaults access for enableCollectWateringBubbles"
    exit 1
fi

echo "✅ All watering bubble separation checks passed!"
