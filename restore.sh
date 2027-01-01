#!/usr/bin/env bash
# Trả lại cấu hình KDE trước khi cài PentaOS shell.
D="$(cd "$(dirname "$0")" && pwd)"
systemctl --user stop plasma-plasmashell
for f in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc kwinrc kglobalshortcutsrc kdeglobals; do
    [ -f "$D/backup/$f" ] && cp "$D/backup/$f" "$HOME/.config/$f"
done
if [ -f "$D/backup/kwinrulesrc" ]; then cp "$D/backup/kwinrulesrc" ~/.config/; else rm -f ~/.config/kwinrulesrc; fi
plasma-apply-lookandfeel -a "$(kreadconfig6 --file "$D/backup/kdeglobals" --group KDE --key LookAndFeelPackage --default org.kde.breeze.desktop)" >/dev/null
qdbus6 org.kde.KWin /KWin reconfigure
systemctl --user start plasma-plasmashell
rm -f ~/.config/autostart/pentakuru.desktop
kwriteconfig6 --file kwinrc --group Plugins --key pentaos-placementEnabled false; qdbus6 org.kde.KWin /KWin reconfigure
