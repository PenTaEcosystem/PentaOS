# PentaOS: biến bản cài trên ổ ngoài thành "máy mới", chạy được trên máy khác.
# Được cai-moi-hdd.sh và hoan-tat-hdd.sh nạp vào, không chạy trực tiếp.
# để ổ mở được trên máy khác: driver cho mọi máy, không chỉ máy đã tạo ra nó. <ổ đích>
may_moi_may_la() {
    local m=$1 f
    # card NVIDIA: chỉ dùng driver có sẵn trong kernel, gói nvidia không được chặn nouveau
    mkdir -p "$m/etc/modprobe.d" "$m/etc/modules-load.d" "$m/etc/kernel/install.d"
    printf '# PentaOS: thay tệp của nvidia-utils để nouveau chạy được trên máy lạ\nblacklist nova_core\nblacklist nova_drm\n' > "$m/etc/modprobe.d/nvidia-utils.conf"
    for f in nvidia nvidia_drm nvidia_modeset nvidia_uvm; do echo "install $f /usr/bin/false"; done > "$m/etc/modprobe.d/penta-may-la.conf"
    # bộ khởi động chứa driver cho mọi máy, không chỉ máy đã tạo ra nó
    sed 's/dracut --hostonly --no-hostonly-cmdline /dracut --no-hostonly /' /usr/lib/kernel/install.d/50-dracut-kifd.install > "$m/etc/kernel/install.d/50-dracut-kifd.install"
    chmod 755 "$m/etc/kernel/install.d/50-dracut-kifd.install"
    grep -q 'dracut --no-hostonly ' "$m/etc/kernel/install.d/50-dracut-kifd.install" || return 1
    echo 'NO_DRACUT_FALLBACK="true"' > "$m/etc/kernel-install-for-dracut.conf"      # bản chính đã đủ driver
}

# may_moi_tep: chỉ ghi tệp. <ổ đích> <tài khoản> <thư mục script>
may_moi_tep() {
    local m=$1 u=$2 d=$3 f
    grep -q "^$u:" "$m/etc/passwd" && [ -x "$d/../bo-cai/penta-cai" ] || return 1
    # bộ cài: mở máy từ ổ này thì hỏi Dùng thử hay Cài lên máy này
    f=$m/usr/local/lib/penta-bo-cai
    rm -rf "$f"; mkdir -p "$f" "$m/etc/systemd/system/graphical.target.wants" "$m/etc/penta" "$m/etc/dracut.conf.d"
    cp -r "$d/../bo-cai/." "$f/"; rm -rf "$f/thu"; chmod -R u=rwX,go=rX "$f"; chown -R 0:0 "$f"
    install -Dm644 "$f/penta-bo-cai.service" "$m/etc/systemd/system/penta-bo-cai.service"
    install -Dm644 "$f/penta-bo-cai.desktop" "$m/usr/share/wayland-sessions/penta-bo-cai.desktop"
    ln -sfn /etc/systemd/system/penta-bo-cai.service "$m/etc/systemd/system/graphical.target.wants/penta-bo-cai.service"
    echo "$u" > "$m/etc/penta/o-mang-di"
    findmnt -no UUID / > "$m/etc/penta/o-goc" || true      # ổ đã tạo ra ổ này: bộ cài không bao giờ xóa nó
    # ổ chỉ đọc, mọi thay đổi nằm trong RAM (tối đa 60%), tắt máy là mất
    echo 'add_dracutmodules+=" overlayfs "' > "$m/etc/dracut.conf.d/penta-bo-cai.conf"
    sed -E -i 's/ ?(rd\.overlay|penta\.dungthu)=[^ ]*//g; s/(^| )rw( |$)/\1ro\2/; s/$/ rd.overlay=tmpfs:size=60% penta.dungthu=1/' "$m/etc/kernel/cmdline"
    sed -E -i 's|^(UUID=[^ ]+ +/(efi)? .*)|# dùng thử không gắn: \1|' "$m/etc/fstab"
    # màn hình chữ của bản trước, nay bộ cài hỏi thay
    rm -f "$m/usr/local/bin/penta-lan-dau" "$m/etc/penta/lan-dau" "$m/etc/systemd/system/penta-lan-dau.service" \
        "$m/etc/systemd/system/graphical.target.wants/penta-lan-dau.service" "$m/etc/systemd/system/plasmalogin.service.d/penta-lan-dau.conf"
    # khóa mọi mật khẩu đang có, người nhận máy tự đặt
    (umask 077; awk -F: 'BEGIN{OFS=":"} $2!~/^[!*]/{$2="!*"} {print}' "$m/etc/shadow" > "$m/etc/shadow.moi")
    chmod 600 "$m/etc/shadow.moi"; mv "$m/etc/shadow.moi" "$m/etc/shadow"
    echo PentaOS > "$m/etc/hostname"
    may_moi_may_la "$m" || return 1
    for f in usr/local/lib/penta-bo-cai/{penta-cai,penta-bo-cai-may,penta-dung-thu,ui/Main.qml} etc/penta/o-mang-di etc/systemd/system/penta-bo-cai.service usr/share/wayland-sessions/penta-bo-cai.desktop etc/shadow; do
        [ -s "$m/$f" ] || { echo "   THIẾU /$f"; return 1; }
    done
    grep -q ' ro .*rd.overlay=tmpfs.* penta.dungthu=1$' "$m/etc/kernel/cmdline" || { echo "   dòng lệnh khởi động chưa có chế độ dùng thử"; return 1; }
    awk -F: '$2!~/^[!*]/{exit 1}' "$m/etc/shadow"      # còn mật khẩu nào chưa khóa thì không đạt
}

