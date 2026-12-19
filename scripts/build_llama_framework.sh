#!/bin/bash

# Build script for llama.cpp macOS framework
# This script compiles llama.cpp as a framework for macOS App Store distribution

set -e

echo "🚀 Building llama.cpp framework for macOS..."

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check if we're on macOS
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

# Directory setup
LLAMA_DIR="llama.cpp"
FRAMEWORK_NAME="llama.framework"
BUILD_DIR="build"
FRAMEWORK_OUTPUT="macos/Frameworks"
MACOS_DEPLOYMENT_TARGET="${MACOS_DEPLOYMENT_TARGET:-12.0}"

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

echo -e "${YELLOW}Step 2: Building llama.cpp for macOS with CMake...${NC}"
echo "🎯 Using macOS deployment target: ${MACOS_DEPLOYMENT_TARGET}"

# Build universal by default so App Store validation passes for Intel Macs too.
MACOS_ARCHS="${MACOS_ARCHS:-arm64;x86_64}"
echo "🧩 Building architectures: ${MACOS_ARCHS}"

# Keep Metal enabled for accelerated path on supported devices.
# RPC lets other devices run part of the model (multi-device mode).
CMAKE_FLAGS="-DLLAMA_METAL=ON -DGGML_RPC=ON"

# Create build directory
BUILD_DIR="build"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

# Configure with CMake
# Use RelWithDebInfo to include debug symbols for dSYM generation
echo "🔧 Configuring CMake..."
cmake .. -DCMAKE_BUILD_TYPE=RelWithDebInfo \
         -DBUILD_SHARED_LIBS=OFF \
         -DCMAKE_OSX_ARCHITECTURES="$MACOS_ARCHS" \
         -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOS_DEPLOYMENT_TARGET" \
         -DCMAKE_CXX_FLAGS_RELWITHDEBINFO="-g -O2" \
         $CMAKE_FLAGS

# Build llama.cpp
echo "🔨 Compiling llama.cpp with debug symbols..."
BUILD_JOBS="${BUILD_JOBS:-4}"
cmake --build . --config RelWithDebInfo -j"${BUILD_JOBS}"

# Go back to llama.cpp directory
cd ..

echo -e "${YELLOW}Step 3: Creating framework structure...${NC}"

# Create proper framework bundle structure (Apple requires Versions directory)
cd ..
FRAMEWORK_PATH="$FRAMEWORK_OUTPUT/$FRAMEWORK_NAME"
VERSION="A"

# Remove old framework if it exists
rm -rf "$FRAMEWORK_PATH"

# Create Versions/A structure
mkdir -p "$FRAMEWORK_PATH/Versions/$VERSION/Headers"
mkdir -p "$FRAMEWORK_PATH/Versions/$VERSION/Resources"

# Find all static libraries in the build directory
echo "🔍 Searching for built libraries..."
ALL_LIBS=$(find "$LLAMA_DIR/$BUILD_DIR" -name "*.a" -type f 2>/dev/null | sort)

if [ -z "$ALL_LIBS" ]; then
    echo "❌ No static libraries found in build directory"
    echo "   Searched in: $LLAMA_DIR/$BUILD_DIR"
    echo "   Please check the CMake build output"
    echo "   Try running: cd $LLAMA_DIR/$BUILD_DIR && find . -name '*.a'"
    exit 1
fi

echo "📦 Found static libraries:"
echo "$ALL_LIBS" | while read lib; do
    echo "   - $lib"
done

# Build the linker command with all libraries
# Order matters: ggml should come before llama
LIB_ARGS=""
for lib in $ALL_LIBS; do
    if [[ "$lib" == *"ggml"* ]]; then
        # Prepend ggml libraries (they should be linked first)
        LIB_ARGS="$lib $LIB_ARGS"
    else
        # Append other libraries
        LIB_ARGS="$LIB_ARGS $lib"
    fi
done

echo "📦 Creating dynamic library for framework..."
echo "   Linking libraries in order: $LIB_ARGS"

# Create dynamic library from all static libraries
# Note: We link against C++ standard library and curl if available
CURL_FLAG=""
if pkg-config --exists libcurl 2>/dev/null || [ -f "/usr/lib/libcurl.dylib" ] || [ -f "/opt/homebrew/lib/libcurl.dylib" ]; then
    CURL_FLAG="-lcurl"
    echo "   Found curl library, will link against it"
