# ổ trong máy ảo, có Windows giả
set -e; cd ~/.cache/penta-thu; rm -f dich.img; truncate -s 40G dich.img
printf 'label: gpt\nsize=100MiB, type=U\nsize=16MiB, type=E3C9E316-0B5C-4DB8-817D-F92DF00215AE\ntype=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, name="Basic data partition"\n' | sfdisk -q dich.img
