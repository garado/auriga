# Backups

## Restoring backups from gethsemane

Backups run nightly on `gethsemane` via `services.restic.backups` (`modules/backup.nix`) to two backup repositories:
- `daily-cloud`: Backblaze B2
- `daily-blackreach`: local HDD

NixOS auto-generates a wrapper script per backup job with credentials already wired in: `restic-daily-cloud` and `restic-daily-blackreach`, available as root on `gethsemane`.

### List snapshots

```sh
sudo restic-daily-cloud snapshots
```

#### Browse snapshots interactively

This mounts the repo as a real filesystem so it can be browsed with `lf`.

```sh
mkdir -p /mnt/restic
sudo restic-daily-cloud mount /mnt/restic

# in another shell:
sudo lf /mnt/restic

# when done:
fusermount -u /mnt/restic
```

#### Restore a single file

```sh
sudo restic-daily-cloud dump latest /path/inside/repo > recovered-file
```

#### Restore a full snapshot to a directory

```sh
sudo restic-daily-cloud restore latest --target /path/to/restore-here
```
