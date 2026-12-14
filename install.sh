#!/usr/bin/env bash
# win11-plasma: the Windows 11 look for KDE Plasma 6, from boot to shutdown.
#
#   ./install.sh --iso ~/Win11.iso              install everything
#   ./install.sh --iso ~/Win11.iso --layout     also replace your panels with the Windows 11 taskbar
#
# Installs: Segoe UI fonts, Windows 11 cursors, sounds (with the startup sound), icons, wallpapers,
# light colours, window borders and widget style, a Windows 11 Start menu, the lock screen, the
# sign-in screen (SDDM), the "Welcome" splash and the boot / "Shutting down" screen (Plymouth).
# All Windows artwork is taken from YOUR OWN Windows 11 disc image; none is shipped here.
#
# Options
#   --iso PATH        Windows 11 disc image (.iso) - needed
#   --layout          replace the current panels with the Windows 11 taskbar + Start menu
#   --no-boot         skip the boot/shutdown screen    (needs root)
#   --no-login        skip the sign-in screen          (needs root, switches to SDDM)
#   --no-lock         skip the lock screen
#   --no-shortcuts    keep your keyboard shortcuts (otherwise: Win+E, Win+I, Win+Tab, Win+Up/Down, ...)
#   -h, --help        show this help
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
XDATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="$XDATA/win11-plasma"

ISO="" LAYOUT=0 BOOT=1 LOGIN=1 LOCK=1 SHORTCUTS=1
while [ $# -gt 0 ]; do
  case "$1" in
    --iso) ISO="${2:?--iso needs a path}"; shift 2 ;;
    --layout) LAYOUT=1; shift ;;
    --no-boot) BOOT=0; shift ;;
    --no-login) LOGIN=0; shift ;;
    --no-lock) LOCK=0; shift ;;
    --no-shortcuts) SHORTCUTS=0; shift ;;
    -h|--help) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 1 ;;
  esac
done
[ -n "$ISO" ] || { echo "Give your Windows 11 disc image: ./install.sh --iso /path/to/Win11.iso" >&2; exit 1; }
[ -f "$ISO" ] || { echo "ISO not found: $ISO" >&2; exit 1; }
ISO="$(readlink -f "$ISO")"

