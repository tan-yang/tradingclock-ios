#!/usr/bin/env bash
# 校验未签名 IPA 的结构、架构与 Info.plist。Linux 和 macOS 都可运行。
set -euo pipefail

IPA="${1:-build/HelloNative-unsigned.ipa}"
APP_NAME="${APP_NAME:-TradingClock}"
EXPECTED_MIN_IOS="${EXPECTED_MIN_IOS:-26.0}"

fail() {
  echo "error: $*" >&2
  exit 1
}

[[ -f "$IPA" ]] || fail "IPA not found: $IPA"
command -v unzip >/dev/null 2>&1 || fail "unzip is required"
command -v python3 >/dev/null 2>&1 || fail "python3 is required"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

unzip -q "$IPA" -d "$WORK_DIR"

APP="$WORK_DIR/Payload/$APP_NAME.app"
EXECUTABLE="$APP/$APP_NAME"
PLIST="$APP/Info.plist"

[[ -d "$APP" ]] || fail "missing Payload/$APP_NAME.app"
[[ -f "$EXECUTABLE" ]] || fail "missing executable: Payload/$APP_NAME.app/$APP_NAME"
[[ -f "$PLIST" ]] || fail "missing Info.plist"

if [[ -e "$APP/_CodeSignature" || -e "$APP/embedded.mobileprovision" ]]; then
  fail "IPA contains signature material; expected an unsigned build"
fi

if command -v file >/dev/null 2>&1; then
  FILE_INFO="$(file "$EXECUTABLE")"
  echo "$FILE_INFO"
  # 不同版本的 file 输出顺序不同：macOS 多为 "executable arm64"，Linux 多为 "arm64 executable"。
  case "$FILE_INFO" in
    *"Mach-O 64-bit"*arm64*) ;;
    *) fail "executable is not a 64-bit arm64 Mach-O binary" ;;
  esac
fi

python3 - "$PLIST" "$APP_NAME" "$EXPECTED_MIN_IOS" <<'PY'
import plistlib
import sys

plist_path, app_name, expected_min_ios = sys.argv[1:4]
with open(plist_path, "rb") as handle:
    info = plistlib.load(handle)

def require(condition, message):
    if not condition:
        print(f"error: Info.plist validation failed: {message}", file=sys.stderr)
        raise SystemExit(1)

require(info.get("CFBundleExecutable") == app_name, "CFBundleExecutable mismatch")
require(bool(info.get("CFBundleIdentifier")), "CFBundleIdentifier is empty")
require(bool(info.get("CFBundleShortVersionString")), "CFBundleShortVersionString is empty")
require(bool(info.get("CFBundleVersion")), "CFBundleVersion is empty")
require(info.get("MinimumOSVersion") == expected_min_ios,
        f"MinimumOSVersion is {info.get('MinimumOSVersion')!r}, expected {expected_min_ios!r}")
require(set(info.get("UIDeviceFamily", [])) == {1, 2}, "UIDeviceFamily must contain iPhone (1) and iPad (2)")
require("iPhoneOS" in info.get("CFBundleSupportedPlatforms", []), "CFBundleSupportedPlatforms missing iPhoneOS")
require(info.get("DTPlatformName") == "iphoneos", "DTPlatformName is not iphoneos")
require(len(info.get("UISupportedInterfaceOrientations", [])) > 0, "iPhone orientations missing")
require(len(info.get("UISupportedInterfaceOrientations~ipad", [])) > 0, "iPad orientations missing")

print(
    "Info.plist OK: "
    f"{info['CFBundleIdentifier']} {info['CFBundleShortVersionString']} ({info['CFBundleVersion']}), "
    f"minimum iOS {info['MinimumOSVersion']}, device families {sorted(info['UIDeviceFamily'])}"
)
PY

echo "OK: $IPA is a structurally valid unsigned arm64 IPA (iPhone + iPad, iOS >= $EXPECTED_MIN_IOS)."
