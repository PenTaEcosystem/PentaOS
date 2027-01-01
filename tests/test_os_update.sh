#!/usr/bin/env bash
# Thử penta-os-update với máy chủ GitHub giả, trong thư mục nhà tạm. Không đụng máy thật, không cần mạng.
# Chạy: bash ~/pentaos-shell/tests/test_os_update.sh
set -u
G="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"; T=$(mktemp -d); trap 'kill $SV 2>/dev/null; rm -rf "$T"' EXIT
R=PenTaEcosystem/PentaOS; W=$T/web; export HOME=$T/nha PENTA_KHONG_PHIEN=1; mkdir -p "$W" "$T/bin" "$HOME/.local/share/pentaos/ban"
loi=0; dat() { if eval "$2"; then echo "ĐẠT   $1"; else echo "HỎNG  $1"; loi=1; fi; }
phien() { cat "$HOME/pentaos-shell/VERSION"; }
# gói giả: mã thật của kho, đổi số phiên bản; <phiên bản> [lệnh làm hỏng, chạy trong thư mục gói]
goi() {
    local d="$T/g/PentaOS-$1"; rm -rf "$T/g"; mkdir -p "$d" "$W/$R/releases/download/v$1"
    (cd "$G" && tar c --exclude=.git --exclude=node_modules --exclude=backup --exclude=goc --exclude='*.bak*' --exclude=watch --exclude=phone --exclude=patches .) | tar x -C "$d"
    echo "$1" > "$d/VERSION"; (cd "$d" && eval "${2:-:}")
    # Penta Business là gói riêng như penta-release làm; ruột thay bằng bản giả để không đụng Docker
    mv "$d/business" "$T/g/PentaBusiness-$1"; cp "$d/VERSION" "$T/g/PentaBusiness-$1/"; printf '#!/bin/bash\necho "GIA $*"\n' > "$T/g/PentaBusiness-$1/penta-suite"
    tar czf "$W/$R/releases/download/v$1/PentaBusiness-$1.tar.gz" -C "$T/g" "PentaBusiness-$1"
    tar czf "$W/$R/releases/download/v$1/PentaOS-$1.tar.gz" -C "$T/g" "PentaOS-$1"
    (cd "$W/$R/releases/download/v$1" && sha256sum ./*.tar.gz | sed 's| \./| |' > SHA256SUMS.txt); echo "$1" > "$W/moi"
}
cat > "$T/sv.py" <<'P'
import http.server, os, sys
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        if self.path.endswith('/releases/latest'):
            self.send_response(302); self.send_header('Location', f"http://127.0.0.1:{self.server.server_port}/x/releases/tag/v{open('moi').read().strip()}"); self.send_header('Content-Length','0'); self.end_headers()
        else: super().do_GET()
os.chdir(sys.argv[1]); s = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); print(s.server_port, flush=True); s.serve_forever()
P
# thông báo giả: trả lời theo tệp $T/tra-loi
printf '#!/bin/bash\necho "$*" >> %q\ncase "$*" in *"-A cai"*) cat %q;; esac\n' "$T/thong-bao" "$T/tra-loi" > "$T/bin/notify-send"; printf '#!/bin/bash\n' > "$T/bin/logger"; chmod +x "$T"/bin/*
export PATH="$T/bin:$PATH"
python3 -I "$T/sv.py" "$W" > "$T/cong" & SV=$!; for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$T/cong" ] && break; sleep 0.2; done
export PENTA_WEB="http://127.0.0.1:$(cat "$T/cong")"
U() { bash "$HOME/pentaos-shell/bin/penta-os-update" "$@" > "$T/ra" 2>&1; }

goi 1.0.0; tar xzf "$W/$R/releases/download/v1.0.0/PentaOS-1.0.0.tar.gz" -C "$HOME/.local/share/pentaos/ban"
mv "$HOME/.local/share/pentaos/ban/PentaOS-1.0.0" "$HOME/.local/share/pentaos/ban/1.0.0"; ln -s "$HOME/.local/share/pentaos/ban/1.0.0" "$HOME/pentaos-shell"
U --hoi; dat "đang bản mới nhất thì không hỏi" '! grep -q "A cai" "$T/thong-bao" 2>/dev/null'
goi 1.0.1 'printf "#!/bin/sh\necho moi\n" > store/penta-store; echo abc > store/commit; mkdir pentakuru; printf kuru-moi > pentakuru/pentakuru; echo v0.2.5 > pentakuru/VERSION'; echo sau > "$T/tra-loi"; U --hoi
dat "có bản mới thì hỏi" 'grep -q "bản mới 1.0.1" "$T/thong-bao"'; dat "chọn Để sau thì giữ nguyên" '[ "$(phien)" = 1.0.0 ]'
: > "$T/thong-bao"; U --hoi; dat "trong 24 giờ không hỏi lại" '! grep -q "A cai" "$T/thong-bao"'
echo "1.0.1 1" > "$HOME/.local/share/pentaos/de-sau"; echo cai > "$T/tra-loi"; mkdir -p "$HOME/.config"; echo giu > "$HOME/.config/kwinrulesrc"
U --hoi; dat "đồng ý thì lên 1.0.1" '[ "$(phien)" = 1.0.1 ]'; dat "không đụng luật cửa sổ người dùng" '[ "$(cat "$HOME/.config/kwinrulesrc")" = giu ]'
dat "lệnh trong ~/.local/bin chạy được" '[ -x "$HOME/.local/bin/pentaai-toggle" ]'
B() { bash "$HOME/.local/bin/penta-suite" "$@" > "$T/ra" 2>&1; }; BD="$HOME/.local/share/penta/bo/business"
dat "máy mới không có sẵn Penta Business" '[ ! -e "$HOME/pentaos-shell/business" ] && ! B status business'
S="$W/$R/releases/download/v1.0.1/SHA256SUMS.txt"; cp "$S" "$T/sums"; sed -i 's/^.*PentaBusiness/0000  PentaBusiness/' "$S"
B add business; ma=$?; dat "Penta Business sai checksum thì không cài, có báo lỗi" '[ $ma = 1 ] && [ ! -e "$BD" ] && grep -q "^err|" "$HOME/.cache/penta-suite/business.progress"'
cp "$T/sums" "$S"; B add business --with crm; dat "bấm Cài thì tải Penta Business về rồi chạy" 'grep -q "GIA add business --with crm" "$T/ra" && [ "$(cat "$BD/VERSION")" = 1.0.1 ]'
B status business; dat "các lệnh khác chuyển thẳng tới bộ đã tải" 'grep -q "GIA status business" "$T/ra"'
dat "cập nhật mang theo Penta Store dựng sẵn và Craft Store" '[ "$("$HOME/.local/opt/penta-store/penta-store")" = moi ] && grep -q -- "--craft" "$HOME/.local/share/applications/craft-store.desktop"'
K="$HOME/.local/opt/pentakuru"; dat "cập nhật mang theo PentaKuru của PentaOS" '[ "$(cat "$K/pentakuru" "$K/VERSION")" = "kuru-moiv0.2.5" ]'; printf kuru-github > "$K/pentakuru"; echo v0.10.0 > "$K/VERSION"
dat "cài lên ổ khác thì đánh dấu dock đã tự ẩn" '[ -e "$HOME/.local/share/pentaos/dock-tu-an" ]'
dat "ẩn thư mục hệ thống trong thư mục nhà" 'grep -qx pentaos-shell "$HOME/.hidden"'; echo rieng > "$HOME/.hidden"
U --quay-lai; dat "quay lại 1.0.0" '[ "$(phien)" = 1.0.0 ]'
: > "$T/thong-bao"; U --hoi; dat "không hỏi lại bản vừa bỏ" '! grep -q "A cai" "$T/thong-bao"'
goi 1.0.2; echo "0000  PentaOS-1.0.2.tar.gz" > "$W/$R/releases/download/v1.0.2/SHA256SUMS.txt"; U --cai; dat "sai checksum thì không cài" '[ "$(phien)" = 1.0.0 ]'
goi 1.0.3 'echo "if then" >> bin/penta-update'; U --cai; dat "gói có script hỏng thì không cài" '[ "$(phien)" = 1.0.0 ]'
goi 1.0.4 'echo "exit 1" > system/nang-cap.sh'; U --cai; dat "áp dụng lỗi thì tự trở về bản cũ" '[ "$(phien)" = 1.0.0 ] && grep -q "1.0.4: lỗi" "$HOME/.local/share/pentaos/lich-su.txt"'
goi 1.1.0 'mkdir pentakuru; printf kuru-cu > pentakuru/pentakuru; echo v0.2.5 > pentakuru/VERSION'; U --cai; dat "bản 1.1.0 lên thẳng từ 1.0.0" '[ "$(phien)" = 1.1.0 ]'
dat "PentaKuru mới hơn từ GitHub thì giữ nguyên" '[ "$(cat "$K/pentakuru")" = kuru-github ]'
dat "không ghi đè danh sách ẩn người dùng đã sửa" '[ "$(cat "$HOME/.hidden")" = rieng ]'
dat "chỉ giữ bản đang dùng và bản trước" '[ "$(ls "$HOME/.local/share/pentaos/ban" | tr "\n" " ")" = "1.0.0 1.1.0 " ]'
dat "không để lại thư mục tạm" '[ -z "$(ls -d "$HOME"/.local/share/pentaos/tam.* 2>/dev/null)" ]'
echo 1.0.9 > "$W/moi"; U --cai; dat "không hạ xuống bản cũ hơn" '[ "$(phien)" = 1.1.0 ]'
echo 1.2.0 > "$W/moi"; kill $SV; wait $SV 2>/dev/null; U --hoi; ma=$?; dat "mất mạng thì bỏ qua êm" '[ $ma = 0 ] && [ "$(phien)" = 1.1.0 ]'
rm "$HOME/pentaos-shell"; mkdir -p "$HOME/pentaos-shell/bin"; cp "$G/bin/penta-os-update" "$HOME/pentaos-shell/bin/"; U --cai; dat "máy phát triển không bao giờ bị ghi" 'grep -q "máy phát triển" "$T/ra"'
exit $loi
