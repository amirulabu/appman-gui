#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/icons
for icon in assets/papirus/*.svg; do
  rsvg-convert -w 160 -h 160 "$icon" -o "build/icons/$(basename "$icon" .svg).png"
done
if [[ ! -f build/wgpu/lib/libwgpu_native.so ]]; then
  curl -fLsS https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1/wgpu-linux-x86_64-release.zip -o build/wgpu.zip
  echo '95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a  build/wgpu.zip' | sha256sum -c -
  unzip -qo build/wgpu.zip 'include/*' 'lib/*.so' -d build/wgpu
fi
export BLOOD_CC="$PWD/tool/wgpu-clang"
blood pkg fetch
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cache=${BLOOD_PKG_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/blood/v1/pkgs}
mkdir "$work/app"
cp -r src "$work/app/"
sed 's/, source: .Blood//;s/, allow_callbacks: \[.*\]//' package.blood > "$work/app/package.blood"
echo 'Workspace { members: ["app", "pkg/*"] }' > "$work/workspace.blood"
mkdir "$work/pkg"
while read -r name hash; do
  cp -r "$cache/$hash" "$work/pkg/$name"
  sed -i '/test_deps:/d' "$work/pkg/$name/package.blood"
done < <(awk -F'"' '/name:/{name=$2} /hash:/{print name,substr($2,8)}' package.lock)
out="$PWD/build/appman_gui"
cd "$work"
blood build appman.main "$@" -o "$out"