say() { printf '\n\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }

# ------------------------------------------------------------------ requirements
missing=()
need() { command -v "$1" >/dev/null 2>&1 || missing+=("$2"); }
need git git
need python3 python3
python3 -c 'import PIL' 2>/dev/null || missing+=("python-pillow")
python3 -c 'import fontTools' 2>/dev/null || missing+=("python-fonttools")
command -v 7z >/dev/null || command -v 7zz >/dev/null || missing+=("7zip")
need wrestool icoutils
need kwriteconfig6 kconfig
need fc-cache fontconfig
[ -f /usr/share/color-schemes/BreezeLight.colors ] || missing+=("breeze")
[ "$BOOT" = 1 ] && need plymouth-set-default-theme plymouth
[ "$LOGIN" = 1 ] && need sddm sddm
if [ ${#missing[@]} -gt 0 ]; then
  echo "Missing: ${missing[*]}" >&2
  echo "On Arch/CachyOS: sudo pacman -S --needed git python-pillow python-fonttools 7zip icoutils kvantum plymouth sddm" >&2
  echo "(or leave out a part with --no-boot / --no-login)" >&2
  exit 1
fi
PLASMA_VER="$(QT_QPA_PLATFORM=offscreen plasmashell --version 2>/dev/null | awk '{print $2}')"
case "$PLASMA_VER" in 6.*) ;; *) echo "KDE Plasma 6 is required (found: ${PLASMA_VER:-none})" >&2; exit 1 ;; esac
command -v kvantummanager >/dev/null || warn "Kvantum is not installed: apps keep the Breeze style (install 'kvantum' and run again for Windows 11 buttons and menus)"

if [ "$(id -u)" = 0 ]; then echo "Run as your normal user, not root." >&2; exit 1; fi
asroot() { if [ -t 0 ] && command -v sudo >/dev/null; then sudo "$@"; else pkexec "$@"; fi; }

mkdir -p "$DATA"
STATE="$DATA/state"; touch "$STATE"
setstate() { grep -v "^$1=" "$STATE" > "$STATE.tmp" || true; echo "$1=$2" >> "$STATE.tmp"; mv "$STATE.tmp" "$STATE"; }

# ------------------------------------------------------------------ backup of your settings (first run only)
BACKUP="$DATA/backup"
CONFIGS="kdeglobals kwinrc kcminputrc ksplashrc kglobalshortcutsrc plasmarc plasmashellrc
  plasma-org.kde.plasma.desktop-appletsrc plasma_workspace.notifyrc kscreenlockerrc
  gtk-3.0/settings.ini gtk-4.0/settings.ini xsettingsd/xsettingsd.conf Kvantum/kvantum.kvconfig"
if [ ! -d "$BACKUP" ]; then
  say "Saving your current settings (uninstall.sh puts them back)"
  mkdir -p "$BACKUP.tmp"
  for f in $CONFIGS; do
    if [ -e "$CONF/$f" ]; then mkdir -p "$BACKUP.tmp/$(dirname "$f")"; cp -a "$CONF/$f" "$BACKUP.tmp/$f"
    else echo "$f" >> "$BACKUP.tmp/.absent"; fi
  done
  [ -e "$HOME/.icons/default/index.theme" ] && cp -a "$HOME/.icons/default/index.theme" "$BACKUP.tmp/icons-default.theme"
  mv "$BACKUP.tmp" "$BACKUP"
fi

# ------------------------------------------------------------------ 1. open-source parts
fetch() {  # fetch NAME URL COMMIT
  local d="$DATA/upstream/$1"
  if [ "$(git -C "$d" rev-parse HEAD 2>/dev/null)" != "$3" ]; then
    rm -rf "$d"; mkdir -p "$d"
    git -C "$d" init -q
    git -C "$d" fetch -q --depth 1 "$2" "$3"
    git -C "$d" checkout -q FETCH_HEAD
  fi
}
say "Downloading the open-source Win11 themes (window borders, widget style, icons)"
while read -r name url commit; do fetch "$name" "$url" "$commit"; done < "$HERE/upstream/COMMITS"
U="$DATA/upstream"

# ------------------------------------------------------------------ 2. artwork from the ISO
say "Building the Windows 11 artwork from your ISO (needs ~8 GB free for a minute)"
python3 -I "$HERE/tools/build_assets.py" --iso "$ISO" --icons "$U/Win11-icon-theme" --out "$DATA/assets"
A="$DATA/assets"

# ------------------------------------------------------------------ 3. install
say "Installing fonts, cursors, sounds, icons, wallpapers"
rm -rf "$XDATA/fonts/win11-plasma"; mkdir -p "$XDATA/fonts"; cp -r "$A/fonts" "$XDATA/fonts/win11-plasma"
fc-cache -f "$XDATA/fonts" >/dev/null
mkdir -p "$XDATA/icons" "$XDATA/sounds" "$XDATA/wallpapers" "$XDATA/color-schemes"
for t in "icons/Windows-11:$A/cursors/Windows-11" "icons/Windows-11-icons:$A/icons/Windows-11-icons" \
         "sounds/Windows-11:$A/sounds/Windows-11" "wallpapers/Windows11:$A/wallpapers/Windows11"; do
  rm -rf "${XDATA:?}/${t%%:*}"; cp -r "${t#*:}" "$XDATA/${t%%:*}"
done
cp "$A/Windows11Light.colors" "$XDATA/color-schemes/"
rm -f "${XDG_CACHE_HOME:-$HOME/.cache}"/icon-cache.kcache

say "Installing window borders, Plasma style and widget style (Win11OS by yeyushengfan258)"
mkdir -p "$XDATA/plasma/desktoptheme" "$XDATA/aurorae/themes"
rm -rf "$XDATA/plasma/desktoptheme/Win11OS-light" "$XDATA/aurorae/themes/Win11OS-light"
cp -r "$U/Win11OS-kde/plasma/desktoptheme/Win11OS-light" "$XDATA/plasma/desktoptheme/"
cp -r "$U/Win11OS-kde/aurorae/Win11OS-light" "$XDATA/aurorae/themes/"
# Windows 11 title bars are solid (Mica), not see-through
sed -i 's/opacity:0.65;mix-blend-mode:darken;fill:#f2f2f2/opacity:1;fill:#f3f3f3/g' "$XDATA/aurorae/themes/Win11OS-light/decoration.svg"
if command -v kvantummanager >/dev/null; then
  mkdir -p "$CONF/Kvantum"; rm -rf "$CONF/Kvantum/Win11OS-light"
  cp -r "$U/Win11OS-kde/Kvantum/Win11OS-light" "$CONF/Kvantum/"
  sed -i 's/^translucent_windows=true/translucent_windows=false/' "$CONF/Kvantum/Win11OS-light/Win11OS-light.kvconfig"
  printf '[General]\ntheme=Win11OS-light\n' > "$CONF/Kvantum/kvantum.kvconfig"
fi

say "Installing the Start menu and the Welcome splash"
P="$XDATA/plasma/plasmoids"; mkdir -p "$P"
for w in org.local.win11start org.local.win11showdesktop; do rm -rf "${P:?}/$w"; cp -r "$HERE/plasmoids/$w" "$P/"; done
I="$P/org.local.win11start/contents/images"; mkdir -p "$I"
cp "$A/images/start.png" "$A/images/user.png" "$I/"; cp -r "$A/glyphs" "$I/glyphs"
L="$XDATA/plasma/look-and-feel/org.local.win11.desktop"; rm -rf "$L"; mkdir -p "$(dirname "$L")"
cp -r "$HERE/lnf/org.local.win11.desktop" "$L"; mkdir -p "$L/contents/splash/images"
cp "$A"/plymouth/win11-boot/ring-*.png "$A/images/lock-blur.jpg" "$A/images/user.png" "$L/contents/splash/images/"

if [ "$LOCK" = 1 ]; then
  say "Lock screen"
  rm -rf "$DATA/lockscreen"; mkdir -p "$DATA/lockscreen/images"
  cp "$HERE/lockscreen/LockScreen.qml" "$DATA/lockscreen/"
  cp "$A"/images/{lock.jpg,lock-blur.jpg,user.png} "$A"/glyphs/*.svg "$DATA/lockscreen/images/"
  mkdir -p "$CONF/plasma-workspace/env"
  install -m 755 "$HERE/lockscreen/win11-plasma-lock.sh" "$CONF/plasma-workspace/env/"
  sh "$CONF/plasma-workspace/env/win11-plasma-lock.sh"
  echo "  done (try it now with: /usr/lib/kscreenlocker_greet --testing)"
fi

# ------------------------------------------------------------------ 4. settings
say "Applying the Windows 11 settings"
K() { kwriteconfig6 --notify "$@"; }
plasma-apply-colorscheme Windows11Light >/dev/null || true
plasma-apply-desktoptheme Win11OS-light >/dev/null || true
changeicons="$(ls /usr/lib*/plasma-changeicons /usr/lib*/*/libexec/plasma-changeicons /usr/libexec/plasma-changeicons 2>/dev/null | head -1 || true)"
if [ -n "$changeicons" ]; then "$changeicons" Windows-11-icons >/dev/null 2>&1 || true
else K --file kdeglobals --group Icons --key Theme Windows-11-icons; fi
font() { echo "Segoe UI,$1,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"; }
K --file kdeglobals --group General --key font "$(font 10)"
K --file kdeglobals --group General --key menuFont "$(font 10)"
K --file kdeglobals --group General --key toolBarFont "$(font 9)"
K --file kdeglobals --group General --key smallestReadableFont "$(font 8)"
K --file kdeglobals --group WM --key activeFont "$(font 9)"
K --file kdeglobals --group General --key fixed "Consolas,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
K --file kdeglobals --group Sounds --key Theme Windows-11
K --file kdeglobals --group Sounds --key Enable true
K --file kdeglobals --group KDE --key AnimationDurationFactor 0.75
command -v kvantummanager >/dev/null && K --file kdeglobals --group KDE --key widgetStyle kvantum
K --file kcminputrc --group Mouse --key cursorTheme Windows-11
K --file kcminputrc --group Mouse --key cursorSize 24
mkdir -p "$HOME/.icons/default"; printf '[Icon Theme]\nInherits=Windows-11\n' > "$HOME/.icons/default/index.theme"
K --file kwinrc --group org.kde.kdecoration2 --key library org.kde.kwin.aurorae
K --file kwinrc --group org.kde.kdecoration2 --key theme __aurorae__svg__Win11OS-light
K --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnLeft ""
K --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnRight IAX
K --file kwinrc --group org.kde.kdecoration2 --key ShowToolTips false
K --file kwinrc --group TabBox --key LayoutName thumbnail_grid
for e in blur kwin4_effect_scale squash dimscreen slidingpopups; do K --file kwinrc --group Plugins --key "${e}Enabled" true; done
K --file kwinrc --group Plugins --key magiclampEnabled false
K --file kwinrc --group Effect-blur --key BlurStrength 10
K --file kwinrc --group Effect-blur --key NoiseStrength 2
K --file ksplashrc --group KSplash --key Engine KSplashQML
K --file ksplashrc --group KSplash --key Theme org.local.win11.desktop
K --file plasma_workspace.notifyrc --group Event/startkde --key Action Sound
K --file plasma_workspace.notifyrc --group Event/startkde --key Sound desktop-login
for f in "$CONF/gtk-3.0/settings.ini" "$CONF/gtk-4.0/settings.ini"; do
  [ -f "$f" ] || continue
  sed -i -e 's/^gtk-font-name=.*/gtk-font-name=Segoe UI,  10/' -e 's/^gtk-sound-theme-name=.*/gtk-sound-theme-name=Windows-11/' \
         -e 's/^gtk-cursor-theme-name=.*/gtk-cursor-theme-name=Windows-11/' \
         -e 's/^gtk-decoration-layout=.*/gtk-decoration-layout=:minimize,maximize,close/' "$f"
done
if [ -f "$CONF/xsettingsd/xsettingsd.conf" ]; then
  sed -i -e 's/^Net\/SoundThemeName .*/Net\/SoundThemeName "Windows-11"/' -e 's/^Gtk\/FontName .*/Gtk\/FontName "Segoe UI,  10"/' \
         -e 's/^Gtk\/DecorationLayout .*/Gtk\/DecorationLayout ":minimize,maximize,close"/' "$CONF/xsettingsd/xsettingsd.conf"
  pkill -HUP -x xsettingsd 2>/dev/null || true
fi
if command -v gsettings >/dev/null; then
  gsettings set org.gnome.desktop.interface font-name 'Segoe UI 10' 2>/dev/null || true
  gsettings set org.gnome.desktop.sound theme-name 'Windows-11' 2>/dev/null || true
  gsettings set org.gnome.desktop.interface cursor-theme 'Windows-11' 2>/dev/null || true
  gsettings set org.gnome.desktop.interface icon-theme 'Windows-11-icons' 2>/dev/null || true
fi
if [ "$SHORTCUTS" = 1 ]; then
  S() { kwriteconfig6 --file kglobalshortcutsrc "$@"; }
  S --group kwin --key "Walk Through Windows" $'Alt+Tab,Alt+Tab\tMeta+Tab,Walk Through Windows'
  S --group kwin --key "Overview" $'Meta+Tab\tMeta+W,Meta+W,Toggle Overview'
  S --group kwin --key "Window Quick Tile Top" "none,Meta+Up,Quick Tile Window to the Top"
  S --group kwin --key "Window Quick Tile Bottom" "none,Meta+Down,Quick Tile Window to the Bottom"
  S --group kwin --key "Window Maximize" "Meta+Up,Meta+PgUp,Maximize Window"
  S --group kwin --key "Window Minimize" "Meta+Down,Meta+PgDown,Minimize Window"
  S --group services --group org.kde.dolphin.desktop --key _launch "Meta+E"
  S --group services --group systemsettings.desktop --key _launch "Meta+I"
  S --group services --group org.kde.krunner.desktop --key _launch $'Search\tAlt+Space\tMeta+R'
  S --group services --group org.kde.spectacle.desktop --key RectangularRegionScreenShot $'Meta+Shift+S\tMeta+Shift+Print'
fi
plasma-apply-wallpaperimage "$XDATA/wallpapers/Windows11/img0.jpg" >/dev/null 2>&1 || warn "could not set the wallpaper (set it in Desktop settings: Windows11/img0.jpg)"
command -v qdbus6 >/dev/null && qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true

if [ "$LAYOUT" = 1 ]; then
  say "Windows 11 taskbar (your old panels are saved in $BACKUP)"
  qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$(cat "$HERE/tools/panel-layout.js")" >/dev/null \
    || warn "could not change the panels now: run ./install.sh again with --layout after logging in"
fi

# ------------------------------------------------------------------ 5. boot + shutdown screen, sign-in screen (root)
ROOTARGS=()
if [ "$BOOT" = 1 ]; then
  prev="$(plymouth-set-default-theme 2>/dev/null || true)"
  [ "$prev" = win11-boot ] || [ -z "$prev" ] || grep -q '^PLYMOUTH_PREV=' "$STATE" || setstate PLYMOUTH_PREV "$prev"
  ROOTARGS+=(boot "$A/plymouth/win11-boot")
  grep -qw splash /proc/cmdline || warn "your kernel command line has no 'splash': add 'quiet splash' to your bootloader to see the boot screen (see docs/GUIDE.md)"
  if [ -f /etc/mkinitcpio.conf ] && ! cat /etc/mkinitcpio.conf /etc/mkinitcpio.conf.d/*.conf 2>/dev/null | grep -E '^\s*HOOKS' | grep -qw plymouth; then
    warn "the 'plymouth' hook is not in HOOKS in /etc/mkinitcpio.conf, so no boot screen will show: add it after 'systemd' (or 'udev') and run ./install.sh again (see docs/GUIDE.md)"
  fi
fi
if [ "$LOGIN" = 1 ]; then
  prev="$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" .service)"
  [ "$prev" = sddm ] || [ -z "$prev" ] || [ "$prev" = display-manager ] || grep -q '^DM_PREV=' "$STATE" || setstate DM_PREV "$prev"
  T="$DATA/win11-login"; rm -rf "$T"; mkdir -p "$T/images" "$T/fonts"
  cp "$HERE"/sddm/win11-login/* "$T/"
  cp "$A"/images/{lock.jpg,lock-blur.jpg,user.png} "$A"/glyphs/*.svg "$T/images/"
  cp "$A"/fonts/{segoeui.ttf,SegUIVar.ttf} "$T/fonts/"
  ROOTARGS+=(login "$T" "$A/cursors/Windows-11")
fi
if [ ${#ROOTARGS[@]} -gt 0 ]; then
  say "System parts (boot screen / sign-in screen): asking for your password"
  asroot "$HERE/tools/root-helper.sh" install "${ROOTARGS[@]}"
fi

say "Finished!"
echo "Log out and back in to see everything. The boot and sign-in screens appear on the next restart."
[ "$LAYOUT" = 1 ] || echo "Want the Windows 11 taskbar too? Run: $0 --iso \"$ISO\" --layout"
echo "To remove: $HERE/uninstall.sh"
