#!/bin/bash
# PentaOS: hoàn tất chuyển sang SSD — kiểm tra lại initramfs và đặt SSD là ổ khởi động đầu tiên.
# Chạy: sudo bash finish-ssd.sh
set -eu
[ "$EUID" = 0 ] || { echo "Cần chạy bằng sudo"; exit 1; }
SSD=/dev/nvme0n1; EFI=${SSD}p1; ROOT=${SSD}p2; MNT=/mnt/pentaos-ssd
mkdir -p "$MNT"
mountpoint -q "$MNT" || mount "$ROOT" "$MNT"
mountpoint -q "$MNT/efi" || mount "$EFI" "$MNT/efi"
NEW_ROOT=$(blkid -s UUID -o value "$ROOT")

echo "== 1/3 Kiểm tra SSD"
ok=1
grep -q "$NEW_ROOT" "$MNT/etc/fstab" && echo "   fstab trỏ SSD" || { echo "   fstab CHƯA trỏ SSD"; ok=0; }
grep -q "$NEW_ROOT" "$MNT/etc/kernel/cmdline" && echo "   dòng lệnh khởi động trỏ SSD" || { echo "   cmdline CHƯA trỏ SSD"; ok=0; }
[ -f "$MNT/efi/EFI/systemd/systemd-bootx64.efi" ] && echo "   có trình khởi động systemd-boot" || { echo "   THIẾU systemd-boot"; ok=0; }
for I in $(find "$MNT/efi" -name initrd); do
    lsinitrd "$I" > /tmp/penta-initrd.txt
    v=$(basename "$(dirname "$I")")
    for m in /nvme.ko /i915.ko themes/pentaos/pentaos.script; do
        grep -q -- "$m" /tmp/penta-initrd.txt && echo "   $v: có ${m#/}" || { echo "   $v: THIẾU ${m#/}"; ok=0; }
    done
done
rm -f /tmp/penta-initrd.txt
umount "$MNT/efi" "$MNT"
[ "$ok" = 1 ] || { echo "Có mục chưa đạt, chưa đổi ổ khởi động. Chụp màn hình gửi Claude."; exit 1; }

echo "== 2/3 Đặt SSD là ổ khởi động đầu tiên"
# bỏ mục PentaOS cũ (nếu chạy lại) rồi tạo mới; efibootmgr tự đưa mục mới lên đầu
for n in $(efibootmgr | awk '/\* PentaOS/{print substr($1,5,4)}'); do efibootmgr -q -b "$n" -B; done
efibootmgr -q --create --disk "$SSD" --part 1 --label "PentaOS" --loader '\EFI\systemd\systemd-bootx64.efi'

echo "== 3/3 Thứ tự khởi động"
efibootmgr | grep -E "BootOrder|PentaOS"
echo
echo "XONG. Khởi động lại máy: máy vào PentaOS từ SSD."
echo "Chạy ổn rồi hãy rút ổ HDD USB (giữ làm dự phòng)."
