# Launch guide

**Status: Awaiting Approval.** The code, website, legal drafts and scripts are built. Nothing is published, signed or notarized, and none of the Swift changes have been compiled yet (see "Test first").

Plan: Option C. **$2.99 per month or $19 one time**, 14-day free trial, direct sales from your own website (not the Mac App Store).

## Next actions

1. **Compile and test.** On your Mac run `./build.sh --install`. Fix any build error, then test the checks listed under "Test first".
2. **Pick your details.** Domain, support email, legal name, country.
3. **Create the store** (steps below) and copy the two checkout links.
4. **Fill in everything at once:**
   ```bash
   scripts/set-config.sh --domain YOURDOMAIN --email YOU@EXAMPLE.COM --name "Your Legal Name" --country "Your Country" \
     --monthly "CHECKOUT_LINK_1" --lifetime "CHECKOUT_LINK_2" --download "https://YOURDOMAIN/downloads/MelcolmAIO-2.70.zip"
   ```
5. **Build a release:** `scripts/release.sh "What's new in one sentence"` makes `dist/MelcolmAIO-2.70.zip`.
6. **Publish the `docs/` folder** (Cloudflare Pages, Netlify or GitHub Pages all work for a static site) and upload the zip to the download link.
7. **Check legal pages**, then delete the yellow draft box on each. Run `scripts/check-launch.sh` until it says Ready.
8. **Run the 10-user test** (below).

## Create the store (Lemon Squeezy)

The app checks keys with Lemon Squeezy's public License API, so no secret key is stored in the app.

1. Make a Lemon Squeezy account and a store. Confirm they accept sellers from your country and check the current fees (small sales carry a fixed fee per sale).
2. Create product 1: **Monthly**, subscription, $2.99 per month. Turn on **license keys**, activation limit **3**, and make the key **expire when the subscription ends**.
3. Create product 2: **Lifetime**, one-time, $19. Turn on **license keys**, activation limit **3**, no expiry.
4. Copy each product's checkout link into `set-config.sh`.
5. Buy your own product once with a test card in test mode, then paste the key into the app (Settings, General, About, License).

If you pick another seller (for example Gumroad or Paddle), only `Licensing.swift` changes. Paddle has no license-key API of its own, so check that before choosing it.

## Test first

- The trial starts on first launch and the License window shows the days left.
- After the trial (set `LaunchConfig.trialDays = 0` to try), clicking the arrow opens the License window instead of the panel.
- A real key activates, shows "Licensed", and survives quitting and reopening. "Reset all settings" does not remove it.
- With Wi-Fi off, a licensed Mac still works. A cancelled monthly key stops working after the next check.
- Settings, General, About: Check for updates shows "up to date", and after you set `build` in `docs/latest.json` above your build, it offers the download.

## Decisions for you

- **Your public GitHub repository is MIT licensed.** Anyone can read the code and build the app for free. Many indie apps sell convenience (signed build, updates, support) and accept this. If you want to stop it, make the repository private. The WhichSpace credit must stay in the app either way.
- **Lifetime means updates for this major version.** I wrote that on the website. Change the wording if you want updates forever.
- **After the trial the bar will not open** until a key is activated. Set `LaunchConfig.enforce = false` to turn that off.
- **Update checks only open the download page.** True in-place updates need Sparkle, and Sparkle works best once the app is signed.

## Signing and notarizing (skipped for now)

Not done, as you asked. Until then other Macs show an "unidentified developer" warning, and the website's FAQ explains the right-click Open step. When ready:

1. Join the Apple Developer Program (about $99 per year).
2. Make a "Developer ID Application" certificate in your Apple account.
3. `xcrun notarytool store-credentials melcolm-notary` once.
4. Run `DEV_ID_APP="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=melcolm-notary scripts/release.sh "Notes"`.
5. Delete the "unidentified developer" FAQ item.

## What was added

| File | Purpose |
| --- | --- |
| `Sources/MelcolmAIO/Licensing.swift` | Trial, license key activation, License window |
| `Sources/MelcolmAIO/Updater.swift` | Daily update check |
| `Sources/MelcolmAIO/App.swift`, `IslandView.swift`, `UpdateLog.swift` | Hooks, Settings rows, version 2.70 notes |
| `THIRD_PARTY_NOTICES.md`, `build.sh` | Credits, copied into the app |
| `docs/` | Website, download page, legal drafts, update feed |
| `scripts/` | `set-config.sh`, `check-launch.sh`, `release.sh` |

## 10-user test

Goal: at least 6 of 10 still use it after a week, and at least 3 say they would pay.

1. Pick 10 people with a Mac on macOS 14 or newer. Message them yourself.
2. Send the build and the download page link. Tell them about the right-click Open step and the permissions.
3. Day 1: ask them to switch Spaces, start a timer and snap two windows. Note what confused them.
4. Day 7: ask what they use most, what broke, and would they pay. Show five people $2.99 per month and five people $19 once.
5. Fix the top three problems, then open sales.
