#!/bin/bash
# PentaOS: khởi động nhanh — chạy: sudo bash fix-boot.sh
set -e
[ "$EUID" = 0 ] || { echo "Cần chạy bằng sudo"; exit 1; }

echo "0) Tường lửa: tin cậy Tailscale, khởi động lại firewalld đang treo"
systemctl stop firewalld || true
firewall-offline-cmd --zone=trusted --add-interface=tailscale0 || true
systemctl start firewalld
timeout 30 firewall-cmd --get-active-zones || echo "   firewalld vẫn chưa trả lời"

echo "1) Docker không chặn khởi động nữa (bật theo yêu cầu qua docker.socket)"
systemctl disable docker.service
systemctl enable docker.socket

echo "2) Docker + container nhường ổ đĩa/CPU cho desktop"
mkdir -p /etc/systemd/system/docker.service.d
cat > /etc/systemd/system/docker.service.d/penta-priority.conf <<'X'
[Service]
Nice=10
IOSchedulingClass=best-effort
IOSchedulingPriority=7
IOWeight=20
X

echo "3) Ổ HDD dùng bộ lập lịch BFQ (ưu tiên app đang dùng)"
cat > /etc/udev/rules.d/60-penta-iosched.rules <<'X'
ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="1", ATTR{queue/scheduler}="bfq"
X
for q in /sys/block/sd?/queue; do
  [ "$(cat $q/rotational)" = 1 ] && echo bfq > $q/scheduler && echo "   $(basename $(dirname $q)): bfq"
done

echo "4) Menu boot chờ 3 giây thay vì lâu hơn"
for f in /efi/loader/loader.conf /boot/loader/loader.conf /boot/efi/loader/loader.conf; do
  [ -f "$f" ] || continue
  t=$(awk '/^timeout/{print $2}' "$f")
  echo "   $f: timeout=${t:-mặc định}"
  if [ -z "$t" ] || [ "$t" -gt 3 ] 2>/dev/null; then
    sed -i '/^timeout/d' "$f"; echo "timeout 3" >> "$f"; echo "   -> timeout 3"
  fi
done

systemctl daemon-reload
echo "Xong. Khởi động lại máy để thấy hiệu quả."
