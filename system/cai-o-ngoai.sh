#!/bin/bash
# PentaOS: cài một PentaOS HOÀN CHỈNH lên phần trống của ổ ngoài đang chia kiểu OTO + APP + DATA.
#   Giữ nguyên OTO và APP. Xóa DATA (phải đang trống), thay bằng phân vùng hệ thống và phân vùng khởi động.
#   Mở máy lần đầu sẽ hỏi ngôn ngữ, tên, mật khẩu. Dữ liệu được lưu bình thường, không phải bản dùng thử.
#   Không mang theo mật khẩu, tài khoản, ghi chú, dự án nào của máy này. Không sửa gì trên ổ trong máy.
# Chạy: sudo bash ~/pentaos-shell/system/cai-o-ngoai.sh /dev/sda <gói PentaOS-x.y.z.tar.gz>
set -Eeuo pipefail
. "$(dirname "$(readlink -f "$0")")/cai-moi-hdd.sh"      # D, SECRETS, HOME_ALLOW, die, copy_system, copy_home, scan_secrets
. "$D/may-moi.sh"
MNT=/mnt/pentaos-o-ngoai
NK=/var/log/penta-cai-o-ngoai.log

nhan() { lsblk -nro LABEL "$1" | head -1; }
kiem_ds() { (cd "$1" && find . -xdev -type f ! -name '$TXRAJNL.DAT' -print0 | sort -z | xargs -0r sha256sum); }
# nội dung hai phân vùng phải giữ, chỉ đọc: <ổ>
dau_van_tay() {
    local i t; t=$(mktemp -d)
    for i in 1 2; do mount -o ro "$1$i" "$t"; kiem_ds "$t"; umount "$t"; done; rmdir "$t"
    sfdisk -d "$1" | grep -E "^$1[12] "; blkid -s UUID -o value "$1"1 "$1"2
}