# tạo lại bộ khởi động rồi kiểm tra: <ổ đích, đã gắn cả efi> <thư mục script> [tệp phải có thêm trong initrd]
may_moi_khoi_dong() {
    local m=$1 d=$2 them=${3-overlayfs-lib.sh} t i v l x ok=1
    t=$(cat "$m/etc/machine-id"); [ -n "$t" ] || return 1
    rm -f "$m/efi/loader/entries/$t"-*-fallback.conf "$m/efi/$t"/*/initrd-fallback
    arch-chroot "$m" reinstall-kernels
    PENTA_ESP="$m/efi" PENTA_MODULES="$m/usr/lib/modules" PENTA_TOKEN="$t" bash "$d/penta-prune-boot" --xem || ok=0
    for i in "$m/efi/$t"/*/initrd; do
        [ -f "$i" ] || { echo "   THIẾU initrd"; return 1; }
        v=$(basename "$(dirname "$i")"); l=$(lsinitrd "$i")
        for x in uas.ko usb-storage.ko ahci.ko nvme.ko i915.ko amdgpu.ko nouveau.ko themes/pentaos/pentaos.script $them; do
            grep -q "/$x" <<< "$l" || grep -q "/$x" "$m/usr/lib/modules/$v/modules.builtin" || { echo "   $v: THIẾU $x"; ok=0; }
        done
    done
    [ "$ok" = 1 ] && echo "   bộ khởi động có driver cho Intel, AMD, NVIDIA (nouveau), ổ SATA, NVMe, USB"
}

# in ra những quyền sudo không hỏi mật khẩu còn sót: <ổ đích>
may_moi_sudo() {
    local h; h=$(grep -rHE '^[^#]*(NOPASSWD|!authenticate)' "$1/etc/sudoers" "$1/etc/sudoers.d" 2>/dev/null || true)
    [ -z "$h" ] || { echo "   LƯU Ý, các lệnh sudo sau không hỏi mật khẩu:"; echo "${h//$1/}"; }
}

# App riêng của máy gốc hoặc nặng mà người mới chưa cần; ai cần thì cài lại từ Penta Store hay pacman
GOI_THUA=(slack-desktop visual-studio-code-bin android-platform android-sdk android-sdk-build-tools android-sdk-platform-tools jdk17-openjdk
    docker docker-buildx docker-compose nvidia-open-dkms nvidia-settings nvidia-utils lib32-nvidia-utils linux-headers linux-lts-headers dbeaver jre21-openjdk jre25-openjdk cloudflared google-chrome)
NHA_THUA=(.local/opt/antigravity .local/bin/antigravity .local/bin/ngrok .local/bin/penta-studio
    .local/share/applications/antigravity.desktop .local/share/applications/penta-studio.desktop .local/share/applications/io.dbeaver.DBeaver.desktop .config/code-flags.conf)

# gỡ app thừa khỏi ổ đích: <ổ đích> <tài khoản>
may_moi_go_app() {
    local m=$1 u=$2 g rc=0 co=()
    for g in "${GOI_THUA[@]}"; do ! pacman -r "$m" -b "$m/var/lib/pacman" -Qq "$g" >/dev/null 2>&1 || co+=("$g"); done
    # bộ khởi động được tạo riêng ở bước sau, đừng để pacman tạo thừa một lượt trong lúc gỡ
    mkdir -p "$m/etc/pacman.d/hooks"; for g in 90-kernel-install 90-kernel-remove; do ln -sfn /dev/null "$m/etc/pacman.d/hooks/$g.hook"; done
    [ "${#co[@]}" = 0 ] || arch-chroot "$m" pacman -Rns --noconfirm "${co[@]}" || rc=1
    rm -f "$m"/etc/pacman.d/hooks/90-kernel-{install,remove}.hook; [ "$rc" = 0 ] || return 1
    for g in "${NHA_THUA[@]}"; do rm -rf "${m:?}/home/$u/$g"; done
    # các gói giao diện, mạng, khởi động không được mất theo
    for g in plasma-desktop plasma-login-manager networkmanager firefox dracut linux linux-lts mesa qt6-declarative rsync arch-install-scripts smartmontools; do
        pacman -r "$m" -b "$m/var/lib/pacman" -Qq "$g" >/dev/null || { echo "   MẤT gói $g"; return 1; }
    done
}
