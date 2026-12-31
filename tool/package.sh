#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -m) == x86_64 ]] || { echo 'This build targets x86_64 Linux.' >&2; exit 1; }
if [[ ${1:-} == --blood ]]; then
  tool/build-blood.sh --release
  root=build/Blood.AppDir
  mkdir -p "$root/usr/wgpu/lib"
  cp build/appman_gui "$root/usr/"
  cp -a build/icons "$root/usr/"
  mkdir -p "$root/usr/share"
  cp -a assets/papirus "$root/usr/share/"
  cp build/wgpu/lib/libwgpu_native.so "$root/usr/wgpu/lib/"
else
  flutter build linux --release
  root=build/AppMan.AppDir
  mkdir -p "$root/usr"
  cp -a build/linux/x64/release/bundle/. "$root/usr/"
fi
out=build/AppMan-GUI-x86_64.AppImage
runtime=build/runtime-x86_64
tool/bundle-appman.sh "$root/usr"
cat > "$root/AppRun" <<'RUN'
#!/bin/sh
base=$(dirname "$(readlink -f "$0")")
export APPMAN_BUNDLED="$base/usr/lib/appman-gui/appman"
exec "$base/usr/appman_gui" "$@"
RUN
chmod +x "$root/AppRun"
cat > "$root/io.github.appman_gui.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=AppMan GUI
Comment=Browse and manage AppImages
Exec=appman_gui
Icon=appman_gui
Terminal=false
Categories=System;PackageManager;
DESKTOP
rsvg-convert -w 256 -h 256 assets/icon.svg > "$root/appman_gui.png"
ln -sf appman_gui.png "$root/.DirIcon"
if [[ ! -f $runtime ]]; then
  curl -fsSL https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64 -o "$runtime"
fi
echo "617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46  $runtime" | sha256sum -c -
mksquashfs "$root" build/AppMan.squashfs -comp zstd -root-owned -noappend -no-progress
cat "$runtime" build/AppMan.squashfs > "$out.tmp"
chmod +x "$out.tmp"
mv -f "$out.tmp" "$out"
sha256sum "$out" > "$out.sha256"
