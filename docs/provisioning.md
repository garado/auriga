
# Provisioning

## Raspberry Pi 4B (Hellene)

This outlines my process for setting up `hellene`, a Raspberry Pi 4B that does offsite backups.

It covers:
- Initial provisioning of NixOS
- Setting up Tailscale access

### Initial provisioning

> *References: [1](https://www.reddit.com/r/NixOS/comments/zezq4m/building_arm_packages_on_a_x86_machine_is/)*

Prerequisites:
- The build machine needs aarch64 QEMU emulation enabled so that it can cross-build an initial image for the Pi.
    - This is something like: `boot.binfmt.emulatedSystems = [ "aarch64-linux" ];`
    - See `[boot.binfmt.emulatedSystems](../hosts/astarion/default.nix)` on `astarion`.
- The build machine's user needs to be in `nix.settings.trusted-users` (see `modules/nix-settings.nix`) so the Nix daemon can use extra download cache that the `nixos-raspberrypi` flake provides.

1. **From the build machine, define a simple initial config** that allows logging in.

For Hellene's initial config, I set up ethernet+mdns and baked the build machine's pubkey into the image, so I could just.

Git hash for initial config: TODO

2. **From the build machine, cross-build the file for a Raspberry Pi 4B.**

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

Replace `/dev/sdX` below with the actual microSD. (In this case: `/dev/sda`.)

```
zstd -d result/sd-image/nixos-image-rpi4-uboot.img.zst -o hellene.img
sudo dd if=hellene.img of=/dev/sdX bs=4M status=progress conv=fsync
```

4. Plug in microSD card into the Pi.

5. Log in to the device.

`ssh alexis@hellene.local`

## Setting up a new device
After the initial NixOS install, a few things need to be manually set up.

## 1. Tailscale
Tailscale will not authenticate on first boot because the Tailscale sops secret can only be decrypted by hosts listed as recipients in [`modules/sops/.sops.yaml`](../modules/sops/.sops.yaml), and a freshly-provisioned device doesn't have its age key registered in sops yet.

1. Boot the device and log in
2. Get the device's age public key, derived from its SSH host key:
    - `nix shell nixpkgs#ssh-to-age --command sh -c 'cat /etc/ssh/ssh_host_ed25519_key.pub | ssh-to-age'`
3. Add the age key to `modules/sops/.sops.yaml` under keys:, and make sure it's included in the `key_groups` for whichever secrets this device needs.
4. Re-encrypt existing secrets so they're now readable by the new key too:
`sops updatekeys modules/sops/secrets.yaml`
5. Commit + push the updated `.sops.yaml` and `secrets.yaml`.
6. Rebuild on the device (`sudo nixos-rebuild switch --flake .#hellene`) - sops-nix will now successfully decrypt `tailscale/key`, and Tailscale should come up.
