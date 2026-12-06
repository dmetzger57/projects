#!/bin/sh
# Builds a notarized installer package for the Mac app: dist/Proj-<version>.pkg, which installs on any Mac
# (macOS 15+) without Gatekeeper warnings. Requires the paid Apple Developer Program:
#   - "Developer ID Application" and "Developer ID Installer" certificates in your keychain
#     (Xcode → Settings → Accounts → Manage Certificates → +)
#   - notary credentials saved once under the keychain profile "proj-notary":
#       xcrun notarytool store-credentials proj-notary --apple-id <apple id> --team-id <team id>
#     (asks for an app-specific password: account.apple.com → Sign-In and Security)
#
#   sh ios/Mac/release_mac.sh        (or: make mac-release)
#
# Environment (optional): TEAM_ID (default: the Xcode project's), BUILD_NUMBER (default: date-based),
# NOTARY_PROFILE (default: proj-notary).
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$HERE/.." && pwd)
OUT="$HERE/build/mac-release"
PROFILE=${NOTARY_PROFILE:-proj-notary}
TEAM=${TEAM_ID:-$(sed -n 's/.*DEVELOPMENT_TEAM = \([A-Z0-9]*\);.*/\1/p' "$HERE/Proj.xcodeproj/project.pbxproj" | head -1)}
BUILD=${BUILD_NUMBER:-$(date +%Y%m%d.%H%M)}

# Fail early, before a long build, on anything missing.
ids=$(security find-identity -v -p basic 2>/dev/null)
echo "$ids" | grep -q '"Developer ID Application' || {
  echo "No 'Developer ID Application' certificate. Xcode → Settings → Accounts → Manage Certificates → + → Developer ID Application." >&2; exit 1; }
echo "$ids" | grep -q '"Developer ID Installer' || {
  echo "No 'Developer ID Installer' certificate. Xcode → Settings → Accounts → Manage Certificates → + → Developer ID Installer." >&2; exit 1; }
xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1 || {
  echo "No notary credentials under keychain profile '$PROFILE'. Run once:" >&2
  echo "  xcrun notarytool store-credentials $PROFILE --apple-id <your Apple ID> --team-id $TEAM" >&2; exit 1; }

echo "==> Archiving the Mac app, build $BUILD (team $TEAM)"
rm -rf "$OUT"
mkdir -p "$OUT"
xcodebuild -project "$HERE/Proj.xcodeproj" -scheme Proj -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$OUT/Proj.xcarchive" \
  CURRENT_PROJECT_VERSION="$BUILD" DEVELOPMENT_TEAM="$TEAM" ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
  -allowProvisioningUpdates archive -quiet

cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>developer-id</string>
	<key>destination</key><string>export</string>
	<key>teamID</key><string>$TEAM</string>
	<key>signingStyle</key><string>automatic</string>
</dict>
</plist>
EOF

echo "==> Signing with Developer ID"
# The export copies with /usr/bin/rsync (openrsync), which runs "rsync" from PATH as its other end;
# a Homebrew rsync found first rejects its options ("Copy failed"). Put the system tools first.
PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH xcodebuild -exportArchive -archivePath "$OUT/Proj.xcarchive" \
  -exportPath "$OUT/export" -exportOptionsPlist "$OUT/ExportOptions.plist" -allowProvisioningUpdates -quiet
APP="$OUT/export/Proj.app"
codesign -dvv "$APP" 2>&1 | grep -q 'Authority=Developer ID Application' || {
  echo "The exported app is not signed with Developer ID." >&2; exit 1; }

echo "==> Packaging"
sh "$HERE/Mac/make_pkg.sh" "$APP"
PKG="$REPO/dist/Proj-$(cat "$REPO/VERSION").pkg"
pkgutil --check-signature "$PKG" | grep -q 'Developer ID Installer' || {
  echo "$PKG is not signed with Developer ID Installer." >&2; exit 1; }

echo "==> Notarizing (usually a few minutes)"
if ! xcrun notarytool submit "$PKG" --keychain-profile "$PROFILE" --wait --output-format plist > "$OUT/notary.plist"; then
  cat "$OUT/notary.plist" >&2; exit 1; fi
status=$(/usr/libexec/PlistBuddy -c 'Print :status' "$OUT/notary.plist")
id=$(/usr/libexec/PlistBuddy -c 'Print :id' "$OUT/notary.plist")
if [ "$status" != Accepted ]; then
  echo "Notarization: $status. Apple's log:" >&2
  xcrun notarytool log "$id" --keychain-profile "$PROFILE" >&2; exit 1; fi

xcrun stapler staple -q "$PKG"
spctl --assess --type install "$PKG" && echo "Notarized and stapled: $PKG"
