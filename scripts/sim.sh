#!/bin/bash
# Build, install and screenshot the iPhone app in the simulator.
#   scripts/sim.sh build                  build + install
#   scripts/sim.sh shot <name> [args...]  relaunch with `-shot <args>` and save screenshots/v3/<name>.png
set -e
cd "$(dirname "$0")/.."
U=${SIM_UDID:-$(xcrun simctl list devices booted | grep -o '[0-9A-F-]\{36\}' | head -1)}
case "$1" in
  build)
    (cd app/ios && xcodebuild -project Siesta.xcodeproj -scheme Siesta -destination "platform=iOS Simulator,id=$U" \
       -derivedDataPath build CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "error:|BUILD" | sort -u)
    xcrun simctl install "$U" app/ios/build/Build/Products/Debug-iphonesimulator/Siesta.app ;;
  shot)
    name=$2; shift 2
    xcrun simctl terminate "$U" vl.Siesta 2>/dev/null || true
    xcrun simctl launch "$U" vl.Siesta "$@" >/dev/null
    sleep ${WAIT:-6}
    mkdir -p screenshots/v3
    xcrun simctl io "$U" screenshot "screenshots/v3/$name.png" >/dev/null 2>&1 && echo "shot $name" ;;
  snap)
    xcrun simctl io "$U" screenshot "screenshots/v3/$2.png" >/dev/null 2>&1 && echo "shot $2" ;;
esac
