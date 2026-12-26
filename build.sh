#!/bin/bash
# Builds QHold and signs it.
#
#     ./build.sh        installs it on this Mac, in /Applications
#     ./build.sh dmg    makes build/QHold.dmg, the disk image to give to others: drag, drop, done
#
# Signs with the first code-signing identity in the keychain and remembers it in .signing-identity,
# so that every build uses the same one. QHOLD_IDENTITY=<name or SHA-1> picks another.
set -euo pipefail
cd "$(dirname "$0")"

bundle_id=local.q-hold
installed=/Applications/QHold.app

fail() {
    printf '\n%s\n' "$*" >&2
    exit 1
}

case "$*" in
    "") dmg=false ;;
    dmg) dmg=true ;;
    *) fail "Run ./build.sh to install QHold on this Mac, or ./build.sh dmg to make a disk image for others." ;;
esac
again="./build.sh${*:+ $*}"

# 1. Tools

no_tools="QHold cannot be built: Apple's developer tools are missing or do not work.
Install the Command Line Tools with
    xcode-select --install
or install Xcode from the App Store and open it once. Then run this script again.
If macOS says that the tools are already installed, run this first:
    sudo xcode-select --reset"
xcode-select -p >/dev/null 2>&1 || fail "$no_tools"
sdk=$(xcrun --sdk macosx --show-sdk-version) || fail "$no_tools"
if [ "$(printf '27.3\n%s\n' "$sdk" | sort -V | head -1)" != 27.3 ]; then
    fail "QHold needs the macOS 27.3 SDK or later, and the selected tools have $sdk.
Update Xcode or the Command Line Tools (System Settings > General > Software Update)."
fi

# 2. Is there a place to install to?

if ! $dmg; then
    [ -w /Applications ] || fail "This account may not write to /Applications. Run the script from an administrator account."
    if [ -e "$installed/Contents" ]; then
        other=$(plutil -extract CFBundleIdentifier raw "$installed/Contents/Info.plist" 2>/dev/null || true)
        [ "$other" = "$bundle_id" ] || fail "$installed is a different app (${other:-no identifier}). Move it away first."
    fi
fi

# 3. Build and put the bundle together, outside this folder: iCloud can add attributes that codesign rejects.

# A disk image is for Macs with Apple silicon and with Intel, any other build for this Mac only.
set --
if $dmg; then set -- --arch arm64 --arch x86_64; fi
echo "Building QHold..."
# --quiet hides even the compiler's errors, so a build that fails is repeated without it.
swift build --quiet -c release --product QHold "$@" || swift build -c release --product QHold "$@"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$work/QHold.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -X Info.plist "$app/Contents/"
cp -X LICENSE Icon/Assets.car Icon/AppIcon.icns "$app/Contents/Resources/"
cp -X "$(swift build -c release "$@" --show-bin-path)/QHold" "$app/Contents/MacOS/"
# The debugging information holds the path of this folder, and with it the name of your account.
strip -S "$app/Contents/MacOS/QHold"

# 4. Sign

identity=${QHOLD_IDENTITY:-$(cat .signing-identity 2>/dev/null || true)}
if [ -z "$identity" ]; then
    # Self-signed certificates count too. macOS lists them as not trusted, but they work for this.
    identity=$(security find-identity -p codesigning | awk '
        !/^ *[0-9]+\) [0-9A-F]+ "/ || /EXPIRED|REVOKED/ { next }
        { rank = /"Apple Development:/ ? 1 : /"Developer ID Application:/ ? 2 : 3 }
        !best || rank < best { best = rank; hash = $2 }
        END { print hash }')
fi
identity=${identity:--}  # "-" is codesign's name for ad hoc
# The hardened runtime keeps other programs from loading code into QHold and using its permission.
codesign --force --options runtime --timestamp=none --sign "$identity" "$app" ||
    fail "Signing with \"$identity\" failed, so the script stops here.
- If macOS asked whether codesign may use the key: run this script again and choose Always Allow.
- If that certificate no longer exists: delete the file .signing-identity, and the script chooses again.
- To sign with another certificate: QHOLD_IDENTITY=\"its name\" $again
- To go on without one: QHOLD_IDENTITY=- $again"
[ "$identity" = - ] || printf '%s\n' "$identity" >.signing-identity

