#!/usr/bin/env bash
# PentaOS: cài Tailscale cho máy tính để điện thoại kết nối được cả khi không cùng Wi-Fi.
# Chạy một lần: ~/pentaos-shell/system/install-tailscale.sh (hỏi mật khẩu sudo, rồi mở link đăng nhập Tailscale)
set -euo pipefail
[ "$(id -u)" -eq 0 ] || exec sudo "$0" "$@"
pacman -S --needed --noconfirm tailscale
systemctl enable --now tailscaled
# --operator: người dùng điều khiển tailscale không cần sudo; đăng nhập bằng link hiện ra bên dưới
tailscale up --operator="${SUDO_USER:-$USER}" || true
echo "Địa chỉ Tailscale của máy tính: $(tailscale ip -4 2>/dev/null || echo 'chưa có, hãy đăng nhập theo link ở trên')"
