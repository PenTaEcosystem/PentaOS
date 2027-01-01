#!/bin/bash
# PentaOS: cài ổ HDD theo đúng PentaOS đang chạy trên SSD, nhưng như MỘT MÁY MỚI.
# Chạy: sudo bash ~/pentaos-shell/system/cai-moi-hdd.sh
# - Mang sang: hệ thống, giao diện, phím tắt, PentaKuru, Penta Store, PentaFlow, công cụ AI (chưa đăng nhập).
# - KHÔNG mang sang: mật khẩu máy, Wi-Fi, ví KDE, tài khoản AI, GitHub, SSH, Tailscale, Bluetooth, ghi chú, chat, dự án, dữ liệu Docker.
# - Thư mục cá nhân chỉ chép những gì có trong HOME_ALLOW; thứ không có tên ở đó thì không sang HDD.
# - Dữ liệu cũ của HDD bị XÓA HẲN: gom vào /penta-cu-<ngày giờ> trong lúc cài, cài đạt thì xoa-do-cu-hdd.sh xóa và ghi đè.
# - Không sửa gì trên SSD, không đổi thứ tự khởi động của máy.
set -euo pipefail
D="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
HDD_ROOT_UUID=${HDD_ROOT_UUID:-afbd831a-c3e9-4fc1-8959-55c157e62d03}
HDD_EFI_UUID=${HDD_EFI_UUID:-4418-37A5}
MNT=/mnt/pentaos-hdd

# Nơi chứa bí mật hoặc dấu vết riêng của máy: thư mục thì bỏ phần ruột, file thì bỏ cả file.
SECRETS=(
    /root /var/log/journal /var/spool /var/lib/systemd/coredump /var/lib/systemd/random-seed /var/lib/systemd/credential.secret
    /var/lib/NetworkManager /var/lib/tailscale /var/lib/tailscale.cu /var/lib/plasmalogin /var/lib/bluetooth /var/lib/fprint /var/lib/docker /var/lib/containerd
    /var/lib/samba /var/lib/openvpn /var/lib/private /var/lib/krb5kdc /var/lib/plocate /var/lib/AccountsService
    /etc/NetworkManager/system-connections /etc/wpa_supplicant /etc/openvpn /etc/wireguard /etc/netctl /etc/ppp/chap-secrets /etc/ppp/pap-secrets
    /etc/credstore /etc/credstore.encrypted /etc/cryptsetup-keys.d /etc/krb5.keytab /etc/docker /etc/pacman.d/gnupg
    /etc/ssh/ssh_host_ed25519_key /etc/ssh/ssh_host_rsa_key /etc/ssh/ssh_host_ecdsa_key
    /etc/shadow- /etc/gshadow- /etc/machine-id /etc/resolv.conf /etc/resolv.pre-tailscale-backup.conf
)
HOME_ALLOW=(
    pentaos-shell .bashrc .bash_profile .bash_logout .gtkrc-2.0
    .local/bin .local/opt/penta-store .local/opt/pentakuru .local/opt/antigravity .local/opt/node-v24.24.0-linux-x64 .local/share/claude/versions
    .local/share/applications .local/share/icons .local/share/plasma .local/share/kwin .local/share/konsole .local/share/pentaai-tts
    .config/autostart .config/environment.d
    .config/systemd/user/{penta-update.service,penta-update.timer,pentaphone-link.service,default.target.wants/pentaphone-link.service,timers.target.wants/penta-update.timer}
    .config/plasma-workspace .config/fcitx5 .config/fcitx .config/kdedefaults
    .config/gtk-3.0 .config/gtk-4.0 .config/xsettingsd .config/pentastore/update.conf .config/code-flags.conf
    .config/kdeglobals .config/kwinrc .config/kwinrulesrc .config/kglobalshortcutsrc .config/kcminputrc .config/kxkbrc .config/kaccessrc
    .config/ksplashrc .config/ksmserverrc .config/kscreenlockerrc .config/powerdevilrc .config/powermanagementprofilesrc
    .config/plasmarc .config/plasmashellrc .config/plasmanotifyrc .config/plasma-localerc .config/plasma-org.kde.plasma.desktop-appletsrc
    .config/mimeapps.list .config/user-dirs.dirs .config/user-dirs.locale
)
HOME_DENY=("Penteye Notes" "*.bak" "*.bak-*" "*.bak.*" "__pycache__" ".env" "*.keystore" ".git-credentials" "*.old" "penta-store.truoc-*" "penta-store.prev" "may-tinh.js" "xem-thu" "watch/dist")
KEYS='sk-ant-[A-Za-z0-9_-]{10}|sk-[A-Za-z0-9]{32}|gh[opsu]_[A-Za-z0-9]{20}|github_pat_[A-Za-z0-9]|AIza[0-9A-Za-z_-]{30}|tskey-[a-z]+-|hf_[A-Za-z0-9]{25}'
# khóa riêng thật: sau dòng BEGIN phải có ruột khóa (tài liệu của npm chỉ có chữ XXXX mẫu)
PEM='BEGIN [A-Z ]*PRIVATE KEY( BLOCK)?-----(\\n|\s)+([A-Za-z-]+: [^\n]*\n|\s)*[A-Za-z0-9+/=]{40}'

