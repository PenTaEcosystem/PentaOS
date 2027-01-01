#!/bin/bash
# PentaOS: xóa hẳn dữ liệu cũ trên ổ HDD sau khi cài mới, rồi ghi đè vùng trống để không khôi phục lại được.
# Chạy sau khi cai-moi-hdd.sh báo XONG: sudo bash ~/pentaos-shell/system/xoa-do-cu-hdd.sh
# Không đụng tới SSD, không xóa PentaOS mới trên HDD. cai-moi-hdd.sh tự gọi với --dong-y.
set -euo pipefail
HDD_ROOT_UUID=${HDD_ROOT_UUID:-afbd831a-c3e9-4fc1-8959-55c157e62d03}
MNT=/mnt/pentaos-hdd
die() { echo "DỪNG: $*"; exit 1; }

# <thư mục gắn HDD>
xoa_cu() {
    local p
    find "$1" -xdev -mindepth 1 -maxdepth 1 -type d -name 'penta-cu-*' -exec rm -rf --one-file-system -- {} +
    # những nơi lúc chép được bỏ qua nên còn đồ cũ của HDD
    for p in tmp var/tmp mnt media run dev var/cache/pacman/pkg; do
        [ ! -d "$1/$p" ] || [ -L "$1/$p" ] || find "$1/$p" -xdev -mindepth 1 -delete
    done
    [ -z "$(find "$1" -mindepth 1 -maxdepth 1 -name 'penta-cu-*')" ]
}

# ghi số 0 cho tới khi đầy ổ rồi xóa tệp đó: <thư mục gắn HDD>
ghi_de() {
    local left
    dd if=/dev/zero of="$1/.penta-ghi-de" bs=4M status=progress conv=fsync || true      # luôn kết thúc bằng "hết chỗ"
    left=$(df -BM --output=avail "$1" | tail -1 | tr -dc 0-9)
    rm -f "$1/.penta-ghi-de"; sync
    [ "$left" -lt 16 ]
}

cleanup() { rm -f "$MNT/.penta-ghi-de"; ! mountpoint -q "$MNT" || umount "$MNT"; }

main() {
    [ "$EUID" = 0 ] || die "cần chạy bằng sudo"
    local ROOT DISK a
    ROOT=$(blkid -U "$HDD_ROOT_UUID") || die "không thấy ổ HDD PentaOS, cắm ổ rồi chạy lại"
    DISK=$(lsblk -no PKNAME "$ROOT")
    [ "$DISK" != "$(lsblk -no PKNAME "$(findmnt -no SOURCE /)")" ] || die "máy đang chạy từ chính HDD, hãy vào PentaOS bằng SSD"
    [ -z "$(lsblk -nro MOUNTPOINTS "/dev/$DISK" | tr -d '\n')" ] || die "HDD đang được dùng. Đợi cài xong, hoặc đóng cửa sổ thư mục của HDD, rồi chạy lại"
    if [ "${1:-}" != --dong-y ]; then
        lsblk -o NAME,SIZE,MODEL,LABEL "/dev/$DISK"
        echo "Xóa HẲN dữ liệu cũ của HDD (penta-cu-*), không lấy lại được. PentaOS mới trên HDD được giữ nguyên."
        read -rp "Gõ XOA để đồng ý: " a; [ "$a" = XOA ] || die "đã hủy, chưa xóa gì"
    fi
    mkdir -p "$MNT"; trap cleanup EXIT; mount -o noatime "$ROOT" "$MNT"
    echo "== 1/2 Xóa dữ liệu cũ"
    xoa_cu "$MNT" || die "chưa xóa hết dữ liệu cũ"
    echo "== 2/2 Ghi đè vùng trống (có thể hơn 1 giờ, đừng rút ổ)"
    ghi_de "$MNT" || die "chưa ghi đè hết, chạy lại script này"
    cleanup; trap - EXIT
    echo "ĐÃ XÓA HẲN dữ liệu cũ trên HDD."
}

[ "${BASH_SOURCE[0]}" != "$0" ] || main "$@"
