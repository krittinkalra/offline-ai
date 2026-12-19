#!/bin/sh

set -e

FRAMEWORK_SOURCE="${PROJECT_DIR}/Frameworks/llama.framework"
FRAMEWORKS_DEST_DIR="${TARGET_BUILD_DIR}/${FRAMEWORKS_FOLDER_PATH}"
FRAMEWORK_DEST="${FRAMEWORKS_DEST_DIR}/llama.framework"

if [ "${PLATFORM_NAME}" = "iphonesimulator" ]; then
  echo "Skipping llama.framework for simulator build"
  exit 0
fi

if [ ! -d "${FRAMEWORK_SOURCE}" ]; then
  echo "error: llama.framework not found at ${FRAMEWORK_SOURCE}" >&2
  exit 1
fi

mkdir -p "${FRAMEWORKS_DEST_DIR}"
rm -rf "${FRAMEWORK_DEST}"
cp -R "${FRAMEWORK_SOURCE}" "${FRAMEWORK_DEST}"

if [ -n "${EXPANDED_CODE_SIGN_IDENTITY}" ]; then
  /usr/bin/codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY}" --preserve-metadata=identifier,entitlements "${FRAMEWORK_DEST}"
fi

echo "Embedded llama.framework at ${FRAMEWORK_DEST}"
