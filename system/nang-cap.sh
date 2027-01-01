#!/usr/bin/env bash
# PentaOS: áp dụng bản đang được ~/pentaos-shell trỏ tới. penta-os-update gọi sau khi đổi bản.
# Khác install.sh: KHÔNG ghi đè phím tắt, luật cửa sổ, thanh panel hay hình nền người dùng đã chỉnh. Không cần sudo.
# PENTA_KHONG_PHIEN=1: chỉ chép tệp, không đụng giao diện đang chạy (dùng lúc cài lên ổ khác).
set -euo pipefail
D="$HOME/pentaos-shell"; PHIEN=1; [ -z "${PENTA_KHONG_PHIEN:-}" ] || PHIEN=0
A="$HOME/.local/share/applications"; I="$HOME/.local/share/icons/hicolor/scalable/apps"; U="$HOME/.config/systemd/user"
mkdir -p "$HOME/.local/bin" "$A" "$I" "$U"

for b in pentaai-toggle pentaos-top-apps pentaos-list-apps pentaai-bridge pentakuru-launch pentakuru-action penta-suite penta-flow penta-update penta-os-update; do
    ln -sfn "$D/bin/$b" "$HOME/.local/bin/$b"
done
install -m644 "$D/logo/pentaai.svg" "$D/flow/penta-flow.svg" "$D/store/penta-store.svg" "$D/store/frappe-store.svg" "$D/store/craft-store.svg" -t "$I"
sed "s|\$HOME|$HOME|g" "$D/bin/pentaai.desktop.in" > "$A/pentaai.desktop"
install -m644 "$D/flow/penta-flow.desktop" -t "$A"
for s in penta-store frappe-store craft-store; do sed "s|/home/[^/]*/|$HOME/|g" "$D/store/$s.desktop" > "$A/$s.desktop"; done
# Penta Store dựng sẵn đi cùng bản phát hành, máy không cần Rust
S="$HOME/.local/opt/penta-store"
if [ -f "$D/store/penta-store" ] && ! cmp -s "$D/store/penta-store" "$S/penta-store"; then
    install -Dm755 "$D/store/penta-store" "$S/penta-store.new"; mv "$S/penta-store.new" "$S/penta-store"; cp "$D/store/commit" "$S/commit"
fi
# PentaKuru dựng sẵn cũng vậy. Máy đã có PentaKuru mới hơn từ GitHub thì để yên.
K="$HOME/.local/opt/pentakuru"; kuru=0
if [ -f "$D/pentakuru/pentakuru" ] && ! cmp -s "$D/pentakuru/pentakuru" "$K/pentakuru" &&
   [ "$(cat "$K/VERSION" "$D/pentakuru/VERSION" 2>/dev/null | sort -V | tail -1)" = "$(cat "$D/pentakuru/VERSION")" ]; then
    install -Dm755 "$D/pentakuru/pentakuru" "$K/pentakuru.new"; mv "$K/pentakuru.new" "$K/pentakuru"; cp "$D/pentakuru/VERSION" "$K/VERSION"; kuru=1
fi
install -m644 "$D/system/user/penta-update.service" "$D/system/user/penta-update.timer" "$D/system/pentaphone-link.service" -t "$U"

# thành phần của Plasma: chỉ chép và chỉ mở lại thanh panel khi có thay đổi
doi=0
dong_bo() {      # <nguồn> <đích>
    diff -rq "$1" "$2" >/dev/null 2>&1 && return 0
    mkdir -p "$(dirname "$2")"; rm -rf "$2.moi"; cp -r "$1" "$2.moi"; rm -rf "$2"; mv "$2.moi" "$2"; doi=1
}
P="$HOME/.local/share/plasma"
for w in org.pentaos.pentaai org.pentaos.dock; do dong_bo "$D/plasmoid/$w" "$P/plasmoids/$w"; done
dong_bo "$D/system/splash/org.pentaos.splash" "$P/look-and-feel/org.pentaos.splash"
panel=$doi; doi=0
dong_bo "$D/kwin/pentaos-placement" "$HOME/.local/share/kwin/scripts/pentaos-placement"

# thư mục của hệ thống và thư mục ít dùng: trình quản lý tệp không hiện (Ctrl+H để xem). Người dùng sửa rồi thì giữ nguyên.
[ -e "$HOME/.hidden" ] || printf '%s\n' pentaos-shell Mẫu Công "Dự án" Templates Public Projects > "$HOME/.hidden"

# dock dưới: PentaOS 1.1.0 trở về trước cài kiểu luôn hiện. Đổi sang tự ẩn đúng một lần, sau đó người dùng chỉnh sao thì giữ vậy.
AN="$HOME/.local/share/pentaos/dock-tu-an"; mkdir -p "${AN%/*}"
[ "$PHIEN" = 1 ] || { touch "$AN"; exit 0; }      # cài lên ổ khác: dock chép sang đã tự ẩn sẵn
[ -e "$AN" ] || ! qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript 'panels().forEach(function (p) {
    if (p.location == "bottom" && p.hiding == "none" && p.widgets("org.pentaos.dock").length) p.hiding = "autohide" })' >/dev/null 2>&1 || touch "$AN"
systemctl --user daemon-reload
systemctl --user enable --now penta-update.timer >/dev/null 2>&1 || true
systemctl --user enable pentaphone-link >/dev/null 2>&1 || true
systemctl --user restart pentaphone-link || true
# mở chương trình nền ở dịch vụ riêng: cập nhật chạy trong dịch vụ tạm, xong là systemd tắt mọi tiến trình con của nó
mo() { systemd-run --user --collect -q -p KillMode=process "$1" >/dev/null 2>&1 8>&- || true; }
# khung chat và cầu nối AI: tắt bản cũ, bấm phím Windows là bản mới mở. Đang trả lời dở thì để yên.
if ! pgrep -f -- "claude -p .*PentaAI" >/dev/null; then
    pkill -f '^qml6 --transparent .*/chat/main\.qml' || true
    B=$(pgrep -f '^(/usr/bin/)?python3 .*pentaai-bridge' | head -1 || true)
    if [ -n "$B" ] && ! pgrep -P "$B" >/dev/null; then kill "$B" || true; sleep 0.5; mo "$D/bin/pentaai-bridge"; fi
fi
# dock của PentaKuru còn nguyên mặc định: mở lại nó một lần để thấy ngay dock của PentaOS (pentakuru-cli-default đặt lúc mở)
[ -e "$HOME/.local/share/pentaos/dock-pentakuru" ] || ! grep -qF 'dock_icons:[Note,Search,Ai,Translate]' "$HOME/.local/share/penteye/app.ron" 2>/dev/null || kuru=1
if [ "$kuru" = 1 ] && pgrep -x pentakuru >/dev/null; then pkill -x pentakuru || true; sleep 1; mo "$D/bin/pentakuru-launch"; fi
[ "$doi" = 0 ] || qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
[ "$panel" = 0 ] || systemctl --user try-restart plasma-plasmashell || true
