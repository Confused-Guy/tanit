#!/usr/bin/env bash
# Ports caelestia-voice-typing (made for MiDnight Shell) onto stock Caelestia.
# Mirrors the system shell into a user copy, adds the add-on, patches 3 spots.
# Rerun after every caelestia-shell update (the user copy shadows /etc/xdg).
set -euo pipefail
SRC=${CAELESTIA_SRC:-/etc/xdg/quickshell/caelestia}
DST=${CAELESTIA_DST:-${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/caelestia}
ADDON="$(cd -- "$(dirname -- "$0")" && pwd)/addon"
MARK=.voice-typing-managed

[[ -f $SRC/shell.qml ]] || { echo "No Caelestia shell at $SRC" >&2; exit 1; }
if [[ -e $DST && ! -e $DST/$MARK ]]; then
    echo "$DST exists and wasn't made by this script; refusing to overwrite it." >&2; exit 1
fi
mkdir -p "$DST"
find "$DST" -mindepth 1 -maxdepth 1 ! -name "$MARK" -exec rm -rf -- {} +
cp -a "$SRC"/. "$DST"/
touch "$DST/$MARK"
cp -r "$ADDON"/services/. "$DST"/services/
cp -r "$ADDON"/scripts/. "$DST"/scripts/
mkdir -p "$DST"/modules/voicetyping
cp -r "$ADDON"/modules/voicetyping/. "$DST"/modules/voicetyping/

python3 - "$DST" <<'PY'
import sys, pathlib
d = pathlib.Path(sys.argv[1])
def patch(rel, old, new):
    p = d / rel; t = p.read_text()
    if t.count(old) != 1:
        sys.exit(f"Patch point not found exactly once in {rel}: {old.strip()[:60]!r}")
    p.write_text(t.replace(old, new, 1))
patch("shell.qml", "import qs.modules.lock\n",
      'import qs.modules.lock\nimport Caelestia.Services\nimport "modules/voicetyping"\n')
patch("shell.qml", "    Loader {\n        active: Config.lock.enabled\n",
      "    // Voice typing (caelestia-voice-typing port)\n"
      "    VoiceTypingOverlay {}\n"
      "    Binding {\n        target: VoiceTyping\n        property: \"sessionLocked\"\n"
      "        value: SessionManager.locked\n    }\n\n"
      "    Loader {\n        active: Config.lock.enabled\n")
# Stock Audio service has no playNotification(); make the success sound a no-op.
patch("services/VoiceTyping.qml", "Services.Audio.playNotification();",
      "Services.Audio.playNotification?.();")
# Language allow-list: "language": "en,fr,ar" detects among those only.
B = "scripts/voice-typing/backend.py"
patch(B, "def short_window_model(",
      "def _vt_lang(request):\n"
      "    value = request.get(\"language\")\n"
      "    if not isinstance(value, str):\n"
      "        return \"\", ()\n"
      "    codes = tuple(c for c in (p.strip().lower() for p in value.split(\",\")) if re.fullmatch(r\"[a-z]{2,3}\", c))\n"
      "    return (codes[0], ()) if len(codes) == 1 else (\"\", codes)\n\n\n"
      "def short_window_model(")
patch(B, '"language": choose("language", {"ru", "en", "es", "ca"}, ""),',
      '"language": _vt_lang(request)[0], "languages": _vt_lang(request)[1],')
patch(B, "        def transcribe():\n            segments, info = self.model.transcribe(\n                samples, language=language,",
         "        def transcribe(language=language):\n            segments, info = self.model.transcribe(\n                samples, language=language,")
patch(B, "            return words, info.language, info.language_probability\n",
         "            return words, info.language, info.language_probability, info.all_language_probs\n")
patch(B, '            self.model = self.load(self.model_type, key[0], "cpu")\n            result = transcribe()\n        return (*result, self.device)\n',
         '            self.model = self.load(self.model_type, self.key[0], "cpu")\n            result = transcribe()\n'
         '        allowed = options.get("languages") or ()\n'
         '        if not language and allowed and result[1] not in allowed:\n'
         '            probs = dict(result[3] or ())\n'
         '            best = max(allowed, key=lambda code: probs.get(code, 0.0))\n'
         '            total = sum(probs.get(code, 0.0) for code in allowed) or 1.0\n'
         '            result = (transcribe(best)[0], best, probs.get(best, 0.0) / total, None)\n'
         '        return (*result[:3], self.device)\n')
PY
echo "Voice typing applied to $DST"
