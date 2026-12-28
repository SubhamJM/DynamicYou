# Pixiv gallery

Run `bash ~/.config/quickshell/scripts/setup-pixiv.sh` once after installation.
Press **Super + Shift + P**, search for **Pixiv** in the launcher or run `qs ipc call notch switchMode pixiv`.

Discover starts with recent scenery illustrations. Search by tag, artwork ID, Pixiv
artwork URL or @ followed by a numeric artist ID. Click an artist in the
preview to browse their work. Wide is the default. Choose All to include
portraits. Desktop requires at least the current monitor resolution.
Click the period in Ranking to cycle daily, weekly and monthly.
Only general-audience static illustrations are supported.

Open a picture and hold Space for a desktop preview. Release to return to the
same spot, or click Preview and use Escape to leave. The list button beside
Preview adds or removes a comparison. Use the arrow keys or wheel to compare
across Pixiv and Wallhaven. Enter opens the selected artwork in its gallery.
Delete removes it from the comparison list. Locking or reloading the shell
clears the list. Previewing never applies the wallpaper.

The heart toggles a local favorite. Saved uses
`$XDG_DATA_HOME/dynamic-you/pixiv/favorites.json`, defaulting to
`~/.local/share/dynamic-you/pixiv/favorites.json`.
The worker trims cached metadata and previews on browse to 256 MiB and
seven days under `$XDG_CACHE_HOME/dynamic-you/pixiv`.
The gallery keeps the current search, filters, page, scroll position, open
artwork, image number and up to 40 Back steps across restarts. Navigation
is stored locally in `$XDG_STATE_HOME/dynamic-you-pixiv.json` (default
`~/.local/state/dynamic-you-pixiv.json`). This includes search terms and artwork
IDs. Public pages resume from the bounded cache while available. Personal
feeds and Saved are read again and may change. Refresh requests fresh results.

Open an illustration to browse **More like this**. Scroll down through two
columns of up to 60 suggestions. Pixiv recommendations come first, followed
by matches from shared tags when the list is short. Both respect your size
and AI filters. Back restores the scroll position. The up arrow jumps to
the original artwork. Click the artwork for a larger view, a tag to search, or the artist
to browse their gallery. Left and Right switch pages within an illustration.
Back or Escape retraces visits. Close with × to resume the open work later.

Download saves the selected original to `~/Pictures/Wallpapers/pixiv-ID_pN.ext`.
Set wallpaper saves it there first and runs the existing wallpaper script.
Use works in accordance with the artist's permissions.

## Optional account

Personal feeds, private bookmarks and @name search use the unofficial PixivPy3
client. They require an existing valid Pixiv refresh token and an unlocked
Secret Service keyring. Use **Account → Connect feeds** to open Kitty.
Enter the token only at the hidden prompt. Never paste it into chat or QML.
Retry the personal tab after connecting. **Sign in on Pixiv** opens the
official Pixiv login page in the browser. That session stays in the browser.
Discovery, related artwork and local favorites work without an account.

To disconnect, run
`~/.local/share/dynamic-you/pixiv-env/bin/python ~/.config/quickshell/scripts/pixiv.py disconnect`.
This removes the local credential. Saved works and downloaded images are independent.

From the quickshell directory, run the offline checks with
`~/.local/share/dynamic-you/pixiv-env/bin/python -B -m unittest discover -s tests/pixiv`.
