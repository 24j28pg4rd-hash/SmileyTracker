# SmileyTracker (iOS)

A simple SwiftUI iOS app that displays a smiley face looking at you.
- On launch, it asks for front camera permission.
- If granted, it uses Apple's Vision framework (`VNDetectFaceRectanglesRequest`) on-device to detect your face and smoothly moves the pupils to follow you.
- If denied (or unavailable), the smiley stays centered and shows a button to open Settings.
- All face tracking runs locally on the device; no images or video are saved or sent anywhere.

## How to build the `.ipa`

Because compiling a real iOS `.ipa` requires macOS and Xcode's iOS SDK, you can build it in either of two ways:

### Option 1: Build with GitHub Actions (no Mac required)
1. Push this folder to a new GitHub repository.
2. Open the **Actions** tab and run **Build iOS IPA** (it also runs automatically on push to `main`).
3. Download the `SmileyTracker-ipa` artifact and unzip it to get `SmileyTracker.ipa`.
4. Sideload `SmileyTracker.ipa` onto your iPhone using Sideloadly, AltStore, or SideStore (which signs it with your Apple ID).

### Option 2: Build locally on a Mac
1. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
2. Inside this directory, run:
   ```bash
   xcodegen generate
   open SmileyTracker.xcodeproj
   ```
3. Select your signing team under **Signing & Capabilities**, choose your iPhone, and press Run (or Archive → Export `.ipa`).
