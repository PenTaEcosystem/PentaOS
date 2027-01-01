#!/bin/bash
# PentaOS: chuyển toàn bộ hệ thống đang chạy (HDD qua USB) sang SSD NVMe trong máy.
# Chạy: sudo bash move-to-ssd.sh
# XÓA SẠCH SSD đích. Ổ HDD cũ giữ nguyên làm bản dự phòng.
set -euo pipefail
[ "$EUID" = 0 ] || { echo "Cần chạy bằng sudo"; exit 1; }
D="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
SSD=/dev/nvme0n1
EFI=${SSD}p1
ROOT=${SSD}p2
MNT=/mnt/pentaos-ssd

# ---- An toàn: không bao giờ xóa ổ đang chạy ----
[ -b "$SSD" ] || { echo "Không thấy $SSD"; exit 1; }
CUR=$(lsblk -no PKNAME "$(findmnt -no SOURCE /)")
[ "/dev/$CUR" != "$SSD" ] || { echo "$SSD là ổ đang chạy hệ thống, dừng."; exit 1; }
if lsblk -no MOUNTPOINTS "$SSD" | grep -q .; then echo "$SSD đang được gắn (mount), tháo ra trước."; exit 1; fi
echo
lsblk -o NAME,SIZE,MODEL,FSTYPE "$SSD"
echo
echo "SẼ XÓA SẠCH ổ trên ($SSD) rồi chép PentaOS sang."
read -rp "Gõ XOA để đồng ý: " ok
[ "$ok" = "XOA" ] || { echo "Hủy."; exit 1; }

echo "== 1/7 Giao diện PentaOS + sửa màn khởi động (trên hệ thống hiện tại)"
bash "$D/fix-splash.sh" --no-initrd

echo "== 2/7 Công cụ cần dùng"
pacman -S --needed --noconfirm arch-install-scripts rsync dosfstools e2fsprogs

echo "== 3/7 Chia lại SSD: EFI 2GB + hệ thống"
for p in "$SSD"p*; do [ -b "$p" ] && wipefs -a "$p"; done
wipefs -a "$SSD"
sfdisk --wipe always "$SSD" <<X
label: gpt
size=2GiB, type=U, name=EFI
type=L, name=PentaOS
X
udevadm settle; sleep 1
mkfs.fat -F32 -n PENTA_EFI "$EFI"
mkfs.ext4 -F -L PentaOS "$ROOT"

echo "== 4/7 Chép hệ thống (khoảng 20–30 phút, nên đóng bớt ứng dụng)"
mkdir -p "$MNT"
mount -o noatime "$ROOT" "$MNT"
mkdir -p "$MNT/efi"
mount -o fmask=0137,dmask=0027 "$EFI" "$MNT/efi"
rsync -aAXH --numeric-ids --info=progress2 \
  --exclude={"/dev/*","/proc/*","/sys/*","/tmp/*","/run/*","/mnt/*","/media/*","/lost+found","/efi/*","/var/cache/pacman/pkg/*","/home/*/.cache/*","/var/tmp/*"} \
  / "$MNT/" || [ $? = 24 ]      # 24 = có tệp biến mất lúc đang chép (bình thường khi máy đang chạy)
rsync -rlt --info=progress2 /efi/ "$MNT/efi/"

echo "== 5/7 Sửa mã ổ đĩa (fstab, dòng lệnh khởi động)"
OLD_ROOT=$(findmnt -no UUID /); OLD_EFI=$(findmnt -no UUID /efi)
NEW_ROOT=$(blkid -s UUID -o value "$ROOT"); NEW_EFI=$(blkid -s UUID -o value "$EFI")
sed -i "s/$OLD_ROOT/$NEW_ROOT/; s/$OLD_EFI/$NEW_EFI/" "$MNT/etc/fstab"
sed -i "s/$OLD_ROOT/$NEW_ROOT/" "$MNT/etc/kernel/cmdline"
grep -q "$NEW_ROOT" "$MNT/etc/fstab" && grep -q "$NEW_ROOT" "$MNT/etc/kernel/cmdline" || { echo "Sửa mã ổ đĩa thất bại"; exit 1; }
cat "$MNT/etc/fstab" | grep -v '^#'

echo "== 6/7 Cài trình khởi động lên SSD + tạo initramfs"
arch-chroot "$MNT" bootctl install --esp-path=/efi
arch-chroot "$MNT" reinstall-kernels
# bootctl trong chroot không ghi biến EFI -> tự tạo mục khởi động PentaOS lên đầu
for n in $(efibootmgr | awk '/\* PentaOS/{print substr($1,5,4)}'); do efibootmgr -q -b "$n" -B; done
efibootmgr -q --create --disk "$SSD" --part 1 --label "PentaOS" --loader '\EFI\systemd\systemd-bootx64.efi'

echo "== 7/7 Kiểm tra"
ok=1
for I in $(find "$MNT/efi" -name initrd); do
    L=$(lsinitrd "$I")
    for m in nvme.ko i915.ko themes/pentaos/pentaos.script; do
        grep -q "$m" <<< "$L" && echo "   $(basename "$(dirname "$I")"): có $m" || { echo "   $(basename "$(dirname "$I")"): THIẾU $m"; ok=0; }
    done
done
grep -rl "$NEW_ROOT" "$MNT/efi/loader/entries" >/dev/null && echo "   mục khởi động trỏ đúng SSD" || { echo "   mục khởi động CHƯA trỏ SSD"; ok=0; }
efibootmgr | grep -E "BootOrder|PentaOS" || true

umount "$MNT/efi" "$MNT"
echo
if [ "$ok" = 1 ]; then
    echo "XONG. Khởi động lại máy: máy sẽ vào PentaOS từ SSD."
    echo "Thấy chạy ổn thì rút ổ HDD USB ra (giữ làm bản dự phòng)."
else
    echo "Có bước chưa đạt (xem ở trên). Máy vẫn khởi động từ HDD như cũ được."
fi
