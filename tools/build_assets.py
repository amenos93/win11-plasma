#!/usr/bin/env python3
"""Build every Windows 11 asset from the user's own Windows 11 disc image (ISO).

usage: build_assets.py --iso WIN11.iso --icons WIN11_ICON_THEME_CHECKOUT --out DIR

Nothing made by Microsoft is shipped with win11-plasma: fonts, sounds, cursors, icons,
pictures and the boot logo are all taken from the ISO you give here. Output in DIR:

  fonts/                 Segoe UI, Segoe UI Variable, Segoe Fluent Icons, Segoe MDL2, Consolas
  cursors/Windows-11     Xcursor theme (aero cursors)
  sounds/Windows-11      freedesktop sound theme (Windows 11 default sound scheme + startup sound)
  icons/Windows-11-icons icon theme: Windows icons from imageres.dll merged into the open Win11 theme
  wallpapers/Windows11   desktop and lock-screen pictures
  images/                lock.jpg, lock-blur.jpg, user.png, start.png (Start button)
  glyphs/                Segoe Fluent Icons glyphs as SVG (Start menu, lock and login screens)
  plymouth/win11-boot/   boot screen (logo + progress ring of this Windows build)
  Windows11Light.colors  KDE colour scheme (made from Breeze Light, Windows 11 accent colours)
"""
import argparse
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cur2xcursor  # noqa: E402

SEVENZ = shutil.which("7z") or shutil.which("7zz")
HERE = os.path.dirname(os.path.abspath(__file__))


def log(msg):
    print("  " + msg, flush=True)


def run(*args, **kw):
    return subprocess.run(args, check=True, **kw)


def sz_paths(archive, *patterns):
    out = subprocess.run([SEVENZ, "l", "-slt", archive, *patterns],
                         capture_output=True, text=True).stdout
    paths = [l[7:] for l in out.splitlines() if l.startswith("Path = ")]
    return paths[1:]  # the first one is the archive itself


# --------------------------------------------------------------------------- ISO
class WindowsFiles:
    """Files from the ISO: boot resources directly, the rest from sources/install.wim|esd."""

    def __init__(self, iso, tmp):
        self.iso, self.tmp = iso, tmp
        self.mount = self.loop = None

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        if self.mount:
            subprocess.run(["udisksctl", "unmount", "-b", self.loop, "--no-user-interaction"],
                           capture_output=True)
        if self.loop:
            subprocess.run(["udisksctl", "loop-delete", "-b", self.loop, "--no-user-interaction"],
                           capture_output=True)

    def extract_boot(self):
        listing = sz_paths(self.iso)
        want = {"boot/resources/bootres.dll", "boot/fonts/segoe_slboot.ttf"}
        found = [p for p in listing if p.lower() in want]
        if len(found) != 2:
            sys.exit("This does not look like a Windows 11 ISO (no boot/resources/bootres.dll).")
        self.image = next((p for p in listing if p.lower() in ("sources/install.wim", "sources/install.esd")), None)
        if not self.image:
            sys.exit("No sources/install.wim or install.esd in the ISO.")
        run(SEVENZ, "e", "-y", "-o" + self.tmp, self.iso, *found, stdout=subprocess.DEVNULL)
        return os.path.join(self.tmp, "bootres.dll"), os.path.join(self.tmp, "segoe_slboot.ttf")

    def _image_path(self):
        """Mount the ISO read-only (udisks, no root) or else copy install.wim out of it."""
        if shutil.which("udisksctl"):
            try:
                out = run("udisksctl", "loop-setup", "-r", "-f", self.iso, "--no-user-interaction",
                          capture_output=True, text=True).stdout
                self.loop = re.search(r"(/dev/loop\d+)", out).group(1)
                mnt = None
                for _ in range(10):  # the desktop may already auto-mount it
                    out = subprocess.run(["findmnt", "-n", "-o", "TARGET", self.loop],
                                         capture_output=True, text=True).stdout.strip()
                    if out:
                        mnt = out.splitlines()[0]
                        break
                    r = subprocess.run(["udisksctl", "mount", "-b", self.loop, "--no-user-interaction"],
                                       capture_output=True, text=True)
                    m = re.search(r" at (.+?)\.?$", r.stdout.strip())
                    if m:
                        mnt = self.mount = m.group(1)
                        break
                    subprocess.run(["sleep", "0.5"])
                if mnt:
                    p = os.path.join(mnt, self.image)
                    if os.path.exists(p):
                        log("reading the ISO in place (mounted read-only)")
                        return p
            except (subprocess.CalledProcessError, AttributeError):
                pass
        size = int(next(l[7:] for l in subprocess.run(
            [SEVENZ, "l", "-slt", self.iso, self.image], capture_output=True, text=True).stdout.splitlines()
            if l.startswith("Size = ")))
        free = shutil.disk_usage(self.tmp).free
        if free < size + 2 * 1024**3:
            sys.exit(f"Not enough free space to unpack {self.image} ({size // 1024**3} GB needed in {self.tmp}).")
        log(f"unpacking {self.image} from the ISO ({size // 1024**3} GB, removed afterwards)")
        run(SEVENZ, "e", "-y", "-o" + self.tmp, self.iso, self.image, stdout=subprocess.DEVNULL)
        return os.path.join(self.tmp, os.path.basename(self.image))

    def extract_windows(self):
        wim = self._image_path()
        prefix = "1/" if sz_paths(wim, "1/Windows/Media/Windows Background.wav") else ""
        W = prefix + "Windows/"
        pats = [W + "Web", W + "Media", W + "Cursors", W + "SystemResources/imageres.dll.mun",
                prefix + "ProgramData/Microsoft/User Account Pictures/user-192.png"]
        pats += [W + "Fonts/" + f for f in FONTS]
        out = os.path.join(self.tmp, "win")
        log("unpacking Windows files (fonts, sounds, cursors, icons, pictures)")
        run(SEVENZ, "x", "-y", "-o" + out, wim, *pats, stdout=subprocess.DEVNULL)
        if wim.startswith(self.tmp + "/"):
            os.remove(wim)  # the unpacked copy is big
        return os.path.join(out, prefix)


