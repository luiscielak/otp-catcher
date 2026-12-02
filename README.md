# OTP Catcher

A native macOS menu bar app. It watches Gmail (and, optionally, macOS Messages) for one-time login/verification codes, copies the code, and posts a notification like **Hevy: 534339, copied**. Promo mail is classified separately: **Coupons** (e.g. Ridge `GIFT10`) show in the menu for click-to-copy, with no notification and no auto-copy.

Requires **macOS 13+**. Lives in the menu bar only — no Dock icon (`LSUIElement`).

Public repo: [github.com/luiscielak/otp-catcher](https://github.com/luiscielak/otp-catcher)

## Clone, open, run

```bash
git clone https://github.com/luiscielak/otp-catcher.git
cd otp-catcher
open OTPCatcher.xcodeproj
```

Then, in Xcode:

1. Select the **OTPCatcher** scheme.
2. Signing & Capabilities: set **Team** to your Personal Team (Apple ID). Debug and Release both use **Apple Development** + Automatic signing — not “Sign to Run Locally” (`-`).
3. Product → Run (⌘R). A key icon appears in the menu bar. There is no Dock icon.
4. Click the key → **Settings…**
5. Import your local `client_secret.json` (see below) and **Connect Gmail**.
6. Allow notifications when macOS asks.

Later updates:

```bash
cd otp-catcher
git pull
# then Product → Run in Xcode
```

## Where to put `client_secret.json`

**Do not commit this file.** It is gitignored. Keep it outside the repo (or in a local path the app never writes into git):

- `~/Downloads/client_secret.json`, or
- `~/Desktop/client_secret.json`

Then in OTP Catcher **Settings → Import client_secret.json…** and choose that file. The app stores the client ID and secret in the data-protection Keychain, not in the project. Tokens never touch disk as source files.

If you paste the JSON into the repo folder by mistake, `.gitignore` already covers `client_secret.json` and `client_secret*.json`. Still: don’t commit it, and don’t paste client IDs/secrets into issues or the README.

## Privacy

- Gmail is **read-only** (`gmail.readonly`). The app never sends mail.
- Message bodies are processed **in memory on this Mac** and discarded. They are not written to disk, not logged, and not sent anywhere except the Google APIs needed to list/read your own recent mail.
- **Login codes stay in memory for 12 hours.** They are never written to UserDefaults, files, or logs. Restarting the app clears the Codes list.
- Coupons (code, sender, timestamp, source, offer/expiry) sit in UserDefaults for ~30 days.
- OAuth client ID, client secret, and refresh token live in the **data-protection Keychain** (`com.luiscielak.otpcatcher`, access group under your Personal Team). They are read once at launch and cached in memory; the 12-second poll does not touch the Keychain.
- Seen Gmail/Messages identifiers (IDs only) are stored so the same mail is not announced twice.

## What you get

- Menu bar extra with the last ~5 **Codes** (sender, age, source). Click a row to copy. Codes older than ~15 minutes are dimmed.
- Automatic clipboard copy + notification on a new **login** code only.
- **Global shortcut** (default **⌃⌥V**, customizable in Preferences) types the latest unexpired code into the focused field. This uses **Accessibility**. Copy-from-menu still works with no extra permission.
- **Floating pill** when a new code arrives, near the focused field (or the mouse / top-right). Click Fill or Copy. Auto-dismisses; **Esc** dismisses.
- **Hide from screen capture** (on by default): the pill uses `sharingType = .none`. The Codes list shows `Copy code · sender` instead of digits; clicking still copies. Coupon codes stay visible.
- **Coupons** section: brand, code, offer (e.g. `10% off`) and expiry when parseable. Click to copy. No banner, no auto-copy. Kept ~30 days or until the stated expiry, up to ~20. Toggle in Settings.
- Optional auto-clear of the clipboard after 2 minutes if it still holds a login code.
- Optional launch at login.
- Optional SMS/iMessage watcher, off by default, behind Full Disk Access.

## Permissions to grant

| Permission | When | How |
|---|---|---|
| **Notifications** | First launch | Allow the system prompt, or **System Settings → Notifications → OTP Catcher** |
| **Gmail OAuth (`gmail.readonly`)** | Settings → Connect Gmail | Google consent in the browser. Only this Mac, read-only. |
| **Accessibility** | First Fill / ⌃⌥V | OTP Catcher shows an explanation, then opens **System Settings → Privacy & Security → Accessibility**. Enable OTP Catcher. Copying from the menu never needs this. |
| **Full Disk Access** | Optional Messages watcher | **System Settings → Privacy & Security → Full Disk Access** → add the exact `OTPCatcher.app` you run, then quit and reopen. |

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

## Google OAuth setup (do this once)

Use a **Desktop** OAuth client. The app speaks the installed-app loopback flow (`http://127.0.0.1:<port>/oauth/callback`) with PKCE.

1. Open [Google Cloud Console](https://console.cloud.google.com/) signed in as the Gmail account you want to watch.
2. Create a project (name it `OTP Catcher` or similar).
3. **APIs & Services → Library** → enable **Gmail API**.
4. **APIs & Services → OAuth consent screen**
   - User type: **External**
   - App name: `OTP Catcher`
   - Support email: your address
   - Scopes: add `https://www.googleapis.com/auth/gmail.readonly`.
   - Test users: add that same address. While the app is in **Testing**, only test users can connect. You do not need to publish it.
5. **APIs & Services → Credentials → Create credentials → OAuth client ID**
   - Application type: **Desktop app**
   - Name: `OTP Catcher Mac`
6. Download the JSON to `~/Downloads/client_secret.json` (keep it **out of this repo**).
7. In OTP Catcher Settings:
   - **Import client_secret.json…** or paste the ID and secret, then **Save client**.
   - **Connect Gmail**. Safari/Chrome opens a Google consent page.
   - Approve readonly access. The browser tab says you can close it; the menu bar status should read `Gmail: watching`.

If Google shows “this app isn’t verified”, that's expected for a private desktop client. Continue as the test user.

Revoke later: [Google Account → Third-party access](https://myaccount.google.com/permissions) plus **Disconnect** in Settings (drops the Keychain refresh token).

Polling: every **12 seconds**, query `newer_than:1h` plus OTP- or coupon-ish keywords (`m` in Gmail is months, not minutes). Social/forums categories are skipped. The first pass after launch records existing mail so hours-old login codes are not copied or listed; coupons in that 1-hour window still appear (they never notify). Messages from the last ~2 minutes are treated as live OTPs (so a code that arrived while you were opening the app is copied).

## Fill shortcut and Accessibility

Default shortcut: **Control-Option-V**. Change it in Settings. It always requires at least two modifiers including ⌘ or ⌃, so it will not steal a plain letter key.

The first time you press the shortcut (or click **Fill** on the pill) without Accessibility:

1. OTP Catcher explains that it needs the same Accessibility permission Raycast uses, only to type into the focused field.
2. Click **Open Settings** and enable OTP Catcher under Accessibility.
3. Press the shortcut again with a login field focused.

**Copy from the menu, Copy on the pill, and auto-clipboard still work with Accessibility off.**

### How to test the shortcut

1. Connect Gmail and wait for a real login code (or send yourself a verification mail).
2. Confirm the code appears under **Codes**.
3. Click a text field in Notes or Safari.
4. Press **⌃⌥V** (or your custom shortcut).
5. Expected: the latest unexpired code is pasted. If Accessibility is off, you get the explanation dialog instead of a silent failure.
6. Click a Codes row: it still copies with no permission prompt.

### How to test the pill

1. Keep Settings → **Show a floating pill when a new code arrives** on.
2. Focus a text field (or leave the pointer somewhere visible).
3. Trigger a live login code (new Gmail or Messages OTP).
4. Expected: a small HUD near the field, else near the mouse, else the top-right of the screen.
5. **Fill** types it (Accessibility). **Copy** copies it (no Accessibility). **Esc** dismisses. It also auto-dismisses after a few seconds.

### How to test screen-capture hiding

1. Leave **Hide codes from screen capture** on (default).
2. Trigger a code so the pill appears. Take a screenshot (⌘⇧4) of the pill: digits should be missing from the capture even though you can see them on screen.
3. Open the menu bar list: Codes rows show **Copy code · sender**, not the digits. Click still copies. Coupons still show `GIFT10` (etc.).
4. Toggle the setting off: digits return in the menu and the next pill can be captured.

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

The extractor is a pure Swift module (`OTPExtractor`) with no AppKit, so it is unit-tested with `swift test` (Linux or macOS).

**Codes (OTP)** — OpenOTP-style pipeline: HTML is parsed into blocks, only whole tokens are considered, claimers exclude URLs, IP/MAC addresses, dates, currency, phone numbers, order numbers, and years, then structural / lexical / shape scores decide. Shape alone never flags. A labeled fallback still covers Hevy “enter the following code”, Google `G-123456`, and bare SMS. Pure letter tokens (`GOOGLE`, `REVIEWS`) are never codes. Promo copy (`use code`, `% off`, coupon, gift) without a strong OTP phrase is not filed as a login code.

Google's `G-123456` form is supported; the clipboard gets `123456`. Hyphenated or spaced OTPs (`582-910`, `5 3 4 3 3 9`) are compacted.

Sender names come from the Gmail **From** display name or domain, not from words in the body.

**Coupons** — mixed alphanumeric tokens (must include a digit) near **promo code / coupon / use code / discount code / % off / gift**. Example: Ridge `Use code GIFT10` → Coupons list, offer `10% off` when stated. Still rejects `GOOGLE`, `REVIEWS`, and `2026`. Coupon classification is separate from the OTP pipeline.

```bash
swift test
swift run otp-extract "Your Hevy verification code is 534339"
# prints 534339
swift run otp-extract "Use code GIFT10 for 10% off"
# prints GIFT10  (10% off)
```

## Repository layout

```
Package.swift                 Swift package (extractor + tests + otp-extract CLI)
Sources/OTPExtractor          Pure extraction logic (including OTPv2, adapted from OpenOTP)
Sources/OTPCatcherCore        CapturedCode, CodeStore, Gmail query helper
Sources/otp-extract           echo 'your code is 123456' | swift run otp-extract
Tests/OTPExtractorTests       Realistic mail/SMS samples + false positives
Apps/OTPCatcher               macOS menu bar app (SwiftUI MenuBarExtra)
Apps/OTPCatcher/Fill          Shortcut, pill, Accessibility, capture hiding
OTPCatcher.xcodeproj          Open this on a Mac
LICENSE                       MIT
THIRD_PARTY_NOTICES           OpenOTP MIT credit
```

## What was verified vs what you must test on the Mac

Extractor tests run on Linux. The macOS GUI cannot run in this environment.

**Verified with `swift test` / `swift build` (package, not the .app):**

- Extractor + `CodeStore` against realistic Hevy/Google/GitHub/Instagram/Amazon/Apple/SMS samples
- False positives (`GOOGLE` / `REVIEWS` / `2026` / IPv6 / ISO dates / prices / phone numbers)
- Coupon classification (`GIFT10` is a coupon, not an OTP)
- 12-hour in-memory code TTL
- `swift run otp-extract` on a sample sentence

**You must verify on your Mac:**

- Xcode build & run of `OTPCatcher.xcodeproj` (macOS 13+ SDK)
- Menu bar extra, no Dock icon
- Notification permission prompt
- Google OAuth loopback + Gmail poll with a real code
- Clipboard copy and the 2-minute auto-clear
- Accessibility prompt, ⌃⌥V fill, floating pill, Esc dismiss
- Screen-capture hiding of the pill and Codes list
- Messages watcher after Full Disk Access
- Launch at login after copying the app to `/Applications`
- Keychain: at most one login-keychain dialog after a Personal Team signed build

## Troubleshooting

- **Gmail: Token request failed (401)** — client ID/secret mismatch, or the Desktop client was deleted. Recreate the OAuth client and import JSON again.
- **redirect_uri mismatch** — Desktop clients allow loopback; do not switch the client type to Web.
- **This app isn't verified** — expected. Add yourself as a test user.
- **No codes from Gmail** — confirm the mail is in the last hour and contains a login-code phrase. Promo mail shows under **Coupons**, not Codes. Social/forums categories are skipped. The poller skips mail it has already seen. Turn coupon capture off in Settings if you only want OTPs.
- **Messages needs Full Disk Access** — you granted FDA to a *different* binary than the one running (Xcode vs `/Applications`). Add the exact app you launch, then quit and reopen.
- **Shortcut does nothing** — grant Accessibility, confirm the shortcut in Settings, and make sure a code is still in the 12-hour in-memory list.
- **Launch at login does nothing** — put a signed build in `/Applications`.
- **Keychain password dialog (`com.luiscielak.otpcatcher`)** — caused by the old file-based login keychain plus ad-hoc signing. This build uses the data-protection keychain and in-memory token cache. After you rebuild with Personal Team:
  1. Quit every OTP Catcher instance (Xcode stop, menu bar Quit).
  2. Run the new build.
  3. You may see the login-keychain dialog **once** while the app copies existing secrets into the new store. Click **Allow**. After that it should not appear again, including across rebuilds with the same team.
  4. **You should not need to reconnect Gmail** if that one-time copy succeeds (status stays `Gmail: watching`). If it shows disconnected, click **Connect Gmail** once — client ID/secret in Settings are reused if they migrated.
  5. If the dialog still loops, Signing is still ad-hoc: Team must not be “None”, and identity must not be “Sign to Run Locally”.
- **Keychain errors / codesign failed on keychain-access-groups** — pick Personal Team so Xcode can stamp `$(AppIdentifierPrefix)`. Ad-hoc builds cannot use that entitlement.

## License

MIT. See [LICENSE](LICENSE). OpenOTP adaptations are credited in [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES).
