#!/bin/bash
# PentaOS: biến ổ HDD thành ổ mang đi. Mở máy từ ổ này thì hỏi: Dùng thử, hoặc Cài lên máy này.
#   Đưa thư mục cá nhân về như mới, gỡ app thừa, nạp bộ cài, tạo lại bộ khởi động, dò lại mật khẩu.
# Chạy: sudo bash ~/pentaos-shell/system/hoan-tat-hdd.sh   (không sửa gì trên SSD)
set -euo pipefail
. "$(dirname "$(readlink -f "$0")")/cai-moi-hdd.sh"      # lấy D, MNT, mã ổ, die, cleanup, scan_secrets
. "$D/may-moi.sh"

# bỏ mọi dấu vết của lần mở trước trên HDD, chép lại thư mục cá nhân sạch từ SSD: <ổ đích> <tài khoản>
hdd_nhu_moi() {
    local p
    for p in "${SECRETS[@]}"; do
        case $p in /etc/machine-id|/etc/resolv.conf|/etc/pacman.d/gnupg) continue;; esac
        if [ -d "$1$p" ] && [ ! -L "$1$p" ]; then find "$1$p" -mindepth 1 -delete; else rm -f "$1$p"; fi
    done
    find "${1:?}/home" -mindepth 1 -delete
    copy_home "" "$1" "$2"
}

hoan_tat() {
    [ "$EUID" = 0 ] || die "cần chạy bằng sudo"
    local ROOT EFI DISK a WHO=${SUDO_USER:-}
    [ -n "$WHO" ] && [ "$WHO" != root ] || die "chạy bằng sudo từ tài khoản đang dùng PentaOS"
    ROOT=$(blkid -U "$HDD_ROOT_UUID") && EFI=$(blkid -U "$HDD_EFI_UUID") || die "không thấy ổ HDD PentaOS, cắm ổ rồi chạy lại"
    DISK=$(lsblk -no PKNAME "$ROOT")
    [ "$DISK" != "$(lsblk -no PKNAME "$(findmnt -no SOURCE /)")" ] || die "máy đang chạy từ chính HDD, hãy vào PentaOS bằng SSD"
    [ -z "$(lsblk -nro MOUNTPOINTS "/dev/$DISK" | tr -d '\n')" ] || die "HDD đang được dùng. Đợi cài xong, hoặc đóng cửa sổ thư mục của HDD, rồi chạy lại"
    if [ "${1:-}" != --dong-y ]; then
        lsblk -o NAME,SIZE,MODEL,LABEL "/dev/$DISK"
        echo "HDD sẽ thành ổ mang đi: mở lên thì hỏi Dùng thử hay Cài lên máy này."
        echo "- Xóa tên, mật khẩu, Wi-Fi và mọi file đã tạo trên HDD ở lần mở trước."
        echo "- Gỡ khỏi HDD: Slack, VS Code, Java, Android SDK, Docker, driver NVIDIA, PentaStudio, Antigravity, ngrok."
        echo "- SSD giữ nguyên, không gỡ gì."
        read -rp "Gõ MAYMOI để đồng ý: " a; [ "$a" = MAYMOI ] || die "đã hủy, chưa thay đổi gì"
    fi
    trap cleanup EXIT
    mkdir -p "$MNT"; mount -o noatime "$ROOT" "$MNT"; mount -o fmask=0137,dmask=0027 "$EFI" "$MNT/efi"
    grep -q "UUID=$HDD_ROOT_UUID " "$MNT/etc/fstab" && grep -q "^$WHO:" "$MNT/etc/passwd" && [ -s "$MNT/etc/machine-id" ] || die "HDD chưa cài xong, chạy lại: sudo bash $D/cai-moi-hdd.sh"
    echo "== 1/5 Đưa HDD về như mới"
    hdd_nhu_moi "$MNT" "$WHO" || die "chép lại phần PentaOS chưa xong, chạy lại script"
    echo "== 2/5 Gỡ app thừa"
    may_moi_go_app "$MNT" "$WHO" || die "gỡ app chưa xong (xem ở trên)"
    echo "== 3/5 Nạp màn hình Dùng thử / Cài lên máy này"
    may_moi_tep "$MNT" "$WHO" "$D" || die "chưa nạp được bộ cài"
    may_moi_sudo "$MNT"
    echo "== 4/5 Tạo lại bộ khởi động (vài phút)"
    may_moi_khoi_dong "$MNT" "$D" || die "bộ khởi động chưa đạt, đừng dùng HDD này"
    echo "== 5/5 Dò lại mật khẩu của SSD"
    scan_secrets "" "$MNT" "$WHO" || die "còn sót thông tin của SSD (xem ở trên), đừng giao ổ này"
    echo "   không còn"
    sync; cleanup; trap - EXIT
    # dữ liệu cũ từ trước lần cài mới thì xóa hẳn và ghi đè; không có thì thôi
    if [ "${1:-}" = --dong-y ]; then echo "== Xóa hẳn dữ liệu cũ"; bash "$D/xoa-do-cu-hdd.sh" --dong-y; fi
    echo; echo "HOÀN TẤT. Tắt máy, mở lại bằng HDD (ThinkPad: F12, chọn ổ USB)."
}

hoan_tat "$@"
