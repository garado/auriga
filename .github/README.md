# Auriga

My personal Nix configuration.

## Hosts

| Machine | Name | Purpose |
| -------------------- | ---------- | --------------------------------------- |
| Framework 13 | astarion | Daily driver |
| Lenovo Ideapad Flex 5 | gethsemane | Home server (former daily driver) |
| Raspberry Pi 4B | hellene | Server for offsite backups |
| Surface Go 2 | archaea  | Travel laptop/tablet |

## Structure

```
.
├── hosts/     # configs for each machine
├── modules/   # configs for each feature
└── devshell/  # development shells
```

This config follows the [dendritic pattern](https://github.com/Doc-Steve/dendritic-design-with-flake-parts).

Neat things about my config structure:
- **Modules are autodiscovered.** With `import-tree`, every Nix file in `modules/` and `hosts/` is autodiscovered, so I almost never have to manually import anything.
- **Feature-oriented modules.** In my old setup, if I wanted to set up some feature that had a NixOS config and a Home Manager config, the two halves lived in separate files. Now they're combined in a single file, so everything about a feature - the system-level service, the user-level program config, any relevant packages, etc. - all live in a single file (or directory).
- **Modular host configs.** Because of the above, adding a feature to a host is as simple as adding one line to the host's import list.
- **Work configs are kept private.** At work I use nixpkgs and home-manager. I want to keep their configs here, but also keep them private. git-crypt encrypts those files so I can do both.
