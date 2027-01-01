#!/bin/bash
# PentaOS: sửa màn hình khởi động đen + thay giao diện/hình EndeavourOS bằng PentaOS.
# Chạy: sudo bash fix-splash.sh   (--poweroff: tắt máy khi xong · --no-initrd: không tạo lại initramfs)
set -e
[ "$EUID" = 0 ] || { echo "Cần chạy bằng sudo"; exit 1; }
D="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"

echo "1) Card Intel nạp sớm, NVIDIA để sau -> ngũ giác Plymouth vẽ được ngay"
cat > /etc/dracut.conf.d/penta-splash.conf <<'X'
# PentaOS: màn hình khởi động (Plymouth) chạy trên card Intel nạp sớm
add_dracutmodules+=" plymouth "
force_drivers+=" i915 "
omit_drivers+=" nvidia nvidia_drm nvidia_modeset nvidia_uvm "
X
plymouth-set-default-theme pentaos
# ghi nhật ký Plymouth (/var/log/plymouth-debug.log) để kiểm tra nếu vẫn đen
grep -q "plymouth.debug" /etc/kernel/cmdline || sed -i 's/$/ plymouth.debug/' /etc/kernel/cmdline

echo "2) Hình nền + giao diện PentaOS làm mặc định (màn đăng nhập dùng cái này)"
rm -rf /usr/share/wallpapers/PentaOS /usr/share/plasma/look-and-feel/org.pentaos.desktop
cp -r "$D/wallpapers/PentaOS" /usr/share/wallpapers/
cp -r "$D/look-and-feel/org.pentaos.desktop" /usr/share/plasma/look-and-feel/
chmod -R a+rX /usr/share/wallpapers/PentaOS /usr/share/plasma/look-and-feel/org.pentaos.desktop
[ -f /etc/xdg/kdeglobals.eos.bak ] || cp /etc/xdg/kdeglobals /etc/xdg/kdeglobals.eos.bak 2>/dev/null || true
echo "   gỡ giao diện 'Breeze Dark EndeavourOS' và app Welcome của EndeavourOS (hiện khi đăng nhập lần đầu)"
for pk in eos-settings-plasma welcome eos-quickstart; do
    pacman -Q $pk >/dev/null 2>&1 && pacman -R --noconfirm $pk || true
done
rm -f /etc/xdg/kdeglobals.pacsave
cat > /etc/xdg/kdeglobals <<'X'
[KDE]
LookAndFeelPackage=org.pentaos.desktop

[General]
AccentColor=146,110,228
LastUsedCustomAccentColor=146,110,228
X

if [ "$1" = "--no-initrd" ]; then echo "Xong (bỏ qua tạo lại initramfs)."; exit 0; fi

echo "3) Tạo lại initramfs (vài phút)"
reinstall-kernels

echo "4) Kiểm tra"
ok=1
for I in $(find "$(bootctl --print-boot-path)" -name initrd -path "*$(uname -r)*"); do
    L=$(lsinitrd "$I")
    echo "$L" | grep -q "themes/pentaos/pentaos.script" && echo "   có giao diện pentaos" || { echo "   THIẾU giao diện pentaos"; ok=0; }
    echo "$L" | grep -q "i915.ko" && echo "   có driver Intel" || { echo "   THIẾU driver Intel"; ok=0; }
    echo "$L" | grep -q "nvidia.ko" && echo "   (vẫn còn NVIDIA trong initrd)" || echo "   không có NVIDIA trong initrd"
done
echo "Xong."
if [ "$ok" = 1 ] && [ "$1" = "--poweroff" ]; then
    echo "Máy sẽ tắt sau 15 giây (Ctrl+C để hủy)..."
    sleep 15
    systemctl poweroff
fi
