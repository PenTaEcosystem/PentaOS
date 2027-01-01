#!/usr/bin/env bash
# PentaOS: khởi động "sạch": ẩn chữ [ OK ] của hệ thống, hiện ngũ giác PentaOS quay (Plymouth).
# Chạy một lần: ~/pentaos-shell/system/install-boot.sh   (hỏi mật khẩu sudo)
# Gỡ: sudo cp /etc/kernel/cmdline.pentaos.bak /etc/kernel/cmdline && sudo reinstall-kernels
set -euo pipefail
D="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
[ "$(id -u)" -eq 0 ] || exec sudo "$0" "$@"

echo "== 1/4 Cài Plymouth (màn hình khởi động)"
pacman -S --needed --noconfirm plymouth

echo "== 2/4 Cài giao diện PentaOS"
install -d /usr/share/plymouth/themes/pentaos
install -m644 "$D"/plymouth/pentaos/{pentaos.plymouth,pentaos.script,logo.png,glow.png} /usr/share/plymouth/themes/pentaos/
plymouth-set-default-theme pentaos

echo "== 3/4 Ẩn chữ hệ thống lúc khởi động"
CMD=/etc/kernel/cmdline
[ -f "$CMD.pentaos.bak" ] || cp "$CMD" "$CMD.pentaos.bak"
line=$(tr -s ' \n' ' ' < "$CMD" | sed 's/ *$//')
for p in quiet splash loglevel=3 rd.udev.log_level=3 rd.systemd.show_status=false systemd.show_status=false vt.global_cursor_default=0; do
    case " $line " in *" ${p%%=*}="*|*" $p "*) ;; *) line="$line $p" ;; esac
done
echo "$line" > "$CMD"
echo "   $line"
# Menu chọn hệ điều hành: không hiện (giữ phím Space lúc bật máy để hiện lại)
ESP=$(bootctl --print-esp-path 2>/dev/null || true)
if [ -n "$ESP" ] && [ -f "$ESP/loader/loader.conf" ]; then
    [ -f "$ESP/loader/loader.conf.pentaos.bak" ] || cp "$ESP/loader/loader.conf" "$ESP/loader/loader.conf.pentaos.bak"
    if grep -q '^timeout' "$ESP/loader/loader.conf"; then
        sed -i 's/^timeout.*/timeout 0/' "$ESP/loader/loader.conf"
    else
        echo "timeout 0" >> "$ESP/loader/loader.conf"
    fi
fi

echo "== 4/4 Tạo lại initramfs + mục khởi động (vài phút)"
reinstall-kernels

echo "Xong. Khởi động lại máy để xem."