FONTS = ["segoeui.ttf", "segoeuib.ttf", "segoeuii.ttf", "segoeuil.ttf", "segoeuisl.ttf", "segoeuiz.ttf",
         "seguibl.ttf", "seguibli.ttf", "seguihis.ttf", "seguili.ttf", "seguisb.ttf", "seguisbi.ttf",
         "seguisli.ttf", "seguisym.ttf", "SegUIVar.ttf", "SegoeIcons.ttf", "segmdl2.ttf",
         "consola.ttf", "consolab.ttf", "consolai.ttf", "consolaz.ttf"]
# (no Segoe UI Emoji: its colour glyphs would replace the Noto emoji everywhere)


# --------------------------------------------------------------------------- fonts
def build_fonts(win, out):
    d = os.path.join(out, "fonts"); os.makedirs(d, exist_ok=True)
    n = 0
    for f in FONTS:
        src = os.path.join(win, "Windows/Fonts", f)
        if os.path.exists(src):
            shutil.copy(src, d); n += 1
    if not os.path.exists(os.path.join(d, "segoeui.ttf")):
        sys.exit("Segoe UI is missing from the ISO.")
    log(f"{n} fonts")
    return d


# --------------------------------------------------------------------------- cursors
CURSORS = [("default", "aero_arrow.cur"), ("help", "aero_helpsel.cur"), ("progress", "aero_working.ani"),
           ("wait", "aero_busy.ani"), ("crosshair", "cross_r.cur"), ("text", "beam_r.cur"),
           ("vertical-text", "beam_r.cur"), ("pencil", "aero_pen.cur"), ("not-allowed", "aero_unavail.cur"),
           ("ns-resize", "aero_ns.cur"), ("ew-resize", "aero_ew.cur"), ("nwse-resize", "aero_nwse.cur"),
           ("nesw-resize", "aero_nesw.cur"), ("all-scroll", "aero_move.cur"), ("up-arrow", "aero_up.cur"),
           ("pointer", "aero_link.cur"), ("pin", "aero_pin.cur"), ("person", "aero_person.cur")]
