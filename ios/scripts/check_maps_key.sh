#!/bin/sh
# Xcode build phase "Check Google Maps key" (Runner target).
#
# MAPS_API_KEY reaches Info.plist (GMSApiKey) from Flutter/Secrets.xcconfig,
# which Debug/Release.xcconfig pull in with `#include?` — a missing file is
# skipped without a word, and AppDelegate then never calls
# GMSServices.provideAPIKey, so every map renders grey. This phase makes
# that loud: a Release build fails, any other configuration warns.
#
# A CI job that builds Release without shipping it (e.g. a compile check)
# can set ALLOW_MISSING_MAPS_KEY=1 to downgrade the failure to a warning.
#
# Never prints the key.

key="${MAPS_API_KEY:-}"
placeholder="your-google-maps-ios-key"

problem=""
if [ -z "$key" ]; then
  problem="MAPS_API_KEY is empty"
elif [ "$key" = "$placeholder" ]; then
  problem="MAPS_API_KEY is still the Secrets.example.xcconfig placeholder"
fi

if [ -n "$problem" ]; then
  message="$problem — Google Maps will render grey. Copy ios/Flutter/Secrets.example.xcconfig to ios/Flutter/Secrets.xcconfig and set the iOS key, or in CI run ios/scripts/write_secrets_xcconfig.sh with MAPS_API_KEY set."
  case "${CONFIGURATION:-}" in
    Release*)
      if [ "${ALLOW_MISSING_MAPS_KEY:-0}" = "1" ]; then
        echo "warning: $message (allowed by ALLOW_MISSING_MAPS_KEY=1)"
        exit 0
      fi
      echo "error: $message"
      exit 1
      ;;
    *)
      echo "warning: $message"
      exit 0
      ;;
  esac
fi

# Google API keys are 39 characters starting with "AIza"; anything else is
# most likely a paste error. Only a warning — Google may change the format.
case "$key" in
  AIza*) ;;
  *) echo "warning: MAPS_API_KEY doesn't look like a Google API key (expected it to start with AIza)." ;;
esac
if [ "${#key}" -ne 39 ]; then
  echo "warning: MAPS_API_KEY is ${#key} characters long; Google API keys are usually 39."
fi
exit 0
