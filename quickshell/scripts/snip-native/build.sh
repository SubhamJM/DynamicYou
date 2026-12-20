#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
base="${XDG_CACHE_HOME:-$HOME/.cache}/dynamic-you/snip"
mkdir -p -m 700 "$base/engine"
moc="$(pkg-config --variable=libexecdir Qt6Core)/moc"
stamp="$(pkg-config --modversion Qt6Quick) $(sha256sum *.cpp *.hpp *.in build.sh | sha256sum)"
if [[ -f $base/engine/libsnip.so && -f $base/Native.qml && -f $base/version && $(cat "$base/version") == "$stamp" ]]; then exit 0; fi
tmp=$(mktemp -d "$base/build.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
read -ra flags <<< "$(pkg-config --cflags Qt6Quick)"
for name in annotationcanvas annotationdocument; do
    "$moc" "${flags[@]}" "$name.hpp" -o "$tmp/moc_$name.cpp"
done
"$moc" "${flags[@]}" bridge.cpp -o "$tmp/bridge.moc"
c++ -std=c++20 -O2 -fPIC -shared -I. -I"$tmp" "${flags[@]}" *.cpp "$tmp"/*.cpp $(pkg-config --libs Qt6Quick) -o "$tmp/libsnip.so"
printf 'module DynamicYou.Snip\nplugin snip\n' > "$tmp/qmldir"
mv "$tmp/libsnip.so" "$tmp/qmldir" "$base/engine/"
cp Native.qml.in "$tmp/Native.qml"
mv "$tmp/Native.qml" "$base/"
echo "$stamp" > "$base/version"
