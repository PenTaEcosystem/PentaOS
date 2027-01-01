#!/bin/bash
# PentaOS: hệ thống chạy XONG mới hiện giao diện; lúc chờ chỉ thấy logo Penta.
# Docker mặc định tắt khi mở máy, tự bật khi người dùng dùng tới (docker.socket).
#   Cài:     sudo bash fix-boot-order.sh
#   Gỡ lại:  sudo bash fix-boot-order.sh --undo
set -e
[ "$EUID" = 0 ] || { echo "Cần chạy bằng sudo"; exit 1; }

QUIT_DIR=/etc/systemd/system/plymouth-quit.service.d
LOGIN_DIR=/etc/systemd/system/plasmalogin.service.d

if [ "$1" = "--undo" ]; then
  rm -f "$QUIT_DIR/penta-wait.conf" "$LOGIN_DIR/penta-wait.conf"
  systemctl enable docker.service
  [ -n "$SUDO_USER" ] && runuser -u "$SUDO_USER" -- env XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" \
    systemctl --user enable penta-business-start.timer 2>/dev/null || true
  [ -f /etc/kernel/cmdline.pentaos-order.bak ] && cp /etc/kernel/cmdline.pentaos-order.bak /etc/kernel/cmdline && reinstall-kernels
  systemctl daemon-reload
  echo "Đã gỡ. Khởi động lại máy."
  exit 0
fi

echo "1) Bỏ chữ trắng: gỡ plymouth.debug khỏi dòng lệnh kernel"
if grep -qw "plymouth.debug" /etc/kernel/cmdline; then
  cp -n /etc/kernel/cmdline /etc/kernel/cmdline.pentaos-order.bak
  sed -i 's/ *plymouth\.debug//g' /etc/kernel/cmdline
  echo "   -> $(cat /etc/kernel/cmdline)"
  reinstall-kernels
else
  echo "   (đã gỡ từ trước)"
fi

echo "2) Docker mặc định TẮT khi mở máy; người dùng dùng tới (Penta Business, lệnh docker) thì tự bật"
systemctl disable docker.service
systemctl enable docker.socket
if [ -n "$SUDO_USER" ]; then
  runuser -u "$SUDO_USER" -- env XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" \
    systemctl --user disable --now penta-business-start.timer 2>/dev/null \
    && echo "   Penta Business không tự chạy 2 phút sau khi mở máy nữa"
fi

echo "   Logo Penta giữ đến khi mạng + dịch vụ hệ thống chạy xong"
mkdir -p "$QUIT_DIR"
cat > "$QUIT_DIR/penta-wait.conf" <<'X'
[Unit]
After=network-online.target power-profiles-daemon.service
X

echo "3) Màn đăng nhập chỉ bật sau khi hệ thống chạy xong (multi-user.target)"
mkdir -p "$LOGIN_DIR"
cat > "$LOGIN_DIR/penta-wait.conf" <<'X'
[Unit]
After=multi-user.target
X

systemctl daemon-reload
echo "4) Kiểm tra vòng lặp thứ tự khởi động"
if systemd-analyze verify plasmalogin.service plymouth-quit.service 2>&1 | grep -i "cycle"; then
  echo "   CÓ VÒNG LẶP -> tự gỡ"; rm -f "$QUIT_DIR/penta-wait.conf" "$LOGIN_DIR/penta-wait.conf"; systemctl daemon-reload; exit 1
fi
echo "   OK"
echo "Xong. Khởi động lại máy để thử."
