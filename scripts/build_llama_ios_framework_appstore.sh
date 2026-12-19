#!/bin/bash

# Build script for llama.cpp iOS framework for App Store submission
# This script creates a device-only (arm64) framework with flat structure
# No simulator architectures, no Versions/A structure

echo "🚀 Building llama.cpp framework for iOS App Store..."

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Check if we're on macOS (required for iOS builds)
if [[ "$OSTYPE" != "darwin"* ]]; then
    echo "❌ This script must be run on macOS"
    exit 1
fi

# Check for required tools
if ! command -v git &> /dev/null; then
    echo "❌ git is required but not installed"
    exit 1
fi

if ! command -v cmake &> /dev/null; then
    echo "❌ cmake is required but not installed"
    echo "   Install with: brew install cmake"
    exit 1
fi

if ! command -v xcodebuild &> /dev/null; then
    echo "❌ xcodebuild is required but not installed"
    echo "   Install Xcode from the App Store"
    exit 1
fi

# Directory setup
LLAMA_DIR="llama.cpp"
FRAMEWORK_NAME="llama.framework"
BUILD_DIR="build-ios-device"
FRAMEWORK_OUTPUT="ios/Frameworks"

# Pinned: lib/features/chat/data/services/llama_ffi_bindings.dart mirrors this
# version's llama.h, so bump both together.
LLAMA_TAG="${LLAMA_TAG:-b7358}"

echo -e "${YELLOW}Step 1: Getting llama.cpp ${LLAMA_TAG}...${NC}"
if [ ! -d "$LLAMA_DIR" ]; then
    git clone https://github.com/ggml-org/llama.cpp.git "$LLAMA_DIR"
fi
git -C "$LLAMA_DIR" fetch --tags --quiet
git -C "$LLAMA_DIR" -c advice.detachedHead=false checkout --quiet "refs/tags/${LLAMA_TAG}"

cd "$LLAMA_DIR"

# Temporarily rename tests, examples, and tools directories to avoid install errors
echo "📦 Temporarily disabling tests/examples/tools..."
if [ -d "tests" ]; then
    mv tests tests.disabled
fi
if [ -d "examples" ]; then
    mv examples examples.disabled
fi
if [ -d "tools" ]; then
    mv tools tools.disabled
fi

echo -e "${YELLOW}Step 2: Building llama.cpp for iOS device (arm64 only)...${NC}"

# Create build directory for iOS device
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

# Configure for iOS device (arm64 only)
# Using RelWithDebInfo to include debug symbols for crash reporting while still being optimized
echo "🔧 Configuring CMake for iOS device (arm64)..."
cmake .. -DCMAKE_BUILD_TYPE=RelWithDebInfo \
         -DBUILD_SHARED_LIBS=OFF \
         -DBUILD_TESTING=OFF \
         -DLLAMA_BUILD_TESTS=OFF \
         -DLLAMA_BUILD_EXAMPLES=OFF \
         -DLLAMA_BUILD_TOOLS=OFF \
         -DCMAKE_SYSTEM_NAME=iOS \
         -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
         -DCMAKE_OSX_ARCHITECTURES="arm64" \
         -DCMAKE_CXX_FLAGS_RELWITHDEBINFO="-g -O2" \
         -DGGML_METAL=ON \
         -DGGML_RPC=ON \
         -DLLAMA_CURL=OFF \
         -DCMAKE_SKIP_INSTALL_RULES=ON

# Build for device
echo "🔨 Compiling llama.cpp for iOS device (arm64)..."
cmake --build . --config RelWithDebInfo -j$(sysctl -n hw.ncpu)

cd ..

# Go back to llama.cpp directory
cd ..

echo -e "${YELLOW}Step 3: Creating App Store-compatible framework (flat structure, arm64 only)...${NC}"

# Create flat framework bundle structure (no Versions/A)
FRAMEWORK_PATH="$FRAMEWORK_OUTPUT/$FRAMEWORK_NAME"

# Remove old framework if it exists
rm -rf "$FRAMEWORK_PATH"

