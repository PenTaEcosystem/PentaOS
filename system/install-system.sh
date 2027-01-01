#!/bin/bash
# Phần hệ thống của PentaOS (cần root, chạy một lần lúc cài):
#   - gói cài sẵn trong packages.txt (git, GitHub CLI, Hugging Face CLI, …)
#   - dịch vụ tường lửa "pentaos-link" (cổng 3911 cho điện thoại, chỉ mạng nhà + Tailscale)
#   - quy tắc polkit: người dùng đang ngồi máy bật/tắt dịch vụ đó trong PentaAI → Cài đặt, không cần mật khẩu
set -e
[ "$(id -u)" = 0 ] || exec sudo "$0" "$@"
D="$(cd "$(dirname "$0")" && pwd)"
# Gói cài sẵn (system/packages.txt)
mapfile -t PKGS < <(grep -vE '^\s*(#|$)' "$D/packages.txt")
[ ${#PKGS[@]} -eq 0 ] || pacman -S --needed --noconfirm "${PKGS[@]}"
command -v git-lfs >/dev/null && sudo -u "${SUDO_USER:-$USER}" git lfs install --skip-repo >/dev/null 2>&1 || true
install -Dm644 "$D/firewalld/pentaos-link.xml" /etc/firewalld/services/pentaos-link.xml
install -Dm755 "$D/pentaos-link-firewall" /usr/local/lib/pentaos/pentaos-link-firewall
install -Dm644 "$D/polkit/vn.pentaos.link-firewall.policy" /usr/share/polkit-1/actions/vn.pentaos.link-firewall.policy
if firewall-cmd --state >/dev/null 2>&1; then
    firewall-cmd -q --reload
    /usr/local/lib/pentaos/pentaos-link-firewall on
    echo "Đã mở kết nối điện thoại cho mạng nhà và Tailscale. Bật/tắt trong PentaAI → Cài đặt."
else
    echo "Máy không bật firewalld: điện thoại kết nối được ngay."
fi