die() { echo "DỪNG: $*"; exit 1; }

# cất đồ cũ của HDD: <đích> <thư mục cất, tính từ đích>
stash_old() {
    local p f
    for p in "${SECRETS[@]}"; do
        if [ -d "$1$p" ] && [ ! -L "$1$p" ]; then
            while IFS= read -r -d '' f; do mkdir -p "$1/$2$p"; mv "$f" "$1/$2$p/"; done < <(find "$1$p" -mindepth 1 -maxdepth 1 -print0)
        elif [ -e "$1$p" ] || [ -L "$1$p" ]; then mkdir -p "$1/$2$(dirname "$p")"; mv "$1$p" "$1/$2$p"; fi
    done
    mkdir -p "$1/$2/home"
    while IFS= read -r -d '' f; do mv "$f" "$1/$2/home/"; done < <(find "$1/home" -mindepth 1 -maxdepth 1 -print0)
}

# chép hệ thống, bỏ mọi nơi có bí mật: <nguồn> <đích> <thư mục cất>
copy_system() {
    local rc=0 p ex=()
    for p in "${SECRETS[@]}"; do if [ -d "$1$p" ] && [ ! -L "$1$p" ]; then ex+=("--exclude=$p/*"); else ex+=("--exclude=$p"); fi; done
    rsync -aAXHx --numeric-ids --delete --backup --backup-dir="$3" --filter='P /penta-cu-*' --info=progress2 "${ex[@]}" \
        --exclude={"/dev/*","/proc/*","/sys/*","/tmp/*","/run/*","/mnt/*","/media/*","/lost+found","/efi/*","/home/*","/penta-cu-*","/var/cache/pacman/pkg/*","/var/tmp/*","/etc/shadow","/etc/fstab","/etc/kernel/cmdline","/etc/dracut.conf.d/penta-usb.conf"} \
        "$1/" "$2/" || rc=$?
    [ "$rc" = 0 ] || [ "$rc" = 24 ] || return 1      # 24 = có tệp biến mất lúc đang chép (bình thường khi máy đang chạy)
    # khóa mọi tài khoản có mật khẩu: mã mật khẩu của SSD không được ghi xuống HDD
    (umask 077; awk -F: 'BEGIN{OFS=":"} $2!="" && $2!~/^[!*]/{$2="!*"} $2==""{$2="!*"} {print}' "$1/etc/shadow" > "$2/etc/shadow.moi")
    chmod 600 "$2/etc/shadow.moi"; mv "$2/etc/shadow.moi" "$2/etc/shadow"
    install -m644 /dev/null "$2/etc/resolv.conf"
    (tr -d - < /proc/sys/kernel/random/uuid) > "$2/etc/machine-id"; chmod 444 "$2/etc/machine-id"
}

