#!/bin/bash
# chay.sh <tên> [thêm tham số qemu]: mở máy ảo, điều khiển qua mon.sock
V=~/.cache/penta-thu; cd $V; export LD_LIBRARY_PATH=$V/root/usr/lib
[ -f vars.fd ] || cp root/usr/share/edk2/x64/OVMF_VARS.4m.fd vars.fd
exec root/usr/bin/qemu-system-x86_64 -L root/usr/share/qemu -M q35 -enable-kvm -cpu host -smp 6 -m ${RAM:-6G} \
 -drive if=pflash,format=raw,readonly=on,file=root/usr/share/edk2/x64/OVMF_CODE.4m.fd -drive if=pflash,format=raw,file=vars.fd \
 -device VGA,xres=1366,yres=768,edid=on -device qemu-xhci -device usb-tablet -display none -nic none \
 -monitor unix:mon.sock,server,nowait -qmp unix:qmp.sock,server,nowait -chardev socket,id=s0,path=ser.sock,server=on,wait=off,logfile=serial.log -serial chardev:s0 "$@"
