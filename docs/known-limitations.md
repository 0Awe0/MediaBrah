# Known limitations and follow-up work

## YouTube sign-in and bot checks

YouTube sometimes asks for a sign-in check ("confirm you're not a bot") before
it serves a video. MediaBrah does not sign in and does not store cookies, so
those requests fail. VPN and datacenter networks trigger it more often. The app
now says so instead of reporting a generic link error. Turn off the VPN, wait a
few minutes, then retry; if it persists, the network is flagged and a different
connection is needed.

YouTube also requires an external JavaScript runtime for newer player
challenges. The Windows package downloads QuickJS-NG with
`tool/fetch_engine.ps1`; Node.js 22 or newer is used when present. Older engine
folders without `qjs.exe` will keep working for many videos but may miss formats.
Re-run `fetch_engine.ps1` if downloads start failing after a YouTube change.

## Android YouTube audio fallback

Audio-only streams are tried first. If both bounded attempts fail, MediaBrah
downloads the smallest available muxed MP4 stream and extracts audio locally.
MP3 is encoded; compatible M4A audio is copied only when no bitrate is requested;
Original preserves the source
audio codec in a compatible audio container.

**Cost:** this fallback transfers video bytes that are discarded afterward.
The actual overhead depends on the selected stream size, plus bytes already
transferred by failed attempts. The temporary video also needs disk space
during extraction. Progress labels identify when this fallback is active.

### Follow-up: reduce fallback data usage

- Investigate a maintained Android yt-dlp integration with current YouTube
  challenge support, to restore reliable audio-only downloads.
- Surface the actual muxed stream size and expected additional data before
  fallback; consider a configurable fallback/data-budget preference.
- Measure audio-only versus muxed transfer sizes on real Android devices.
- Keep fallback optional if a reliable low-data alternative becomes available.

No fixed download-size estimate is guaranteed. Private, unavailable, or
restricted videos may still fail with either approach.

## Android video resolution and container

The Windows downloader uses yt-dlp and FFmpeg for resolution and container
presets. Android can combine separate MP4 video and AAC audio streams when
YouTube offers them, but it does not convert video to other containers. Audio
presets are converted locally with FFmpeg Kit, including MP3, M4A, AAC, OPUS,
WAV and FLAC.

Windows can download and convert videos, but the built-in player has no
Windows video backend in this release.

## Android playlist downloads

Playlist entries are queued as individual jobs so each tape gets independent
progress, retry handling and a reliable library import. This also avoids the
Android engine's single-video limitation.

## Subtitles, clips and the desktop deck

Wide library views show a selectable cassette preview beside the shelf. On
Windows, an embedded now-playing deck plays audio in the right-hand pane and
shares one player with the full-screen music player, so opening or closing the
full player does not restart or double the audio. Video still opens the full
player, and Android tablets keep the preview-only deck. The selected tape is
restored across restarts.

Windows downloads can embed English subtitles or save them as SRT sidecars
(when the source provides them). Android writes SRT sidecars beside the media
and the player loads the primary track automatically. Android subtitle fetching
supports YouTube, not direct media URLs. Embedding is not implemented. Missing
captions or caption-fetch failures do not fail the media download.

Both platforms accept a start/end clip for a single tape; playlists queue their
entries untrimmed. Windows asks yt-dlp to download only the section. Android
downloads the whole stream first and cuts it with FFmpeg Kit, re-encoding the
selected section so clip boundaries are exact. The full stream still consumes
data and trimming takes extra processing time. MP4 video cuts use MPEG-4 video
with AAC audio because the Android FFmpeg Kit audio build does not include
x264. A failed Android cut deletes the untrimmed result instead of silently
keeping the whole tape; pausing or stopping during the cut keeps the completed
untrimmed output. Subtitle cues are shifted and clipped to the requested
section. Native execution still needs device verification.

## Windows system media controls

Windows publishes the current tape to the System Media Transport Controls via a
small native bridge in the runner. The media flyout, hardware media keys and
the lock-screen style overlay can play, pause, stop, seek and skip within the
full player's queue. Metadata updates are cached so only the timeline is pushed
while a track plays. The controls are best-effort: an unavailable flyout never
interrupts playback.

