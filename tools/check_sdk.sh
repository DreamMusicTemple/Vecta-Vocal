#!/bin/sh
# check_sdk.sh — Xcode build phase. App Store / TestFlight builds of Vektur
# Vocal must be built with the iOS 27 SDK or later (Xcode 27+). Release builds
# (archives) fail below that; Debug only warns. The deployment target
# (minimum OS, iOS 17) is unaffected.
MIN=${VV_MIN_SDK_MAJOR:-27}
major=$(printf '%s' "${SDK_VERSION:-0}" | cut -d. -f1)
if [ "$major" -lt "$MIN" ]; then
  msg="Built with the ${PLATFORM_NAME} ${SDK_VERSION} SDK (Xcode ${XCODE_PRODUCT_BUILD_VERSION:-?}). TestFlight builds need the ${MIN} SDK or later: install Xcode ${MIN} or newer."
  if [ "${CONFIGURATION}" = "Release" ]; then echo "error: $msg"; exit 1; else echo "warning: $msg"; fi
fi
echo "SDK check: ${PLATFORM_NAME} ${SDK_VERSION} (minimum ${MIN}) — ok"
