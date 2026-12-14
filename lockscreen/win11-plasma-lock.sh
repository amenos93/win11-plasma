#!/bin/sh
# win11-plasma: Windows 11 lock screen.
# Plasma reads this file at every login (~/.config/plasma-workspace/env). It builds a user copy of
# Plasma's desktop shell package whose only change is the lock screen: everything else is a symlink
# to the system package, so Plasma updates keep working. (Sourced by Plasma: never "exit" here.)
(
  SYS=/usr/share/plasma/shells/org.kde.plasma.desktop
  SRC="${XDG_DATA_HOME:-$HOME/.local/share}/win11-plasma/lockscreen"
  OV="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/shells/org.kde.plasma.desktop"
  if [ -d "$SYS/contents" ] && [ -f "$SRC/LockScreen.qml" ]; then
    rm -rf "$OV.tmp"
    if mkdir -p "$OV.tmp/contents/lockscreen"; then
      for f in "$SYS"/*; do n=$(basename "$f"); [ "$n" = contents ] || ln -s "$f" "$OV.tmp/$n"; done
      for f in "$SYS"/contents/*; do n=$(basename "$f"); [ "$n" = lockscreen ] || ln -s "$f" "$OV.tmp/contents/$n"; done
      # keep the System Settings lock-screen page working
      for f in config.qml config.xml; do
        [ -e "$SYS/contents/lockscreen/$f" ] && ln -s "$SYS/contents/lockscreen/$f" "$OV.tmp/contents/lockscreen/$f"
      done
      cp -r "$SRC/LockScreen.qml" "$SRC/images" "$OV.tmp/contents/lockscreen/"
      rm -rf "$OV" && mv "$OV.tmp" "$OV"
    fi
  fi
)
