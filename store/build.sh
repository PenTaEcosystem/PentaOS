#!/usr/bin/env bash
# Dựng Penta Store + Frappe Store + Craft Store (một file chạy) từ ~/src/PentaStore-App.
# Cài vào ~/.local/opt/penta-store/penta-store. Cần Rust (cargo).
set -euo pipefail
SRC="${PENTA_STORE_SRC:-$HOME/src/PentaStore-App}"
OPT="$HOME/.local/opt/penta-store"
export PATH="$HOME/.cargo/bin:$PATH"
# rustup chưa đặt bản mặc định trên máy này: dùng bản đã cài đầu tiên
[ -n "${RUSTUP_TOOLCHAIN:-}" ] || export RUSTUP_TOOLCHAIN="$(rustup toolchain list 2>/dev/null | awk 'NR==1{print $1}')"
[ -d "$SRC/.git" ] || git clone https://github.com/PenTaEcosystem/PentaStore-App "$SRC"
cd "$SRC"
cargo build --release
install -Dm755 target/release/penta-store "$OPT/penta-store.new"
mv "$OPT/penta-store.new" "$OPT/penta-store"
git rev-parse HEAD > "$OPT/commit"     # penta-update so với GitHub để biết có bản mới
echo "Đã cài Penta Store, Frappe Store và Craft Store."
