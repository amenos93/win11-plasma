# win11-plasma: the Windows 11 look for KDE Plasma 6

Turn a KDE Plasma 6 desktop into Windows 11 (light), **from the boot screen to the shutdown screen**, with one command.

![Windows 11 Start menu on KDE Plasma](docs/screenshots/start-menu.png)

| | |
|---|---|
| **Boot screen** | The Windows logo with the spinning progress ring of your Windows 11 build (Plymouth) |
| **Shutdown screen** | "Shutting down" / "Restarting" over the blurred lock-screen picture |
| **Sign-in screen** | Windows 11 sign-in: big clock on the lock picture, then the account picture, password box, power and accessibility buttons (SDDM) |
| **Lock screen** | The same Windows 11 lock screen when you lock the computer |
| **Welcome** | The Windows 11 "Welcome" screen with the spinning ring while Plasma starts |
| **Start menu** | A Windows 11 Start menu: search box, *Pinned* grid, *All apps*, *Recommended* files, your account and the power menu, plus the Search and Task view buttons |
| **Taskbar** | Centred icons, weather on the left, tray, clock and the thin *Show desktop* strip on the right (`--layout`) |
| **Look** | Segoe UI fonts, Windows 11 light colours with the blue accent, solid Windows 11 title bars, Windows 11 buttons and menus (Kvantum), Windows 11 wallpapers |
| **Icons** | Folders, drives, devices and file types from Windows 11 itself, merged with the open-source Win11 icon theme for everything else |
| **Cursors** | The Windows 11 (aero) cursors, animated busy cursors included |
| **Sounds** | The Windows 11 sound scheme, with the real startup sound when you sign in |
| **Shortcuts** | Win+E files, Win+I settings, Win+R run, Win+Tab task view, Win+Up/Down maximise/minimise, Win+Shift+S snip (keep yours with `--no-shortcuts`) |

> **No Microsoft files are included.** Fonts, sounds, cursors, icons, pictures and the Windows logo are taken from **your own Windows 11 disc image** (`.iso`) on your own computer when you install. You need a Windows 11 image you are licensed to use. Download one from Microsoft: <https://www.microsoft.com/software-download/windows11> ("Download Windows 11 Disk Image (ISO)").

## Screenshots

| Desktop and taskbar | Folders |
|---|---|
| ![Desktop with the Windows 11 taskbar](docs/screenshots/desktop.png) | ![A folder with Windows 11 icons](docs/screenshots/folders.png) |

| Boot screen | Sign-in screen | Welcome |
|---|---|---|
| ![Boot screen](docs/screenshots/boot.png) | ![Sign-in screen](docs/screenshots/sign-in.png) | ![Welcome screen](docs/screenshots/welcome.png) |
| **Lock screen** | **Shutting down** | |
| ![Lock screen](docs/screenshots/lock-screen.png) | ![Shutting down](docs/screenshots/shutdown.png) | |

## Install

Requirements: KDE Plasma 6, `sudo` rights, about 8 GB of free disk space during the install, and a Windows 11 `.iso` (tested with build 26300, English).

Arch / CachyOS / Manjaro:

```sh
sudo pacman -S --needed git python-pillow python-fonttools 7zip icoutils kvantum plymouth sddm
```

Fedora: `git python3-pillow python3-fonttools p7zip p7zip-plugins icoutils kvantum plymouth sddm`.
Debian / Ubuntu / KDE neon: `git python3-pil python3-fonttools 7zip icoutils qt6-style-kvantum plymouth sddm`.

```sh
git clone https://github.com/amenos93/win11-plasma
cd win11-plasma
./install.sh --iso ~/Downloads/Win11_English_x64.iso --layout
```

Then **log out and back in**. The boot and sign-in screens appear on the next restart.

`--layout` replaces your panels with the Windows 11 taskbar; leave it out to keep your panels (you can add the *Windows 11 Start* widget yourself). Other options:

| Option | |
|---|---|
| `--no-boot` | skip the boot/shutdown screen (Plymouth) |
| `--no-login` | skip the sign-in screen (keeps your login manager; otherwise it switches to SDDM) |
| `--no-lock` | skip the lock screen |
| `--no-shortcuts` | keep your keyboard shortcuts |

The boot screen needs Plymouth in your initramfs and `splash` on the kernel command line; the installer warns you when either is missing. It rebuilds the initramfs with `limine-mkinitcpio`, `mkinitcpio`, `dracut` or `update-initramfs`, whichever your system has.

## Uninstall

```sh
./uninstall.sh
```

It puts back the settings saved on the first install (colours, fonts, panels, shortcuts, ...), removes every installed file, the boot and sign-in screens, and switches back to your previous login manager.

## How it works

* `tools/build_assets.py` opens the ISO with 7-Zip, takes the files it needs out of `sources/install.wim` (fonts, `Media`, `Cursors`, `Web`, `imageres.dll.mun`, the default account picture) and `boot/resources/bootres.dll` (boot logo and the `segoe_slboot.ttf` progress-ring font), and turns them into Linux themes: an Xcursor theme (`tools/cur2xcursor.py`, no ImageMagick needed), a freedesktop sound theme, an icon theme, a Plymouth theme, SVG icons from *Segoe Fluent Icons* and the pictures for the Start menu, lock and sign-in screens.
* The window borders, Plasma style and Kvantum widget style come from [Win11OS-kde](https://github.com/yeyushengfan258/Win11OS-kde) and the icons not taken from Windows from [Win11-icon-theme](https://github.com/yeyushengfan258/Win11-icon-theme), both by yeyushengfan258 (GPL-3.0), downloaded at a fixed commit (`upstream/COMMITS`). The installer makes the title bars solid like Windows 11 and the tray icons dark for the light taskbar.
* The Start menu (`plasmoids/org.local.win11start`), lock screen (`lockscreen/`), sign-in screen (`sddm/`), Welcome splash (`lnf/`) and boot script (`plymouth/`) are written for this project.
* The lock screen is a user copy of Plasma's shell package in which only the lock screen is changed and everything else links to the system files, rebuilt at every login, so Plasma updates keep working.

## License

GPL-3.0-or-later for the code in this repository. Windows, Windows 11 and Segoe are trademarks of Microsoft; this project is not affiliated with or endorsed by Microsoft.
