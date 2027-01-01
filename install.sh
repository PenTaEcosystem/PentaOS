#!/usr/bin/env bash
# Cài PentaOS shell: logo PentaAI, khung chat (phím Meta), dock 5 app dùng nhiều nhất, PentaKuru tự mở.
set -e
D="$(cd "$(dirname "$0")" && pwd)"
B="$D/backup"; mkdir -p "$B"
for f in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc kwinrc kglobalshortcutsrc kwinrulesrc; do
    [ -f "$HOME/.config/$f" ] && [ ! -f "$B/$f" ] && cp "$HOME/.config/$f" "$B/"
done
mkdir -p ~/.local/bin ~/.local/share/applications ~/.local/share/icons/hicolor/scalable/apps
ln -sf "$D/bin/pentaai-toggle" ~/.local/bin/pentaai-toggle
cp "$D/logo/pentaai.svg" ~/.local/share/icons/hicolor/scalable/apps/
cp "$D/logo/PentaLogo.qml" "$D/plasmoid/org.pentaos.pentaai/contents/ui/"
sed "s|\$HOME|$HOME|g" "$D/bin/pentaai.desktop.in" > ~/.local/share/applications/pentaai.desktop
ln -sf "$D/bin/pentaos-top-apps" ~/.local/bin/pentaos-top-apps
ln -sf "$D/bin/pentaos-list-apps" ~/.local/bin/pentaos-list-apps
ln -sf "$D/bin/pentaai-bridge" ~/.local/bin/pentaai-bridge
ln -sf "$D/bin/pentakuru-launch" ~/.local/bin/pentakuru-launch
ln -sf "$D/bin/penta-suite" ~/.local/bin/penta-suite
ln -sf "$D/bin/penta-update" ~/.local/bin/penta-update
ln -sf "$D/bin/penta-os-update" ~/.local/bin/penta-os-update
# PentaStudio (PC): viết PentaApp cho điện thoại, xem thử, deploy APK
ln -sf "$D/bin/penta-studio" ~/.local/bin/penta-studio
g++ -O2 -fPIC -std=c++17 "$D/studio/webview.cpp" -o "$D/studio/penta-webview" $(pkg-config --cflags --libs Qt6Gui Qt6Qml Qt6WebEngineQuick) || echo "PentaStudio: không dựng được penta-webview (cần qt6-webengine, gcc)"
install -Dm644 "$D/studio/penta-studio.svg" ~/.local/share/icons/hicolor/scalable/apps/penta-studio.svg
install -Dm644 "$D/studio/penta-studio.desktop" -t ~/.local/share/applications/
ln -sf "$D/bin/penta-flow" ~/.local/bin/penta-flow
install -Dm644 "$D/flow/penta-flow.svg" ~/.local/share/icons/hicolor/scalable/apps/penta-flow.svg
install -Dm644 "$D/flow/penta-flow.desktop" -t ~/.local/share/applications/
install -Dm644 "$D"/system/user/penta-update.{service,timer} -t ~/.config/systemd/user/ && systemctl --user daemon-reload && systemctl --user enable --now penta-update.timer
install -Dm644 "$D"/business/penta-business-start.{service,timer} -t ~/.config/systemd/user/ && systemctl --user daemon-reload && systemctl --user enable penta-business-start.timer
# Splash KDE -> ngũ giác PentaOS
mkdir -p ~/.local/share/plasma/look-and-feel && rm -rf ~/.local/share/plasma/look-and-feel/org.pentaos.splash && cp -r "$D/system/splash/org.pentaos.splash" ~/.local/share/plasma/look-and-feel/
printf "[KSplash]\nEngine=KSplashQML\nTheme=org.pentaos.splash\n" > ~/.config/ksplashrc
# script KWin: gắn khung phụ PentaKuru vào khối 3D
kpackagetool6 -t KWin/Script -i "$D/kwin/pentaos-placement" 2>/dev/null \
  || kpackagetool6 -t KWin/Script -u "$D/kwin/pentaos-placement"
kwriteconfig6 --file kwinrc --group Plugins --key pentaos-placementEnabled true
for w in org.pentaos.pentaai org.pentaos.dock; do
    kpackagetool6 -t Plasma/Applet -i "$D/plasmoid/$w" 2>/dev/null \
      || kpackagetool6 -t Plasma/Applet -u "$D/plasmoid/$w"
