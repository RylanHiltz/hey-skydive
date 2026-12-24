#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="Hey Skydive.app"
mkdir -p .build/modules
identity="-"
if [[ -f .signing-identity ]]; then
    identity=$(cat .signing-identity)
    [[ $identity =~ ^[[:xdigit:]]{40}$ ]] || { echo "Invalid signing certificate fingerprint." >&2; exit 1; }
elif [[ -e "$app" ]] && ! codesign -dv "$app" 2>&1 | grep -q 'Signature=adhoc'; then
    echo 'Refusing to replace a certificate-signed app with an ad-hoc build. Restore .signing-identity.' >&2
    exit 1
fi

# Only replace the app on a source or identity change. Never rewrite the
# running executable in place, or silently fall back to a different signer.
stamp=$( { shasum -a 256 Sources/*.swift Resources/Info.plist Scripts/build.sh; echo "$identity"; uname -m; swiftc --version; } | shasum -a 256 | cut -d ' ' -f1)
if [[ -f "$app/Contents/Resources/BuildID" && $(cat "$app/Contents/Resources/BuildID") == "$stamp" ]] &&
    codesign --verify --strict "$app" 2>/dev/null; then
    echo "Unchanged. Kept existing signed application."
    exit 0
fi
stage=$(mktemp -d .build/stage.XXXXXXXX)
target="$stage/$app"
mkdir -p "$target/Contents/MacOS" "$target/Contents/Resources"
swiftc -O -whole-module-optimization -target "$(uname -m)-apple-macos14.0" \
    -module-cache-path .build/modules Sources/*.swift -o "$target/Contents/MacOS/HeySkydive"
cp Resources/Info.plist "$target/Contents/"
echo "$stamp" > "$target/Contents/Resources/BuildID"
codesign --force --timestamp=none --sign "$identity" "$target"
codesign --verify --strict "$target"
if [[ "$identity" != "-" ]]; then
    codesign --verify -R="identifier \"local.rylan.HeySkydive\" and certificate leaf = H\"$identity\"" "$target"
fi
if [[ -e "$app" ]]; then
    if [[ "$identity" != "-" ]] && ! codesign -dv "$app" 2>&1 | grep -q 'Signature=adhoc'; then
        prior=$(codesign -dr - "$app" 2>&1 | sed -n 's/^designated => //p')
        [[ -n "$prior" ]] && codesign --verify -R="$prior" "$target" || {
            echo 'Signing identity changed. Original app left intact.' >&2
            exit 1
        }
    fi
    mv "$app" "$stage/previous"
fi
mv "$target" "$app" || { if [[ -d "$stage/previous" ]]; then mv "$stage/previous" "$app"; fi; exit 1; }
du -sh "$app"
