#!/usr/bin/env bash
# ./build.sh thu : bản cho máy ảo, mở cổng dò lỗi của trang (build/pentamedia-thu.apk). Đừng cài bản này lên điện thoại thật.
# Đóng gói PentaMusic + PentaClip cho điện thoại (không cần Gradle).  Ra: build/pentamedia.apk
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
SDK=${ANDROID_HOME:-/opt/android-sdk}
BT=$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)
JAR=$(ls -d "$SDK"/platforms/android-*/android.jar | sort -V | tail -1)
KS=${PENTAAI_KEYSTORE:-$HOME/.config/pentaai/phone-app.keystore}
PW="$HOME/.config/pentaai/phone-app.pass"
DEBUG=""; NAME=pentamedia; [ "${1:-}" = thu ] && { DEBUG=--debug-mode; NAME=pentamedia-thu; }
rm -rf build && mkdir -p build/res build/cls build/dex

# khóa ký riêng của máy này (giữ nguyên để cập nhật app không phải gỡ)
if [ ! -f "$KS" ]; then
    mkdir -p "$(dirname "$KS")"; umask 077
    head -c 24 /dev/urandom | base64 | tr -d '/+=' > "$PW"
    keytool -genkeypair -keystore "$KS" -storepass "$(cat "$PW")" -alias pentaai \
        -keyalg RSA -keysize 3072 -validity 36500 -dname "CN=PentaOS" >/dev/null 2>&1
fi

"$BT/aapt2" compile --dir res -o build/res.zip
"$BT/aapt2" link -I "$JAR" --manifest AndroidManifest.xml -o build/unsigned.apk \
    --java build/gen -A assets $DEBUG build/res.zip
javac -nowarn -Xlint:none --release 11 -cp "$JAR" -d build/cls $(find src build/gen -name '*.java')
"$BT/d8" --release --lib "$JAR" --min-api 26 --output build/dex $(find build/cls -name '*.class')
python3 -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1],'a').write(sys.argv[2],'classes.dex')" build/unsigned.apk build/dex/classes.dex
"$BT/zipalign" -f 4 build/unsigned.apk build/aligned.apk
"$BT/apksigner" sign --ks "$KS" --ks-pass "file:$PW" --out "build/$NAME.apk" build/aligned.apk
echo "build/$NAME.apk"
