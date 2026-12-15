#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/ModuleCache
flags=(-swift-version 5 -target "$(uname -m)-apple-macosx14.0" -module-cache-path "$PWD/.build/ModuleCache" -O -whole-module-optimization -framework Carbon)
xcrun swift -module-cache-path "$PWD/.build/ModuleCache" Tools/GIFSamples.swift .build/GIFSamples
if [[ "$#" -eq 1 && "$1" == "test" ]]; then
  xcrun swiftc "${flags[@]}" -D CLIP_TEST Sources/*.swift Tests/*.swift -o .build/ClipTests
  .build/ClipTests
  exit
fi
xcrun swiftc "${flags[@]}" Sources/*.swift -o .build/Clip
mkdir -p .build/Clip.iconset
xcrun swift -module-cache-path "$PWD/.build/ModuleCache" Icon.swift .build/Clip.iconset
iconutil -c icns .build/Clip.iconset -o .build/Clip.icns
contents=Clip.app/Contents
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Info.plist "$contents/Info.plist"
cp .build/Clip.icns "$contents/Resources/Clip.icns"
cp Resources/Characters.tsv Resources/Unicode-License.txt Resources/Kaomojikan-License.txt "$contents/Resources/"
cp -R .build/GIFSamples "$contents/Resources/"
install -m 755 .build/Clip "$contents/MacOS/Clip"
plutil -lint "$contents/Info.plist"
codesign --force --sign - Clip.app
codesign --verify --strict --verbose=2 Clip.app
echo "Built $PWD/Clip.app"
