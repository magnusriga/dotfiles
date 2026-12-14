# dotfiles

Sets up a new Arch Linux or Ubuntu machine: packages, desktop (Hyprland, SDDM), services, configuration files and developer tools.

## New machine

Arch Linux, or Ubuntu 26.04 or later (earlier Ubuntu releases lack the desktop packages, the script stops with a message).

1. Install the OS. Any user will do, the hostname is chosen here. In the Arch installer, choose "Use Network Manager (default backend)" for the network: the bootstrap then leaves the network untouched.
2. Boot the installed system and get online. With that installer option, Wi-Fi from the installation is not carried over: connect once with `nmtui`. A cable needs nothing.
3. Open a terminal, as root or as any user with `sudo`, and run:

   ```bash
   bash <(curl -fsSL https://raw.githubusercontent.com/magnusriga/dotfiles/main/scripts/bootstrap.sh)
   ```

   Ubuntu without `curl`: `apt install -y curl` first.

4. Answer the two questions that come right at the start, before anything is installed: the sudo password (unless root) and, when user `magnus` does not exist yet, a password for it. The script creates the user, gives it passwordless sudo and continues as that user in the same run. Nothing else is asked.
5. Reboot and log in as `magnus`.
6. A terminal opens by itself with the sign-in step. It waits until the network is up, then goes through GitHub (with a new SSH key), Doppler, Claude Code, Codex and Google Drive, clones the private repositories and sets up `~/nfront`. It also offers the sign-ins only some work needs (AWS, HCP Terraform, Docker Hub, GitHub Container Registry). It skips what is done, prints what is left to do by hand, and opens again at the next login until the first group is done. Besides the sign-ins themselves it asks for a passphrase for the new SSH key, which shared drive to mount, whether to turn SSH password login off (only where it was on before the setup), and at the end whether to open again at the next login. Ubuntu: start it by hand, `~/dotfiles/scripts/setup_signin.sh`.

The bootstrap can be repeated at any time: as `magnus` with `~/dotfiles/scripts/bootstrap.sh`, or as any other user with the one-line command above. Every step is idempotent.

The machine is set up for user `magnus` (`-u <user>` to change), with the work repository at `~/nfront`: agent memory, Doppler scopes and tool trust settings are keyed to `/home/magnus/nfront`.

## What the bootstrap does

`scripts/bootstrap.sh` runs the steps below in order, each as its own script. A failing required step stops the run. Failing optional steps (third-party downloads and packages) are listed at the end without failing the run, and are retried on the next run.

| Step | Script | Required |
| --- | --- | --- |
| Target user (created when missing), passwordless sudo (validated drop-in), user manager (lingering), switch to that user | `bootstrap.sh` | yes |
| Locale `en_US.UTF-8`, timezone `Europe/Oslo`, keymap `us` | `setup_system.sh` | yes |
| Packages from the official repositories. CPU microcode, GPU drivers and kernel headers are chosen by detecting the hardware | `setup_packages.sh` | yes |
| Arch: ChatGPT desktop app from OpenAI's repository | `setup_packages_chatgpt.sh` | no |
| Arch: AUR packages through `yay` | `setup_packages_aur.sh` | no |
| Ubuntu: tools apt does not have (`cargo`, vendor installers, `nvm`) | `setup_packages_cargo.sh`, `setup_packages_manual.sh`, `setup_nvm.sh` | no |
| Directories, `stow`, seeded config files | `setup_dotfiles.sh` | yes |
| Groups, files in `/etc` (zram, zswap off), SDDM theme, services, sshd, zsh as login shell, user units | `setup_services.sh` | yes |
| `bun` global packages, Playwright browsers | `setup_bun.sh` | no |
| Claude Code and its plugins | `setup_agents.sh` | no |
| tmux, yazi, eza and delta plugins and themes | `setup_plugins.sh` | no |
| Fonts no package provides | `setup_fonts.sh` | no |
| Swap file as overflow behind zram, unless the machine already has disk swap | `setup_swap.sh` | yes |
| Hyprland plugins (`hyprpm`): built at the first Hyprland login, as `hyprpm` needs a running session | `stow/hypr/.config/hypr/scripts/plugins.sh` | - |
| Sign-ins, SSH key for GitHub, private repositories, Google Drive, `~/nfront` setup: in the desktop session after the reboot, opened by `stow/hypr/.config/hypr/scripts/signin.sh` | `setup_signin.sh` | - |

