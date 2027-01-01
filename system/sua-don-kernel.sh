#!/bin/bash
# PentaOS: thay script dọn kernel cũ trên máy đang chạy bằng bản an toàn.
# Chạy: sudo bash ~/pentaos-shell/system/sua-don-kernel.sh
set -euo pipefail
[ "$EUID" = 0 ] || { echo "Cần chạy bằng sudo"; exit 1; }
D="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
BIN=/usr/local/bin/penta-prune-boot

echo "== 1/3 Sẽ dọn những gì (chưa xóa)"
ok=1; bash "$D/penta-prune-boot" --xem || ok=0

echo "== 2/3 Cài bản mới"
[ ! -f "$BIN" ] || cmp -s "$D/penta-prune-boot" "$BIN" || cp -p "$BIN" "/root/penta-prune-boot.cu-$(date +%Y%m%d-%H%M%S)"
install -Dm755 "$D/penta-prune-boot" "$BIN"
install -Dm644 "$D/99-penta-prune-boot.hook" /etc/pacman.d/hooks/99-penta-prune-boot.hook
echo "   đã cài"

echo "== 3/3 Dọn"
if [ "$ok" = 1 ]; then
    read -rp "Xóa các tệp kernel cũ liệt kê ở bước 1? (c/k) " a
    if [ "$a" = c ]; then "$BIN"; else echo "   để lại, lần nâng cấp kernel sau sẽ tự dọn"; fi
else
    echo "   có kernel chưa dùng được, không dọn. Gửi phần chữ ở bước 1 cho Claude."
fi
df -h /efi | tail -1
