#!/usr/bin/env python3
"""Khay hệ thống chỉ hiện 5 icon; còn lại vào nút mũi tên. Chạy khi plasmashell đã dừng."""
import re, os
SHOWN = ["org.kde.plasma.networkmanagement", "org.kde.plasma.volume", "org.kde.plasma.battery",
         "Fcitx", "org.kde.plasma.notifications"]
HIDDEN_EXTRA = ["firewall-applet", "kded6", "org.kde.plasma.brightness", "org.kde.plasma.clipboard",
                "org.kde.kdeconnect", "org.kde.plasma.keyboardindicator", "org.kde.plasma.keyboardlayout",
                "org.kde.kscreen", "org.kde.plasma.manage-inputmethod", "org.kde.plasma.mediacontroller",
                "org.kde.plasma.weather", "org.kde.plasma.devicenotifier", "org.kde.plasma.dwellclicker",
                "org.kde.plasma.cameraindicator", "org.kde.plasma.printmanager", "org.kde.plasma.bluetooth"]
p = os.path.expanduser("~/.config/plasma-org.kde.plasma.desktop-appletsrc")
s = open(p).read()
pat = re.compile(r"(\[Containments\]\[\d+\]\[Applets\]\[\d+\]\[General\]\n)((?:[^\[\n].*\n)*)")
def fix(m):
    body = m.group(2)
    if "extraItems=" not in body:
        return m.group(0)
    known = re.search(r"knownItems=(.*)", body)
    items = known.group(1).split(",") if known else []
    hidden = [i for i in dict.fromkeys(items + HIDDEN_EXTRA) if i and i not in SHOWN]
    body = re.sub(r"^(shownItems|hiddenItems|showAllItems)=.*\n", "", body, flags=re.M)
    body += "shownItems=" + ",".join(SHOWN) + "\nhiddenItems=" + ",".join(hidden) + "\nshowAllItems=false\n"
    return m.group(1) + body
s, n = pat.subn(fix, s)
open(p, "w").write(s)
print("tray groups:", n)
