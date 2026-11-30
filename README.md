# Pay Tracker (iOS)

SwiftUI app. Enter clock-in/out for up to two shifts per day (Mon-Sat); it works out regular, 1.5x and Monday double-time pay plus estimated taxes.

**Previous week snapshots:** When the week is done, use “Save week snapshot” (or “Save & start next week”) so you can open **Previous weeks** later and verify hours / pay against your actual paycheck. Snapshots freeze the times, rates, and totals used at save time.

## Get the .ipa (no Mac needed)
1. Create a new GitHub repo and push everything in this folder to it.
2. Open the repo's Actions tab. The "Build IPA" workflow runs on push (or run it by hand with "Run workflow").
3. When it finishes, download the `PayTracker-ipa` artifact and unzip it to get `PayTracker.ipa`.
4. Sideload it with AltStore or Sideloadly using your Apple ID. It is unsigned, and they sign it for you.

## Notes
- Requires iOS 17 or later.
- Free Apple IDs expire sideloaded apps after 7 days; AltStore can refresh them.
- Rules are in `PayTracker/Models.swift` (`compute`) if you need to change them.
