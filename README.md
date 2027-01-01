# PentaOS

Giao diện, trợ lý AI và bộ công cụ của PentaOS, chạy trên nền Arch Linux (EndeavourOS) và KDE Plasma 6.

| Thư mục | Nội dung |
| --- | --- |
| `chat/`, `plasmoid/`, `kwin/`, `logo/` | Khung chat PentaAI (phím Windows), dock, luật đặt cửa sổ |
| `bin/` | Các lệnh: cầu nối AI, mở PentaKuru, nối điện thoại, cập nhật, phát hành |
| `flow/`, `studio/`, `store/` | PentaFlow, PentaStudio, lối vào Penta Store |
| `phone/`, `watch/` | App PentaAI cho Android và đồng hồ Amazfit |
| `business/` | Penta Business: gói riêng, không có sẵn trong bản cài, tải về khi bấm Cài trong Penta Store |
| `bo-cai/` | Ổ dùng thử và cài lên máy khác |
| `system/` | Cài đặt hệ thống, màn hình khởi động, thiết lập lần đầu |
| `patches/` | Bản vá của PentaOS cho PentaKuru và Penta Store |
| `huong-dan/` | Trang hướng dẫn cho người mới |

## Phiên bản và cập nhật

Số phiên bản nằm trong `VERSION`. Mỗi bản phát hành là một [Release](https://github.com/PenTaEcosystem/PentaOS/releases) gồm gói `PentaOS-x.y.z.tar.gz`, gói riêng `PentaBusiness-x.y.z.tar.gz` và `SHA256SUMS.txt`.

Máy cài PentaOS kiểm tra bản mới 10 phút sau khi mở máy, rồi mỗi 6 giờ. Có bản mới thì hiện thông báo, **chỉ cài khi người dùng bấm "Cập nhật ngay"**. Chọn "Để sau" thì hôm sau hỏi lại.

```bash
penta-os-update              # bản đang dùng và bản mới nhất
penta-os-update --cai        # cập nhật ngay
penta-os-update --quay-lai   # trở về bản trước
penta-os-update --lich-su    # các lần đã cập nhật
```

Tắt phần hỏi: thêm `ASK_OS=0` vào `~/.config/pentastore/update.conf`.

Phần này cập nhật giao diện và công cụ của PentaOS. Kernel, driver và KDE vẫn do `pacman` quản lý, người dùng tự chạy `sudo pacman -Syu`.

## Cài

Trên máy Arch/EndeavourOS đã có KDE Plasma 6:

```bash
git clone https://github.com/PenTaEcosystem/PentaOS ~/pentaos-shell
~/pentaos-shell/install.sh
```

Cài theo cách này là bản dành cho người phát triển: thư mục thật nên không tự cập nhật, dùng `git pull`. `install.sh` sắp lại thanh panel và luật cửa sổ của KDE.

## Phát hành (người phát triển)

```bash
penta-release 1.0.1 "Có gì mới"
```

Tăng số cuối khi sửa lỗi, số giữa khi thêm tính năng. Lệnh này dò khóa và địa chỉ máy riêng trong gói trước khi đẩy lên.

Các agent mẫu trong `flow/store/goc` là của bên thứ ba, giấy phép kèm theo trong thư mục đó.