## Layout

| Path | What |
| --- | --- |
| `stow/<package>/` | Linked into `$HOME` with `stow --no-folding`, one package per application. Edit files here. |
| `seed/` | Copied into `$HOME` once, never overwritten: config files that applications rewrite themselves (Claude Code and Codex settings, OBS, default applications). The agent settings give full access, and a Claude Code hook (`stow/claude/.claude/hooks/allow-permission-requests.sh`) answers the few prompts that mode still shows, so on a new machine no session waits on a permission prompt. Questions Claude asks on purpose and plan approval are still yours to answer. Change the live file, and copy it back here by hand when the change should reach new machines (never a rule that holds a token, password or signed URL). |
| `etc/`, `usr/share/` | System files, installed as root-owned copies by `setup_services.sh` and `setup_sshd.sh` (sshd drop-in, logind, NetworkManager, netplan, SDDM theme). |
| `usr/local/bin/` | `rpbcopy` and `rpbpaste` (clipboard over SSH) and `vnc` (remote desktop of another machine), linked into `~/.local/bin` by `setup_dotfiles.sh`. `pbpaste-service` belongs to `host/mac`. |
| `scripts/` | The bootstrap. `lib.sh` is sourced by every script. |
| `host/mac/` | macOS settings, not used by the bootstrap. |

This repository is public. Nothing secret belongs in it: no tokens, keys, `rclone.conf`, kubeconfigs, agent memory or customer names. Check `seed/` files for secrets before copying a live file back.

## Notes

