#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Compilador cruzado ARMv6 (iOS 4.2.1 - iPod touch 2G) en Linux x86_64
# Compila mbedTLS 2.28 LTS (TLS 1.2 + SNI) + Boumusic Lite (Objective-C MRC)
# y empaqueta tanto .ipa (AppSync) como .deb (Cydia/SSH).
# ==============================================================================

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IOS_DIR="$ROOT_DIR/ios-app"
BUILD_DIR="$ROOT_DIR/build-ipod"
DIST_DIR="$ROOT_DIR/dist"

TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-/opt/ios-toolchain}"
SDK_DIR="${SDK_DIR:-/opt/sdks/iPhoneOS4.2.sdk}"
MBEDTLS_DIR="${MBEDTLS_DIR:-/opt/mbedtls-2.28.9}"
VERSION="${APP_VERSION:-1.0.0}"

mkdir -p "$BUILD_DIR/obj/mbedtls" "$BUILD_DIR/obj/app" "$DIST_DIR"

CLANG="$TOOLCHAIN_DIR/bin/clang"
AR="$TOOLCHAIN_DIR/bin/llvm-ar"
if [ ! -x "$AR" ]; then
    AR="$(command -v ar)"
fi

if [ ! -x "$CLANG" ]; then
    echo "ERROR: No se encontro clang en $CLANG"
    exit 1
fi
if [ ! -d "$SDK_DIR" ]; then
    echo "ERROR: No se encontro el SDK iOS 4.2 en $SDK_DIR"
    exit 1
fi

export PATH="$TOOLCHAIN_DIR/bin:$PATH"

echo "=== [1/5] Compilando mbedTLS 2.28 LTS (TLS 1.2 + SNI) para ARMv6 (iOS 4.2) ==="
COMMON_TARGET_FLAGS=(
    -target armv6-apple-darwin10
    -arch armv6
    -marm
    -miphoneos-version-min=4.0
    -isysroot "$SDK_DIR"
    -Os
)

MBEDTLS_CFLAGS=(
    "${COMMON_TARGET_FLAGS[@]}"
    -I"$IOS_DIR"
    -I"$MBEDTLS_DIR/include"
    -I"$MBEDTLS_DIR/library"
    -DMBEDTLS_CONFIG_FILE=\"mbedtls_config.h\"
    -Wno-unused-function
    -Wno-deprecated-declarations
)

