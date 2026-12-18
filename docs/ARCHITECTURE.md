# How Refrain is built

Refrain is plain SwiftUI and AppKit, with two small C files for the audio thread. It has no dependencies and no Xcode project: `build.sh` compiles `Sources/` with `swiftc`.

Choosing how a line of lyrics looks is the job of the **Director**: it reads each line's mood, meaning and speed, and picks the type, layout, camera and animation. Everything else feeds it or draws what it decides.

| File | Holds |
| --- | --- |
| App.swift | start-up and the bird menu |
| Island.swift | window, notch size, hover, banners |
| Views.swift, Tabs.swift | everything you see |
| Music.swift, NowPlaying.swift | players, browsers, artwork, lyrics |
| Sound.swift, EQ.c | per-app equaliser |
| Motion.swift, Meter.c | sound levels, moving shapes, roaming lyrics |
| Words.swift, CoverColors.swift | kinetic typography for the lyrics, colours from the cover |
| Director.swift | chooses the typeface, layout, camera and word animation of every line from its mood, meaning and speed |
| Moments.swift | the cover inside the letters, the big moment, remembered choruses, shared words, held notes, duets and the ending |
| Posters.swift | flat graphic scenes: bars, bricks, split screen, waves, giant letters, rings and frames |
| Looks.swift | film subtitles over the cover, torn paper strips, old television |
| Acts.swift | trails, glow, drops, cracks and the other things words do |
| Pictures.swift | small flat pictures that replace a letter, and words that act out their meaning |
| Echoes.swift | background vocals, the lyrics in brackets, behind the words |
| Structure.swift | finds the chorus, and notices when the drums stop and come back |
| Shapes.swift | the same parts with flat shapes, for when motion is turned off |
| Airy.swift | the pale look with one small scene per line, used in verses |
| Title.swift | the title of the song in big rows, at the start |
| Neon.swift | the equalizer at the top and bottom of the screen for parts without singing |
| Turbulence.swift | bends the background of Words like moving water |
| Moods.swift | reads the feeling of each part and paints its background |
| Extras.swift | weather, Focus, coding assistants |
| LockScreen.swift | lock screen card, rounded corners |
| Power.swift | batteries and the shelf |
| Welcome.swift | the first-run welcome tab |
| Updates.swift | new versions, from GitHub releases or from the files next to the app |

## Parts that a macOS update could break

Browser playback (MediaRemote), the lock screen card (SkyLight), the Focus file and the session logs are not official interfaces. If one stops working, only that feature goes quiet.

## Releases

Push a tag such as `v2.1`. `.github/workflows/release.yml` sets the version, builds `Refrain.zip` on a macOS runner and attaches it to a GitHub release. Downloaded copies check the latest release, verify the download (same bundle ID, expected version, valid signature) and swap themselves in.
