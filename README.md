<p align="center">
  <img src="assets/icon.png" width="128" alt="Refrain icon">
</p>

<h1 align="center">Refrain</h1>

<p align="center">
  <b>Lyrics that move, in your Mac's notch and on your lock screen.</b><br>
  A music player for the notch, with kinetic-typography lyrics that follow the mood of the song.
</p>

<p align="center">
  <a href="../../releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/starboy29/Refrain?color=ff7a59&label=release"></a>
  <img alt="macOS 14.2 or later" src="https://img.shields.io/badge/macOS-14.2%2B-16181d">
  <img alt="Swift, no dependencies" src="https://img.shields.io/badge/Swift-no%20dependencies-16181d">
  <a href="LICENSE"><img alt="MIT licence" src="https://img.shields.io/badge/licence-MIT-16181d"></a>
</p>

## Why Refrain

Most lyrics apps show a scrolling list. Refrain treats every line as a small piece of motion design. Verses stay calm and airy, choruses fill the screen, and words act out what they mean. All of it takes its colours from the album cover.

It also lives in the notch, where it controls your music, holds files, shows your equaliser and keeps an eye on your coding assistants.

## Lyrics that move

- **A director for every line.** Refrain reads the mood, meaning and speed of each line and chooses the typeface, layout, camera and animation. Scenes include a type wall, airy single-line scenes, flat posters, film subtitles over the cover, torn paper and an old TV.
- **Words act out their meaning.** Fire burns a word to coal, a storm flashes, a king is crowned, gold gleams, quiet words fade, wind blows them away. Heat haze, embers, stars, slow motion and more are built in.
- **Colours from the cover.** The palette comes from the album art and the mood of the part. If the cover is pale or grey, Refrain switches to vivid colours instead.
- **Background vocals stay in the background.** Lines in brackets sit behind the main lyrics, and duets get their own voices.
- **Calm songs stay calm.** The type reacts a little to drum hits and never to voices. Screen shake is small, and fast full-screen flashes are avoided.
- **No lyrics, no empty screen.** Instrumental parts show an equaliser along the top and bottom edges, and the song title comes back in giant type at the start.

## Three lock-screen looks

Lock your Mac while music plays and the screen becomes the player: cover, lyrics and controls, with the password box left clear.

| Look | What you get |
| --- | --- |
| **Cover** | the cover large, a blurred copy behind, clickable synced lyrics |
| **Stage** | the cover and lyrics, moving with the sound |
| **Words** | full kinetic typography, as described above |

## In the notch

Hover over the notch and it opens. The closed notch shows the cover and moving bars while music plays, and a terminal icon while a coding assistant works.

| Tab | What it does |
| --- | --- |
| **Music** | Spotify, Apple Music, and browsers or other players. Clickable synced lyrics, volume, shuffle and seeking |
| **Shelf** | drop files on the notch and drag them out later. It keeps links only, so the originals never move |
| **Equaliser** | five bands for each app |
| **Coding assistants** | shows whether Claude Code or Codex sessions are working, finished or waiting for you |
| **Welcome** | a short first-run setup |

The top right of the open notch also shows your Focus, the weather for a city you choose, headphone battery and Mac battery.

## Install

Requires **macOS 14.2 or later**. The downloads are built for Apple silicon. On a Mac without a notch, Refrain draws the same shape at the top centre of the screen.

1. Download `Refrain.zip` from the [latest release](../../releases/latest) and unzip it.
2. Move **Refrain** to your **Applications** folder, then open it.
3. Follow the welcome steps. Everything is optional.

**macOS says it can't verify the app.** Refrain isn't signed with a paid Apple Developer ID, so macOS asks once. Open **System Settings → Privacy & Security**, scroll to the message about Refrain and choose **Open Anyway**. Or run this once in Terminal:

```sh
xattr -dr com.apple.quarantine /Applications/Refrain.app
```

### Build from source

You need Xcode or its Command Line Tools.

```sh
git clone https://github.com/starboy29/Refrain.git
cd Refrain
bash build.sh && open Refrain.app
```

Afterwards, **Update Refrain** in the gear menu rebuilds and restarts it.

## Updates

Downloaded copies check GitHub every few hours. When a new version exists, an **Update** button appears in the notch. One click downloads it, checks it, and restarts Refrain. You can turn the check off in the gear menu.

## Permissions

Refrain works if you refuse any of these. Only the matching feature goes quiet.

| Permission | Used for |
| --- | --- |
| Automation | controlling Spotify and Apple Music |
| System Audio Recording | the equaliser, and moving the lock screen with the real sound. Nothing is recorded or stored |
| Full Disk Access | the Focus name only. It is a broad permission, so skip it if you don't need that |

## Privacy

Refrain has no account, no analytics and no tracking. It sends only these requests:

| Sent to | What | Why |
| --- | --- | --- |
| [lrclib.net](https://lrclib.net) | track title, artist, album and length | to find synced lyrics |
| [open-meteo.com](https://open-meteo.com) | the city you typed | weather. Nothing is sent unless you set a city |
| github.com | a request for the latest release | update check, downloaded copies only |

Coding-assistant session logs are read on your Mac and never leave it. Lyrics come from LRCLIB at the moment you play a song. Refrain doesn't ship or store them, and they belong to their rights holders.

## Troubleshooting

- **No lyrics.** Not every song has synced lyrics on LRCLIB. Refrain checks several versions and picks the one closest to the track length.
- **Two apps fight over the notch.** If you run another app that draws in the notch, quit it first, because both draw in the same place.
- **macOS asks for permission again after a rebuild.** Each build from source has a new signature. Downloaded releases keep theirs until you update.
- **Something stopped working after a macOS update.** Browser playback, the lock-screen card, Focus and session logs rely on interfaces that Apple doesn't document. If one breaks, only that feature goes quiet. Please [open an issue](../../issues) with your macOS version.

## Under the hood

SwiftUI and AppKit with two small C files for audio, no dependencies and no Xcode project. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how the lyrics director and the rest fit together.

## Credits and licence

Refrain is an independent project. It is not affiliated with Apple or Spotify, and those names belong to their owners. Synced lyrics are provided by [LRCLIB](https://lrclib.net) and weather by [Open-Meteo](https://open-meteo.com).

Released under the [MIT licence](LICENSE).
