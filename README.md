# OTP Catcher

A native macOS menu bar app for Luis Cielak. It watches Gmail (and, optionally, macOS Messages) for one-time login/verification codes, copies the code to the clipboard, and posts a notification like **Hevy: 534339, copied** so you never have to flip to Mail to find it. Promo mail is classified separately: **Coupons** (e.g. Ridge `GIFT10`) show in the menu for click-to-copy, with no notification and no auto-copy.

Requires **macOS 13+**. Lives in the menu bar only — no Dock icon (`LSUIElement`).

## Privacy

- Gmail is **read-only** (`gmail.readonly`). The app never sends mail.
- Message bodies are processed **in memory on this Mac** and discarded. They are not written to disk, not logged, and not sent anywhere except the Google APIs needed to list/read your own recent mail.
- The menu stores only the last few **codes** and **coupons** (value, sender, timestamp, source; coupons also keep offer/expiry) in UserDefaults.
- OAuth client ID, client secret, and refresh token live in the **data-protection Keychain** (`com.luiscielak.otpcatcher`, access group under your Personal Team). They are read once at launch and cached in memory; the 12-second poll does not touch the Keychain.
- Seen Gmail/Messages identifiers (IDs only) are stored so the same mail is not announced twice.

## What you get

- Menu bar extra with the last ~5 **Codes** (sender, age, source). Click a row to copy. Codes older than ~15 minutes are dimmed.
- Automatic clipboard copy + notification on a new **login** code only.
- **Coupons** section: brand, code, offer (e.g. `10% off`) and expiry when parseable. Click to copy. No banner, no auto-copy. Kept ~30 days or until the stated expiry, up to ~20. Toggle in Settings.
- Optional auto-clear of the clipboard after 2 minutes if it still holds a login code.
- Optional launch at login.
- Optional SMS/iMessage watcher, off by default, behind Full Disk Access.

## Gmail API vs IMAP

This app uses the **Gmail API + OAuth**, not IMAP.

| | Gmail API (what we shipped) | IMAP + App Password |
|---|---|---|
| Access | `gmail.readonly` only | Full mailbox via IMAP |
| Secrets | OAuth refresh token in Keychain, revocable in Google Account | App password is a mailbox credential |
| Setup | Google Cloud OAuth client (one-time) | Enable 2FA, mint an app password |
| Filtering | Server-side `newer_than:1h` query (`m` in Gmail means months) | Client has to search IMAP |
| Google's stance | Supported for installed apps | App passwords are being restricted on some accounts |

IMAP would have been fewer Google Cloud clicks, but it is a broader credential and easier to leak. If Google ever makes the OAuth client painful, IMAP is the fallback — it is **not implemented** here on purpose.

## Build and run (on your Mac)

