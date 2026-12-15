#!/usr/bin/env bash
# CorpayssDesk: verify a built DMG the way a user's Mac will see it.
#
# Usage: corpayss-macos-verify.sh <dmg> <app-name> <expected-archs> <signed: true|false>
#
# - codesign --verify --deep --strict on the DMG and on the app copied out of it
# - signed only: spctl on the DMG (after notarization + staple) and on the app
# - lipo -archs of the main executable, `service` and FlutterMacOS
# - `--version` smoke test, then a real launch: the process must still be alive after
#   15 s and no crash report may appear (this is what caught the ad-hoc + hardened-runtime
#   "different Team IDs" dyld abort that `--version` alone does not reproduce).

set -euo pipefail

dmg=$1
app_name=$2
expected_archs=$3
signed=$4

work="${RUNNER_TEMP:-/tmp}/corpayss-verify"
mount="$work/mount"
rm -rf "$work"
mkdir -p "$mount" "$work/app"

cleanup() {
  pkill -f "$work/app/$app_name.app/Contents/MacOS/" 2>/dev/null || true
  hdiutil detach "$mount" -quiet 2>/dev/null || hdiutil detach "$mount" -force -quiet 2>/dev/null || true
}
trap cleanup EXIT

fail() { echo "::error::$*"; exit 1; }

echo "== DMG signature =="
if [[ "$signed" == "true" ]]; then
  codesign --verify --deep --strict --verbose=2 "$dmg"
  spctl -a -t open --context context:primary-signature -vv "$dmg"
  xcrun stapler validate "$dmg"
else
  echo "unsigned build: skipping DMG spctl/staple checks"
fi

echo "== Mount and copy the app =="
hdiutil attach "$dmg" -nobrowse -readonly -mountpoint "$mount" -quiet
test -d "$mount/$app_name.app" || fail "$dmg does not contain $app_name.app"
cp -R "$mount/$app_name.app" "$work/app/"
hdiutil detach "$mount" -quiet
app="$work/app/$app_name.app"

echo "== App signature =="
codesign --verify --deep --strict --verbose=2 "$app"
codesign -dvv "$app" 2>&1 | grep -E "^(Identifier|Authority|TeamIdentifier|Timestamp|Runtime Version)=|flags=" || true
if [[ "$signed" == "true" ]]; then
  spctl --assess --type execute -vv "$app"
  codesign -d --entitlements :- "$app" 2>/dev/null | plutil -p - | grep -E "audio-input|camera|allow-jit" || true
fi

echo "== Architectures (expected: $expected_archs) =="
for bin in "$app/Contents/MacOS/$app_name" "$app/Contents/MacOS/service" "$app/Contents/Frameworks/FlutterMacOS.framework/FlutterMacOS"; do
  test -f "$bin" || fail "missing binary $bin"
  archs=$(lipo -archs "$bin")
  echo "$bin: $archs"
  case " $archs " in
    *" $expected_archs "*) ;;
    *) fail "$bin is built for '$archs', expected '$expected_archs'" ;;
  esac
done

echo "== --version =="
reported=$("$app/Contents/MacOS/$app_name" --version)
echo "reports: $reported"

echo "== Launch test (15 s) =="
marker="$work/launch-marker"
touch "$marker"
sleep 1
open -n "$app"
sleep 15
if pgrep -f "$app/Contents/MacOS/$app_name" > /dev/null; then
  echo "process alive after 15 s"
else
  echo "::group::system log for $app_name"
  log show --last 1m --predicate "process == \"$app_name\" OR eventMessage CONTAINS \"$app_name\"" 2>/dev/null | tail -n 60 || true
  echo "::endgroup::"
  fail "$app_name exited within 15 s of launch"
fi
reports=$(find "$HOME/Library/Logs/DiagnosticReports" /Library/Logs/DiagnosticReports -maxdepth 1 \
  \( -name "${app_name}*" -o -name "service*" \) -newer "$marker" 2>/dev/null || true)
if [[ -n "$reports" ]]; then
  echo "::group::crash reports"
  for r in $reports; do echo "--- $r"; head -n 60 "$r"; done
  echo "::endgroup::"
  fail "crash report written after launch"
fi
pkill -f "$app/Contents/MacOS/" || true
echo "launch test passed"