# Create flat framework structure (App Store compatible)
mkdir -p "$FRAMEWORK_PATH/Headers"
mkdir -p "$FRAMEWORK_PATH"

# Find all static libraries from device build
echo "🔍 Searching for built libraries (device)..."
DEVICE_LIBS=$(find "$LLAMA_DIR/$BUILD_DIR" -name "*.a" -type f 2>/dev/null | sort)

if [ -z "$DEVICE_LIBS" ]; then
    echo "❌ No static libraries found in build directory"
    exit 1
fi

echo "📦 Creating dynamic library for framework..."

# Get iOS SDK path
IOS_SDK=$(xcrun --sdk iphoneos --show-sdk-path)
DEVICE_ARCH="arm64"

# Build library list for arm64 device
ARCH_LIBS=""
for device_lib in $DEVICE_LIBS; do
    # Check if library contains arm64
    if lipo -info "$device_lib" 2>/dev/null | grep -q "arm64"; then
        ARCH_LIBS="$ARCH_LIBS $device_lib"
    fi
done

# Order libraries: ggml libraries first
ORDERED_LIBS=""
for lib in $ARCH_LIBS; do
    if [[ "$lib" == *"ggml"* ]]; then
        ORDERED_LIBS="$lib $ORDERED_LIBS"
    else
        ORDERED_LIBS="$ORDERED_LIBS $lib"
    fi
done

# Build device arm64 dylib with proper flags for App Store
echo "   Linking for architecture: $DEVICE_ARCH (device, App Store compatible)"
dylib_file="$FRAMEWORK_PATH/llama"

# Use xcrun with proper flags for App Store compatibility
xcrun --sdk iphoneos clang++ -shared \
    -arch "$DEVICE_ARCH" \
    -isysroot "$IOS_SDK" \
    -L"$IOS_SDK/usr/lib" \
    -F"$IOS_SDK/System/Library/Frameworks" \
    -Wl,-syslibroot,"$IOS_SDK" \
    -Wl,-platform_version,ios,13.0,13.0 \
    -Wl,-search_paths_first \
    -mios-version-min=13.0 \
    -Wl,-all_load $ORDERED_LIBS \
    -framework Accelerate \
    -framework Foundation \
    -framework Metal \
    -framework MetalKit \
    -install_name "@rpath/llama.framework/llama" \
    -compatibility_version 1.0.0 \
    -current_version 1.0.0 \
    -stdlib=libc++ \
    -fembed-bitcode \
    -o "$dylib_file" 2>&1 | grep -v "ld:" || true

# Check if file was created
if [ ! -f "$dylib_file" ] || [ ! -s "$dylib_file" ]; then
    echo "❌ Failed to create framework binary"
    exit 1
fi

echo "   ✅ Device arm64 dylib created successfully"

# Verify it's arm64 only
ARCH_INFO=$(lipo -info "$dylib_file" 2>&1)
if echo "$ARCH_INFO" | grep -q "x86_64"; then
    echo "❌ Framework still contains x86_64 architecture"
    exit 1
fi
if ! echo "$ARCH_INFO" | grep -q "arm64"; then
    echo "❌ Framework does not contain arm64 architecture"
    exit 1
fi
echo "   ✅ Verified: Framework contains only arm64"

# Copy headers
echo "📋 Copying headers..."
if [ -f "$LLAMA_DIR/include/llama.h" ]; then
    cp "$LLAMA_DIR/include/llama.h" "$FRAMEWORK_PATH/Headers/"
    echo "✅ Copied llama.h"
elif [ -f "$LLAMA_DIR/llama.h" ]; then
    cp "$LLAMA_DIR/llama.h" "$FRAMEWORK_PATH/Headers/"
    echo "✅ Copied llama.h"
else
    FOUND_HEADER=$(find "$LLAMA_DIR" -name "llama.h" -type f 2>/dev/null | head -1)
    if [ -n "$FOUND_HEADER" ] && [ -f "$FOUND_HEADER" ]; then
        cp "$FOUND_HEADER" "$FRAMEWORK_PATH/Headers/"
        echo "✅ Found and copied llama.h"
    else
        echo "⚠️  llama.h not found - framework may not work correctly"
    fi
