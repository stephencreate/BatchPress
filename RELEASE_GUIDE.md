# BatchPress - Release & Update Guide

> **Current release: 6.1** (as of this guide).

## One-time GitHub Setup

1. Go to https://github.com and create a free account
2. Create a new repository called `batchpress-releases` (set to Public)
3. Upload `appcast.xml` to the repository root

4. In `main.swift` and `appcast.xml`, replace:
   `YOUR_GITHUB_USERNAME` with your actual GitHub username

5. In `build.sh`, replace:
   `YOUR_GITHUB_USERNAME` with your actual GitHub username

---

## Releasing v5.0 (first release)

1. Build the app and DMG:
   ```
   cd ~/Downloads/Batchpress_App
   ./build.sh
   ```

2. Go to your GitHub repo > Releases > "Create a new release"
3. Tag: `v5.0`
4. Title: `BatchPress 5.0`
5. Upload: `BatchPress_v5.0.dmg`
6. Publish release

7. Update `appcast.xml` with the real download URL from GitHub
8. Commit and push `appcast.xml` to your repo

---

## Pushing a future update (e.g. v5.1)

1. Update version numbers:
   - In `main.swift`: change `let currentVersion = 500` to `510`
   - In `build.sh`: change `VERSION="5.0"` to `VERSION="5.1"`
   - In `build.sh` Info.plist: change `<string>500</string>` to `<string>510</string>`

2. Build: `./build.sh` — produces `BatchPress_v5.1.dmg`

3. On GitHub, create a new Release tagged `v5.1`, upload the DMG

4. In `appcast.xml`, add a new `<item>` block at the top (above the v5.0 item):
   ```xml
   <item>
       <title>BatchPress 5.1</title>
       <pubDate>Wed, 01 Jan 2027 12:00:00 +0000</pubDate>
       <sparkle:version>510</sparkle:version>
       <sparkle:shortVersionString>5.1</sparkle:shortVersionString>
       <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
       <description><![CDATA[
           <h3>What's new in 5.1</h3>
           <ul><li>Your update notes here</li></ul>
       ]]></description>
       <enclosure
           url="https://github.com/YOUR_GITHUB_USERNAME/batchpress-releases/releases/download/v5.1/BatchPress_v5.1.dmg"
           sparkle:version="510"
           sparkle:shortVersionString="5.1"
           type="application/octet-stream"
       />
   </item>
   ```

5. Commit and push `appcast.xml`

Every user's BatchPress will silently check on next launch and prompt them to download.

---

## How users receive the update

- BatchPress checks the appcast 2 seconds after launch (silently)
- If a newer version exists, an alert appears:
  "BatchPress 5.1 is Available — Download Update / Later"
- Clicking Download Update opens the GitHub release page
- They download the new DMG, drag-replace the app
- Their licence key is preserved automatically

Users can also manually check: **Help > Check for Updates...**

---

## File checklist for each release

- [ ] `BatchPress_vX.X.dmg` — uploaded to GitHub Releases
- [ ] `appcast.xml` — updated and pushed to GitHub repo
- [ ] Version numbers updated in `main.swift` and `build.sh`
