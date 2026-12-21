# Pixlpal for Mac

A small menu bar app that shows what your Mac is playing on a Pixlpal L2. It works with the Pixlpal's **Now
Playing** app, the same app that shows what an iPhone plays.

- It reads **Apple Music** and **Spotify**: the title, artist, album, progress and the Mac's volume. The Pixlpal finds
  the album cover itself.
- The Pixlpal's knob controls the Mac: click to play or pause, double click for next, triple click for previous, and
  turn it for the Mac's volume.
- When an iPhone and the Mac both play, the Pixlpal shows the one that started last.
- It works over your home Wi-Fi. No account is needed and nothing goes to the internet.

## Use

1. Open **Now Playing** on the Pixlpal.
2. Click the Pixlpal icon in the Mac's menu bar, then **Pair with …**.
3. The Pixlpal shows a 6-digit code. Type it on the Mac.
4. The first time it reads Music or Spotify, macOS asks for permission to control it. Click **Allow**. To change this
   later, go to System Settings > Privacy & Security > Automation.

Turn on **Open at Login** so it starts with the Mac. It only works while Now Playing is open on the Pixlpal, and stays
idle otherwise.

To unpair, use **Forget** in the menu, or **Forget Paired Macs** in the Pixlpal phone app (Now Playing).

## How it talks to the Pixlpal

While Now Playing is open, the Pixlpal advertises `_pixlpal-np._tcp` with Bonjour and answers HTTP on port 8790. The
API is documented in the firmware, in `App_Meterbit_Now_Playing/include/nwp_Mac.h`:

| Call | What it does |
|---|---|
| `GET /np/info` | Returns the Pixlpal's name and ID. |
| `POST /np/pair` `{"name"}` | The Pixlpal shows a code. Returns a pairing ID. |
| `POST /np/pair/confirm` `{"pairing", "code"}` | Returns a key (32 characters). Three wrong codes end the pairing. |
| `POST /np/state`, with `Authorization: Bearer <key>` | Sent twice a second with what is playing. The reply holds the knob's commands. |

The key is kept in the Mac's login keychain. The Pixlpal stores only its SHA-256 and keeps up to 4 Macs. Traffic is
plain HTTP on the home network, like the local link of Send to Pixlpal.

## Build

Requirements: macOS 13 or later to run it, and Xcode's command line tools to build it.

```sh
./build-app.sh                       # build/Pixlpal.app, signed ad hoc (runs on this Mac only)
```

To build a copy for other Macs, sign it with a Developer ID and have Apple notarise it:

```sh
SIGN_IDENTITY="Developer ID Application: <name> (<team>)" ./build-app.sh
ditto -c -k --keepParent build/Pixlpal.app build/Pixlpal.zip
xcrun notarytool submit build/Pixlpal.zip --keychain-profile <profile> --wait
xcrun stapler staple build/Pixlpal.app
```

## Licence

Pixlpal for Mac is free software under the GNU Lesser General Public License, version 3. See [LICENSE.md](LICENSE.md),
[COPYING.LESSER](COPYING.LESSER) and [COPYING](COPYING).
