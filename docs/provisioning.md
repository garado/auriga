
# Provisioning

## Raspberry Pi 4B (Hellene)

This outlines my process for provisioning `hellene`, a Raspberry Pi 4B that does offsite backups, with a barebones baseline NixOS install.

> *References: [1](https://www.reddit.com/r/NixOS/comments/zezq4m/building_arm_packages_on_a_x86_machine_is/)*

Prerequisites:
- The build machine needs aarch64 QEMU emulation enabled so that it can cross-build an initial image for the Pi.
    - This is something like: `boot.binfmt.emulatedSystems = [ "aarch64-linux" ];`
    - See `[boot.binfmt.emulatedSystems](../hosts/astarion/default.nix)` on `astarion`.
- The build machine's user needs to be in `nix.settings.trusted-users` (see `modules/nix-settings.nix`) so the Nix daemon can use extra download cache that the `nixos-raspberrypi` flake provides.

1. **From the build machine, define a simple initial config** that allows logging in.

For Hellene's initial config, I set up ethernet+mdns and baked the build machine's pubkey into the image, so I could just plug it into ethernet and `ssh alexis@hellene.local`.

Original config: [74da9ac53f8b7c03ea49931496ade11dce97f44c](https://github.com/garado/auriga/blob/74da9ac53f8b7c03ea49931496ade11dce97f44c/hosts/hellene/default.nix)

2. **From the build machine, cross-build the image for the Raspberry Pi.**

`nix build .#nixosConfigurations.hellene.config.system.build.sdImage --accept-flake-config`

The resulting image will be in `//result/sd-image/` as a `.img.zst` file:

```
[dotfiles] ls -la result/sd-image/
total 1624088
dr-xr-xr-x 2 root root       4096 Dec 31  1969 .
dr-xr-xr-x 4 root root       4096 Dec 31  1969 ..
-r--r--r-- 2 root root 1663051346 Dec 31  1969 nixos-image-rpi4-uboot.img.zst
```

3. **From the build machine, decompress the resulting image, then flash it to a microSD card.**

Find the microSD with `lsblk`:

```
$ lsblk
NAME        MAJ:MIN RM   SIZE RO TYPE MOUNTPOINTS
sda           8:0    1  59.5G  0 disk              <- THIS ONE
└─sda1        8:1    1  59.5G  0 part 
nvme0n1     259:0    0 931.5G  0 disk 
├─nvme0n1p1 259:1    0   512M  0 part /boot
└─nvme0n1p2 259:2    0   931G  0 part /nix/store
                                      /
```

Replace `/dev/sdX` below with the actual microSD. (In this case: `/dev/sda`)

```
zstd -d result/sd-image/nixos-image-rpi4-uboot.img.zst -o hellene.img
sudo dd if=hellene.img of=/dev/sdX bs=4M status=progress conv=fsync
```

4. Plug in microSD card into the Pi.

5. Log in to the device.

`ssh alexis@hellene.local`

6. Beyond this step, follow everything in the "Setting up a new device" section below, but *stop* before rebuilding.

The Pi's compute is decent enough to handle rebuilds on its own (and most builds are cached anyways), so I like to ssh and build from there.

Remove these lines in the config to let the Pi build for itself:

```
# cross-compile for anything not already covered by nixos-raspberrypi's own cachix cache
nixpkgs.buildPlatform = "x86_64-linux";
```

Then rebuild.

## Setting up a new device
After the initial NixOS install, a few things need to be manually set up.

### Change the password

```sh
passwd
```

### Github setup

1. **Add new device's ssh key to Github.**

```sh
ssh-keygen  # if not already set up
cat ~/.ssh/id_ed25519.pub
```

2. Clone dotfiles.

```
mkdir -p ~/Github/dotfiles/
git clone git@github.com:garado/auriga.git ~/Github/dotfiles
```

### Tailscale

1. **Get the device's age public key.**

Run the following command on the new device to output its age key. Copy the result.

```sh
nix shell nixpkgs#ssh-to-age --command sh -c 'cat /etc/ssh/ssh_host_ed25519_key.pub | ssh-to-age'
```

2. **Register the new device's key in sops.**

On *another* machine that is already in the Tailnet, open `modules/sops/.sops.yaml`.

Add the new device's age key under `keys:`, and add it to all the necessary `key_groups`.

Then, re-encrypt secrets so the new device can access them:

```sh
sops --config modules/sops/.sops.yaml updatekeys modules/sops/secrets.yaml
```

Commit and push the updated `.sops.yaml` and `secrets.yaml`.

3. **Rebuild dotfiles on the new device.**

```
sudo nixos-rebuild switch --flake .#hellene
```

### git-crypt

1. scp the git-crypt key to new device
2. Run command to unlock git-crypt

```sh
nix shell nixpkgs#git-crypt --command git-crypt unlock ~/auriga-git-crypt.key
```

### Finally... rebuild

`sudo nixos-rebuild switch --flake .#hellene`

`sudo tailscale up` this will prompt you to open in browser; should work after that
