# pb-gdrive-sync

One-way sync of a Google Drive folder to a PocketBook reader, run from the reader's app menu. Built on rclone and the reader's busybox shell.

## Features

- Mirrors a Drive folder (with subfolders) to one folder on the reader. Files that are not selected are deleted from that folder.
- Blacklist in a Google Sheet: paste Drive links to files or folders, and they stay off the reader.
- When a book exists as PDF and EPUB in the same folder, only the EPUB goes to the reader.
- Safety limits: no changes when the file list or blacklist cannot be read, or when a sync would delete more than `MAX_DELETE` files.
- Runs in the background. Launch the app again to see progress ("Do pobrania: X z Y").
- Shows the last result and asks before a new sync. Detects an interrupted run.
- Survives sleep: up to 5 attempts, each one reconnects Wi-Fi and fetches only what is missing.
- Turns Wi-Fi on for the sync and off afterwards, also when the sync is stopped.
- Rescans the library after changes, no reboot needed.
- FAT-safe file names.

## Installation

1. Download `pb-gdrive-sync-vX.Y.Z.zip` from [Releases](../../releases). It contains the app, the rclone ARM binary and `cacert.pem`.
2. Connect the reader over USB. Extract the zip to the root of the reader's storage, so `applications/` merges with the existing folder.
3. Rename `applications/gdrive-sync/sync.cfg.example` to `sync.cfg` and set `REMOTE`, `LOCAL` and `BLACKLIST`.
4. On a computer, create a read-only rclone config:
   ```sh
   rclone config create gdrive drive scope=drive.readonly --config rclone.conf
   ```
   Copy `rclone.conf` to `applications/gdrive-sync/`. Keep the remote name `gdrive`, or change `REMOTE` and `BLACKLIST` to match.
5. In the Drive folder, create a Google Sheet `pocketbook_blacklist`. Put Drive links in any cell; other text is ignored.

Warning: `LOCAL` must be a folder used only by this app. Everything in it that is not on the list is deleted.

Update: extract a new release the same way. Your `sync.cfg` and `rclone.conf` are not in the zip, so they stay.

## Usage

1. Open **Applications → GDrive Sync** on the reader. The sync starts in the background.
2. Launch it again to see the status.
3. After it finishes, the reader shows the result. Details are in `applications/gdrive-sync/last-sync.log`.

Tip: connect the charger and set a longer auto-sleep time for the first, large sync.

## Configuration (`sync.cfg`)

| Key | Meaning |
|---|---|
| `REMOTE` | rclone path of the Drive folder |
| `LOCAL` | Target folder on the reader, under `/mnt/ext1` or `/mnt/ext2` |
| `BLACKLIST` | rclone path of the blacklist sheet, with `.csv` at the end |
| `MAX_DELETE` | Stop without changes when a sync would delete more files |
| `WIFI_OFF_AFTER` | `1`: turn Wi-Fi off after the sync, if the app turned it on |

## Development

```sh
sh tests/test_mkfilelist.sh                 # system awk
sh tests/test_mkfilelist.sh "busybox awk"   # same awk as the reader
```

Release: push a semver tag (`git tag v0.2.0 && git push origin v0.2.0`). The workflow tests, builds the zip and publishes the release.
