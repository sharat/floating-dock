# Signing releases

Until this is set up, releases are signed ad hoc and macOS stops them on first launch. Signing with a
Developer ID and having Apple notarise the app removes that. The release workflow already does both once
it finds the secrets below.

You need the [Apple Developer Program](https://developer.apple.com/programs/), which costs US$99 a year.

## 1. Get the certificate

1. In Xcode, open **Settings › Accounts**, choose your team, then **Manage Certificates**.
2. Click **+** and choose **Developer ID Application**. Only the team's Account Holder can.
3. In Keychain Access, find it under **My Certificates**, right-click and export it as a `.p12` with a
   strong password.

## 2. Get a notarising key

In [App Store Connect](https://appstoreconnect.apple.com/access/integrations/api), open **Users and
Access › Integrations** and create a team key with the **Developer** role. Download the `.p8` (you only
get one chance) and note the **Key ID** and **Issuer ID**.

## 3. Give them to GitHub

They go in the repository's `release` environment, so only the release workflow can read them:

```sh
base64 -i certificate.p12 | gh secret set MACOS_CERTIFICATE --env release
gh secret set MACOS_CERTIFICATE_PASSWORD --env release
gh secret set NOTARY_KEY --env release < AuthKey_XXXXXXXXXX.p8
gh secret set NOTARY_KEY_ID --env release
gh secret set NOTARY_ISSUER_ID --env release
```

Then delete the `.p12` and `.p8`, or keep them in a password manager. Never commit them. In the
repository's settings, limit the `release` environment to tags matching `v*`.

## 4. Release and check

Push a tag as usual. On the downloaded `.dmg`:

```sh
spctl --assess --type open --context context:primary-signature --verbose Floating-Dock-*.dmg
```

It should say `accepted` and `source=Notarized Developer ID`. Then remove the Open Anyway steps from the
README and website.

## On your own Mac

```sh
CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./scripts/package.sh
```
