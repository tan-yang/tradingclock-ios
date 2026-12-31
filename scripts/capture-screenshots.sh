#!/usr/bin/env bash
# 在 macOS 上用 iOS 模拟器批量截取 App Store 上架截图（iPhone 6.3"/6.9" + iPad 13"）。
#
# 用法：
#   APP_PATH=build/SimDerivedData/Build/Products/Debug-iphonesimulator/TradingClock.app \
#     bash scripts/capture-screenshots.sh [out_dir]
#
# 环境变量：
#   BUNDLE_ID     默认 com.yang.tradingclock
#   LAUNCH_WAIT   每次启动后的等待秒数，默认 6
#   SKIP_LARGE    1 = 跳过 6.9" 大屏那组（省时间）
#   SKIP_IPAD     1 = 跳过 iPad 13" 那组
#
# 画面内容由 App 内的截图开关决定（见 App/ShotMode.swift，通过启动参数传入），
# 输出为无 alpha 通道的 JPG，符合 App Store Connect 规格。
set -euo pipefail

APP_PATH="${APP_PATH:?set APP_PATH to a .app built for the iOS simulator}"
BUNDLE_ID="${BUNDLE_ID:-com.yang.tradingclock}"
OUT="${1:-${OUT_DIR:-screenshots}}"
LAUNCH_WAIT="${LAUNCH_WAIT:-6}"
SKIP_LARGE="${SKIP_LARGE:-0}"
SKIP_IPAD="${SKIP_IPAD:-0}"

log() { printf '==> %s\n' "$*"; }
fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

for tool in xcrun python3 sips; do
  command -v "$tool" >/dev/null 2>&1 || fail "$tool is required"
done
[[ -d "$APP_PATH" ]] || fail "app not found: $APP_PATH"

# class | 模拟器候选名（按顺序匹配） | 允许的像素尺寸 | App Store Connect 槽位
CLASSES=(
  "iphone-6.3-medium|iPhone 17 Pro,iPhone 16 Pro,iPhone 15 Pro,iPhone 17|1206x2622 1179x2556|iPhone with Dynamic Island (medium display) - required"
  "iphone-6.9-large|iPhone 17 Pro Max,iPhone 16 Pro Max,iPhone 17 Pro Max,iPhone 16 Plus|1320x2868 1290x2796 1260x2736|iPhone with Dynamic Island (large display) - recommended"
  "ipad-13|iPad Pro 13-inch,iPad Pro 13,iPad Pro 12.9|2064x2752 2048x2732|iPad 13-inch display - required if app runs on iPad"
)

# label | 启动参数
SHOTS=(
  "01-markets-deep-space|-TCScene markets -TCTheme dark -TCLang en"
  "02-markets-glacier|-TCScene markets -TCTheme glacier -TCLang zh"
  "03-markets-mocha|-TCScene markets -TCTheme mocha -TCLang en"
  "04-settings-overview|-TCScene settings -TCTheme dark -TCLang en"
  "05-settings-amber-dawn|-TCScene settings -TCTheme light -TCLang zh"
  "06-settings-reminders|-TCScene settings -TCTheme glacier -TCLang en -TCScroll notifications"
  "07-settings-languages|-TCScene settings -TCTheme pink -TCLang ja -TCScroll language"
)

shots_for() {
  case "$1" in
    iphone-6.3-medium) printf '%s\n' "${SHOTS[@]}" ;;
    iphone-6.9-large) printf '%s\n' "${SHOTS[@]:0:5}" ;;
    ipad-13) printf '%s\n' "${SHOTS[@]:0:5}" ;;
    *) fail "unknown class $1" ;;
  esac
}

# 解析候选设备名 -> "udid\n实际设备名"
resolve_device() {
  python3 - "$1" <<'PY'
import json, re, subprocess, sys

candidates = [c.strip() for c in sys.argv[1].split(",") if c.strip()]
data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "--json"]))
# `simctl list devices --json` has no top-level "runtimes" key; the runtime
# identifiers are the keys of "devices".
devices = data.get("devices", {})
rt_re = re.compile(r"^com\.apple\.CoreSimulator\.SimRuntime\.iOS-(\d+)(?:[._-](\d+))?")

runtimes = []
for rid, devs in devices.items():
    m = rt_re.match(rid)
    if not m:
        continue
    usable = [d for d in devs if d.get("isAvailable", True) and d.get("state") != "Deleting"]
    if usable:
        runtimes.append(((int(m.group(1)), int(m.group(2) or 0)), rid))
if not runtimes:
    sys.exit("no usable iOS simulator runtime; runtime keys: " + ", ".join(sorted(devices)))
runtimes.sort(reverse=True)


def name_ok(name, cand):
    if name == cand:
        return True
    if not name.startswith(cand):
        return False
    tail = name[len(cand):]
    blocked = any(k in tail for k in ("Max", "Plus", "mini"))
    return not blocked or tail.strip().startswith("(")


for _, rid in runtimes:
    for dev in data["devices"].get(rid, []):
        if not dev.get("isAvailable", True):
            continue
        for cand in candidates:
            if name_ok(dev["name"], cand):
                print(dev["udid"])
                print(dev["name"])
                sys.exit(0)