A Windows runtime check confirmed the published title, artist, album and
30-second timeline, and verified that media-session pause, play and seek
commands reach the shared deck (the same event path used by the flyout and
hardware keys). A physical media-key press and the visual flyout were not
separately exercised.

## Private vault

Tapes flagged private are filtered out of the library shelf, search, downloads,
history, smart playlists and playlist views until the vault is unlocked. The
vault reuses the App lock PIN (and biometrics when the user enabled them) and
requires an app lock to be configured. It closes again when the app is
backgrounded or restarted.

This is a UI/index privacy feature, not encryption. Media files, thumbnails and
playlist references stay on disk in normal app storage and can still be found
with a file manager. A tape that is already playing continues to play if the
vault is locked. Use OS-level device encryption or a protected folder for
stronger guarantees.

The app lock and vault share a retry delay after repeated incorrect PINs.
Existing PINs are upgraded to PBKDF2-SHA256 on the next successful PIN entry.

## Verification

Brand icons are generated from the design SVG, including Android adaptive
safe-zone padding and a multi-resolution Windows ICO. Launcher masking, Windows
icon caching and tray appearance still need interactive device/desktop checks.

Windows Release packaging has been exercised end-to-end: runtime file hashes
were verified after extracting the ZIP and the extracted executable reached
input-idle without exiting. This is a launch smoke check, not interactive
playback/downloader verification. The portable testing package is unsigned.

The unsigned Windows installer was checked for per-user installation, installed
file hashes, Start menu shortcut, app startup and uninstall. Uninstall
preserved a test file in the app-data directory. Upgrade behavior and the
interactive installer screens still need manual verification.

Music keyboard widget tests cover shortcut dispatch, loading-state suppression,
text-field isolation and modal-dialog isolation. Keyboard seeking clamps to the
available duration. Physical keyboard/native audio interaction remains pending.

Smart mixtape playback has widget coverage for row/play-all navigation,
audio-only queue contents, video routing, play-history updates, vault relocking
and empty/video-only lists. Native audio/video playback still needs an
interactive check; routing tests do not exercise playback plugins.

Player preference persistence has tests for cross-instance restoration,
independent updates and malformed settings. Queue-order tests cover repeat and
shuffle decisions. Analysis, 10 targeted tests and Windows/Android debug builds
pass. Native playback across track boundaries and restoration of
video settings still need interactive testing.

The video keyboard accessibility update passes static analysis, two targeted
widget tests and Windows/Android debug builds. Tests cover focus retention,
single button activation, Tab reveal and modified-key handling. Native keyboard
navigation and screen-reader announcements still need interactive verification.

The Android subtitle/trim batch passes static analysis, 147 tests, and
Windows/Android debug builds. The Windows executable also passes a launch smoke
test. Clip parsing, SRT writing, cue slicing, caption selection and trim
arguments are covered by unit tests; fetching real captions and running the
Android cut still need device testing. Vault filtering and relock behavior are
covered by widget/state tests; entering a real PIN or biometric prompt still
needs an interactive check on Windows and Android.
Android runtime verification remains pending overall: no device is connected
and the available emulator cannot boot in this environment. The Windows SMTC
session check from the previous batch still stands; physical media keys and the
visual flyout still need a manual check.

Android audio conversion now stages and verifies output before replacing the
source, including same-format bitrate changes. Explicit M4A bitrate choices
re-encode compatible AAC rather than silently copying it. Failed conversions
retain the source and report failure instead of claiming format conversion
succeeded. These native FFmpeg paths still need device testing.

## Accessibility pass

Automated accessibility tests exercise the five app tabs in light, dark and
AMOLED themes, at normal and 2x text, plus the populated library (grid and
list), smart mixtapes, the mixtape shelf and detail screens, the create-mixtape
dialog and every accent preset. They enforce labelled tap targets, Android's
48 dp minimum and WCAG AA text contrast. The muted brown label colour was
darkened to 4.63:1 on beige, accent fills now pick cream or deep brown ink by
contrast, and the coral accent is deepened only as far as needed to keep pills
readable. Several icon buttons and popup menus gained labels.

