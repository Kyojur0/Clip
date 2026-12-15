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
# Resolve the same local certificate on every rebuild. Never silently downgrade
# an already certificate-signed installation to a per-build ad hoc signature.
identity="${CLIP_SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identity=$(security find-identity -p codesigning | awk -F'"' '$2 == "Clip Local Code Signing" {print $1}' | awk '{print $2}')
  if [[ "$identity" == *$'\n'* ]]; then
    echo "Multiple Clip identities found. Set CLIP_SIGN_IDENTITY to the desired fingerprint." >&2
    exit 1
  fi
  if [[ -z "$identity" ]]; then
    if [[ -d Clip.app ]] && codesign -dr - Clip.app 2>&1 | grep -q 'certificate'; then
      echo "Signing identity unavailable. Set CLIP_SIGN_IDENTITY before rebuilding." >&2
      exit 1
    fi
    identity=-
    echo "Using ad hoc signing. A rebuild may require new Accessibility approval." >&2
  fi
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
codesign --force --sign "$identity" Clip.app
codesign --verify --strict --verbose=2 Clip.app
echo "Built $PWD/Clip.app"
