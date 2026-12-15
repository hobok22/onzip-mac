#!/bin/bash
set -eu
P=${1:-/Library/Frameworks/Python.framework/Versions/3.13}
B=$(mktemp -d ./build.XXXXXX)
A=$B/OnZip.app
C=$A/Contents
R=$C/Resources/runtime
L=$R/lib/python3.13
mkdir -p "$C/MacOS" "$R/bin" "$L/lib-dynload"
cp Info.plist "$C"
cp convert.py Icon.icns LICENSE "$C/Resources"
cp "$P/Python" "$R"

cp "$P"/lib/python3.13/{*.py,LICENSE.txt} "$L/"
for d in encodings re zipfile zipfile/_path pathlib collections importlib urllib; do
 mkdir "$L/$d"
 cp "$P/lib/python3.13/$d/"*.py "$L/$d/"
done
for d in _sha1 _sha2 _sha3 _md5 _blake2 _struct _random _bisect math _posixsubprocess unicodedata zlib binascii _bz2 _lzma _opcode; do
 cp "$P/lib/python3.13/lib-dynload/$d."*.so "$L/lib-dynload/"
done
install_name_tool -id @executable_path/../Python "$R/Python"
for f in "$R/Python" "$L"/lib-dynload/*.so; do codesign -fs - "$f" 2>/dev/null; done
clang -arch arm64 -arch x86_64 -mmacosx-version-min=14.0 launcher.c "$R/Python" -o "$R/bin/python3.13"
codesign -fs - "$R/bin/python3.13"
for arch in arm64 x86_64; do
 swiftc -O -module-cache-path "$B/cache" -target "$arch-apple-macosx14.0" main.swift -o "$B/$arch"
done
lipo -create "$B/arm64" "$B/x86_64" -output "$C/MacOS/OnZip"
codesign -fs - "$A"
codesign --verify --deep --strict "$A"
"$R/bin/python3.13" -I -S -B test.py "$C/Resources/convert.py"
ln -s /Applications "$B/Applications"
mkdir "$B/image"
mv "$A" "$B/Applications" "$B/image/"
hdiutil create -volname OnZip -srcfolder "$B/image" -format UDZO "$B/OnZip.dmg"
