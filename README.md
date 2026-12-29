# nix-config

NixOS + Home Manager configuration (flake), ported from the Guix setup in
[guix-config](https://github.com/nmaupu/guix-config).

```
flake.nix                       generated input manifest; do not edit by hand
flake.lock                      pinned revisions, managed by Nix
outputs.nix                     evaluates the modules and exposes flake outputs
modules/flake-file.nix          shared inputs and flake-file setup
modules/den.nix                 den entities: host, its users, standalone home
modules/aspects/<feature>/      den aspects: NixOS (nixos) and/or user (homeManager) config of one feature
modules/aspects/*/_files/       dotfiles linked by home-manager, next to the aspect using them
modules/aspects/nmaupu-laptop/  host aspect: hardware, boot, disk layout (_disko.nix), users
pkgs/                           packages missing from nixpkgs (overlay)
```

## Day to day

System (NixOS) and user (home-manager) are applied separately, like the old
Guix `update-system` / `update-home`. Scripts come from `modules/aspects/base/nix-scripts.nix`:

```bash
update-nix       # nix flake update: bump flake.lock only, applies nothing (was update-channels)
update-system    # sudo nixos-rebuild switch --flake .#$(hostname), then package diff (nvd)
update-home      # home-manager switch --flake .#$USER@$(hostname), then package diff
update-system --home  # system, then home in one go
update-system --dry   # build only (same for update-home, also works with --home)
```

Extra arguments go to the underlying command (`update-system --show-trace`).
The repo is expected in `~/work/perso/nix-config` (override with `NIX_CONFIG_DIR`).

Notes:

- Flakes only see git-tracked files: `git add` new files before rebuilding.
- `xmonad.hs` changes: `update-home`, then `mod+ctrl+r` to recompile and reload
  (xmonad's default `mod+q` is rebound to "view screen 1").
- `.xsession` changes (modules/aspects/wm/_files/xsession/init.sh, modules/aspects/wm/home.nix):
  `update-home`, then log out/in.
- Check without switching: `nix flake check`.
- `guix locate` → `nix-locate bin/foo`, run without installing: `, foo`
  (nix-index-database + comma, `modules/aspects/base/default.nix`).
- Guix → Nix command cheatsheet: [docs/guix-to-nix-cheatsheet.pdf](docs/guix-to-nix-cheatsheet.pdf)
  (source `.typ` next to it, build command in its header).

Work tools come from the `work` aspect (`modules/aspects/work`), included
in the user aspect (`modules/aspects/nmaupu-laptop/users.nix`).

## Changing flake inputs

Declare shared inputs in [`modules/flake-file.nix`](modules/flake-file.nix).
If an input belongs to a single aspect, declare it there with `flake-file.inputs`
(see [`custom-tools`](modules/aspects/custom-tools/default.nix) for PennyVAT).
From the repo root, after adding any new module files to Git, run:

```bash
nix run .#write-flake  # regenerate flake.nix from the module declarations
nix flake lock        # lock new or changed inputs without bumping the rest
nix flake check       # includes a check that flake.nix is up to date
```

Keep both `flake.nix` and `flake.lock` tracked. To bump versions without
changing the input declarations, keep using `update-nix` (or `update-nix pennyvat`
for just PennyVAT); no regeneration is needed.

## Fresh install

Disk layout (same as Guix, minus the Guix store):

```
p1  1G    vfat   /boot  (ESP, kernels + initrds: no separate /boot with systemd-boot)
p2  rest  LUKS2  crypt-nixos -> LVM VG "nixos"
  nixos-root    20G    ext4  /
  nixos-nix     200G   ext4  /nix
  nixos-docker  100G   ext4  /var/lib/docker
  nixos-log     10G    ext4  /var/log
  nixos-swap    32G    swap  (hibernation)
  nixos-home    350G   ext4  /home
  (rest of the VG left unallocated, as on Guix)
```

Differences with Guix, on purpose:

- bootloader is systemd-boot with the ESP on `/boot` (Guix: GRUB, ESP on
  `/boot/efi`, `/boot` on the encrypted root). LUKS is only unlocked once, in
  the initrd, and LUKS2 can use its default argon2id (Guix needed `--pbkdf
  pbkdf2` for GRUB).
- `/nix` is one LV (Guix had `/gnu/store` + `/nix/store`).
- VG is `nixos` and the LUKS mapping `crypt-nixos` (Guix: `sys` / `crypt-root`)
  so the two disks can be plugged in the same machine without name clashes.

Migrating from the Guix laptop with the new disk on a USB adapter:
see [docs/MIGRATION.md](docs/MIGRATION.md).

1. Boot the NixOS minimal ISO, get network (`sudo systemctl start wpa_supplicant`
   + `wpa_cli`, or ethernet).
2. Get the config:

   ```bash
   sudo -i
   nix-shell -p git
   git clone https://github.com/nmaupu/nix-config /tmp/nix-config
   cd /tmp/nix-config
   ```

3. Partition, format and mount with disko. **This wipes `/dev/nvme0n1`.**

   ```bash
   nix --experimental-features "nix-command flakes" run github:nix-community/disko/latest -- \
     --mode destroy,format,mount --flake .#nmaupu-laptop
   ```

   disko asks for the LUKS passphrase. Everything ends up mounted under `/mnt`.

   If the disk is not `/dev/nvme0n1` (USB adapter), pass the file instead of the flake:

   ```bash
   nix run github:nix-community/disko/latest -- --mode destroy,format,mount \
     --argstr device /dev/sdX ./modules/aspects/nmaupu-laptop/_disko.nix
   ```

   To only mount an already formatted disk: `--mode mount`.

4. Install:

   ```bash
   nixos-install --flake .#nmaupu-laptop --no-root-passwd
   nixos-enter --root /mnt -c 'passwd nmaupu'
   reboot
   ```

5. User config is not part of `nixos-install`: log in on a TTY (ctrl-alt-F2)
   and apply it once (afterwards `update-home` does it), then log in through
   SDDM (session "home-manager", it runs `~/.xsession`):

   ```bash
   git clone https://github.com/nmaupu/nix-config ~/work/perso/nix-config
   cd ~/work/perso/nix-config
   nix run home-manager -- switch -b hm-bak --flake .#nmaupu@nmaupu-laptop
   # then, once logged in:
   # pi is an npm install (prefix ~/.npm-global is set by ~/.npmrc)
   npm install -g @earendil-works/pi-coding-agent
   # first run clones doom + config, ~5 min
   doom-emacs
   # tmux plugins come from Nix (no tpm); sessions auto-restore after reboot
   # krew plugins: ~/.krew (manual, as before)
   # private files not managed here: ~/.gitconfig-pro, ~/.zshrc.d/*, ~/.kube/conf.d/*,
   # ~/.config/workmux/review-ignored-repos (owner/repo hidden from the review-PR list)
   # fingerprints: see "Fingerprint" below
   ```

## Fingerprint

The power-button reader (Synaptics `06cb:0123`, stock libfprint) works for:

- the screen lock: finger and password both work at any time, a touch
  unlocks without pressing a key. A `fprintd-verify` loop runs next to
  xsecurelock
  (`modules/aspects/wm/_files/xsession/xsecurelock-fingerprint.sh`),
  xsecurelock's PAM service is password only.
- polkit prompts, i.e. 1Password's "Unlock using system authentication"
  (Settings > Security), shown by the polkit-gnome agent started with the
  session (`modules/aspects/wm/home.nix`). PAM, so one after the
  other: finger first, password after 10s or 3 bad reads (unknown finger).

SDDM login (gnome-keyring), sudo, su and TTYs stay password only
(`modules/aspects/fingerprint`).

Enroll once (stored in `/var/lib/fprint`, not in this repo); `fprintd-enroll`
asks for the password through polkit:

```bash
fprintd-enroll                      # right index finger by default
fprintd-enroll -f left-index-finger # more fingers
fprintd-list $USER
fprintd-verify                      # test
```

With the lid closed (docked) polkit prompts skip the reader and ask the
password right away.

1Password only offers system unlock (fingerprint button) once it has been
unlocked with the account password since it started: after a login / restart
of the app, type the password once.

## Notes

- `programs.nix-ld` is enabled: prebuilt binaries (goenv's go toolchains,
  tfenv's terraform, npm native modules such as pi-lens' ast-grep, ...) run
  without the `LD_LIBRARY_PATH` wrappers Guix needed.
- `nmaupu` is a nix trusted user, so `~/.config/nix/nix.conf` can add work
  substituters / `netrc-file`.
- xmonad is provided by the NixOS module (ghc + xmonad-contrib on PATH), so
  `mod+ctrl+r` recompiles `~/.config/xmonad/xmonad.hs` and restarts xmonad.
  The file is a read-only link to this repo: edit it here, then `update-home`.
- `~/.pi/agent/settings.json` gets the pi package list merged in at activation
  (`modules/aspects/development/pi.nix`), pi installs them on next startup.
- `~/.pi/agent/{skills,agents,prompts,extensions,mcp.json,APPEND_SYSTEM.md}`
  are read-only links to the store: skills/agents come from pinned upstream
  sources (`pkgs/`, flake inputs) or `modules/aspects/development/_files/pi`,
  declared in `modules/aspects/development/pi.nix`. Hand edits, or tools
  writing there (`npx skills
  add`, ...), fail on purpose: add the entry to `pi.nix`.