# chép phần PentaOS trong thư mục cá nhân: <nguồn> <đích> <tên người dùng>
copy_home() {
    local s="$1/home/$3" d="$2/home/$3" p list=() deny=() own
    own=$(stat -c %u:%g "$s")
    install -d -m700 "$d"; [ ! -d "$2/etc/skel" ] || cp -a "$2/etc/skel/." "$d/"
    for p in "${HOME_ALLOW[@]}"; do [ ! -e "$s/$p" ] || list+=("$s/./$p"); done
    for p in "${HOME_DENY[@]}"; do deny+=("--exclude=$p"); done
    rsync -aAXHR --numeric-ids "${deny[@]}" "${list[@]}" "$d/" || return 1
    # tạo sẵn Tài liệu, Ảnh, Màn hình nền...: thiếu thì màn hình nền hiện nhầm cả thư mục cá nhân
    while IFS= read -r p; do mkdir -p "$d/$p"; done < <(sed -nE 's|^XDG_[A-Z]+_DIR="\$HOME/(.+)"$|\1|p' "$s/.config/user-dirs.dirs")
    chown -R -h "$own" "$d"
    chmod 700 "$d"
}

# đổi mã ổ: <nguồn> <đích> <root cũ> <root mới> <efi cũ> <efi mới>
fix_ids() {
    mkdir -p "$2/etc/kernel" "$2/etc/dracut.conf.d"
    sed "s/$3/$4/g; s/$5/$6/g" "$1/etc/fstab" > "$2/etc/fstab"
    sed "s/$3/$4/g" "$1/etc/kernel/cmdline" > "$2/etc/kernel/cmdline"
    echo 'force_drivers+=" uas usb_storage "' > "$2/etc/dracut.conf.d/penta-usb.conf"      # HDD cắm qua USB
    grep -q "UUID=$4 " "$2/etc/fstab" && grep -q "UUID=$6 " "$2/etc/fstab" && grep -q "root=UUID=$4" "$2/etc/kernel/cmdline"
}

# dò lại bí mật trên đích, chỉ in tên file: <nguồn> <đích> <tên người dùng>
scan_secrets() {
    local bad=0 p h="$2/home/$3" hit
    for p in .claude .claude.json .gemini .ssh .gnupg .config/gh .config/pentaai .config/mozilla .config/Code .config/ngrok .cloudflared .config/google-chrome .config/systemd/user/jetson-tunnel.service .docker .local/share/kwalletd .local/share/keyrings .local/share/penteye .local/share/QtProject .bash_history PentaAI src Frappe; do
        [ ! -e "$h/$p" ] || { echo "   CÒN: ~/$p"; bad=1; }
    done
    for p in "${SECRETS[@]}"; do
        case $p in /etc/machine-id|/etc/resolv.conf|/etc/pacman.d/gnupg) continue;; esac
        if [ -d "$2$p" ]; then hit=$(find "$2$p" -mindepth 1 -type f 2>/dev/null | head -3); else hit=$(ls -d "$2$p" 2>/dev/null || true); fi
        [ -z "$hit" ] || { echo "   CÒN: ${hit//$2/}"; bad=1; }
    done
    # bỏ node_modules khi dò API key: đó là thư viện công khai, có sẵn key mẫu của nhà làm ra nó
    # language_server là chương trình của Antigravity, khóa bên trong do nhà sản xuất đóng sẵn
    hit=$( { grep -rIlE --exclude-dir={gnupg,node_modules} "$KEYS" "$2/home" "$2/root" "$2/etc" "$2/srv"; grep -rIlPz --exclude-dir=gnupg --exclude=language_server "$PEM" "$2/home" "$2/root" "$2/etc" "$2/srv"; } 2>/dev/null | head -20 || true)
    [ -z "$hit" ] || { echo "   CÓ KHÓA TRONG: ${hit//$2/}"; bad=1; }
    # mã mật khẩu của SSD không được xuất hiện trên HDD
    while IFS=: read -r _ hit _; do
        case $hit in ''|'!'*|'*'*) continue;; esac
        ! grep -rqFf <(printf '%s\n' "$hit") "$2/etc" || { echo "   CÒN mã mật khẩu của SSD trong /etc"; bad=1; }
    done < "$1/etc/shadow"
    return $bad
}

cleanup() { mountpoint -q "$MNT/efi" && umount "$MNT/efi"; mountpoint -q "$MNT" && umount "$MNT"; true; }