cai_o_ngoai() {
    local O=${1:-} GOI=${2:-} WHO=${SUDO_USER:-} V T TRUOC p a bd tong efi UR UE m h id
    [ "$EUID" = 0 ] || die "cần chạy bằng sudo"
    [ -n "$WHO" ] && [ "$WHO" != root ] && [ -d "/home/$WHO/pentaos-shell/" ] || die "chạy bằng sudo từ tài khoản đang dùng PentaOS"
    [ -b "$O" ] && [ -s "$GOI" ] || die "cách dùng: sudo bash $0 /dev/sdX <PentaOS-x.y.z.tar.gz>"
    V=$(basename "$GOI" .tar.gz); V=${V#PentaOS-}; [[ $V =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "tên gói không đúng: $GOI"
    for m in rsync arch-chroot lsinitrd smartctl sfdisk mkfs.ext4 mkfs.vfat; do command -v "$m" >/dev/null || die "thiếu lệnh $m"; done

    echo "== 1/10 Kiểm tra ổ $O"
    [ "$(lsblk -dno TYPE "$O")" = disk ] && [ "$(lsblk -dno TRAN "$O")" = usb ] || die "$O không phải ổ cắm ngoài"
    [ "$(basename "$O")" != "$(lsblk -no PKNAME "$(findmnt -no SOURCE /)")" ] || die "$O là ổ đang chạy máy này"
    [ "$(lsblk -dno PTTYPE "$O")" = dos ] || die "bảng phân vùng không phải MBR như dự kiến"
    [ "$(lsblk -nro TYPE "$O" | grep -c part)" = 3 ] && [ "$(nhan "${O}1")" = OTO ] && [ "$(nhan "${O}2")" = APP ] && [ "$(nhan "${O}3")" = DATA ] ||
        die "ổ không còn đúng ba phân vùng OTO, APP, DATA; không dám đụng vào"
    while IFS= read -r m; do [ -z "$m" ] || umount "$(printf '%b' "$m")" || die "ổ đang được dùng ở $m, đóng cửa sổ thư mục rồi chạy lại"; done < <(lsblk -nro MOUNTPOINTS "$O")
    T=$(mktemp -d); mount -o ro "${O}3" "$T"
    a=$(find "$T" -mindepth 1 -not -name lost+found | head -5); umount "$T"; rmdir "$T"
    [ -z "$a" ] || die "DATA không còn trống, hãy chép ra chỗ khác trước:"$'\n'"$a"
    a=$(smartctl -H -A -d sat "$O" 2>&1 || true)
    grep -iE 'overall-health|Reallocated_Sector|Current_Pending|Offline_Uncorrect|Power_On_Hours' <<< "$a" || echo "   không đọc được SMART qua cổng USB này"
    ! grep -qE 'result: FAILED|FAILING_NOW|Health Status: *BAD' <<< "$a" || die "ổ báo sắp hỏng, không nên dùng nữa"
    TRUOC=$(dau_van_tay "$O"); [ -n "$TRUOC" ] || die "không đọc được OTO và APP"
    echo; lsblk -o NAME,SIZE,MODEL,LABEL "$O"; echo
    echo "- OTO và APP: giữ nguyên."
    echo "- DATA (đang trống): xóa, thay bằng PentaOS $V."
    if [ -z "${PENTA_DONG_Y:-}" ]; then read -rp "Gõ CAIMOI để bắt đầu: " a; [ "$a" = CAIMOI ] || die "đã hủy, chưa thay đổi gì"; fi

    echo "== 2/10 Chia lại phần DATA"
    sfdisk -d "$O" > "/var/log/penta-bang-phan-vung-$(date +%Y%m%d-%H%M%S).txt"      # để khôi phục nếu cần
    bd=$(sfdisk -d "$O" | sed -nE "s|^${O}3 : start= *([0-9]+),.*|\1|p"); tong=$(blockdev --getsz "$O"); efi=$((2 * 1024 * 2048))
    [ -n "$bd" ] && [ $((tong - bd)) -gt $((60 * 1024 * 2048)) ] || die "phần DATA quá nhỏ"
    a=$(( (tong - bd - efi) / 2048 * 2048 - 2048 ))
    wipefs -aq "${O}3"; sfdisk -q --delete "$O" 3
    printf 'start=%s, size=%s, type=83\nstart=%s, size=%s, type=ef\n' "$bd" "$a" $((bd + a)) "$efi" | sfdisk -q --append --wipe-partitions always "$O"
    partprobe "$O" 2>/dev/null || true; udevadm settle
    [ -b "${O}4" ] || die "chưa thấy phân vùng mới, rút ổ cắm lại rồi chạy lại"
    mkfs.ext4 -qF -L PentaOS "${O}3"; mkfs.vfat -F32 -n PENTA_EFI "${O}4" >/dev/null; udevadm settle
    UR=$(blkid -s UUID -o value "${O}3"); UE=$(blkid -s UUID -o value "${O}4"); [ -n "$UR" ] && [ -n "$UE" ]
    [ "$(dau_van_tay "$O")" = "$TRUOC" ] || die "OTO hoặc APP khác trước, dừng lại. Bảng phân vùng cũ nằm trong /var/log"
    echo "   OTO và APP giống hệt trước khi chia"

    trap cleanup EXIT
    mkdir -p "$MNT"; mount -o noatime "${O}3" "$MNT"; mkdir -p "$MNT/efi"; mount -o fmask=0137,dmask=0027 "${O}4" "$MNT/efi"
    echo "== 3/10 Chép hệ thống (lâu nhất, đừng rút ổ)"
    copy_system "" "$MNT" penta-cu-tam || die "chép chưa xong"
    rm -rf "$MNT/penta-cu-tam"; find "$MNT/var/log" -type f -delete          # nhật ký của máy gốc

    echo "== 4/10 Chép giao diện và app của PentaOS"
    a=(); for p in "${HOME_ALLOW[@]}"; do case $p in pentaos-shell|.local/share/claude/versions) ;; *) a+=("$p") ;; esac; done
    p=$(readlink "/home/$WHO/.local/bin/claude" || true); [ -z "$p" ] || a+=("${p#/home/"$WHO"/}")
    HOME_ALLOW=("${a[@]}"); copy_home "" "$MNT" "$WHO" || die "chép chưa xong"
    h=$MNT/home/$WHO; id=$(stat -c %u:%g "/home/$WHO")
    # PentaOS lấy từ gói phát hành, giống hệt bản trên GitHub, nên cập nhật được
    mkdir -p "$h/.local/share/pentaos/ban"; tar xzf "$GOI" --no-same-owner -C "$h/.local/share/pentaos/ban"
    mv "$h/.local/share/pentaos/ban/PentaOS-$V" "$h/.local/share/pentaos/ban/$V"
    ln -sfn "/home/$WHO/.local/share/pentaos/ban/$V" "$h/pentaos-shell"
    # những chỗ còn nhắc tới máy gốc
    sed -i -E "s|^Image=file:///home/.*|Image=file:///home/$WHO/pentaos-shell/wallpaper/pentaos-chip.png|; /^screenMapping=/d" "$h/.config/plasma-org.kde.plasma.desktop-appletsrc"
    for p in "$h/.config/mimeapps.list" "$h/.config/kdeglobals"; do [ ! -f "$p" ] || sed -i 's/google-chrome\.desktop/firefox.desktop/g' "$p"; done
    sed -i '/Antigravity CLI installer/,+1d' "$h/.bashrc" "$h/.bash_profile"
    printf '[Desktop Entry]\nType=Application\nName=Bắt đầu với PentaOS\nExec=/home/%s/pentaos-shell/bin/penta-chao\nX-KDE-autostart-phase=2\n' "$WHO" > "$h/.config/autostart/penta-chao.desktop"
    chown -R -h "$id" "$h"
    arch-chroot "$MNT" runuser -u "$WHO" -- env HOME="/home/$WHO" PENTA_KHONG_PHIEN=1 bash "/home/$WHO/pentaos-shell/system/nang-cap.sh" || die "chưa áp dụng được PentaOS $V"

    echo "== 5/10 Gỡ app riêng của máy gốc (VS Code, Slack, Docker, DBeaver...)"
    may_moi_go_app "$MNT" "$WHO" || die "gỡ app chưa xong (xem ở trên)"

    echo "== 6/10 Thiết lập lần đầu"
    mkdir -p "$MNT/etc/kernel" "$MNT/etc/dracut.conf.d" "$MNT/etc/penta" "$MNT/etc/udev/rules.d" "$MNT/etc/systemd/system/graphical.target.wants" "$MNT/etc/systemd/system/systemd-boot-update.service.d"
    printf 'UUID=%s  /efi  vfat  fmask=0137,dmask=0027  0 2\nUUID=%s  /  ext4  noatime  0 1\n' "$UE" "$UR" > "$MNT/etc/fstab"
    sed -E "s/root=UUID=[^ ]*/root=UUID=$UR/" /etc/kernel/cmdline > "$MNT/etc/kernel/cmdline"; grep -q "root=UUID=$UR" "$MNT/etc/kernel/cmdline"
    echo 'force_drivers+=" uas usb_storage "' > "$MNT/etc/dracut.conf.d/penta-usb.conf"
    # bảng phân vùng MBR: systemd chỉ nhận phân vùng khởi động trên GPT, phải nói rõ chỗ và bỏ bước kiểm tra đó
    printf 'BOOT_ROOT=/efi\nlayout=bls\n' > "$MNT/etc/kernel/install.conf"
    printf '[Service]\nEnvironment=SYSTEMD_RELAX_ESP_CHECKS=1\n' > "$MNT/etc/systemd/system/systemd-boot-update.service.d/penta-mbr.conf"
    # gọn như Windows: mở ổ chỉ thấy thư mục người dùng, không hiện thư mục hệ thống (Ctrl+H để xem) và hai phân vùng dành cho TV
    (cd "$MNT" && ls -A | grep -vxE 'home|\.hidden') > "$MNT/.hidden"; chmod 644 "$MNT/.hidden"
    printf '# Không hiện OTO và APP trong trình quản lý tệp. Muốn hiện: xóa tệp này rồi khởi động lại.\nENV{ID_FS_UUID}=="%s|%s", ENV{UDISKS_IGNORE}="1"\n' \
        "$(blkid -s UUID -o value "${O}1")" "$(blkid -s UUID -o value "${O}2")" > "$MNT/etc/udev/rules.d/90-penta-an-phan-vung.rules"
    echo PentaOS > "$MNT/etc/hostname"; sed -i -E 's/^(127\.0\.1\.1\s+).*/\1PentaOS/' "$MNT/etc/hosts"
    may_moi_may_la "$MNT"
    p=$MNT/usr/local/lib/penta-lan-dau; rm -rf "$p"; mkdir -p "$p"
    cp -r "$D"/lan-dau/{ui,penta-lan-dau,penta-lan-dau-may,penta-lan-dau-phien,penta-lan-dau.desktop} "$p/"; cp -r "$D"/../bo-cai/ui/{May,Nut,ONhap}.qml "$D"/../bo-cai/ui/logo "$p/ui/"
    chown -R 0:0 "$p"; chmod -R u=rwX,go=rX "$p"; ln -sfn /usr/local/lib/penta-lan-dau/penta-lan-dau "$MNT/usr/local/bin/penta-lan-dau"
    install -m644 "$D"/lan-dau/penta-lan-dau{,-chu}.service -t "$MNT/etc/systemd/system"
    ln -sfn /etc/systemd/system/penta-lan-dau.service "$MNT/etc/systemd/system/graphical.target.wants/penta-lan-dau.service"
    echo "$WHO" > "$MNT/etc/penta/lan-dau"; echo "$WHO" > "$MNT/etc/penta/o-mang-di"
    awk -F: '$2!~/^[!*]/{exit 1}' "$MNT/etc/shadow" || die "còn tài khoản chưa khóa mật khẩu"
    may_moi_sudo "$MNT"

    echo "== 7/10 Tạo khóa kiểm tra phần mềm riêng cho ổ"
    arch-chroot "$MNT" bash -c 'pacman-key --init && pacman-key --populate; r=$?; gpgconf --homedir /etc/pacman.d/gnupg --kill all; exit $r' >/dev/null 2>&1 || echo "   chưa tạo được, vào PentaOS mới chạy: sudo pacman-key --init && sudo pacman-key --populate"

    echo "== 8/10 Tạo bộ khởi động (vài phút)"
    SYSTEMD_RELAX_ESP_CHECKS=1 arch-chroot "$MNT" bootctl install --variables=no --esp-path=/efi
    install -m644 "$D/../bo-cai/loader.conf" "$MNT/efi/loader/loader.conf"
    may_moi_khoi_dong "$MNT" "$D" "" || die "bộ khởi động chưa đạt, đừng dùng ổ này"
    [ -s "$MNT/efi/EFI/BOOT/BOOTX64.EFI" ] || die "thiếu BOOTX64.EFI"
    a=$(cat "$MNT/etc/machine-id"); [ -z "$(grep -L "root=UUID=$UR" "$MNT/efi/loader/entries/$a"-*.conf)" ] || die "mục khởi động chưa trỏ đúng ổ"

    echo "== 9/10 Dò lại mật khẩu, tài khoản và dữ liệu của máy này"
    scan_secrets "" "$MNT" "$WHO" || die "còn sót thông tin của máy này (xem ở trên), đừng dùng ổ"
    a=$(find "$h/.config/systemd/user" -type f ! -name 'penta*' | head); [ -z "$a" ] || die "còn dịch vụ riêng: $a"
    echo "   không thấy gì"

    echo "== 10/10 Ghi nốt xuống ổ"
    sync; cleanup; trap - EXIT
    [ "$(dau_van_tay "$O")" = "$TRUOC" ] || die "OTO hoặc APP khác trước"
    e2fsck -fn "${O}3" >/dev/null || die "hệ thống tệp mới có lỗi"
    echo; lsblk -o NAME,SIZE,FSTYPE,LABEL "$O"
    echo; echo "HOÀN TẤT PentaOS $V. Tắt máy, bật lại và chọn ổ USB (ThinkPad: F12)."
}

cai_o_ngoai "$@" 2>&1 | tee "$NK"
