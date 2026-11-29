#!/usr/bin/env zsh
# Removes Fanline: hands the fan back to macOS, then deletes the app, its root helper and its settings.
# The source folder is left alone; delete it yourself afterwards.
#   zsh scripts/uninstall.sh
set -euo pipefail

BUNDLE_ID="com.fiveamai.Fanline"
HELPER="/Library/PrivilegedHelperTools/com.fiveamai.mm-smc-helper"

if [[ "$(defaults read -g AppleLanguages 2>/dev/null | sed -n 2p)" == *zh* ]]; then ZH=1; else ZH=0; fi
say()  { if (( ZH )); then print -- "==> $2"; else print -- "==> $1"; fi }
fail() { if (( ZH )); then print -u2 -- "✗ $2"; else print -u2 -- "✗ $1"; fi; exit 1; }

if pgrep -xq Fanline; then
  say "Quitting Fanline..." "正在退出 Fanline..."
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

for app in "/Applications/Fanline.app" "$HOME/Applications/Fanline.app"; do
  [[ -e "$app" ]] || continue
  if [[ "$(defaults read "$app/Contents/Info" CFBundleIdentifier 2>/dev/null || true)" == "$BUNDLE_ID" ]]; then
    say "Removing $app" "正在删除 $app"
    rm -rf "$app"
  fi
done

if [[ -e "$HELPER" ]]; then
  # The helper is setuid root, so it can hand the fan back without sudo.
  "$HELPER" auto >/dev/null 2>&1 || true
  say "Removing the fan helper. Enter your Mac login password (nothing shows while you type)." \
      "正在删除风扇辅助程序。请输入 Mac 开机密码（输入时屏幕上不会显示）。"
  sudo rm -f "$HELPER"
fi

defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true

say "Fanline is uninstalled and the fan is back under macOS control. If it still shows under System Settings > General > Login Items, remove it there. You can now delete the Fanline source folder." \
    "Fanline 已卸载，风扇已交还 macOS 控制。如果「系统设置 › 通用 › 登录项」里还有它，在那里删掉即可。现在可以删除 Fanline 源码文件夹了。"