else
    echo "   ⚠️  curl not found - some download features may not work"
fi

# Build with debug symbols for dSYM generation
# One -arch per architecture, or clang links only the host one.
ARCH_FLAGS=""
for arch in ${MACOS_ARCHS//;/ }; do ARCH_FLAGS="$ARCH_FLAGS -arch $arch"; done
clang++ -shared -g $ARCH_FLAGS -o "$FRAMEWORK_PATH/Versions/$VERSION/llama" \
    -Wl,-all_load $LIB_ARGS \
    -lc++ \
    $CURL_FLAG \
    -mmacosx-version-min="$MACOS_DEPLOYMENT_TARGET" \
    -framework Accelerate \
    -framework Foundation \
    -framework Metal \
    -framework MetalKit \
    -install_name "@rpath/$FRAMEWORK_NAME/Versions/$VERSION/llama" \
    -compatibility_version 1.0.0 \
    -current_version 1.0.0 \
    -stdlib=libc++

# Generate dSYM file
echo "📦 Generating dSYM file..."
dsymutil "$FRAMEWORK_PATH/Versions/$VERSION/llama" -o "$FRAMEWORK_OUTPUT/$FRAMEWORK_NAME.dSYM"
if [ -d "$FRAMEWORK_OUTPUT/$FRAMEWORK_NAME.dSYM" ]; then
    echo "✅ dSYM created at: $FRAMEWORK_OUTPUT/$FRAMEWORK_NAME.dSYM"
else
    echo "⚠️  Warning: dSYM generation failed, but continuing..."
fi

# Copy headers
echo "📋 Copying headers..."
if [ -f "$LLAMA_DIR/llama.h" ]; then
    cp "$LLAMA_DIR/llama.h" "$FRAMEWORK_PATH/Versions/$VERSION/Headers/"
    echo "✅ Copied llama.h"
else
    echo "⚠️  llama.h not found in $LLAMA_DIR, searching..."
    FOUND_HEADER=$(find "$LLAMA_DIR" -name "llama.h" -type f 2>/dev/null | head -1)
    if [ -n "$FOUND_HEADER" ] && [ -f "$FOUND_HEADER" ]; then
        cp "$FOUND_HEADER" "$FRAMEWORK_PATH/Versions/$VERSION/Headers/"
        echo "✅ Found and copied llama.h from: $FOUND_HEADER"
    else
        echo "⚠️  llama.h not found - framework may not work correctly"
    fi
fi

# Create Info.plist for framework
cat > "$FRAMEWORK_PATH/Versions/$VERSION/Resources/Info.plist" << EOF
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
    <key>LSMinimumSystemVersion</key>
    <string>${MACOS_DEPLOYMENT_TARGET}</string>
</dict>
</plist>
EOF

# Create module map
cat > "$FRAMEWORK_PATH/Versions/$VERSION/Headers/module.modulemap" << EOF
framework module llama {
    umbrella header "llama.h"
    export *
    module * { export * }
}
EOF

# Create required symlinks for proper framework structure
echo "🔗 Creating framework symlinks..."
cd "$FRAMEWORK_PATH"

# Create Versions/Current -> Versions/A
ln -sf "$VERSION" "Versions/Current"

# Create root-level symlinks
ln -sf "Versions/Current/llama" "llama"
ln -sf "Versions/Current/Headers" "Headers"
ln -sf "Versions/Current/Resources" "Resources"

cd - > /dev/null

echo -e "${GREEN}✅ Framework created at: $FRAMEWORK_OUTPUT/$FRAMEWORK_NAME${NC}"
echo "   Structure: Versions/$VERSION/ with proper symlinks"
echo ""
echo "📝 Next steps:"
echo "1. Open macos/Runner.xcworkspace in Xcode"
echo "2. Drag $FRAMEWORK_OUTPUT/$FRAMEWORK_NAME into the project"
echo "3. Add to 'Frameworks, Libraries, and Embedded Content'"
echo "4. Ensure 'Code Sign On Copy' is enabled"
echo "5. Build and test!"