ALIASES = {
    "default": "left_ptr arrow top_left_arrow context-menu alias copy cell 08e8e1c95fe2fc01f976f1e063a24ccd "
               "3085a0e285430894940527032f8b26df 640fb0e74195791501fd1ed57b41487f 6407b0e94181790501fd1ed57b41487f "
               "link dnd-none dnd-move dnd-copy dnd-link dnd-ask default-ptr X_cursor x-cursor",
    "help": "question_arrow whats_this left_ptr_help d9ce0ab605698f320427677b458ad60b 5c6cd98b3f3ebcb1f9c7f1c204630408",
    "progress": "left_ptr_watch half-busy 00000000000000020006000e7e9ffc3f 3ecb610c1bf2410f44200f48c40d3599 "
                "08e8e1c95fe2fc01f976f1e063a24ccd",
    "wait": "watch",
    "crosshair": "cross tcross cross_reverse diamond_cross plus color-picker",
    "text": "xterm ibeam",
    "pencil": "draft",
    "not-allowed": "forbidden crossed_circle circle no-drop 03b6e0fcb3499374a867c041f52298f0",
    "ns-resize": "sb_v_double_arrow v_double_arrow n-resize s-resize row-resize split_v size_ver "
                 "00008160000006810000408080010102 top_side bottom_side size-ver",
    "ew-resize": "sb_h_double_arrow h_double_arrow e-resize w-resize col-resize split_h size_hor "
                 "028006030e0e7ebffc7f7070c0600140 left_side right_side size-hor",
    "nwse-resize": "nw-resize se-resize size_fdiag fd_double_arrow top_left_corner bottom_right_corner "
                   "c7088f0f3e6c8088236ef8e1e3e70000 size-fdiag",
    "nesw-resize": "ne-resize sw-resize size_bdiag bd_double_arrow top_right_corner bottom_left_corner "
                   "fcf1c3c07f8aff88f9b9e1e1080d6403 size-bdiag",
    "all-scroll": "move fleur size_all grab grabbing closedhand openhand dnd-none 4498f0e0c1937ffe01fd06f973665830 "
                  "9081237383d90e509aa00f00170e968f fcf21c00b30f7e3f83fe0dfd12e71cff "
                  "5aca4d189052212118709018842178c0 9d800788f1b08800ae810202380a0822",
    "up-arrow": "center_ptr sb_up_arrow",
    "pointer": "hand hand1 hand2 pointing_hand e29285e634086352946a0e7090d73106 9d800788f1b08800ae810202380a0822",
}


def build_cursors(win, out):
    T = os.path.join(out, "cursors", "Windows-11")
    shutil.rmtree(T, ignore_errors=True); os.makedirs(T + "/cursors")
    with open(T + "/index.theme", "w") as f:
        f.write("[Icon Theme]\nName=Windows 11\nComment=Windows 11 default cursors (from your own ISO)\n"
                "Inherits=breeze_cursors\n")
    with open(T + "/cursor.theme", "w") as f:
        f.write("[Icon Theme]\nInherits=Windows-11\n")
    C = os.path.join(win, "Windows/Cursors")
    for name, src in CURSORS:
        cur2xcursor.convert(os.path.join(T, "cursors", name), [os.path.join(C, src)])
    for src, names in ALIASES.items():
        for n in names.split():
            p = os.path.join(T, "cursors", n)
            if os.path.lexists(p):
                os.remove(p)
            os.symlink(src, p)
    log(f"{len(CURSORS)} cursors")


# --------------------------------------------------------------------------- sounds
SOUNDS = [
    ("Windows Background.wav", "bell bell-window-system bell-terminal dialog-warning dialog-information "
     "dialog-question audio-volume-change battery-caution message-attention window-attention dialog-warning-auth"),
    ("Windows Foreground.wav", "dialog-error dialog-error-serious dialog-error-critical battery-low suspend-error"),
    ("Windows Notify System Generic.wav", "message complete outcome-success message-new-system"),
    ("Windows Notify Messaging.wav", "message-new-instant"),
    ("Windows Notify Email.wav", "message-new-email"),
    ("Windows Notify Calendar.wav", "alarm-clock-elapsed"),
    ("Windows Hardware Insert.wav", "device-added power-plug"),
    ("Windows Hardware Remove.wav", "device-removed power-unplug"),
    ("Windows Hardware Fail.wav", "device-added-failure"),
    ("Windows Recycle.wav", "trash-empty"),
    ("Windows User Account Control.wav", "dialog-password"),
    ("Windows Message Nudge.wav", "phone-incoming-call"),
]