warn_if_ad_hoc() {
    [ "$identity" = - ] || return 0
    echo
    echo "WARNING: QHold is signed ad hoc, that is, without a signing certificate."
    echo "macOS then ties the permission to this exact build: after every change to QHold it"
    echo "has to be given again. README.md shows how to make a free certificate that avoids this."
}

# 5. Make a disk image

if $dmg; then
    disk="$work/disk"
    trap 'diskutil eject force "$disk" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
    # An empty disk, filled and then compressed. diskutil can also take a folder, but then it leaves .DS_Store out.
    diskutil image create blank --size 100m --volumeName QHold "$work/QHold.dmg" >/dev/null
    diskutil image attach --nobrowse --mountPoint "$disk" "$work/QHold.dmg" >/dev/null
    cp -R "$app" "$disk/"
    ln -s /Applications "$disk/Applications"
    mkdir "$disk/.background"
    swiftc -o "$work/background" installer/background.swift
    "$work/background" "$disk/.background/background.tiff"
    # What Finder remembers of a window: its size, the places of the icons and the picture behind them.
    # Finder looks for the picture by its name and the name of the disk, so both have to stay as they are.
    cp -X installer/DS_Store "$disk/.DS_Store"
    # The icon of the disk, and the mark that tells Finder to look for it.
    cp -X Icon/AppIcon.icns "$disk/.VolumeIcon.icns"
    xattr -wx com.apple.FinderInfo 0000000000000000040000000000000000000000000000000000000000000000 "$disk"
    # macOS can still be busy looking through the new files.
    for _ in {1..15}; do diskutil eject "$disk" >/dev/null 2>&1 && break; sleep 2; done
    [ ! -e "$disk/QHold.app" ] || fail "macOS does not let go of the new disk image. Run this script again."
    mkdir -p build
    rm -f build/QHold.dmg
    diskutil image create from --format ULFO "$work/QHold.dmg" build/QHold.dmg >/dev/null
    echo
    echo "Made build/QHold.dmg"
    warn_if_ad_hoc
    exit
fi

# 6. Install

# The permission belongs to the signature of the app that got it. Does this build still match the installed one?
requirement=$(codesign -d -r- "$installed" 2>/dev/null | sed -n 's/^\(# \)*designated => //p') || true
permission_kept=false
if codesign --verify -R="$requirement" "$app" 2>/dev/null; then permission_kept=true; fi

is_running() { pgrep -U "$UID" -f "^$installed/Contents/MacOS/QHold" >/dev/null; }
was_running=false
if is_running; then
    was_running=true
    pkill -U "$UID" -f "^$installed/Contents/MacOS/QHold" || true
    for _ in {1..25}; do is_running && sleep 0.2; done
    if is_running; then fail "QHold does not quit. Quit it from the menu bar, then run this script again."; fi
fi

cannot_install() {
    rmdir "$installed" 2>/dev/null || true  # Only goes if it is empty, as after a refused first install.
    if $was_running; then open "$installed" || true; fi
    fail "Could not put the new QHold into /Applications. What was there before is unchanged.
If macOS said that the terminal may not change apps, allow it in
System Settings > Privacy & Security > App Management and run this script again."
}

# Moving a folder happens completely or not at all. Only Contents changes places: when an app folder itself goes,
# macOS can take the app for uninstalled and forget what belongs to it, such as Launch at Login.
mkdir -p "$installed"
if [ -e "$installed/Contents" ]; then
    mv "$installed/Contents" "$work/old" || cannot_install
fi
if ! mv "$app/Contents" "$installed/Contents"; then
    mv "$work/old" "$installed/Contents" 2>/dev/null || true
    cannot_install
fi

echo
echo "Installed $installed"
warn_if_ad_hoc
if ! $permission_kept; then
    echo
    # The entry of another build stays on the list and blocks this one. QHold has quit by now, which matters:
    # taking the permission from a running copy can freeze the keyboard and the mouse.
    # Not if QHold.app was gone: then nothing shows whether the old permission still fits.
    if [ -e "$work/old" ] && tccutil reset All "$bundle_id" >/dev/null 2>&1; then
        echo "The permission of the earlier build does not count for this one, so it was removed."
        echo "QHold will ask for it again."
    else
        echo "If QHold had the permission before and gets none now, the entry of an earlier build blocks it."
        echo "Quit QHold, run"
        echo "    tccutil reset All $bundle_id"
        echo "and open QHold again."
    fi
fi
echo
if $was_running; then
    open "$installed"
    echo "QHold is running again."
else
    echo "Start it with:  open $installed"
fi
