#!/usr/bin/env bash
# Install addon ZIPs that are on the Thor itself (e.g. in ~/Downloads).
# Run on the Thor:
#   ./scripts/install-addon.sh ~/Downloads/ForeverLevelingBiS-v1.20.0-forever.zip
# With no argument it offers each ZIP in ~/Downloads.
# Each ZIP may hold one or more addon folders (<name>/<name>.toc).
# THOR_WOW_DIR picks the game folder (default: found under Steam's Proton
# prefixes).
set -euo pipefail
for c in python3; do command -v "$c" >/dev/null || { echo "Missing $c" >&2; exit 1; }; done
zips=("$@")
if (( ${#zips[@]} == 0 )); then
    shopt -s nullglob
    cands=("$HOME"/Downloads/*.zip)
    shopt -u nullglob
    (( ${#cands[@]} )) || { echo "No ZIPs in ~/Downloads. Usage: $0 addon.zip [more.zip ...]" >&2; exit 2; }
    echo "ZIPs in ~/Downloads:"
    for i in "${!cands[@]}"; do printf '  %d) %s\n' "$((i+1))" "$(basename "${cands[$i]}")"; done
    read -r -p "Install which (numbers, space separated)? " picks
    for n in $picks; do
        [[ "$n" =~ ^[0-9]+$ ]] && (( n>=1 && n<=${#cands[@]} )) || { echo "Not a choice: $n" >&2; exit 2; }
        zips+=("${cands[$((n-1))]}")
    done
    (( ${#zips[@]} )) || { echo "Nothing picked."; exit 0; }
fi
for f in "${zips[@]}"; do [[ -f "$f" ]] || { echo "ZIP not found: $f" >&2; exit 1; }; done
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT

# Extract only top-level addon folders that have their own .toc; reject
# traversal, absolute paths and links.
mapfile -t addons < <(python3 - "$stage" "${zips[@]}" <<'PY'
import pathlib, stat, sys, zipfile
dest = pathlib.Path(sys.argv[1])
names = []
for path in sys.argv[2:]:
    with zipfile.ZipFile(path) as z:
        items = z.infolist()
        for item in items:
            p = pathlib.PurePosixPath(item.filename)
            if p.is_absolute() or ".." in p.parts or "\\" in item.filename or stat.S_ISLNK(item.external_attr >> 16):
                raise SystemExit(f"Unsafe ZIP member in {path}: {item.filename}")
        roots = sorted({pathlib.PurePosixPath(i.filename).parts[0] for i in items if pathlib.PurePosixPath(i.filename).parts})
        found = [r for r in roots if any(i.filename == f"{r}/{r}.toc" for i in items)]
        if not found:
            raise SystemExit(f"{path}: no addon folder (<name>/<name>.toc) at the top of the ZIP")
        z.extractall(dest, [i for i in items if pathlib.PurePosixPath(i.filename).parts[0] in found])
        names += found
for n in dict.fromkeys(names):
    print(n)
PY
)
(( ${#addons[@]} )) || { echo "Nothing to install." >&2; exit 1; }
printf 'Addons: %s\n' "${addons[*]}"

shopt -s nullglob
games=()
if [[ -n "${THOR_WOW_DIR:-}" ]]; then
    games+=("$THOR_WOW_DIR")
else
    for root in "$HOME"/.local/share/Steam/steamapps/compatdata/*/pfx/drive_c/"Program Files (x86)"/"World of Warcraft" \
                "$HOME"/.steam/steam/steamapps/compatdata/*/pfx/drive_c/"Program Files (x86)"/"World of Warcraft"; do
        for flavor in _forever_ _classic_beta_; do
            [[ -d "$root/$flavor" ]] && games+=("$root/$flavor")
        done
    done
fi
found=0
declare -A seen
for game in "${games[@]}"; do
    [[ -d "$game/Interface" || -d "$game/WTF" || -n "$(compgen -G "$game/Wow*.exe")" ]] || continue
    game=$(realpath "$game")
    [[ -z "${seen[$game]:-}" ]] || continue
    seen[$game]=1
    dir="$game/Interface/AddOns"
    mkdir -p "$dir"
    pending=$(mktemp -d "$dir/.addon-install.XXXXXXXX")
    for addon in "${addons[@]}"; do cp -a "$stage/$addon" "$pending/"; done
    # older copies kept outside AddOns, so the game never loads two
    keep="$HOME/.local/share/thorsplit/addon-backups"
    mkdir -p "$keep"
    backup=$(mktemp -d "$keep/$(date +%Y%m%d-%H%M%S).XXXXXXXX")
    for addon in "${addons[@]}"; do
        if [[ -e "$dir/$addon" || -L "$dir/$addon" ]]; then mv -- "$dir/$addon" "$backup/"; fi
        if ! mv -- "$pending/$addon" "$dir/$addon"; then
            [[ ! -e "$backup/$addon" ]] || mv -- "$backup/$addon" "$dir/"
            echo "Install failed; old files are in $backup" >&2; exit 1
        fi
    done
    rmdir "$pending"
    if [[ -z "$(ls -A "$backup")" ]]; then rmdir "$backup"; else echo "Previous versions: $backup"; fi
    echo "Installed ${addons[*]} in $dir"
    found=1
done
(( found )) || { echo "No WoW Forever directory found. Set THOR_WOW_DIR to its absolute path." >&2; exit 1; }
echo "Done. /reload in game, or enable the addon at character selection."