def build_sounds(win, out, tmp):
    T = os.path.join(out, "sounds", "Windows-11")
    shutil.rmtree(T, ignore_errors=True); os.makedirs(T + "/stereo")
    with open(T + "/index.theme", "w") as f:
        f.write("[Sound Theme]\nName=Windows 11\nComment=Windows 11 default sound scheme (from your own ISO)\n"
                "Inherits=freedesktop\nDirectories=stereo\n\n[stereo]\nOutputProfile=stereo\n")
    # the startup sound lives inside imageres.dll.mun (WAVE resource 5080)
    with open(T + "/stereo/desktop-login.wav", "wb") as f:
        run("wrestool", "-x", "--raw", "--type=WAVE", "--name=5080",
            os.path.join(win, "Windows/SystemResources/imageres.dll.mun"), stdout=f)
    M = os.path.join(win, "Windows/Media")
    for src, names in SOUNDS:
        if not os.path.exists(os.path.join(M, src)):
            log(f"(no {src} on this ISO)"); continue
        for n in names.split():
            shutil.copy(os.path.join(M, src), os.path.join(T, "stereo", n + ".wav"))
    log("sound theme")


# --------------------------------------------------------------------------- icons
ICON_MAP = {
    "places": {
        3: ["folder", "inode-directory", "folder-open", "folder-documents-open"],
        183: ["user-desktop", "folder-desktop"],
        184: ["folder-download", "folder-downloads"],
        1002: ["folder-documents", "folder-text"],
        1003: ["folder-pictures", "folder-images"],
        1004: ["folder-music", "folder-sound"],
        1005: ["folder-videos", "folder-video"],
        109: ["computer", "user-home-computer"],
        25: ["network-workgroup", "folder-network", "network-server", "folder-remote"],
        55: ["user-trash", "trash-empty"],
        54: ["user-trash-full", "trash-full"],
        1020: ["folder-favorites", "bookmarks"],
        1040: ["folder-onedrive", "folder-cloud"],
        1023: ["folder-templates"],
        178: ["folder-publicshare", "folder-public"],
        186: ["folder-games"],
        185: ["folder-link", "inode-symlink"],
        1001: ["folder-new"],
    },
    "devices": {
        36: ["drive-harddisk-system", "drive-harddisk-root"],
        32: ["drive-harddisk", "drive-partition", "drive-harddisk-solidstate", "drive-harddisk-ieee1394"],
        30: ["drive-removable-media", "drive-removable-media-usb", "drive-removable-media-usb-pendrive",
             "drive-harddisk-usb", "media-flash"],
        56: ["drive-optical", "media-optical", "media-optical-dvd"],
        61: ["media-optical-cd", "media-optical-cd-audio", "media-optical-data"],
        109: ["computer", "computer-laptop"],
        76: ["printer", "printer-network"],
        95: ["scanner"],
        182: ["input-keyboard"],
        60: ["media-flash-sd-mmc", "media-flash-memory-stick"],
        57: ["camera-photo"],
        47: ["phone", "smartphone"],
        1008: ["video-display", "monitor"],
    },
    "apps": {
        5325: ["system-file-manager", "org.kde.dolphin", "file-manager", "dolphin"],
        5323: ["utilities-terminal", "org.kde.konsole", "konsole", "terminal"],
        5372: ["powershell"],
        27: ["preferences-desktop", "preferences-system-windows"],
        150: ["utilities-system-monitor", "org.kde.plasma-systemmonitor", "ksysguard"],
        177: ["system-search", "org.kde.krunner"],
        1028: ["preferences-security", "security-high"],
        88: ["user-identity", "system-users", "preferences-system-users"],
    },
    "mimes": {
        2: ["unknown", "application-octet-stream", "text-x-generic-template"],
        102: ["text-plain", "text-x-generic"],
        15: ["application-x-executable", "application-x-ms-dos-executable", "application-x-msdownload"],
        70: ["image-x-generic", "image-png", "image-jpeg", "image-bmp", "image-gif", "image-webp"],
        22: ["audio-x-generic", "audio-mpeg", "audio-x-wav", "audio-flac", "audio-ogg"],
        23: ["video-x-generic", "video-mp4", "video-x-matroska", "video-webm"],
        174: ["application-zip", "application-x-compressed-tar", "application-x-tar", "application-x-7z-compressed",
              "application-x-rar", "application-vnd.rar", "package-x-generic", "application-x-archive"],
        8302: ["application-vnd.openxmlformats-officedocument.wordprocessingml.document", "application-msword",
               "x-office-document", "application-vnd.oasis.opendocument.text"],
        8301: ["application-vnd.openxmlformats-officedocument.spreadsheetml.sheet", "application-vnd.ms-excel",
               "x-office-spreadsheet", "application-vnd.oasis.opendocument.spreadsheet", "text-csv"],
        8309: ["application-vnd.openxmlformats-officedocument.presentationml.presentation",
               "application-vnd.ms-powerpoint", "x-office-presentation",
               "application-vnd.oasis.opendocument.presentation"],
        124: ["font-x-generic", "application-x-font-ttf", "font-ttf", "font-otf"],
    },
    "status": {
        81: ["dialog-information"], 84: ["dialog-warning"], 98: ["dialog-error"], 99: ["dialog-question"],
        78: ["dialog-password", "security-medium"],
    },
}
ICON_SIZES = [16, 22, 24, 32, 48, 64, 96, 128, 256]
CTX = {"places": "Places", "devices": "Devices", "apps": "Applications", "mimes": "MimeTypes", "status": "Status"}
WIN11_DIRS = ["actions", "animations", "apps", "categories", "devices", "emotes", "emblems", "mimes", "places",
              "preferences"]