done
# PentaKuru v0.2.5 (server AI cổng 3899), tự mở khi đăng nhập
# Penta Store: kho app của PentaOS (PenTaEcosystem/PentaStore-App)
for s in penta-store frappe-store craft-store; do      # ba kho, chung một file chạy
    install -Dm644 "$D/store/$s.svg" ~/.local/share/icons/hicolor/scalable/apps/$s.svg
    sed "s|/home/[^/]*/|$HOME/|g" "$D/store/$s.desktop" > ~/.local/share/applications/$s.desktop
done
[ -x "$HOME/.local/opt/penta-store/penta-store" ] || "$D/store/build.sh" || echo "Chưa dựng được Penta Store (cần Rust). Chạy lại: $D/store/build.sh"

O="$HOME/.local/opt/pentakuru"
if [ ! -x "$O/pentakuru" ]; then
    T="$(mktemp -d)"; U=https://github.com/PenTaEcosystem/pentakuruV7/releases/download/v0.2.5
    curl -sSL -o "$T/pk.tgz" "$U/PentaKuru-Full-Linux-x86_64.tar.gz"
    curl -sSL -o "$T/sums" "$U/SHA256SUMS.txt"
    want="$(grep Full-Linux "$T/sums" | cut -d' ' -f1)"
    [ "$(sha256sum "$T/pk.tgz" | cut -d' ' -f1)" = "$want" ] || { echo "Sai checksum PentaKuru"; exit 1; }
    mkdir -p "$O" && tar xzf "$T/pk.tgz" -C "$O" && rm -rf "$T"
fi
mkdir -p ~/.config/autostart
sed "s|/home/[^/]*/|$HOME/|g" "$D/bin/pentakuru-autostart.desktop" > ~/.config/autostart/pentakuru.desktop
grep -v "^X-KDE-autostart" ~/.config/autostart/pentakuru.desktop > ~/.local/share/applications/pentakuru.desktop
kbuildsycoca6 >/dev/null 2>&1 || true
kwriteconfig6 --file kglobalshortcutsrc --group services --group pentaai.desktop --key _launch "Meta+Alt+Space"
# Phím tắt PentaKuru toàn hệ thống (KWin xử lý trước mọi app): gọi POST /api/action
ln -sf "$D/bin/pentakuru-action" ~/.local/bin/pentakuru-action
for f in "$D"/bin/shortcuts/pentakuru-*.desktop; do
    n="$(basename "$f")"
    sed "s|/home/[^/]*/|$HOME/|g" "$f" > ~/.local/share/applications/"$n"
    kwriteconfig6 --file kglobalshortcutsrc --group services --group "$n" --key _launch "$(sed -n 's/^X-KDE-Shortcuts=//p' "$f")"
done
kbuildsycoca6 >/dev/null 2>&1
cp "$D/bin/kwinrulesrc" ~/.config/kwinrulesrc
qdbus6 org.kde.KWin /KWin reconfigure
plasma-apply-desktoptheme breeze-dark >/dev/null || true      # logo và chấm trang của dock màu trắng, cần thanh nền tối
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$(cat "$D/bin/panel-setup.js")"
# Plasmashell hay tự xếp lại thứ tự: dừng, đưa logo lên đầu thanh trên, bật lại
systemctl --user stop plasma-plasmashell; sleep 1
python3 "$D/bin/fix-order.py"
python3 "$D/bin/tray-setup.py"
systemctl --user start plasma-plasmashell
# Kết nối điện thoại: dịch vụ nền (cổng 3911) + phần hệ thống cần root một lần (tường lửa, polkit)
mkdir -p ~/.config/systemd/user
sed "s|%h/pentaos-shell|$D|" "$D/system/pentaphone-link.service" > ~/.config/systemd/user/pentaphone-link.service
systemctl --user daemon-reload && systemctl --user enable --now pentaphone-link
"$D/system/install-system.sh" || echo "Bỏ qua phần hệ thống (chạy lại sau: $D/system/install-system.sh)"
echo "Xong."
