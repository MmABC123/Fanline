#!/usr/bin/env zsh
# Builds Fanline from this folder and installs it into Applications. Run it again to update.
#   zsh scripts/install.sh
set -euo pipefail

ROOT_DIR="${0:A:h:h}"
BUNDLE_ID="com.fiveamai.Fanline"
HELPER="/Library/PrivilegedHelperTools/com.fiveamai.mm-smc-helper"

# Messages follow the Mac's first preferred language.
if [[ "$(defaults read -g AppleLanguages 2>/dev/null | sed -n 2p)" == *zh* ]]; then ZH=1; else ZH=0; fi
say()  { if (( ZH )); then print -- "==> $2"; else print -- "==> $1"; fi }
fail() { if (( ZH )); then print -u2 -- "✗ $2"; else print -u2 -- "✗ $1"; fi; exit 1; }

[[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" == 1 ]] ||
  fail "Fanline needs an Apple Silicon Mac (M1 or later)." \
       "Fanline 只支持 Apple 芯片的 Mac（M1 及更新）。"

OS_VERSION="$(sw_vers -productVersion)"
(( ${OS_VERSION%%.*} >= 14 )) ||
  fail "Fanline needs macOS 14 Sonoma or later; this Mac runs $OS_VERSION." \
       "Fanline 需要 macOS 14 Sonoma 或更新版本，这台 Mac 是 $OS_VERSION。"

if ! xcode-select -p >/dev/null 2>&1; then
  say "Apple's Command Line Tools are needed to build Fanline. In the window that opens, click Install, wait for it to finish, then run this script again." \
      "编译 Fanline 需要 Apple 命令行工具。请在弹出的窗口里点「安装」，装完后再运行一次这个脚本。"
  xcode-select --install 2>/dev/null || true
  exit 1
fi

say "Building Fanline (about a minute)..." "正在编译 Fanline（约一分钟）..."
zsh "$ROOT_DIR/scripts/build_app.sh"

# /Applications is writable for administrator accounts; standard accounts get ~/Applications.
if [[ -w /Applications ]]; then DEST_DIR="/Applications"; else DEST_DIR="$HOME/Applications"; mkdir -p "$DEST_DIR"; fi
DEST="$DEST_DIR/Fanline.app"

if [[ -e "$DEST" ]]; then
  existing="$(defaults read "$DEST/Contents/Info" CFBundleIdentifier 2>/dev/null || true)"
  [[ "$existing" == "$BUNDLE_ID" ]] ||
    fail "$DEST already exists and isn't Fanline. Move it away, then run this script again." \
         "$DEST 已存在，但不是 Fanline。请先把它移走，再运行一次这个脚本。"
fi

# Quitting hands the fan back to macOS, so nothing is left pinned while the app is replaced.
if pgrep -xq Fanline; then
  say "Quitting the running Fanline..." "正在退出运行中的 Fanline..."
  for _ in {1..10}; do
    osascript -e "quit app id \"$BUNDLE_ID\"" >/dev/null 2>&1 || true
    sleep 1
    pgrep -xq Fanline || break
  done
  if pgrep -xq Fanline; then
    fail "Fanline didn't quit. Quit it from its menu bar icon, then run this script again." \
         "Fanline 没有退出。请从菜单栏图标里退出它，再运行一次这个脚本。"
  fi
fi

say "Installing to $DEST" "正在安装到 $DEST"
rm -rf "$DEST"
ditto "$ROOT_DIR/Fanline.app" "$DEST"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" >/dev/null 2>&1 || true

# The app installs the fan helper once and never replaces it, so an update has to refresh it here.
NEW_HELPER="$DEST/Contents/MacOS/mm-smc-helper"
if [[ -e "$HELPER" ]] && ! cmp -s "$NEW_HELPER" "$HELPER"; then
  say "The fan helper changed in this version. Enter your Mac login password to update it (nothing shows while you type)." \
      "这个版本的风扇辅助程序有更新。请输入 Mac 开机密码来更新它（输入时屏幕上不会显示）。"
  sudo install -o root -g wheel -m 4755 "$NEW_HELPER" "$HELPER"
fi

open "$DEST"
if [[ -e "$HELPER" ]]; then
  say "Done. Fanline is in your menu bar (top right of the screen)." "完成。Fanline 在屏幕右上角的菜单栏里。"
  exit 0
fi
say "Done. Fanline is in your menu bar (top right of the screen). To let it control the fan, click \"Unlock fan control\" and enter your Mac password once." \
    "完成。Fanline 在屏幕右上角的菜单栏里。想让它控制风扇，点「解锁风扇控制」并输入一次 Mac 开机密码。"
