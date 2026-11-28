# Step-by-step guide — automatic installation on Arch/Manjaro

This guide explains how to use `arch-autoinstall.sh` to move the software of a Debian/Ubuntu machine to Arch Linux or Manjaro. The target desktop environment does not matter: the script detects it but **does not depend on it** (GNOME, KDE Plasma, XFCE, LXQt, i3, sway, Hyprland or headless).

---

## 1. Preparation

You need:

- An **Arch Linux** or **Manjaro** live ISO (or an already installed Arch system).
- Internet access.
- At least **5 GB free** plus the size of the apps (change with `--min-free-gb`).
- An AUR helper (`yay`, `paru`, `trizen` or `pikaur`) if you want AUR packages.

Download the project:

```bash
git clone https://github.com/BENDER35/sc_autoinst_arch_C20.git
cd sc_autoinst_arch_C20
```

> On an Arch live ISO `git` may be missing. Install it first with `pacman -Sy git`.

---

## 2. Inspect the disk first

The script lists partitions automatically. To do it manually:

```bash
lsblk -f              # disks, partitions, filesystem and mount points
findmnt -T /          # device holding the root filesystem
df -h /               # total, used and free space in GB
```

Real output from the source machine:

```text
sdb       931,5G disk
├─sdb1      1G part vfat   /boot/efi
└─sdb2    930,5G part ext4  /
Target: / (/dev/sdb2)
Partition: 914.8 GB total | 580.4 GB used | 287.9 GB free (67%)
```

`sdb2` is the root partition, about 931 GB with 288 GB free. The script reserves 5 GB and checks how many applications fit in the rest. Anything that does not fit is reported as `sin-espacio` instead of being installed blindly.

---

## 3. Generate a plan (nothing is changed)

```bash
./arch-autoinstall.sh --plan-only --report plan.json
```

The table uses these states:

| State | Meaning |
|---|---|
| `instalar` | Will be installed: exists in the repos/AUR/Flathub and fits on disk. |
| `sin-espacio` | Exists but does not fit within the reserved margin. |
| `omitido` | No Arch equivalent (e.g. `apt`, snap bases, Debian `-dev` packages). |

`plan.json` contains the same data in machine-readable form, including the detected device, the GB values and every item.

Profiles:

```bash
--profile core    # essentials only (base-devel, git, curl, ffmpeg, ...)
--profile user    # default: essentials + everyday applications
--profile full    # the whole catalog, including heavy games
--profile games   # games plus essentials
```

Restrictive example:

```bash
./arch-autoinstall.sh --plan-only --profile core --min-free-gb 20
```

---

## 4. Dry run

```bash
./arch-autoinstall.sh --dry-run
```

It prints the exact commands that would run:

```text
pacman -S --noconfirm --needed base-devel curl git ...
yay -S --noconfirm --needed brave-browser discord ...
flatpak install -y flathub org.kde.kdenlive
```

---

## 5. Install

### 5.1 On the running system

```bash
sudo ./arch-autoinstall.sh            # asks for confirmation
sudo ./arch-autoinstall.sh --yes      # unattended
```

### 5.2 Into a system mounted at `/mnt`

```bash
sudo mount /dev/sdb2 /mnt
sudo mount /dev/sdb1 /mnt/boot/efi    # if applicable
sudo ./arch-autoinstall.sh --root /mnt --yes
```

With `--root`, every command runs inside `arch-chroot /mnt`. This is the recommended method when booting from a live ISO.

### 5.3 From scratch (bootstrap)

```bash
sudo ./arch-autoinstall.sh --root /mnt --bootstrap --yes
```

This runs `pacstrap -K /mnt base linux linux-firmware git base-devel sudo`, installs `yay` from the AUR inside the chroot, and then applies the application plan. **It only works if `/mnt` is empty** and never overwrites an existing system.

You still need to configure `fstab`, timezone, locale, user and bootloader as in a manual Arch installation.

---

## 6. Advanced options

| Option | Purpose |
|---|---|
| `--no-aur` | Official packages only; useful on stable Manjaro or restricted environments. |
| `--no-flatpak` | Skip the 54 Flathub applications. |
| `--with-pipx` | Add the 13 Python tools (`yt-dlp`, `gallery-dl`, `spotdl`, ...). |
| `--with-cargo` | Compile the 6 Rust tools (`cargo-cache`, `wisodown`, ...). This can take a while. |
| `--verbose` | Also show skipped items and why. |
| `--report plan.json` | Save the JSON report. |
| `LOGFILE=path` | Change the log file path. |

Full example:

```bash
sudo ./arch-autoinstall.sh --root /mnt --profile full \
  --min-free-gb 10 --with-pipx --no-flatpak --report /tmp/plan.json --yes
```

---

## 7. Bidirectional mirror (GitHub ↔ GitLab)

- GitHub → GitLab: `.github/workflows/mirror.yml` (GitHub Actions).
- GitLab → GitHub: `.gitlab-ci.yml` (GitLab CI).

Each side stores the **private SSH key of a deploy key** created in the other repository. `scripts/mirror.sh`:

1. Clones source and target.
2. Compares file trees (`diff -qr --exclude=.git`).
3. If identical, exits without changes — this breaks the mirror loop.
4. Otherwise it copies the content, creates a `chore(mirror): ...` commit and pushes.

### Verify it

1. Push a commit to GitHub and wait about a minute.
2. On GitLab, check that the same commit appears: `git log --oneline -3`.
3. Push a commit directly to GitLab and check that it reaches GitHub.
4. Both the GitLab pipeline and the GitHub workflow must be green.

### Rotate a key

```bash
ssh-keygen -t ed25519 -N '' -f /tmp/new_key
```

Add the public key as a write-enabled deploy key in the destination repository and store the private key in the `GL_DEPLOY_KEY` GitHub secret or in the masked `GH_DEPLOY_KEY_B64` GitLab variable.

---

## 8. Troubleshooting

| Symptom | Fix |
|---|---|
| `No se encontró el catálogo` | Run from the repository root or pass `--catalog`. |
| `no parece un sistema Arch` | `--root` needs `/bin/bash` and `/usr/bin/pacman`, or use `--bootstrap`. |
| `requiere ayudante AUR` | Install `yay`: `pacman -S --needed git base-devel && git clone https://aur.archlinux.org/yay.git && cd yay && makepkg -si`. |
| Almost everything is `sin-espacio` | Lower `--min-free-gb` or free disk space; check `df -h`. |
| Flatpak cannot add Flathub | Check the clock: `timedatectl set-ntp true`. |
| Mirror does not trigger | Check the `main` branch, the secret and that the pipeline is enabled. |

---

## 9. Download the release

The release contains a ZIP with the code, catalog and guides:

```bash
curl -L -o sc_autoinst_arch_C20.zip \
  https://github.com/BENDER35/sc_autoinst_arch_C20/releases/latest/download/sc_autoinst_arch_C20.zip
unzip sc_autoinst_arch_C20.zip
```

It is also published as a GitLab release.