def ico_frames(path):
    im = Image.open(path)
    return {s[0]: im.ico.getimage(s).convert("RGBA") for s in im.ico.sizes()}


def overlay(src, dst):
    """Like `cp -r src/. dst/`: entries of src (symlinks kept as symlinks) replace those in dst."""
    for root, dirs, files in os.walk(src):
        rel = os.path.relpath(root, src)
        os.makedirs(os.path.join(dst, rel), exist_ok=True)
        for n in files + [d for d in dirs if os.path.islink(os.path.join(root, d))]:
            s, t = os.path.join(root, n), os.path.join(dst, rel, n)
            if os.path.lexists(t) and not (os.path.isdir(t) and not os.path.islink(t)):
                os.remove(t)
            if os.path.islink(s):
                os.symlink(os.readlink(s), t)
            else:
                shutil.copy2(s, t)


def ini_value(text, key):
    m = re.search(r"^" + key + r"=(.*)$", text, re.M)
    return [d for d in m.group(1).split(",") if d] if m else []


def build_icons(win, win11, out, tmp):
    """One theme: the Windows icons first, the open Win11 theme (yeyushengfan258) for everything else.
    Kept as ONE theme (not an overlay that inherits Win11) because KDE tries the fallback names
    (audio-volume-high -> audio-...) inside each theme before going to the next one."""
    T = os.path.join(out, "icons", "Windows-11-icons")
    shutil.rmtree(T, ignore_errors=True); os.makedirs(T)
    src = os.path.join(win11, "src")
    for d in WIN11_DIRS:
        shutil.copytree(os.path.join(src, d), os.path.join(T, d), symlinks=True)
    for s in ("16", "22", "24", "32", "symbolic"):
        shutil.copytree(os.path.join(src, "status", s), os.path.join(T, "status", s), symlinks=True)
    for d in WIN11_DIRS + ["status"]:
        if os.path.isdir(os.path.join(win11, "links", d)):
            overlay(os.path.join(win11, "links", d), os.path.join(T, d))
    for f in ("COPYING", "AUTHORS"):
        if os.path.exists(os.path.join(win11, f)):
            shutil.copy(os.path.join(win11, f), os.path.join(T, f + ".Win11-icon-theme"))
    for f in ("user-trash-dark.svg", "user-trash-full-dark.svg"):
        p = os.path.join(T, "places/scalable", f)
        if os.path.lexists(p):
            os.remove(p)
    if not os.path.lexists(os.path.join(T, "preferences/22")) and os.path.isdir(os.path.join(T, "preferences/32")):
        os.symlink("32", os.path.join(T, "preferences/22"))
    # tray icons of the light variant are drawn white: make them dark for the light taskbar
    for s in ("16", "22", "24", "32"):
        for p in glob.glob(os.path.join(T, "status", s, "*.svg")):
            if os.path.islink(p):
                continue
            t = open(p, encoding="utf-8", errors="surrogateescape").read()
            n = t.replace("#f2f2f2", "#363636").replace("color:#ffffff", "color:#363636")
            if n != t:
                open(p, "w", encoding="utf-8", errors="surrogateescape").write(n)

    # Windows icons from imageres.dll.mun
    icodir = os.path.join(tmp, "imageres"); os.makedirs(icodir, exist_ok=True)
    run("wrestool", "-x", "--type=group_icon", "-o", icodir,
        os.path.join(win, "Windows/SystemResources/imageres.dll.mun"), stderr=subprocess.DEVNULL)
    mine = []
    for ctx, table in ICON_MAP.items():
        for rid, names in table.items():
            found = glob.glob(os.path.join(icodir, f"*_{rid}.ico"))
            if not found:
                log(f"(no icon {rid} in this Windows build: {names[0]} stays from Win11)"); continue
            fr = ico_frames(found[0])
            for size in ICON_SIZES:
                img = fr.get(size)
                if img is None:
                    big = min((s for s in fr if s > size), default=max(fr))
                    img = fr[big].resize((size, size), Image.LANCZOS)
                d = f"{size}x{size}/{ctx}"
                os.makedirs(os.path.join(T, d), exist_ok=True)
                if d not in mine:
                    mine.append(d)
                for n in names:
                    img.save(os.path.join(T, d, n + ".png"))

    w = open(os.path.join(src, "index.theme")).read()
    wdirs = [d for d in ini_value(w, "Directories") if os.path.isdir(os.path.join(T, d))]
    wscaled = [d for d in ini_value(w, "ScaledDirectories") if os.path.isdir(os.path.join(T, d))]
    sections = {}
    for m in re.finditer(r"^\[([^\]]+)\]\n(.*?)(?=^\[|\Z)", w, re.M | re.S):
        sections[m.group(1)] = m.group(2).strip()
    with open(os.path.join(T, "index.theme"), "w") as f:
        f.write("[Icon Theme]\nName=Windows 11\n"
                "Comment=Windows 11 icons from your own ISO, with the Win11 icon theme by yeyushengfan258\n"
                "Inherits=breeze,hicolor\nExample=folder\n"
                "Directories=" + ",".join(mine + wdirs) + "\n")
        if wscaled:
            f.write("ScaledDirectories=" + ",".join(wscaled) + "\n")
        for d in mine:
            f.write(f"\n[{d}]\nSize={d.split('x')[0]}\nContext={CTX[d.split('/')[1]]}\nType=Fixed\n")
        for d in wdirs + wscaled:
            if d in sections:
                f.write(f"\n[{d}]\n{sections[d]}\n")
    log(f"icon theme ({len(mine)} folders of Windows icons)")