fi

# Create Info.plist for framework (flat structure)
cat > "$FRAMEWORK_PATH/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>llama</string>
    <key>CFBundleIdentifier</key>
    <string>com.llamacpp.framework</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>llama</string>
    <key>CFBundlePackageType</key>
    <string>FMWK</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>MinimumOSVersion</key>
    <string>13.0</string>
</dict>
</plist>
EOF

# Create module map
cat > "$FRAMEWORK_PATH/Headers/module.modulemap" << EOF
framework module llama {
    umbrella header "llama.h"
    export *
    module * { export * }
}
EOF

# Generate dSYM file for crash reporting
echo "📦 Generating dSYM file..."
dsymutil "$FRAMEWORK_PATH/llama" -o "$FRAMEWORK_OUTPUT/$FRAMEWORK_NAME.dSYM"
if [ -d "$FRAMEWORK_OUTPUT/$FRAMEWORK_NAME.dSYM" ]; then
    echo "✅ dSYM created at: $FRAMEWORK_OUTPUT/$FRAMEWORK_NAME.dSYM"
    # Verify UUID matches
    FRAMEWORK_UUID=$(dwarfdump -u "$FRAMEWORK_PATH/llama" 2>/dev/null | grep "UUID:" | awk '{print $2}')
    DSYM_UUID=$(dwarfdump -u "$FRAMEWORK_OUTPUT/$FRAMEWORK_NAME.dSYM" 2>/dev/null | grep "UUID:" | awk '{print $2}')
    if [ "$FRAMEWORK_UUID" = "$DSYM_UUID" ]; then
        echo "✅ dSYM UUID matches framework UUID: $FRAMEWORK_UUID"
    else
        echo "⚠️  Warning: dSYM UUID may not match framework UUID"
    fi
else
    echo "⚠️  Warning: dSYM generation failed, but continuing..."
fi

# Restore directories
echo "📦 Restoring tests/examples/tools directories..."
if [ -d "$LLAMA_DIR/tests.disabled" ]; then
    mv "$LLAMA_DIR/tests.disabled" "$LLAMA_DIR/tests"
fi
if [ -d "$LLAMA_DIR/examples.disabled" ]; then
    mv "$LLAMA_DIR/examples.disabled" "$LLAMA_DIR/examples"
fi
if [ -d "$LLAMA_DIR/tools.disabled" ]; then
    mv "$LLAMA_DIR/tools.disabled" "$LLAMA_DIR/tools"
fi

# Verify framework was created
if [ -f "$FRAMEWORK_PATH/llama" ]; then
    echo -e "${GREEN}✅ App Store-compatible framework created successfully at: $FRAMEWORK_OUTPUT/$FRAMEWORK_NAME${NC}"
    echo "   Structure: Flat (no Versions/A)"
    echo "   Architecture: arm64 only"
    
    # Show framework info
    echo ""
    echo "📊 Framework details:"
    lipo -info "$FRAMEWORK_PATH/llama" | sed 's/^/   /'
    
    # Verify arm64 only
    if lipo -info "$FRAMEWORK_PATH/llama" 2>/dev/null | grep -q "Non-fat file.*is architecture: arm64"; then
        echo "   ✅ Device arm64 only (App Store ready)"
    elif lipo -info "$FRAMEWORK_PATH/llama" 2>/dev/null | grep -q "are: arm64"; then
        echo "   ✅ Device arm64 only (App Store ready)"
    else
        echo "   ⚠️  Warning: Framework may contain unsupported architectures"
        lipo -info "$FRAMEWORK_PATH/llama"
    fi
    
    echo ""
    echo "📝 Next steps:"
    echo "1. Clean build: flutter clean"
    echo "2. Rebuild: flutter build ios --release"
    echo "3. Archive and submit to App Store"
    echo ""
    echo "⚠️  Note: This framework is for devices only; the simulator isn't supported."
else
    echo -e "${RED}❌ Framework creation failed${NC}"
    exit 1
fi