MBEDTLS_OBJS=()
for src in "$MBEDTLS_DIR"/library/*.c; do
    base="$(basename "$src" .c)"
    obj="$BUILD_DIR/obj/mbedtls/${base}.o"
    "$CLANG" "${MBEDTLS_CFLAGS[@]}" -c "$src" -o "$obj"
    MBEDTLS_OBJS+=("$obj")
done

"$AR" rcs "$BUILD_DIR/libmbedtls_armv6.a" "${MBEDTLS_OBJS[@]}"
echo "libmbedtls_armv6.a compilada ($(du -h "$BUILD_DIR/libmbedtls_armv6.a" | cut -f1))"

echo "=== [2/5] Compilando Boumusic Lite (Objective-C MRC) para ARMv6 (iOS 4.2.1) ==="
OBJC_CFLAGS=(
    "${COMMON_TARGET_FLAGS[@]}"
    -fno-objc-arc
    -fobjc-abi-version=2
    -I"$IOS_DIR"
    -I"$IOS_DIR/src"
    -I"$MBEDTLS_DIR/include"
    -DMBEDTLS_CONFIG_FILE=\"mbedtls_config.h\"
    -Wall
    -Wno-deprecated-declarations
)

APP_OBJS=()
for src in "$IOS_DIR"/src/*.m; do
    base="$(basename "$src" .m)"
    obj="$BUILD_DIR/obj/app/${base}.o"
    "$CLANG" "${OBJC_CFLAGS[@]}" -c "$src" -o "$obj"
    APP_OBJS+=("$obj")
done

echo "=== [3/5] Enlazando binario Mach-O ARMv6 ==="
# Nota: En iOS 4.2.1 ARMv6 usamos -no_pie (ASLR/PIE llego en iOS 4.3), -marm y crt1.3.1.o/crt1.o
CRT_OBJ=""
for cand in "$SDK_DIR/usr/lib/crt1.3.1.o" "$SDK_DIR/usr/lib/crt1.o"; do
    if [ -f "$cand" ]; then
        CRT_OBJ="$cand"
        break
    fi
done
if [ -z "$CRT_OBJ" ]; then
    echo "ERROR: No se encontro crt1.3.1.o ni crt1.o en $SDK_DIR/usr/lib"
    ls -la "$SDK_DIR/usr/lib/" | grep -i crt || true
    exit 1
fi
echo "Usando startup CRT: $CRT_OBJ"

EXTRA_LIBS=()
if [ -e "$SDK_DIR/usr/lib/libgcc_s.1.dylib" ]; then
    EXTRA_LIBS+=("-lgcc_s.1")
fi

LD_BIN="${LD_BIN:-$HOME/cctools-armv6/bin/arm-apple-darwin10-ld}"
if [ ! -x "$LD_BIN" ]; then
    LD_BIN="$TOOLCHAIN_DIR/bin/ld"
fi
echo "Usando linker: $LD_BIN"

"$LD_BIN" \
    -arch armv6 \
    -iphoneos_version_min 4.0 \
    -syslibroot "$SDK_DIR" \
    -no_pie \
    -dead_strip \
    -dead_strip_dylibs \
    -F"$SDK_DIR/System/Library/Frameworks" \
    -L"$SDK_DIR/usr/lib" \
    "$CRT_OBJ" \
    "${APP_OBJS[@]}" \
    "$BUILD_DIR/libmbedtls_armv6.a" \
    -framework Foundation \
    -framework UIKit \
    -framework AVFoundation \
    -framework CoreGraphics \
    -lobjc \
    -lSystem \
    "${EXTRA_LIBS[@]}" \
    -o "$BUILD_DIR/Boumusic"

file "$BUILD_DIR/Boumusic"
"$TOOLCHAIN_DIR/bin/otool" -hv "$BUILD_DIR/Boumusic" || true
"$TOOLCHAIN_DIR/bin/otool" -L "$BUILD_DIR/Boumusic" || true
if command -v ldid >/dev/null 2>&1; then
    ldid -S "$BUILD_DIR/Boumusic"
    echo "Binario fakesigned con ldid -S"
elif [ -x "$TOOLCHAIN_DIR/bin/ldid" ]; then
    "$TOOLCHAIN_DIR/bin/ldid" -S "$BUILD_DIR/Boumusic"
    echo "Binario fakesigned con toolchain ldid -S"
fi

echo "=== [4/5] Creando bundle Boumusic.app + Iconos ==="
APP_BUNDLE="$BUILD_DIR/Boumusic.app"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE"
cp "$BUILD_DIR/Boumusic" "$APP_BUNDLE/Boumusic"
chmod 755 "$APP_BUNDLE/Boumusic"
cp "$IOS_DIR/Info.plist" "$APP_BUNDLE/Info.plist"
python3 "$IOS_DIR/gen_icons.py" "$APP_BUNDLE"

echo "=== [5/5] Empaquetando .ipa (AppSync) y .deb (Cydia/SSH) ==="
# 1. IPA
IPA_STAGE="$BUILD_DIR/ipa_stage"
rm -rf "$IPA_STAGE"
mkdir -p "$IPA_STAGE/Payload"
cp -R "$APP_BUNDLE" "$IPA_STAGE/Payload/"
(cd "$IPA_STAGE" && zip -qr "$DIST_DIR/Boumusic-iPod-v${VERSION}.ipa" Payload)

# 2. DEB (Cydia / dpkg -i)
DEB_STAGE="$BUILD_DIR/deb_stage"
rm -rf "$DEB_STAGE"
mkdir -p "$DEB_STAGE/DEBIAN" "$DEB_STAGE/Applications"
cp "$IOS_DIR/control" "$DEB_STAGE/DEBIAN/control"
cp -R "$APP_BUNDLE" "$DEB_STAGE/Applications/"
chmod 755 "$DEB_STAGE/DEBIAN"
dpkg-deb -Zgzip -b "$DEB_STAGE" "$DIST_DIR/com.boumusic.ipod_${VERSION}_iphoneos-arm.deb"

# 3. Paquete del servidor Python Funnel
(cd "$ROOT_DIR" && zip -qr "$DIST_DIR/boumusic-funnel-server-v${VERSION}.zip" server)

ls -lh "$DIST_DIR"
