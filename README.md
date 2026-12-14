# tanit

*Tanit: the Carthaginian goddess of the sky. A Tunisian take on Caelestia.*

My [Caelestia](https://github.com/caelestia-dots/caelestia) setup plus the extras that make it mine.
One command takes a bare Arch + Hyprland install to this desktop.

## What you get on top of Caelestia

| Extra | What it does |
| --- | --- |
| **Voice typing** | Offline dictation into any text field. `Ctrl+Super+V` to start/stop, `Esc` to finish. Runs Whisper locally (GPU if available). Detects English, French and Arabic only. Re-applies itself automatically after every Caelestia update. |
| **KuroCat** | Desktop cat pet in the bottom-right corner, pinned on every workspace. `Super+K` toggles it. Custom gold-on-black keyboard skin. |
| **Mirror Observatory** | Desktop widget for an Arch Linux mirror: sync age, latency, TLS expiry, ranking. Run `mirror-observatory` to toggle. |
| **Media GIF** | Replaces the dashboard's Bongo Cat with a transparent, levelled Angel Dust GIF. |
| **Wallpapers** | My wallpaper set, copied to `~/Pictures/Wallpapers` (pick them in Caelestia's wallpaper switcher). |

## Install

```sh
git clone https://github.com/Confused-Guy/tanit.git
cd tanit
./install.sh
```

Options:

- `--nvidia`: adds a software-cursor fix and native-resolution XWayland, for NVIDIA / hybrid-graphics laptops.
- `--no-voice`: skip voice typing (saves ~4 GB of model and CUDA libraries).
- `--model tiny|base|small|medium|large-v3-turbo`: speech model. Default is `large-v3-turbo` with an NVIDIA GPU, `small` without.

If Caelestia isn't installed yet, the script installs `caelestia-cli` and runs `caelestia install` first. Any file it replaces is backed up to `~/.local/state/dots/backup-<date>/`.

## Configuration

- **Voice typing**: `~/.config/caelestia/voice-typing.json`. `"language"` takes one code (`"en"`) or a comma list (`"en,fr,ar"`); other keys are documented in the [add-on README](https://github.com/DevMagician543/caelestia-voice-typing).
- **Mirror Observatory**: watches `mirror.safiabidi.com` by default. Put another hostname in `~/.config/mirror-observatory/host` to watch your own mirror.
- **KuroCat**: its own settings menu writes to `~/.config/kurocat/config.ini`. Its corner position is set by `RIGHT`/`BOTTOM` at the top of `~/.local/bin/kurocat-toggle`.

## How it stays update-proof

- Hyprland changes live in `~/.config/caelestia/dots.lua`, loaded from Caelestia's official `hypr-user.lua` hook. Nothing in `~/.config/hypr` is edited.
- Voice typing needs a patched copy of the shell (`~/.config/quickshell/caelestia`). A systemd user unit watches `/etc/xdg/quickshell/caelestia`; when `caelestia-shell` updates, it re-applies the patch and restarts the shell. If a future update breaks the patch, it falls back to stock Caelestia and sends a notification instead of leaving you with a broken bar.

## Uninstall

```sh
systemctl --user disable --now caelestia-voice-typing.path caelestia-voice-typing.service
rm -rf ~/.config/quickshell/caelestia ~/.local/share/dots ~/.config/caelestia/dots*.lua ~/.local/bin/kurocat-toggle
sed -i '/require("dots")/d' ~/.config/caelestia/hypr-user.lua
```

## Credits

- [Caelestia](https://github.com/caelestia-dots/caelestia) and [Caelestia Shell](https://github.com/caelestia-dots/shell): the base desktop (GPL-3.0).
- [caelestia-voice-typing](https://github.com/DevMagician543/caelestia-voice-typing) by DevMagician543: the voice typing add-on (GPL-3.0). This repo ports it from the MiDnight fork to stock Caelestia and adds the language allow-list.
- [KuroCat](https://github.com/chanke17/KuroCat) by chanke17. Keyboard skin "黑金极客 65" by LebronZz2361.
- Wallpapers and the media GIF belong to their original artists and are included for personal use. If you made one and want it removed or credited, open an issue.

## License

GPL-3.0, same as Caelestia and the voice typing add-on.