main() {
    [ "$EUID" = 0 ] || die "cần chạy bằng sudo"
    local ROOT EFI DISK SRC_DISK SU SE STAMP T ok m v I L used size WHO=${SUDO_USER:-}
    [ -n "$WHO" ] && [ "$WHO" != root ] && [ -d "/home/$WHO/pentaos-shell" ] || die "chạy bằng sudo từ tài khoản đang dùng PentaOS"
    ROOT=$(blkid -U "$HDD_ROOT_UUID") && EFI=$(blkid -U "$HDD_EFI_UUID") || die "không thấy ổ HDD PentaOS, cắm ổ rồi chạy lại"
    DISK=$(lsblk -no PKNAME "$ROOT"); SRC_DISK=$(lsblk -no PKNAME "$(findmnt -no SOURCE /)")
    [ -n "$DISK" ] && [ "$DISK" = "$(lsblk -no PKNAME "$EFI")" ] || die "hai phân vùng HDD không nằm cùng một ổ"
    [ "$DISK" != "$SRC_DISK" ] || die "máy đang chạy từ chính HDD, hãy vào PentaOS bằng SSD"
    [ "$(lsblk -dno TRAN "/dev/$SRC_DISK")" = nvme ] || die "hệ thống đang chạy không nằm trên SSD NVMe"
    mountpoint -q /efi || die "/efi của SSD chưa được gắn"
    for m in rsync arch-chroot lsinitrd smartctl; do command -v "$m" >/dev/null || die "thiếu lệnh $m"; done

    cmp -s "$D/penta-prune-boot" /usr/local/bin/penta-prune-boot || die "chưa cài script dọn kernel mới, chạy trước: sudo bash $D/sua-don-kernel.sh"

    echo "== 1/9 Kiểm tra SSD và sức khỏe HDD"
    bash "$D/penta-prune-boot" --xem || die "kernel trên SSD chưa ổn, sửa trước khi chép"
    L=$(smartctl -H -A -d sat "/dev/$DISK" 2>&1 || true)
    grep -iE 'overall-health|Reallocated_Sector|Current_Pending|Offline_Uncorrect|Power_On_Hours' <<< "$L" || echo "   không đọc được SMART qua cổng USB này"
    # Không tìm chữ FAILED trần: tiêu đề cột WHEN_FAILED luôn có, ổ tốt cũng bị chặn.
    ! grep -qE 'result: FAILED|FAILING_NOW|Health Status: *BAD' <<< "$L" || die "HDD báo sắp hỏng, không nên dùng nữa"
    while IFS= read -r m; do [ -z "$m" ] || umount "$(printf '%b' "$m")" || die "HDD đang được dùng ở $m, đóng cửa sổ thư mục rồi chạy lại"; done < <(lsblk -nro MOUNTPOINTS "/dev/$DISK")
    e2fsck -p "$ROOT" || [ $? -le 1 ] || die "hệ thống tệp trên HDD có lỗi, chạy: sudo e2fsck -f $ROOT"
    trap cleanup EXIT
    mkdir -p "$MNT"; mount -o noatime "$ROOT" "$MNT"
    mkdir -p "$MNT/efi"; mount -o fmask=0137,dmask=0027 "$EFI" "$MNT/efi"
    [ -d "$MNT/etc" ] && [ -d "$MNT/home" ] && [ -d "$MNT/usr/lib/modules" ] || die "HDD không giống một ổ PentaOS"
    used=$(( $(df -BM --output=used / | tail -1 | tr -dc 0-9) + $(df -BM --output=used "$MNT" | tail -1 | tr -dc 0-9) ))
    size=$(df -BM --output=size "$MNT" | tail -1 | tr -dc 0-9)
    [ $((used + 10240)) -lt "$size" ] || die "HDD không đủ chỗ. Xóa bớt thư mục penta-cu-* cũ trên HDD rồi chạy lại"

    echo; lsblk -o NAME,SIZE,MODEL,LABEL "/dev/$DISK"; echo
    echo "Cài mới PentaOS lên ổ trên theo bản SSD, không mang theo mật khẩu hay tài khoản nào."
    echo "Hệ thống và dữ liệu cũ của HDD sẽ bị XÓA HẲN sau khi cài xong, không lấy lại được."
    read -rp "Gõ CAIMOI để đồng ý: " m; [ "$m" = CAIMOI ] || die "đã hủy, chưa thay đổi gì"

    STAMP=penta-cu-$(date +%Y%m%d-%H%M%S)
    SU=$(findmnt -no UUID /); SE=$(findmnt -no UUID /efi)
    mkdir -p "$MNT/$STAMP/efi/entries" "$MNT/$STAMP/efi/kernel"; chmod 700 "$MNT/$STAMP"
    cp -a "$MNT/etc/fstab" "$MNT/etc/kernel/cmdline" "$MNT/etc/shadow" "$MNT/$STAMP/" 2>/dev/null || true

    echo "== 2/9 Gom dữ liệu cũ của HDD để xóa"
    stash_old "$MNT" "$STAMP"
    for I in "$MNT"/efi/loader/entries/*.conf; do [ ! -f "$I" ] || mv "$I" "$MNT/$STAMP/efi/entries/"; done
    for I in "$MNT"/efi/*/*/; do [ ! -f "$I/linux" ] || mv "$I" "$MNT/$STAMP/efi/kernel/"; done

    echo "== 3/9 Chép hệ thống (lâu, đừng rút ổ)"
    copy_system "" "$MNT" "$STAMP" || die "chép chưa xong, chạy lại script"

    echo "== 4/9 Chép phần PentaOS của người dùng"
    copy_home "" "$MNT" "$WHO" || die "chép chưa xong, chạy lại script"
    fix_ids "" "$MNT" "$SU" "$HDD_ROOT_UUID" "$SE" "$HDD_EFI_UUID" || die "đổi mã ổ đĩa thất bại"

    echo "== 5/9 Tạo khóa riêng cho HDD (chữ ký gói pacman)"
    arch-chroot "$MNT" bash -c 'pacman-key --init && pacman-key --populate; r=$?; gpgconf --homedir /etc/pacman.d/gnupg --kill all; exit $r' >/dev/null 2>&1 || echo "   chưa tạo được, vào HDD chạy: sudo pacman-key --init && sudo pacman-key --populate"

    echo "== 6/9 Tạo bộ khởi động cho HDD (vài phút)"
    arch-chroot "$MNT" bootctl install --variables=no --esp-path=/efi
    cp /efi/loader/loader.conf "$MNT/efi/loader/loader.conf"
    sed -i 's/^default .*/default *-lts.conf/' "$MNT/efi/loader/loader.conf"
    arch-chroot "$MNT" reinstall-kernels

    echo "== 7/9 Kiểm tra khởi động"
    ok=1; T=$(cat "$MNT/etc/machine-id")
    PENTA_ESP="$MNT/efi" PENTA_MODULES="$MNT/usr/lib/modules" PENTA_TOKEN="$T" bash "$D/penta-prune-boot" --xem || ok=0
    for I in "$MNT/efi/$T"/*/initrd; do
        [ -f "$I" ] || { echo "   THIẾU initrd"; ok=0; continue; }
        v=$(basename "$(dirname "$I")"); L=$(lsinitrd "$I")
        for m in uas.ko usb-storage.ko i915.ko themes/pentaos/pentaos.script; do
            grep -q "$m" <<< "$L" && echo "   $v: có $m" || { echo "   $v: THIẾU $m"; ok=0; }
        done
    done
    [ -z "$(grep -L "root=UUID=$HDD_ROOT_UUID" "$MNT/efi/loader/entries/$T"-*.conf || true)" ] && echo "   mục khởi động trỏ đúng HDD" || { echo "   mục khởi động CHƯA trỏ HDD"; ok=0; }
    [ -f "$MNT/efi/EFI/BOOT/BOOTX64.EFI" ] && echo "   khởi động được từ cổng USB" || { echo "   THIẾU BOOTX64.EFI"; ok=0; }

    echo "== 8/9 Dò lại mật khẩu và tài khoản"
    scan_secrets "" "$MNT" "$WHO" && echo "   không thấy mật khẩu hay khóa nào của SSD" || ok=0

    sync; cleanup; trap - EXIT
    ! mountpoint -q "$MNT" || echo "LƯU Ý: HDD còn đang được gắn, tắt máy rồi mới rút ổ."
    echo
    [ "$ok" = 1 ] || die "có mục chưa đạt (xem ở trên). SSD không bị ảnh hưởng."
    echo "== 9/9 Thiết lập như máy mới, xóa dữ liệu cũ"
    bash "$D/hoan-tat-hdd.sh" --dong-y || die "đã chép xong nhưng chưa hoàn tất, chạy: sudo bash $D/hoan-tat-hdd.sh"
}

[ "${BASH_SOURCE[0]}" != "$0" ] || main "$@"
