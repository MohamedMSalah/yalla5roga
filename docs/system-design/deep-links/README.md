# Invite and place links

Flutter handles these URLs in-app via `app_links`:

- Custom scheme: `yalla5roga://invite?invitationId={id}&groupId={groupId}`
- HTTPS invite: `https://yalla5roga.com/invite/{invitationId}?groupId={groupId}`
- HTTPS place: `https://yalla5roga.com/place/{placeId}`
- Custom-scheme place: `yalla5roga://place/{placeId}`

Share on Place Details sends the custom-scheme URL for the public branch.
The app opens that branch after sign-in if necessary. Messaging clients that
only linkify HTTPS text need a hosted, associated domain to open the app
from a tap.

HTTPS App Links / Universal Links only auto-open the app after you host the
verification files at the domain apex (and `www` if used):

| Platform | Path |
|----------|------|
| Android | `https://yalla5roga.com/.well-known/assetlinks.json` |
| iOS | `https://yalla5roga.com/.well-known/apple-app-site-association` (no `.json` extension; `application/json`) |

Templates live next to this README. Replace:

- Android `sha256_cert_fingerprints` with your upload/signing key SHA-256
- iOS `appID` team prefix (`TEAMID`) with your Apple Team ID and include `/place/*` in the hosted paths

Until those files are live, use the custom scheme for manual testing:

```text
adb shell am start -a android.intent.action.VIEW -d "yalla5roga://invite?invitationId=TEST&groupId=GROUP_UUID"
adb shell am start -a android.intent.action.VIEW -d "yalla5roga://place/PUBLIC_BRANCH_UUID"
xcrun simctl openurl booted "yalla5roga://invite?invitationId=TEST&groupId=GROUP_UUID"
```
