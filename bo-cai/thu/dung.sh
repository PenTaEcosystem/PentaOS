#!/bin/bash
# dựng bản PentaOS thử trong fakeroot, từ SSD (chỉ đọc), bỏ các gói nặng không liên quan
set -eu
V=~/.cache/penta-thu; R=$V/goc; D=~/pentaos-shell/system
. $D/cai-moi-hdd.sh; D=~/pentaos-shell/system; . $D/may-moi.sh; set +e
pacman -Qlq nvidia-utils lib32-nvidia-utils nvidia-open-dkms slack-desktop visual-studio-code-bin android-sdk android-platform android-sdk-build-tools android-sdk-platform-tools jdk17-openjdk noto-fonts-extra noto-fonts-cjk docker containerd linux-headers linux-lts-headers linux gcc | grep -v '/$' > $V/bo.txt
ex=(); for p in "${SECRETS[@]}"; do ex+=("--exclude=$p/*"); done
rsync -aHx --numeric-ids --delete --exclude-from=$V/bo.txt "${ex[@]}" --exclude={"/dev/*","/proc/*","/sys/*","/tmp/*","/run/*","/mnt/*","/media/*",/lost+found,"/efi/*","/home/*","/var/cache/*","/var/tmp/*",/usr/lib/modules/7.3.8-arch1-1,/usr/src,/swapfile} / $R/ 2> $V/rsync.err; echo rsync=$?
awk -F: 'BEGIN{OFS=":"}{print $1,"!*",19000,"","","","","",""}' /etc/passwd | sed 's/::::::$/::::::/' > $R/etc/shadow; chmod 600 $R/etc/shadow
printf 'root ALL=(ALL:ALL) ALL\n%%wheel ALL=(ALL:ALL) ALL\n' > $R/etc/sudoers; chmod 440 $R/etc/sudoers
echo 0123456789abcdef0123456789abcdef > $R/etc/machine-id; install -m644 /dev/null $R/etc/resolv.conf
copy_home "" $R pentaos; echo home=$?
fix_ids "" $R f55cd96d-b60f-439a-9238-6d962908ce2e 11111111-2222-3333-4444-555555555555 02A2-9256 AAAA-BBBB; echo ids=$?
may_moi_tep $R pentaos $D; echo tep=$?
cat $R/etc/kernel/cmdline $R/etc/fstab | grep -v '^# '; echo; ls -la $R/usr/local/lib/penta-bo-cai $R/etc/penta