1. Install Xcode 15+ (macOS 13 SDK or newer).
2. Open `OTPCatcher.xcodeproj`.
3. Select the **OTPCatcher** scheme.
4. Signing & Capabilities: set **Team** to your Personal Team (Luis's Apple ID). Debug and Release both use **Apple Development** + Automatic signing — not “Sign to Run Locally” (`-`). Ad-hoc signing is what made the login-keychain password dialog return on every rebuild. Xcode fills in `DEVELOPMENT_TEAM` when you pick the team.
5. Quit any already-running OTP Catcher (menu bar → Quit, and stop the Xcode run). Product → Run (⌘R). A key icon appears in the menu bar. There is no Dock icon. The login-keychain password dialog should appear at most once (migration of old secrets). After that, Gmail should stay connected without reconnecting.
6. Click the key → **Settings…**
7. Allow notifications when macOS asks.

To keep it around: Product → Archive, or copy the built `OTPCatcher.app` from the Products group into `/Applications`.

Extractor unit tests (no Mac required):

```bash
swift test
```

CLI sanity check:

```bash
swift run otp-extract "Your Hevy verification code is 534339"
# prints 534339
```

## Google OAuth setup (do this once)

Use a **Desktop** OAuth client. The app speaks the installed-app loopback flow (`http://127.0.0.1:<port>/oauth/callback`) with PKCE.

1. Open [Google Cloud Console](https://console.cloud.google.com/) signed in as `luis.cielak@gmail.com`.
2. Create a project (name it `OTP Catcher` or similar).
3. **APIs & Services → Library** → enable **Gmail API**.
4. **APIs & Services → OAuth consent screen**
   - User type: **External**
   - App name: `OTP Catcher`
   - Support email: `luis.cielak@gmail.com`
   - Scopes: add `https://www.googleapis.com/auth/gmail.readonly` (readonly.gmail / Gmail API).
   - Test users: add `luis.cielak@gmail.com`. While the app is in **Testing**, only test users can connect. You do not need to publish it.
5. **APIs & Services → Credentials → Create credentials → OAuth client ID**
   - Application type: **Desktop app**
   - Name: `OTP Catcher Mac`
6. Download the JSON (or copy Client ID + Client secret).
7. In OTP Catcher Settings:
   - **Import client_secret.json…** or paste the ID and secret, then **Save client**.
   - **Connect Gmail**. Safari/Chrome opens a Google consent page.
   - Approve readonly access. The browser tab says you can close it; the menu bar status should read `Gmail: watching`.

If Google shows “this app isn’t verified”, that's expected for a private desktop client. Continue as the test user.

Revoke later: [Google Account → Third-party access](https://myaccount.google.com/permissions) plus **Disconnect** in Settings (drops the Keychain refresh token).

Polling: every **12 seconds**, query `newer_than:1h` plus OTP- or coupon-ish keywords (`m` in Gmail is months, not minutes). Social/forums categories are skipped. The first pass after launch records existing mail so hours-old login codes are not copied or listed; coupons in that 1-hour window still appear (they never notify). Messages from the last ~2 minutes are treated as live OTPs (so a code that arrived while you were opening the app is copied).

## Notifications

macOS will prompt on first launch. If it doesn't:

**System Settings → Notifications → OTP Catcher** → allow banners and sounds.

The banner title is `{sender}: {code}, copied`. Coupons never notify.

## Messages (SMS / iMessage)

Feasible, but Apple does not offer a public API. The app reads `~/Library/Messages/chat.db` **read-only** when you turn the toggle on.

1. Settings → enable **Watch macOS Messages for codes**.
2. **System Settings → Privacy & Security → Full Disk Access**.
3. Click **+**, add `OTPCatcher.app` (the one you are actually running — if you launch from Xcode, add that Xcode-built app in `DerivedData`, or copy the app to `/Applications` and add that).
4. Quit OTP Catcher completely and reopen it.

Without Full Disk Access the menu shows `Messages: needs Full Disk Access` and Gmail still works.

Limitations:

- iMessage/SMS must be received on this Mac (Messages in iCloud / Text Message Forwarding).
- Some newer Messages rows store the body only in an attributed blob; the app scrapes printable text from that blob. If a specific SMS never triggers, the body may be missing from `chat.db`.
- Group chats and your own outbound messages are ignored.

## Launch at login

Settings → **Launch OTP Catcher at login**. This uses `SMAppService` (macOS 13+).

It is much more reliable if:

- The app lives in `/Applications`
- It is signed with your Apple ID team in Xcode (not ad-hoc)

If register fails, the error string is shown in Settings. You can also add it manually: **System Settings → General → Login Items**.

## Code extraction

The extractor is a pure Swift module (`OTPExtractor`) with no AppKit, so it is unit-tested on Linux with `swift test`.

**Codes (OTP)** — 4–8 digit codes and mixed alphanumeric tokens (e.g. `7K2M9P`) near phrases like **verification / OTP / passcode / one-time / security code / login / enter the following code**. Pure letter tokens (`GOOGLE`, `REVIEWS`) are never codes. Calendar years (`2026`) are rejected unless the mail is clearly a verification message. Promo copy (`use code`, `% off`, coupon, gift) without a strong OTP phrase is not filed as a login code.

Google's `G-123456` form is supported; the clipboard gets `123456`. Hyphenated or spaced OTPs (`582-910`, `5 3 4 3 3 9`) are compacted. A short SMS that is *only* a 4–8 digit code is accepted even without extra wording.

Sender names come from the Gmail **From** display name or domain, not from words in the body.

**Coupons** — mixed alphanumeric tokens (must include a digit) near **promo code / coupon / use code / discount code / % off / gift**. Example: Ridge `Use code GIFT10` → Coupons list, offer `10% off` when stated. Still rejects `GOOGLE`, `REVIEWS`, and `2026`.

```bash
swift run otp-extract "Use code GIFT10 for 10% off"
# prints GIFT10  (10% off)
```

## Repository layout

```
Package.swift                 Swift package (extractor + tests + otp-extract CLI)
Sources/OTPExtractor          Pure extraction logic
Sources/OTPCatcherCore        CapturedCode, CodeStore, Gmail query helper
Sources/otp-extract           echo 'your code is 123456' | swift run otp-extract
Tests/OTPExtractorTests       Realistic mail/SMS samples + false positives
Apps/OTPCatcher               macOS menu bar app (SwiftUI MenuBarExtra)
OTPCatcher.xcodeproj          Open this on a Mac
```

## What was verified vs what you must test on the Mac

This repo was assembled on a Linux cloud VM. macOS GUI apps cannot run here.

**Verified on Linux (once the Swift toolchain is present):**

- `swift test` — extractor + `CodeStore` against realistic Hevy/Google/GitHub/Instagram/Amazon/Apple/SMS samples, false positives (`GOOGLE` / `REVIEWS` / `2026`), and coupon classification (`GIFT10` is a coupon, not an OTP).
- `swift run otp-extract` on a sample sentence.

**You must verify on your Mac:**

- Xcode build & run of `OTPCatcher.xcodeproj`
- Menu bar extra, no Dock icon
- Notification permission prompt
- Google OAuth loopback + Gmail poll with a real code to `luis.cielak@gmail.com`
- Clipboard copy and the 2-minute auto-clear
- Messages watcher after Full Disk Access, using Text Message Forwarding
- Launch at login after copying the app to `/Applications`

## Troubleshooting

- **Gmail: Token request failed (401)** — client ID/secret mismatch, or the Desktop client was deleted. Recreate the OAuth client and import JSON again.
- **redirect_uri mismatch** — Desktop clients allow loopback; do not switch the client type to Web.
- **This app isn't verified** — expected. Use the test user `luis.cielak@gmail.com`.
- **No codes from Gmail** — confirm the mail is in the last hour and contains a login-code phrase. Promo mail shows under **Coupons**, not Codes. Social/forums categories are skipped. The poller skips mail it has already seen. Turn coupon capture off in Settings if you only want OTPs.
- **Messages needs Full Disk Access** — you granted FDA to a *different* binary than the one running (Xcode vs `/Applications`). Add the exact app you launch, then quit and reopen.
- **Launch at login does nothing** — put a signed build in `/Applications`.
- **Keychain password dialog (`com.luiscielak.otpcatcher`)** — caused by the old file-based login keychain plus ad-hoc signing. This build uses the data-protection keychain and in-memory token cache. After you rebuild with Personal Team:
  1. Quit every OTP Catcher instance (Xcode stop, menu bar Quit).
  2. Run the new build.
  3. You may see the login-keychain dialog **once** while the app copies existing secrets into the new store. Click **Allow**. After that it should not appear again, including across rebuilds with the same team.
  4. **You should not need to reconnect Gmail** if that one-time copy succeeds (status stays `Gmail: watching`). If it shows disconnected, click **Connect Gmail** once — client ID/secret in Settings are reused if they migrated.
  5. If the dialog still loops, Signing is still ad-hoc: Team must not be “None”, and identity must not be “Sign to Run Locally”.
- **Keychain errors / codesign failed on keychain-access-groups** — pick Personal Team so Xcode can stamp `$(AppIdentifierPrefix)`. Ad-hoc builds cannot use that entitlement.

## License

Personal utility for Luis Cielak. Not App Store ready (no sandbox — sandboxing would block `chat.db` even with Full Disk Access).
