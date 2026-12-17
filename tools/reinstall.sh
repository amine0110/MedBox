#!/bin/zsh
# Rebuilds MedBox and reinstalls it on the iPhone (over Wi-Fi or cable) when
# the free-account signature is about to expire (≤ 2 days left). Run by launchd
# every hour; `--force` reinstalls now.
# Medicines saved in the app are kept.
#
# macOS doesn't let background jobs read ~/Documents, so the scheduled run
# builds from a copy in ~/Library/Application Support/MedBoxReinstall.
# Running this script by hand from the project refreshes that copy first.
set -u
SRC="$(cd "$(dirname "$0")/.." && pwd)"  # the project, when run from tools/
WORK="$HOME/Library/Application Support/MedBoxReinstall"
PROJ="$WORK/src"
APP="$WORK/build/Build/Products/Debug-iphoneos/MedBox.app"
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

notify() { osascript -e "display notification \"$1\" with title \"MedBox reinstall\"" >/dev/null 2>&1; }
log() { echo "$(date '+%F %T') $*"; }

days_left() { # $1 = .mobileprovision file
  local exp
  exp=$(security cms -D -i "$1" 2>/dev/null | plutil -extract ExpirationDate raw -o - - 2>/dev/null) || return 1
  echo $(( ( $(date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$exp" +%s) - $(date +%s) ) / 86400 ))
}

# Run by hand (the project is readable): refresh the copy the scheduled run uses.
if head -c1 "$SRC/MedBox.xcodeproj/project.pbxproj" >/dev/null 2>&1; then
  mkdir -p "$PROJ"
  rsync -a --delete --exclude build --exclude .git --exclude PLAN.md "$SRC/" "$PROJ/"
  cp "$SRC/tools/reinstall.sh" "$WORK/reinstall.sh"
fi
if [[ ! -r "$PROJ/MedBox.xcodeproj/project.pbxproj" ]]; then
  log "no project copy yet: run tools/reinstall.sh --force once by hand"
  notify "MedBox reinstall needs one manual run."
  exit 1
fi

# Your iPhone id and bundle id live in the git-ignored Config/Local.xcconfig.
setting() { sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$PROJ/Config/Local.xcconfig" 2>/dev/null | tail -1 | tr -d '[:space:]'; }
DEVICE="$(setting MEDBOX_DEVICE_ID)"
BUNDLE="$(setting PRODUCT_BUNDLE_IDENTIFIER)"
if [[ -z "$DEVICE" || -z "$BUNDLE" ]]; then
  log "set MEDBOX_DEVICE_ID and PRODUCT_BUNDLE_IDENTIFIER in Config/Local.xcconfig"
  exit 1
fi

# A build that couldn't reach the iPhone: install it now if the phone is here.
IPHONE_PENDING="$WORK/.iphone-install-pending"
if [[ -f "$IPHONE_PENDING" && "${1:-}" != "--force" ]]; then
  if xcrun devicectl device install app --device "$DEVICE" "$APP" >/dev/null 2>&1; then
    rm -f "$IPHONE_PENDING"; log "installed on the iPhone (retry)"; notify "Reinstalled on your iPhone."
  else
    log "iPhone retry: not reachable"
  fi
fi

if [[ "${1:-}" != "--force" && -f "$APP/embedded.mobileprovision" ]]; then
  left=$(days_left "$APP/embedded.mobileprovision")
  if [[ -n "$left" && "$left" -gt 2 ]]; then
    log "$left days left, nothing to do"
    exit 0
  fi
fi

# --- Only use Xcode's Apple account when the Mac is really in use. ---
# During a "DarkWake" (Mac asleep, woken for a few seconds) or with the screen
# locked, Xcode can't read the account from the keychain and drops it, which
# breaks every app (seen on 5 and 11 Dec 2026). So wait for an awake Mac.
alert_once() { # a notification at most every 6 hours
  local stamp="$WORK/.last-alert"
  if [[ ! -f "$stamp" || -n "$(find "$stamp" -mmin +360 2>/dev/null)" ]]; then notify "$1"; touch "$stamp"; fi
}
mac_in_use() {
  pmset -g systemstate 2>/dev/null | grep -q "Capabilities are:.*Graphics" || return 1
  ioreg -n Root -d1 2>/dev/null | grep -q '"CGSSessionScreenIsLocked" = Yes' && return 1
  security show-keychain-info "$HOME/Library/Keychains/login.keychain-db" >/dev/null 2>&1 || return 1
  return 0
}
xcode_signed_in() {
  defaults export com.apple.dt.Xcode - 2>/dev/null | python3 -c 'import plistlib,sys; d=plistlib.loads(sys.stdin.buffer.read()).get("DVTDeveloperAccountManagerAppleIDLists",{}); sys.exit(0 if any(d.values()) else 1)'
}
if ! mac_in_use; then
  log "Mac asleep or locked, trying again in an hour"; exit 0
fi
# A free account only makes a profile for an iPhone it can see, so build only
# when the phone is reachable (unlocked, same Wi-Fi or plugged in).
iphone_reachable() { # "info details" succeeds even when the phone is away, so read its state
  local j="$WORK/.device.json"
  xcrun devicectl device info details --device "$DEVICE" --timeout 30 --json-output "$j" >/dev/null 2>&1 || return 1
  python3 -c 'import json,sys; r=json.load(open(sys.argv[1])).get("result",{}); c=r.get("connectionProperties",{}); sys.exit(0 if c.get("tunnelState")=="connected" or r.get("deviceProperties",{}).get("ddiServicesAvailable") else 1)' "$j"
}
if ! iphone_reachable; then
  log "iPhone not reachable, trying again in an hour"; exit 0
fi
if ! xcode_signed_in; then
  log "Xcode is signed out of the Apple account"
  alert_once "Xcode is signed out of your Apple account. Open Xcode > Settings > Accounts and sign in again."
  exit 1
fi

# Drop this app's cached profiles that expire soon, so Xcode makes a fresh 7-day one.
for f in "$PROFILES"/*.mobileprovision(N); do
  if security cms -D -i "$f" 2>/dev/null | grep -q "$BUNDLE"; then
    l=$(days_left "$f")
    if [[ -z "$l" || "$l" -le 3 ]]; then rm -f "$f"; log "removed expiring profile $(basename "$f")"; fi
  fi
done

log "building"
if ! xcodebuild -project "$PROJ/MedBox.xcodeproj" -scheme MedBox -configuration Debug \
     -destination "id=$DEVICE" -derivedDataPath "$WORK/build" -allowProvisioningUpdates -quiet build; then
  log "build failed"; notify "Build failed. See ~/Library/Logs/medbox-reinstall.log."; exit 1
fi

log "installing"
if ! xcrun devicectl device install app --device "$DEVICE" "$APP" >/dev/null 2>&1; then
  log "iPhone not reachable"
  touch "$IPHONE_PENDING"
  notify "Couldn't reach your iPhone. Unlock it on the same Wi-Fi as the Mac (or plug it in). I'll retry later."
  exit 1
fi

rm -f "$IPHONE_PENDING"
log "installed, good for $(days_left "$APP/embedded.mobileprovision") days"
notify "MedBox reinstalled on your iPhone. Good for 7 more days."