# --------------------------------------------------------------------------- pictures
def build_pictures(win, out):
    web = os.path.join(win, "Windows/Web")
    W = os.path.join(out, "wallpapers", "Windows11")
    shutil.rmtree(W, ignore_errors=True); os.makedirs(W)
    pics = glob.glob(web + "/Wallpaper/Windows/img*.jpg") + glob.glob(web + "/Wallpaper/Theme*/img*.jpg") \
        + glob.glob(web + "/Wallpaper/Spotlight/img*.jpg") + glob.glob(web + "/Screen/img*.jpg")
    for p in pics:
        shutil.copy(p, W)
    if not os.path.exists(os.path.join(W, "img0.jpg")):
        sys.exit("The default wallpaper (Windows/Web/Wallpaper/Windows/img0.jpg) is missing from the ISO.")
    I = os.path.join(out, "images"); os.makedirs(I, exist_ok=True)
    lock = next((p for p in (web + "/Screen/img100.jpg", web + "/Screen/img101.jpg") if os.path.exists(p)),
                os.path.join(W, "img0.jpg"))
    im = Image.open(lock).convert("RGB")
    im.save(I + "/lock.jpg", quality=92)
    b = im.resize((1920, round(1920 * im.height / im.width)), Image.LANCZOS)
    top = max(0, (b.height - 1080) // 2)
    b = b.crop((0, top, 1920, top + 1080)).filter(ImageFilter.GaussianBlur(50))
    ImageEnhance.Brightness(b).enhance(0.80).save(I + "/lock-blur.jpg", quality=90)
    upic = os.path.join(win, "ProgramData/Microsoft/User Account Pictures/user-192.png")
    if os.path.exists(upic):
        shutil.copy(upic, I + "/user.png")
    else:  # plain grey person, like Windows' default account picture
        u = Image.new("RGBA", (192, 192), (0, 0, 0, 0)); d = ImageDraw.Draw(u)
        d.ellipse((0, 0, 191, 191), fill=(196, 196, 196, 255))
        d.ellipse((66, 40, 126, 100), fill=(255, 255, 255, 255))
        d.pieslice((36, 110, 156, 230), 180, 360, fill=(255, 255, 255, 255))
        u.save(I + "/user.png")
    log(f"{len(pics)} wallpapers, lock-screen pictures")
    return lock


# --------------------------------------------------------------------------- glyphs
GLYPHS = {"search": 0xE721, "power": 0xE7E8, "chevron-right": 0xE76C, "chevron-left": 0xE76B, "sleep": 0xE708,
          "restart": 0xE777, "lock": 0xE72E, "signout": 0xF3B1, "settings": 0xE713, "pin": 0xE718,
          "unpin": 0xE77A, "up": 0xE74A, "contact": 0xE77B, "arrow-right": 0xE72A, "wifi": 0xE701,
          "ease": 0xE776, "eye": 0xE7B3, "network": 0xE839, "battery": 0xE83F}


def build_glyphs(fonts, out):
    """Segoe Fluent Icons glyphs as SVG files (Plasma cannot be trusted to pick the icon font for
    private-use code points: it may fall back to another font that has them)."""
    from fontTools.pens.svgPathPen import SVGPathPen
    from fontTools.ttLib import TTFont
    G = os.path.join(out, "glyphs"); os.makedirs(G, exist_ok=True)
    font = TTFont(os.path.join(fonts, "SegoeIcons.ttf"))
    gs, cmap = font.getGlyphSet(), font.getBestCmap()
    upm, asc = font["head"].unitsPerEm, font["hhea"].ascent
    for name, cp in GLYPHS.items():
        pen = SVGPathPen(gs); gs[cmap[cp]].draw(pen)
        with open(os.path.join(G, name + ".svg"), "w") as f:
            f.write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {upm} {upm}" width="16" height="16">'
                    f'<path fill="#000000" transform="matrix(1 0 0 -1 0 {asc})" d="{pen.getCommands()}"/></svg>\n')
    log(f"{len(GLYPHS)} glyphs")