available = ", ".join(sorted({d["name"] for d in data["devices"].get(runtimes[0][1], [])}))
sys.exit(f"no simulator matched {candidates}; available on {runtimes[0][1]}: {available}")
PY
}

check_size() {
  local file="$1"; shift
  local dims w h pair ok=0
  dims="$(sips -g pixelWidth -g pixelHeight "$file" | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w"x"h}')"
  for allowed in "$@"; do
    [[ "$dims" == "$allowed" ]] && ok=1
  done
  if [[ "$ok" != 1 ]]; then
    fail "$file is $dims, expected one of: $*"
  fi
  local bytes
  bytes="$(wc -c < "$file" | tr -d ' ')"
  if [[ "$bytes" -lt 60000 ]]; then
    fail "$file looks blank (${bytes} bytes)"
  fi
  printf '    size OK %s, %s KB\n' "$dims" "$((bytes / 1024))"
}

capture_class() {
  local spec="$1"
  local class cands sizes slot
  class="${spec%%|*}"; local rest="${spec#*|}"
  cands="${rest%%|*}"; rest="${rest#*|}"
  sizes="${rest%%|*}"; slot="${rest#*|}"

  if [[ "$class" == "iphone-6.9-large" && "$SKIP_LARGE" == "1" ]]; then
    log "skip $class (SKIP_LARGE=1)"; return 0
  fi
  if [[ "$class" == "ipad-13" && "$SKIP_IPAD" == "1" ]]; then
    log "skip $class (SKIP_IPAD=1)"; return 0
  fi

  local resolved udid name
  if ! resolved="$(resolve_device "$cands" 2>&1)"; then
    fail "[$class] $resolved"
  fi
  udid="$(printf '%s' "$resolved" | sed -n 1p)"
  name="$(printf '%s' "$resolved" | sed -n 2p)"
  log "$class -> $name ($udid) [$slot]"

  mkdir -p "$OUT/$class"
  xcrun simctl boot "$udid" 2>/dev/null || true
  xcrun simctl bootstatus "$udid" -b >/dev/null
  # 冻结背景动效 + 固定状态栏，让每次截图内容稳定
  xcrun simctl spawn "$udid" defaults write com.apple.Accessibility ReduceMotionEnabled --bool true 2>/dev/null || true
  xcrun simctl status-bar "$udid" set --time 9:41 --batteryLevel 100 --batteryState charged \
    --dataNetwork wifi --wifiBars 3 --cellularBars 4 2>/dev/null || true
  xcrun simctl install "$udid" "$APP_PATH"

  while IFS= read -r shot; do
    [[ -z "$shot" ]] && continue
    local label="${shot%%|*}" args="${shot#*|}"
    # shellcheck disable=SC2086
    xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID" $args >/dev/null
    sleep "$LAUNCH_WAIT"
    xcrun simctl io "$udid" screenshot "$OUT/$class/$label.png"
    sips -s format jpeg -s formatOptions 95 "$OUT/$class/$label.png" --out "$OUT/$class/$label.jpg" >/dev/null
    # shellcheck disable=SC2086
    check_size "$OUT/$class/$label.jpg" $sizes
    printf '    captured %s/%s\n' "$class" "$label"
  done < <(shots_for "$class")

  xcrun simctl terminate "$udid" "$BUNDLE_ID" 2>/dev/null || true
  xcrun simctl shutdown "$udid" 2>/dev/null || true
}

log "capturing screenshots from $APP_PATH into $OUT"
for spec in "${CLASSES[@]}"; do
  capture_class "$spec"
done

log "manifest"
{
  printf '# App Store screenshots\n'
  printf 'generated: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf 'bundle: %s\n\n' "$BUNDLE_ID"
  for spec in "${CLASSES[@]}"; do
    class="${spec%%|*}"; rest="${spec#*|}"; rest="${rest#*|}"; sizes="${rest%%|*}"; slot="${rest#*|}"
    printf '%s -> %s\n' "$class" "$slot"
    printf '  accepted: %s\n' "$sizes"
    for f in "$OUT/$class"/*.jpg; do
      [[ -e "$f" ]] || continue
      dims="$(sips -g pixelWidth -g pixelHeight "$f" | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w"x"h}')"
      printf '  %s (%s)\n' "${f#"$OUT"/}" "$dims"
    done
    printf '\n'
  done
} | tee "$OUT/MANIFEST.txt"

# 交付用 JPG（无 alpha）；PNG 仅留作二次设计
required_ok=1
for class in iphone-6.3-medium ipad-13; do
  count="$(find "$OUT/$class" -maxdepth 1 -name '*.jpg' 2>/dev/null | wc -l | tr -d ' ')"
  if [[ "$count" -lt 1 ]]; then
    printf 'error: no screenshots captured for required class %s\n' "$class" >&2
    required_ok=0
  fi
done
[[ "$required_ok" == 1 ]] || exit 1

log "done: $(find "$OUT" -name '*.jpg' | wc -l | tr -d ' ') jpg + $(find "$OUT" -name '*.png' | wc -l | tr -d ' ') png in $OUT"
