#!/usr/bin/env python3
"""Đưa logo PentaAI lên đầu thanh trên (chạy khi plasmashell đã dừng)."""
import re, os
p = os.path.expanduser("~/.config/plasma-org.kde.plasma.desktop-appletsrc")
s = open(p).read()
m = re.search(r"\[Containments\]\[(\d+)\]\[Applets\]\[(\d+)\]\n(?:[^\[\n].*\n)*?plugin=org\.pentaos\.pentaai", s)
cont, logo = m.group(1), m.group(2)
pat = re.compile(r"(\[Containments\]\[%s\]\[General\]\nAppletOrder=)([^\n]*)" % cont)
def fix(mm):
    ids = [i for i in mm.group(2).split(";") if i and i != logo]
    return mm.group(1) + ";".join([logo] + ids)
s, n = pat.subn(fix, s)
open(p, "w").write(s)
print("containment", cont, "logo", logo, "patched", n)