- **Hardware**: nothing is tied to one machine. Monitor rules match by monitor description with a generic fallback (`stow/hypr/.config/hypr/conf/monitors/default.lua`), keyboard backlight uses whichever device exists.
- **Services**: enabled for the next boot, not started during the run, and SDDM is the display manager.
- **Network**: where the OS installer already set up NetworkManager, nothing is changed. Otherwise NetworkManager takes over, because the desktop's network applet needs it: on Arch with standalone iwd it uses iwd as its Wi-Fi backend, so the Wi-Fi from the installation keeps working, and on Ubuntu Server netplan hands the devices to NetworkManager. systemd-networkd is then turned off. One exception: a static address set up through systemd-networkd is left exactly as installed, and NetworkManager is not enabled.
- **Swap**: two tiers, both set up as the Arch Wiki describes, so heavy work (large type checks, several agents) slows the machine down instead of getting processes killed.
  - zram first: `zram-generator` (Ubuntu: `systemd-zram-generator`) with `/etc/systemd/zram-generator.conf` holding only `[zram0]`, which gives its defaults: half the RAM, at most 4 GiB, priority 100. A different zram configuration is replaced (its old content is printed). zswap is turned off, as the wiki recommends with zram, through its sysfs setting at every boot (`/etc/tmpfiles.d/zswap.conf`). Both take effect at the next boot. Sources: [zram](https://wiki.archlinux.org/title/Zram), [zswap](https://wiki.archlinux.org/title/Zswap#Toggling_zswap).
  - A swap file behind it, priority 10: the size of RAM (memory rounded up to whole GiB), which the wiki advises for hibernation. A 16 GB machine gets 16 GiB, a 64 GB machine 64 GiB. The file is only made when 12 GiB stay free next to it: the wiki sizes a root partition with a swap file as "adding the size of your RAM to be able to hibernate and an additional 8–12 GiB for /var" ([Partitioning#/](https://wiki.archlinux.org/title/Partitioning#/)), and the upper end of that `/var` allowance is kept. The step runs last, after every install, so the check sees the disk as the finished setup leaves it. Free space is what `df` shows as available, which on ext4 leaves out the blocks reserved for root. With less room there is no swap file, and the step says how much free space it needs. ext4 and XFS: `/swapfile`. Btrfs: `/swap/swapfile` in its own subvolume `/swap`, as a subvolume with an active swap file cannot be snapshotted, and only on a single-device filesystem. Other filesystems, containers and machines that already have disk swap (a swap partition, Ubuntu's `/swap.img`, an earlier swap file) are left alone, whatever their size. Sources: [Partitioning#Swap](https://wiki.archlinux.org/title/Partitioning#Swap), [Swap#Swap file](https://wiki.archlinux.org/title/Swap#Swap_file).
- **sshd**: enabled, key-based login only, default port (`scripts/setup_sshd.sh`). The sign-in step reads `SSH_TRUSTED_PEERS` from the private Doppler project `dotfiles`, config `prd`. This JSON object maps the receiving machine’s hostname to a list of GitHub SSH key titles. Setup makes `~/.ssh/authorized_keys` hold exactly the matching keys of your GitHub account and removes the account’s other keys. An empty list removes them all. Hosts without an entry import all the account’s keys. Keys added by hand that are not on the GitHub account are kept. Run `scripts/setup_ssh_access.sh` to repeat just this step. Where sshd was already on with password login before the setup (a machine set up remotely), it is left that way, and the sign-in step asks before turning password login off.
- **Arch**: once OpenAI's repository is in `pacman.conf` (for `chatgpt-bin`), every `pacman -Sy` needs that host to be reachable.
- **Google Drive sign-in**: browser only, after the Doppler sign-in. Each remote uses its own Google OAuth client, read from Doppler project `dotfiles` (rclone's built-in client is being retired).
- **Google Drive**: `rclone-mount@personal.service` and `rclone-mount@nfront-shared.service` (user units) mount the remotes under `~/google-drive` and retry until the network is up. `~/Documents` links into the personal drive.
- **Tailscale**: setup installs the stable client and enables its service at boot. The sign-in step opens device approval in your browser. Join the same tailnet on both machines and enable MagicDNS there. Use `ssh <hostname>` across networks with the ordinary OpenSSH keys.
- **Remote desktop**: `vnc <host>` shows the Hyprland desktop of another machine set up from this repository in a window and controls it with this machine's keyboard and mouse, for example to sign in to a browser the agents over there use. `<host>` is whatever `ssh <host>` reaches.
  - Everything travels through that SSH connection. On the other machine `wayvnc` listens on a unix socket in the user's runtime directory (`wayvnc.socket`, a user unit that `vnc` starts on its first visit) and never on a network port. It has no password or certificate of its own: your SSH access to the other machine is what lets you in.
  - `wayvnc` runs only while a viewer is connected. It shows every monitor, side by side as Hyprland lays them out.
  - A locked screen shows its lock screen: type the password there to unlock it.
  - While the pointer is over the remote screen every key goes to the other machine, Hyprland shortcuts included. Move the pointer onto the viewer's menu bar or out of its window to use this machine's shortcuts again.
  - After a reboot the other machine has no desktop session until someone logs in at its own keyboard. `vnc` then shows the error `wayvnc` gave.
  - Sources: [wayvnc](https://github.com/any1/wayvnc/blob/master/wayvnc.scd), [systemd.socket](https://www.freedesktop.org/software/systemd/man/latest/systemd.socket.html), [ssh](https://man.openbsd.org/ssh), [gtk-vnc](https://gitlab.gnome.org/GNOME/gtk-vnc).
- **SSH hosts**: `~/.ssh/config` is tracked here and public. Hosts of your own go in `~/.ssh/config.local`, which it includes.
- **SSH key**: the sign-in step creates a new key per machine, hands it to the SSH agent and uploads it to GitHub. No key is carried between machines.
- **Ubuntu** (26.04 or later): gets the same steps. Limits: Ubuntu's Hyprland is older than the Lua configuration in `stow/hypr` needs, and Ubuntu has no packages for `hyprsunset`, `matugen`, `waypaper`, `hyprshade`, `gpu-screen-recorder`, Zoom, Teams and the Catppuccin GTK theme, so the desktop is incomplete there. The remote desktop needs `wayvnc` 0.10, which Ubuntu has from 26.10.
- **Checks**: `shellcheck -x scripts/*.sh` (configuration in `.shellcheckrc`).
