#!/bin/zsh
# Fabrique TableauDeBord.ipa, non signé : SideStore le signe à l'installation.
set -e
cd "${0:A:h}"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
xcodebuild -project TableauDeBord.xcodeproj -scheme TableauDeBord -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$T/dd" CODE_SIGNING_ALLOWED=NO build > "$T/log" 2>&1 \
  || { grep "error:" "$T/log"; exit 1; }
mkdir "$T/Payload"
cp -R "$T/dd/Build/Products/Release-iphoneos/TableauDeBord.app" "$T/Payload/"
rm -f TableauDeBord.ipa
(cd "$T" && zip -qry app.ipa Payload)
mv "$T/app.ipa" TableauDeBord.ipa
echo "Prêt : $PWD/TableauDeBord.ipa"