# --------------------------------------------------------------------------- boot screen
def logo_with_alpha(bmp):
    logo = Image.open(bmp).convert("RGB")
    logo.putalpha(Image.eval(logo.split()[2], lambda v: 255 if v > 40 else v * 6))
    return logo


def build_boot(bootres, boot_font, lock, fonts, out, tmp):
    P = os.path.join(out, "plymouth", "win11-boot")
    shutil.rmtree(P, ignore_errors=True); os.makedirs(P)
    rc = os.path.join(tmp, "bootres.rcdata")
    with open(rc, "wb") as f:
        run("wrestool", "-x", "--raw", "--type=10", "--name=1", bootres, stdout=f)
    run(SEVENZ, "e", "-y", "-o" + os.path.join(tmp, "bootlogo"), rc, "winlogo*.bmp", stdout=subprocess.DEVNULL)
    bl = os.path.join(tmp, "bootlogo")
    logo_with_alpha(os.path.join(bl, "winlogo3.bmp")).save(P + "/logo.png")   # the 1080p logo

    # Start button: the same logo, cropped and scaled down
    s = logo_with_alpha(os.path.join(bl, "winlogo5.bmp"))
    s = s.crop(s.getchannel("A").point(lambda v: 255 if v > 60 else 0).getbbox())
    side = max(s.size); sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(s, ((side - s.width) // 2, (side - s.height) // 2))
    os.makedirs(os.path.join(out, "images"), exist_ok=True)
    sq.resize((96, 96), Image.LANCZOS).save(os.path.join(out, "images", "start.png"))

    def frames(first, last, prefix, size=32):  # 32 px font: ring ~42 px across at 1080p, like Windows
        f = ImageFont.truetype(boot_font, size)
        cps = range(first, last + 1)
        box = [10**6, 10**6, -10**6, -10**6]
        for c in cps:
            x0, y0, x1, y1 = f.getbbox(chr(c))
            box = [min(box[0], x0), min(box[1], y0), max(box[2], x1), max(box[3], y1)]
        w, h = box[2] - box[0] + 2, box[3] - box[1] + 2
        side = max(w, h)
        for i, c in enumerate(cps):
            m = Image.new("L", (side, side), 0)
            ImageDraw.Draw(m).text((-box[0] + (side - w) // 2 + 1, -box[1] + (side - h) // 2 + 1), chr(c),
                                   font=f, fill=255)
            im = Image.new("RGBA", (side, side), (255, 255, 255, 0)); im.putalpha(m)
            im.save(os.path.join(P, f"{prefix}-{i}.png"))
        return len(cps)

    n_ring = frames(0xE100, 0xE176, "ring")   # progress ring of Windows 11
    n_dots = frames(0xE052, 0xE0CB, "dots")   # classic spinning dots

    bg = Image.open(lock).convert("RGB")
    bg = bg.resize((1920, round(1920 * bg.height / bg.width)), Image.LANCZOS)
    top = max(0, (bg.height - 1080) // 2)
    bg = bg.crop((0, top, 1920, top + 1080)).filter(ImageFilter.GaussianBlur(60))
    ImageEnhance.Brightness(bg).enhance(0.62).save(P + "/shutdown.png")
    font = ImageFont.truetype(os.path.join(fonts, "segoeui.ttf"), 32)
    for key, text in (("shutdown", "Shutting down"), ("reboot", "Restarting")):
        x0, y0, x1, y1 = font.getbbox(text)
        m = Image.new("L", (x1 - x0 + 4, 48), 0)
        ImageDraw.Draw(m).text((-x0 + 2, (48 - (y1 - y0)) // 2 - y0), text, font=font, fill=255)
        im = Image.new("RGBA", m.size, (255, 255, 255, 0)); im.putalpha(m)
        im.save(P + f"/text-{key}.png")
    script = open(os.path.join(HERE, "..", "plymouth", "win11-boot.script")).read()
    open(P + "/win11-boot.script", "w").write(script.replace("@RING@", str(n_ring)).replace("@DOTS@", str(n_dots)))
    open(P + "/win11-boot.plymouth", "w").write(
        "[Plymouth Theme]\nName=Windows 11\n"
        "Description=Windows 11 boot screen (artwork from your own Windows 11 ISO)\n"
        "ModuleName=script\n\n[script]\nImageDir=/usr/share/plymouth/themes/win11-boot\n"
        "ScriptFile=/usr/share/plymouth/themes/win11-boot/win11-boot.script\n")
    log(f"boot screen ({n_ring} ring frames), Start button")


# --------------------------------------------------------------------------- colours
def build_colors(out):
    src = "/usr/share/color-schemes/BreezeLight.colors"
    s = open(src).read()
    s = re.sub(r"^Name\[.*\n", "", s, flags=re.M)
    s = re.sub(r"^# SPDX.*\n", "", s, flags=re.M)
    rep = [("61,174,233", "0,95,184"), ("163,212,250", "204,228,247"), ("41,128,185", "0,95,184"),
           ("29,153,243", "96,205,255"), ("155,89,182", "108,57,166"), ("218,68,83", "196,43,28"),
           ("246,116,0", "157,93,0"), ("39,174,96", "15,123,15"), ("35,38,41", "27,27,27"),
           ("112,125,138", "96,96,96"), ("239,240,241", "243,243,243"), ("227,229,231", "238,238,238"),
           ("252,252,252", "251,251,251"), ("222,224,226", "243,243,243"), ("247,247,247", "249,249,249"),
           ("176,55,69", "255,200,190"), ("198,92,0", "255,230,160"), ("23,104,57", "200,255,200"),
           ("253,188,75", "255,255,255")]
    for a, b in rep:
        s = s.replace(a, b)
    s = s.replace("ColorScheme=BreezeLight", "ColorScheme=Windows11Light").replace("Name=Breeze Light",
                                                                                    "Name=Windows 11 Light")
    s = s.replace("activeBackground=238,238,238", "activeBackground=243,243,243")
    s = s.replace("activeBlend=238,238,238", "activeBlend=243,243,243")
    s = s.replace("inactiveForeground=96,96,96", "inactiveForeground=150,150,150")
    open(os.path.join(out, "Windows11Light.colors"), "w").write(s)
    log("colour scheme")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--iso", required=True)
    ap.add_argument("--icons", required=True, help="checkout of github.com/yeyushengfan258/Win11-icon-theme")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    if not SEVENZ:
        sys.exit("7z (7zip) is needed")
    os.makedirs(a.out, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".build-", dir=a.out) as tmp, WindowsFiles(a.iso, tmp) as wf:
        bootres, boot_font = wf.extract_boot()
        win = wf.extract_windows()
        fonts = build_fonts(win, a.out)
        build_cursors(win, a.out)
        build_sounds(win, a.out, tmp)
        build_icons(win, a.icons, a.out, tmp)
        lock = build_pictures(win, a.out)
        build_glyphs(fonts, a.out)
        build_boot(bootres, boot_font, lock, fonts, a.out, tmp)
        build_colors(a.out)
        json.dump({"iso": os.path.basename(a.iso)}, open(os.path.join(a.out, "built-from.json"), "w"))


if __name__ == "__main__":
    main()
