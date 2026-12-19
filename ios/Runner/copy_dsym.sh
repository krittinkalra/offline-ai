#!/bin/bash

# Copy llama.framework.dSYM to DWARF_DSYM_FOLDER_PATH
# Xcode will automatically include dSYMs from this location in the archive

DSYM_SOURCE="$PROJECT_DIR/Frameworks/llama.framework.dSYM"

if [ -d "$DSYM_SOURCE" ]; then
    # Copy to DWARF_DSYM_FOLDER_PATH if set (Release builds)
    if [ -n "$DWARF_DSYM_FOLDER_PATH" ]; then
        DSYM_DEST="$DWARF_DSYM_FOLDER_PATH/llama.framework.dSYM"
        echo "Copying llama.framework.dSYM to: $DSYM_DEST"
        mkdir -p "$DWARF_DSYM_FOLDER_PATH"
        cp -R "$DSYM_SOURCE" "$DSYM_DEST"
        echo "✅ dSYM copied successfully"
    else
        # Fallback: copy to built products directory
        if [ -n "$BUILT_PRODUCTS_DIR" ]; then
            DSYM_DEST="$BUILT_PRODUCTS_DIR/llama.framework.dSYM"
            echo "Copying llama.framework.dSYM to built products: $DSYM_DEST"
            mkdir -p "$(dirname "$DSYM_DEST")"
            cp -R "$DSYM_SOURCE" "$DSYM_DEST"
            echo "✅ dSYM copied to built products"
        else
            echo "⚠️  Neither DWARF_DSYM_FOLDER_PATH nor BUILT_PRODUCTS_DIR is set"
        fi
    fi
else
    echo "⚠️  dSYM not found at: $DSYM_SOURCE"
    exit 1
fi