These checks run on Flutter's semantics tree in a widget test, not on a device.
TalkBack/Narrator phrasing and focus order, OS-level text-size overrides, and
the players' full-screen layouts still need interactive verification. Large-text
layout is only guaranteed for the audited surfaces; uncommon combinations such
as long titles with 2x text remain untested.

## Android removable storage

Open **Settings → Download folder** with a writable SD card mounted, then
choose **SD card / removable storage**. Downloads and local imports go into
MediaBrah's app-specific folder on the card. Reinsert a disconnected card
before playing its tapes or retrying downloads, or choose a different folder
for new downloads. Changing folders does not move existing tapes. The library
scan can rediscover tapes in MediaBrah folders on mounted cards.

Android may remove app-specific files when MediaBrah is uninstalled. Shared
folders selected through Android's Storage Access Framework are still
unsupported. Native install, download, playback, and card removal/reinsertion
all need verification on a device with a physical SD card.

## Video quality

On Windows, resolution choices use the video heights reported by yt-dlp.
They are upper limits; if yt-dlp can no longer find a matching format, it
will fail instead of downloading above the limit. Playlist listings often
omit stream details, so those entries may only offer Best and Smallest.

For YouTube, Android can combine separate MP4 video and AAC audio streams
without re-encoding. The resolution list depends on streams the source
reports and may include HD, 4K, or 8K. 240p is also available where reported.
A fixed choice caps the download; Best prioritizes resolution and Smallest
considers both streams' sizes. High resolutions can require extra temporary
space and a device that can decode the source codec. Direct video links keep
the original quality. Android video container conversion is still unavailable,
and merged playback still needs device verification.

## Android background music

The audio service keeps the playback queue when the player screen is closed.
The player and Android media controls use the same shuffled order, and
**Queue → Shuffle all** starts another tape immediately. Closing the vault
removes queued private tapes; the tape already playing can continue.
Screen-off transitions, notification and Bluetooth skips, and behavior after
swiping the app away still need a real Android device check. The queue is in
memory and is not restored after the app process is terminated.

## Windows music queue

The full music player advances the queue and applies **Repeat Off**, **Repeat
All**, and **Repeat One**. With Shuffle on and Repeat Off, it plays one shuffled
pass and stops. The Now Playing bar can pause or resume the current tape and
reopen the queue; automatic queue advancement and repeat require the full
player to stay open on Windows.

The music player has persistent 0.5x to 2.0x playback speed presets and resumes
a tape from its saved library position when opened. While the full player is
open, position is saved every few seconds during playback and on pause, track
changes and leaving the player. A completed tape resets to the start, and
positions within two seconds of the end are treated as finished. Resume on
non-Windows desktop players and native Android playback still need runtime
verification.

## Local MP3 tags

MediaBrah reads embedded title, contributing artist, album artist, album,
year, genre, track, disc and composer tags. JPEG, PNG and WebP covers up to
8 MiB are cached in the app-data folder. **Library → Scan downloads folder**
also reads tags for MP3s already in the library. Their library IDs, favorites,
playlist membership and play history are retained.

Missing tags fall back to the original library title and artwork. The reader
does not rewrite MP3 tags. Android cover extraction still needs verification
on a physical device.

## Song lyrics

The music player reads `.lrc` sidecars and supported embedded MP3 lyrics.
Choose **Find song lyrics** when queuing a full audio download to look up
matching lyrics on LRCLIB and save them beside the file for offline use. For a
song already in the library, open **Lyrics → Find on LRCLIB**. The lookup sends
track name, artist, and any available album and duration; it does not send the
audio or the file path. Not every recording has a match. Downloaded source
captions are separate from song lyrics and can contain speech or auto-generated
text. Use **Lyrics → Show source subtitles** when both are present. The music
and video players recognize both plain and language-suffixed SRT or WebVTT
files beside the media. When Android cannot save a requested subtitle, the
download shows a notice and keeps the media.

## YouTube rate limits

MediaBrah starts one YouTube job at a time and spaces their starts. When
YouTube reports a rate limit, the queue waits for one minute before trying
again, then backs off to two and four minutes on repeated limits. Individual
tapes stop retrying after three automatic retries. Other download sources
can continue during the wait. YouTube controls when its limit lifts.

