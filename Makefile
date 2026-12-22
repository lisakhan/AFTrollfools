SDK := $(shell xcrun --sdk iphoneos --show-sdk-path)
CLANG := $(shell xcrun --sdk iphoneos --find clang)
VERSION := v3.3.6
TARGET := build/AntForestPort-$(VERSION).dylib
IOS14_TARGET := build/AntForestPort-$(VERSION)-iOS14.dylib
SOURCES := PortEntry.m antforest/AntForestManager.m antforest/StepSimulator.m antforest/DebugTool/Tool.m antforest/DebugTool/UIView+Toast.m
INCLUDES := -Iantforest -Iantforest/Headers/PSDJsBridge -Iantforest/Headers/PSDJsBridge/Protocol -Iantforest/DebugTool
FRAMEWORKS := -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics -framework WebKit
CFLAGS := -Os -g0 -fobjc-arc -fvisibility=hidden -DNDEBUG -DNS_BLOCK_ASSERTIONS=1 -DENABLE_PROBE_LOGS=0 -DENABLE_RAIN_CANVAS_PROBE=0
LDFLAGS := -dynamiclib -Wl,-dead_strip,-x,-S

.PHONY: all clean test ios14

all: $(TARGET)

ios14: $(IOS14_TARGET)

test:
	sh tests/check_water_gift_recheck.sh
	sh tests/check_reward_patrol_paths.sh
	sh tests/check_ocean_task_paths.sh
	sh tests/check_manor_automation_paths.sh
	sh tests/check_farm_task_paths.sh
	sh tests/check_auto_revive_paths.sh
	sh tests/check_global_probe_multiuser_serial.sh
	sh tests/check_watering_bubble_separation.sh
	sh tests/check_step_simulator_schedule_monotonic.sh
	sh tests/check_subtask_interval.sh

$(TARGET): $(SOURCES)
	@mkdir -p build
	$(CLANG) -target arm64-apple-ios15.0 -isysroot $(SDK) $(CFLAGS) $(LDFLAGS) $(SOURCES) $(INCLUDES) $(FRAMEWORKS) -o $@

$(IOS14_TARGET): $(SOURCES)
	@mkdir -p build
	$(CLANG) -target arm64-apple-ios14.0 -isysroot $(SDK) $(CFLAGS) $(LDFLAGS) $(SOURCES) $(INCLUDES) $(FRAMEWORKS) -o $@

clean:
	rm -rf build
