#!/usr/bin/env bash
# win11-plasma: remove the Windows 11 look and put your previous settings back.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
XDATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="$XDATA/win11-plasma"
STATE="$DATA/state"; BACKUP="$DATA/backup"
[ -d "$DATA" ] || { echo "win11-plasma is not installed."; exit 0; }
asroot() { if [ -t 0 ] && command -v sudo >/dev/null; then sudo "$@"; else pkexec "$@"; fi; }
get() { grep "^$1=" "$STATE" 2>/dev/null | cut -d= -f2- || true; }

echo "==> Restoring your settings"
if [ -d "$BACKUP" ]; then
  (cd "$BACKUP" && find . -type f ! -name .absent ! -name icons-default.theme) | while read -r f; do
    mkdir -p "$CONF/$(dirname "$f")"; cp -a "$BACKUP/$f" "$CONF/$f"; done
  [ -f "$BACKUP/.absent" ] && while read -r f; do rm -f "${CONF:?}/$f"; done < "$BACKUP/.absent"
  if [ -f "$BACKUP/icons-default.theme" ]; then cp -a "$BACKUP/icons-default.theme" "$HOME/.icons/default/index.theme"
  else rm -f "$HOME/.icons/default/index.theme"; fi
fi

echo "==> Removing the Windows 11 files"
rm -f "$CONF/plasma-workspace/env/win11-plasma-lock.sh"
rm -rf "$XDATA/plasma/shells/org.kde.plasma.desktop" \
       "$XDATA/fonts/win11-plasma" "$XDATA/icons/Windows-11" "$XDATA/icons/Windows-11-icons" \
       "$XDATA/sounds/Windows-11" "$XDATA/wallpapers/Windows11" "$XDATA/color-schemes/Windows11Light.colors" \
       "$XDATA/plasma/desktoptheme/Win11OS-light" "$XDATA/aurorae/themes/Win11OS-light" "$CONF/Kvantum/Win11OS-light" \
       "$XDATA/plasma/plasmoids/org.local.win11start" "$XDATA/plasma/plasmoids/org.local.win11showdesktop" \
       "$XDATA/plasma/look-and-feel/org.local.win11.desktop"
fc-cache -f "$XDATA/fonts" >/dev/null 2>&1 || true
rm -f "${XDG_CACHE_HOME:-$HOME/.cache}"/icon-cache.kcache

ROOTARGS=()
[ -d /usr/share/plymouth/themes/win11-boot ] && ROOTARGS+=(boot "$(get PLYMOUTH_PREV)")
[ -d /usr/share/sddm/themes/win11-login ] && ROOTARGS+=(login "$(get DM_PREV)")
if [ ${#ROOTARGS[@]} -gt 0 ]; then
  echo "==> Removing the boot / sign-in screens: asking for your password"
  asroot "$HERE/tools/root-helper.sh" uninstall "${ROOTARGS[@]}"
fi
rm -rf "$DATA"
echo "Done. Log out and back in to get your old desktop back."
