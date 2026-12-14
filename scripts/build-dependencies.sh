#!/bin/bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
deps="$root/build/dependencies"
mkdir -p "$deps"/{downloads,src,lib,Frameworks,ThirdPartyNotices}
cd "$deps"

fetch() {
    local archive="downloads/$1" url=$2 sha=$3
    if [[ ! -f "$archive" ]]; then
        curl --fail --location --retry 3 "$url" -o "$archive.part"
        mv "$archive.part" "$archive"
    fi
    printf '%s  %s\n' "$sha" "$archive" | shasum -a 256 --check
}

fetch flac-1.5.0.tar.xz https://downloads.xiph.org/releases/flac/flac-1.5.0.tar.xz \
    f2c1c76592a82ffff8413ba3c4a1299b6c7ab06c734dee03fd88630485c2b920
fetch taglib-2.3.2.tar.gz https://github.com/taglib/taglib/releases/download/v2.3.2/taglib-2.3.2.tar.gz \
    3ca2d8afaa7f1cf7f6ed10e511ebc368bfacd6dcaa3dbfa690b89e502e8963dc
letsmove=70c5772c2ce84613ba539cb122e4065a9e33db5b
fetch LetsMove-70c5772.tar.gz "https://codeload.github.com/potionfactory/LetsMove/tar.gz/$letsmove" \
    5230476626fd96908c037e1f7a916568ba15ee2c7e873c29f006afa7b4a54c28
fetch Sparkle-1.27.3.tar.xz https://github.com/sparkle-project/Sparkle/releases/download/1.27.3/Sparkle-1.27.3.tar.xz \
    b4c70198aba86a65dc04550fbd0a97243a9ba3b98d73d138c877347f27920952

tar -xf downloads/flac-1.5.0.tar.xz -C src
tar -xf downloads/taglib-2.3.2.tar.gz -C src
tar -xf downloads/LetsMove-70c5772.tar.gz -C src
tar -xf downloads/Sparkle-1.27.3.tar.xz -C Frameworks ./Sparkle.framework
tar -xOf downloads/Sparkle-1.27.3.tar.xz ./LICENSE > ThirdPartyNotices/Sparkle.txt
cp src/flac-1.5.0/COPYING.Xiph ThirdPartyNotices/FLAC.txt
cp src/taglib-2.3.2/COPYING.MPL ThirdPartyNotices/TagLib-MPL.txt
cp src/taglib-2.3.2/AUTHORS ThirdPartyNotices/TagLib-authors.txt
cp src/taglib-2.3.2/3rdparty/utfcpp/LICENSE ThirdPartyNotices/utfcpp.txt

# Configure each slice separately so FLAC detects the appropriate CPU intrinsics.
for arch in arm64 x86_64; do
    for package in flac-1.5.0 taglib-2.3.2; do
        if [[ $package == flac-* ]]; then
            options=(-DBUILD_PROGRAMS=OFF -DBUILD_DOCS=OFF -DWITH_OGG=OFF)
        else
            options=(-DBUILD_BINDINGS=OFF)
        fi
        build="$deps/objects/$package-$arch"
        cmake -S "src/$package" -B "$build" -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_OSX_DEPLOYMENT_TARGET=12.0 \
            -DCMAKE_INSTALL_PREFIX="$deps/$arch" -DBUILD_SHARED_LIBS=OFF \
            -DBUILD_TESTING=OFF -DBUILD_EXAMPLES=OFF "${options[@]}"
        cmake --build "$build" --parallel "$(sysctl -n hw.activecpu)"
        cmake --install "$build"
    done
done
ditto arm64/include include
for lib in libFLAC.a libFLAC++.a libtag.a; do
    lipo -create "arm64/lib/$lib" "x86_64/lib/$lib" -output "lib/$lib"
done

xcodebuild -project "src/LetsMove-$letsmove/LetsMove.xcodeproj" -target LetsMove \
    -configuration Release ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    MACOSX_DEPLOYMENT_TARGET=12.0 CODE_SIGN_IDENTITY=- \
    CONFIGURATION_BUILD_DIR="$deps/Frameworks" OBJROOT="$deps/objects/LetsMove" build

for framework in LetsMove Sparkle; do
    for arch in arm64 x86_64; do
        lipo "Frameworks/$framework.framework/$framework" -verify_arch "$arch"
    done
done
