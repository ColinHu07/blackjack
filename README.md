# Blackjack Display Coach

Native Swift/SwiftUI iPhone prototype for Meta Ray-Ban Display glasses. It takes two frames from the glasses camera, sends each to Gemini 3.5 Flash for conservative card recognition, calculates basic strategy locally, and shows the recommendation on both the iPhone and glasses.

Use this only for practice or a consented private table. Cameras and real-time electronic assistance are commonly prohibited during casino play; venue rules and local law take precedence.

## What is implemented

- iOS 17+ SwiftUI companion app and ready-to-open Xcode project.
- Meta Wearables Device Access Toolkit (DAT) 0.8.0 camera and Display integration.
- Display-glasses registration, permission, connection, scanning, result, and retry flows.
- Gemini `gemini-3.5-flash` image input with JSON-schema output.
- Two-frame agreement and per-card confidence checks before advice appears.
- No attempt to infer a face-down dealer hole card.
- Local, deterministic 4–8 deck strategy for S17/H17, DAS/no-DAS, and late surrender.
- Small Node server that keeps the Gemini API key off the iPhone and requests `store: false`.

## Architecture

```text
Meta glasses camera
        │ DAT raw video stream
        ▼
Swift iPhone app ── two JPEG frames ──► private Node endpoint ──► Gemini 3.5 Flash
        │                                      │
        │◄──────── structured visible cards ───┘
        │
        ├── local basic-strategy engine
        └── SwiftUI phone UI + native glasses Display UI
```

Gemini only recognizes visible cards. The iPhone app makes the blackjack decision, using the dealer's original exposed upcard.

## Prerequisites

- A Mac with full Xcode 16 or newer.
- An iPhone running iOS 17 or newer.
- Meta Ray-Ban Display glasses, the Meta AI iPhone app, and the DAT glasses app.
- Meta AI Developer Mode enabled for local testing, or credentials from the Wearables Developer Center.
- Node.js 20.6 or newer.
- A Gemini API key from Google AI Studio.

Meta DAT is currently a developer preview. Physical-device availability and distribution are subject to Meta's current developer terms and release channels.

## 1. Start the recognition server

```bash
cd server
cp .env.example .env
```

Edit `server/.env`:

```dotenv
GEMINI_API_KEY=your_key
GEMINI_MODEL=gemini-3.5-flash
BLACKJACK_SHARED_TOKEN=use-a-long-random-value
PORT=8787
```

Then run:

```bash
npm test
npm start
```

Check `http://localhost:8787/health`. The server accepts a raw JPEG at `POST /api/recognize`, sets `store: false` on the Gemini interaction, and does not write images to disk.

An iPhone cannot use the Mac's `127.0.0.1`. For on-device testing, expose the server through a private HTTPS development tunnel or deploy it behind HTTPS. The shared token is prototype protection; add real authentication, device attestation, rate limiting, and secret rotation before public deployment.

## 2. Configure and run the iPhone app

1. Open `BlackjackDisplayCoach.xcodeproj` in Xcode.
2. Select the **BlackjackDisplayCoach** target, then **Signing & Capabilities**. Choose your Apple developer team and change the example bundle identifier.
3. Under the target's **Build Settings**, set these user-defined values:
   - `BLACKJACK_API_URL`: your private HTTPS server base URL, without `/api/recognize`.
   - `BLACKJACK_API_TOKEN`: the same value as `BLACKJACK_SHARED_TOKEN`.
   - `META_APP_ID`: `0` for Meta Developer Mode, otherwise your Wearables Developer Center app ID.
   - `CLIENT_TOKEN`: `0` for Developer Mode, otherwise your Meta client token.
4. Let Xcode resolve the official `meta-wearables-dat-ios` Swift package at version 0.8.0.
5. Run the app on the iPhone. The glasses camera and Display APIs require real compatible hardware; the normal iOS Simulator cannot provide them.
6. Tap **Register Meta AI**, complete the Meta AI handoff, then tap **Start glasses** and grant camera permission.
7. Center one player hand near the bottom of view and the dealer upcard near the top, then tap **Scan table** on the phone or glasses.

`Config/BuildSettings.xcconfig.example` is a reference for the four build-setting values. The project already contains safe development placeholders, so do not ship without replacing them.

## Strategy assumptions

The engine is total-dependent basic strategy for a 4–8 deck shoe, dealer peek, and doubling on any initial two cards. The iPhone UI exposes the rule changes that affect the bundled table:

- dealer stands on soft 17 (S17) or hits soft 17 (H17);
- double after split (DAS);
- late surrender.

It does not support single/double-deck composition-dependent changes, European no-hole-card rules, Spanish 21, Free Bet, side bets, insurance, card counting, or deviations based on remaining cards. If the table differs, the recommendation is not guaranteed to be optimal.

The table follows the [Wizard of Odds 4–8 deck reference](https://wizardofodds.com/games/blackjack/strategy/4-decks/).

## Tests

From the project root:

```bash
# Portable Swift strategy, decoding, and confidence checks
swift run BlackjackCoreChecks

# Server contract and Gemini request tests
npm --prefix server test
```

To compile the iOS app itself, use full Xcode:

```bash
xcodebuild \
  -project BlackjackDisplayCoach.xcodeproj \
  -scheme BlackjackDisplayCoach \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

## Prototype limits

- Gemini 3.5 Flash does not provide a Live API, so the app submits two still frames instead of maintaining a model video stream.
- First-person card placement can be ambiguous at a crowded table. The app rejects low-confidence or disagreeing frames; it does not guess.
- The camera LED and Meta permission flows remain active and must not be bypassed.
- Card recognition still needs calibration against real glasses footage, lighting, table layouts, and exact device firmware.
- Rules are selected manually; the camera does not identify table rules.
