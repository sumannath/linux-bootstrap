# linux-bootstrap

Set up a fresh Linux install in one go. `bootstrap.sh` works out which distro it's on, lets you pick software groups from a menu, and installs them with the native package manager. It also sets up Flathub, the Docker and VS Code repos, a starship prompt and a Nerd Font.

| Family | Distros | Package manager |
|---|---|---|
| `fedora` | Fedora, RHEL, Rocky, AlmaLinux, CentOS Stream | dnf (+ EPEL/CRB on RHEL-likes, optional RPM Fusion on Fedora) |
| `debian` | Debian, Ubuntu, Mint, Pop!_OS | apt |
| `arch` | Arch, EndeavourOS, Manjaro | pacman |
| `suse` | openSUSE Tumbleweed, Leap | zypper |

## Usage

```bash
git clone https://github.com/sumannath/linux-bootstrap.git
cd linux-bootstrap
./bootstrap.sh            # menu to pick groups
```

Run it as your normal user; it asks for sudo once. Running it again is safe: anything already installed is skipped.

| Option | What it does |
|---|---|
| `-n`, `--dry-run` | print every command instead of running it |
| `-y`, `--yes` | no menu or questions: every group, default answers |
| `-g`, `--groups cli,dev` | just these groups |
| `-c`, `--config FILE` | another package list |
| `--upgrade` / `--no-upgrade` | full system upgrade first, or skip it (it asks otherwise; Arch defaults to yes) |
| `--skip-hooks flatpak,fonts` | leave out these hooks |

A log of each real run goes to `~/.local/state/linux_bootstrap/`.

## Groups

| Group | What's in it |
|---|---|
| `cli` | git, curl, wget, neovim, vim, htop, btop, tmux, ripgrep, fd, fzf, jq, bat, eza, zip/unzip, tree, rsync, bash-completion, compilers and make |
| `dev` | Python + pip, Node.js + npm, Go, Rust + cargo, cmake, Podman, ShellCheck, Docker Engine + Compose, VS Code |
| `desktop` | Firefox, VLC, GIMP; from Flathub: Chrome, Spotify, Obsidian |
| `shell` | zsh with autosuggestions and syntax highlighting, starship prompt, JetBrainsMono Nerd Font, zsh as login shell (asks first) |

## Changing the software list

Edit [`packages.yaml`](packages.yaml). A plain name is used as-is everywhere; use a mapping when a distro names it differently or doesn't have it:

```yaml
groups:
  cli:
    description: CLI essentials
    packages:
      - git                     # same name everywhere
      - name: fd
        fedora: fd-find         # different name on this family
        debian: fd-find
      - name: python3-venv
        fedora: null            # null = skip on this family
      - name: eza
        rhel: null              # rhel overrides fedora on RHEL/Rocky/Alma
    flatpaks: [org.gimp.GIMP]   # Flathub app IDs
    hooks: [docker]             # runs hooks/docker.sh
```

New groups show up in the menu by themselves. Check the file with:

```bash
python3 lib/resolve.py packages.yaml --check
```

To add a hook, create `hooks/<name>.sh` that defines a `hook_main` function. It can use `DISTRO_FAMILY`, `pm_install`, `run`/`srun` (which respect `--dry-run`), `confirm` and `note`, and it should check before doing something it may have done on an earlier run.

## Layout

```
bootstrap.sh       entry point
packages.yaml      the software list
lib/common.sh      logging, dry-run, sudo, prompts
lib/detect.sh      distro detection from /etc/os-release
lib/pkg.sh         dnf / apt / pacman / zypper wrappers
lib/menu.sh        group picker (whiptail if installed, plain text otherwise)
lib/resolve.py     reads packages.yaml
hooks/             docker, vscode, flatpak, starship, fonts
```

## Notes

- On Debian/Ubuntu the `fd` and `bat` commands are called `fdfind` and `batcat`.
- On Arch, `code` is the open-source build from the official repos; Microsoft's build is `visual-studio-code-bin` in the AUR.
- Firefox is left alone on Debian/Ubuntu, where it comes preinstalled.
- After the Docker hook, log out and back in to use `docker` without sudo.
