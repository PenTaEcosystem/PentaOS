set -e; cd /home/pentaos/.cache/penta-thu
mkdir -p esp/EFI/{BOOT,systemd} esp/loader/entries esp/0123456789abcdef0123456789abcdef/6.18.67-1-lts
cp goc/usr/lib/systemd/boot/efi/systemd-bootx64.efi esp/EFI/BOOT/BOOTX64.EFI
cp goc/usr/lib/modules/6.18.67-1-lts/vmlinuz esp/0123456789abcdef0123456789abcdef/6.18.67-1-lts/linux; cp initrd.img esp/0123456789abcdef0123456789abcdef/6.18.67-1-lts/initrd; cp goc/usr/local/lib/penta-bo-cai/loader.conf esp/loader/
printf 'title PentaOS\nversion 6.18.67-1-lts\noptions %s systemd.machine_id=0123456789abcdef0123456789abcdef %s\nlinux /0123456789abcdef0123456789abcdef/6.18.67-1-lts/linux\ninitrd /0123456789abcdef0123456789abcdef/6.18.67-1-lts/initrd\n' "$(cat goc/etc/kernel/cmdline)" "${THEM:-systemd.debug_shell=ttyS0}" > esp/loader/entries/0123456789abcdef0123456789abcdef-6.18.67-1-lts.conf
rm -f hdd.img; truncate -s 18G hdd.img
printf 'label: gpt\nsize=1GiB, type=U\ntype=L\n' | sfdisk -q hdd.img
truncate -s 1G esp.img; mkfs.vfat -F32 -i AAAABBBB esp.img >/dev/null; mcopy -s -i esp.img esp/* ::/
dd if=esp.img of=hdd.img bs=1M seek=1 conv=notrunc status=none
truncate -s $(( 18*1024 - 1024 - 2 ))M root.img
mke2fs -q -F -t ext4 -U 11111111-2222-3333-4444-555555555555 -d goc root.img
dd if=root.img of=hdd.img bs=4M oflag=seek_bytes seek=$((1025*1048576)) conv=notrunc,sparse status=none; rm root.img
