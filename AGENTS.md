# AGENTS.md

## Layout

- `applications/` mirrors the reader's `/mnt/ext1/applications/`. The release zip is this folder plus `rclone` and `cacert.pem`.
- `applications/GDrive Sync.app`: launcher. Shows status or the last result, then starts `worker.sh` in the background.
- `applications/gdrive-sync/worker.sh`: Wi-Fi, file list, dry run, delete guard, sync with retries, library rescan.
- `applications/gdrive-sync/mkfilelist.awk`: selection rules (blacklist, EPUB over PDF).
- `tests/test_mkfilelist.sh`: the only automated test.
- `.github/workflows/release.yml`: on tag `vX.Y.Z`, tests with busybox awk, builds and publishes the zip.

## Constraints

- Target is PocketBook firmware: busybox `sh` and `awk`. POSIX only: no bash, no gawk extensions, `timeout -t N`.
- Reader storage is FAT32: no executable bit, limited file name characters (`FAT_ENC` in `worker.sh`).
- Device tools: `/ebrmain/bin/dialog` (exit code = button number), `/ebrmain/bin/netagent`, `/ebrmain/bin/scanner.app`.
- `--files-from` with `--delete-excluded` deletes everything not selected. Any change that can produce an empty or partial list must abort before the sync.
- Keep `--max-delete` out of the dry run, so the dry run counts every deletion.
- Never commit `rclone.conf` (OAuth token) or `sync.cfg`.

## Conventions

- Code, comments and docs in English. Messages shown on the reader are Polish without diacritics.
- Keep it small: shell plus awk, no new dependencies.
- Not testable off-device: dialogs, `netagent`, sleep. Say so when a change touches them.

## Check

```sh
sh tests/test_mkfilelist.sh
```
