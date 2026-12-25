# TestFlight and App Store

Runs on a Mac, not in CI. Nothing secret is in this repo: credentials are in `~/.emberkiln.env` (mode 600), or in
the file that `EMBERKILN_ENV` names.

## Once

1. Create the credentials file with these, one `NAME=value` per line, then `chmod 600` it:

   | Name | What |
   |---|---|
   | `DEVELOPMENT_TEAM` | Apple team ID |
   | `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_PATH` | App Store Connect API key, with the App Manager role |
   | `SIGNING_KEYCHAIN`, `SIGNING_KEYCHAIN_PASSWORD_PATH` | The keychain that holds the Apple Distribution certificate |

   The certificate's App Store Connect ID goes in `~/.appstoreconnect/signing/distribution.id`.
2. Run `python3 scripts/signing-setup.py`. It registers the bundle ID and installs a signing profile.
   Run it again each year, when the profile expires.
3. Create the app in [App Store Connect](https://appstoreconnect.apple.com/apps) by hand, as Apple's API can't:
   Apps → + → New App.

   | Field | Value |
   |---|---|
   | Platform | iOS |
   | Name | Emberkiln |
   | Primary language | English (U.S.) |
   | Bundle ID | `tools.prathamesh.emberkiln` |
   | SKU | `emberkiln-ios` |
   | User access | Full access |

4. In the app's TestFlight tab, create an internal testing group, turn on automatic distribution and add yourself.
   Internal builds need no review by Apple.

## Each build

```sh
scripts/release.sh
```

`--dry-run` builds and checks without signing. `--no-upload` stops once the app is signed. The build number is the
number of commits on `main`, so each commit can be uploaded once. For the same commit again, set a higher
`BUILD_NUMBER`.

Apple usually needs a few minutes to process a build. `python3 scripts/testflight-status.py` shows how the latest
builds are doing. Update `Config/WhatToTest.txt` before uploading: once the build is in the list, `--notes` puts it
in TestFlight.

## Before the App Store

- App Privacy: **Data Not Collected**. It matches `Emberkiln/PrivacyInfo.xcprivacy`.
- Export compliance is answered in the app's Info.plist: the app uses no encryption.
