#!/bin/bash
# Builds, signs and uploads the app to TestFlight. See RELEASE.md.
#
#   scripts/release.sh             build, sign and upload
#   scripts/release.sh --no-upload stop once the signed app is ready
#   scripts/release.sh --dry-run   build and check only: no signing, no account needed
#
# The build number is the number of commits on main. To upload the same commit again, set BUILD_NUMBER higher.
# Credentials come from ~/.emberkiln.env (or the file named in EMBERKILN_ENV). Their values are never printed.
set -euo pipefail
cd "$(dirname "$0")/.."
MODE=${1:-}
case $MODE in "" | --no-upload | --dry-run) ;; *) echo "release: unknown option $MODE" >&2; exit 1 ;; esac
OUT=build/release
ARCHIVE=$OUT/Emberkiln.xcarchive
APP=$ARCHIVE/Products/Applications/Emberkiln.app
BUILD_NUMBER=${BUILD_NUMBER:-$(git rev-list --count HEAD)}
rm -rf "$OUT"
mkdir -p "$OUT"
xcodegen generate --quiet

if [[ $MODE == --dry-run ]]; then
    SIGNING=(CODE_SIGNING_ALLOWED=NO)
else
    [[ -z $(git status --porcelain) ]] || { echo "release: commit your changes first" >&2; exit 1; }
    [[ $(git branch --show-current) == main ]] || { echo "release: switch to main first" >&2; exit 1; }
    ENV_FILE=${EMBERKILN_ENV:-$HOME/.emberkiln.env}
    [[ -f $ENV_FILE ]] || { echo "release: $ENV_FILE is missing (see RELEASE.md)" >&2; exit 1; }
    set -a
    # shellcheck disable=SC1090
    source "$ENV_FILE"
    set +a
    for name in DEVELOPMENT_TEAM ASC_KEY_ID ASC_ISSUER_ID SIGNING_KEYCHAIN SIGNING_KEYCHAIN_PASSWORD_PATH; do
        [[ -n ${!name:-} ]] || { echo "release: $name is missing from $ENV_FILE" >&2; exit 1; }
    done
    security unlock-keychain -p "$(cat "$SIGNING_KEYCHAIN_PASSWORD_PATH")" "$SIGNING_KEYCHAIN"
    # EK_PROFILE is set for the target in project.yml.
    # shellcheck disable=SC2016
    SIGNING=(CODE_SIGN_STYLE=Manual "DEVELOPMENT_TEAM=$DEVELOPMENT_TEAM" "CODE_SIGN_IDENTITY=Apple Distribution"
        'PROVISIONING_PROFILE_SPECIFIER=$(EK_PROFILE)' "OTHER_CODE_SIGN_FLAGS=--keychain $SIGNING_KEYCHAIN")
fi

xcodebuild -project Emberkiln.xcodeproj -scheme Emberkiln -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath build/release-cache -archivePath "$ARCHIVE" \
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER" "${SIGNING[@]}" -quiet archive

# What Apple's upload checks would otherwise reject.
value() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Info.plist"; }
[[ $(value "$APP" ITSAppUsesNonExemptEncryption) == false ]] || { echo "release: export compliance isn't answered" >&2; exit 1; }
[[ -f $APP/PrivacyInfo.xcprivacy ]] || { echo "release: no privacy manifest in the app" >&2; exit 1; }
echo "release: built $(value "$APP" CFBundleIdentifier) $(value "$APP" CFBundleShortVersionString) ($(value "$APP" CFBundleVersion))"
if [[ $MODE == --dry-run ]]; then exit 0; fi

(umask 077; sed "s/TEAM_ID_PLACEHOLDER/$DEVELOPMENT_TEAM/" Config/ExportOptions.plist > "$OUT/ExportOptions.plist")
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OUT/ExportOptions.plist" \
    -exportPath "$OUT/export" -quiet
IPA=$(ls "$OUT"/export/*.ipa)
codesign --verify --deep --strict "$APP"
echo "release: signed $IPA ($(du -h "$IPA" | cut -f1))"
if [[ $MODE == --no-upload ]]; then exit 0; fi

LOG=$OUT/upload.log
# altool can print "ERROR:" lines for uploads that worked, so only its verdict counts.
(umask 077; xcrun altool --upload-app -f "$IPA" -t ios --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" > "$LOG" 2>&1) || true
if ! grep -q "UPLOAD SUCCEEDED" "$LOG"; then
    grep -viE "issuer|apikey" "$LOG" >&2 || true
    echo "release: the upload failed" >&2
    exit 1
fi
echo "release: uploaded build $BUILD_NUMBER. It shows up in TestFlight once Apple has processed it."
