#!/usr/bin/env bash
# Run on the computer holding the two original addon ZIPs, not on the Thor.
set -euo pipefail
host=${THOR_HOST:-armada@azuATM}
world=${1:-"$HOME/Downloads/OpenMap-v0.8.19.1-forever.zip"}
mini=${2:-"$HOME/Downloads/OpenMap_MiniMap-2.0.1.zip"}
if (( $# > 2 )); then echo "Usage: $0 [OpenMap.zip [OpenMap_MiniMap.zip]]" >&2; exit 2; fi
for c in python3 tar ssh; do command -v "$c" >/dev/null || { echo "Missing $c" >&2; exit 1; }; done
for f in "$world" "$mini"; do [[ -f "$f" ]] || { echo "ZIP not found: $f" >&2; exit 1; }; done
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT

# Extract only the expected addon directories; reject traversal and links.
python3 - "$stage" "$world" "$mini" <<'PY'
import pathlib, stat, sys, zipfile
dest = pathlib.Path(sys.argv[1])
for path, root in zip(sys.argv[2:], ("OpenMap", "OpenMap_MiniMap")):
    with zipfile.ZipFile(path) as z:
        members = []
        for item in z.infolist():
            p = pathlib.PurePosixPath(item.filename)
            if p.is_absolute() or ".." in p.parts or "\\" in item.filename or stat.S_ISLNK(item.external_attr >> 16):
                raise SystemExit(f"Unsafe ZIP member: {item.filename}")
            if p.parts and p.parts[0] == root:
                members.append(item)
        z.extractall(dest, members)
    if not (dest / root / (root + ".toc")).is_file():
        raise SystemExit(f"{path}: missing {root}/{root}.toc")
PY

read -r -d '' remote <<'REMOTE' || true
set -euo pipefail
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
tar -xf - -C "$stage"
for addon in OpenMap OpenMap_MiniMap; do
    [[ -f "$stage/$addon/$addon.toc" ]] || { echo "Incomplete upload: $addon" >&2; exit 1; }
done
shopt -s nullglob
games=()
if [[ -n "${1:-}" ]]; then
    games+=("$1")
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
    addons="$game/Interface/AddOns"
    mkdir -p "$addons"
    pending=$(mktemp -d "$addons/.openmap-install.XXXXXXXX")
    cp -a "$stage/OpenMap" "$stage/OpenMap_MiniMap" "$pending/"
    # Store older releases outside AddOns to avoid duplicate addon loading.
    keep="$HOME/.local/share/thorsplit/openmap-backups"
    mkdir -p "$keep"
    backup=$(mktemp -d "$keep/$(date +%Y%m%d-%H%M%S).XXXXXXXX")
    for addon in OpenMap OpenMap_MiniMap; do
        if [[ -e "$addons/$addon" || -L "$addons/$addon" ]]; then
            mv -- "$addons/$addon" "$backup/"
        fi
        if ! mv -- "$pending/$addon" "$addons/$addon"; then
            [[ ! -e "$backup/$addon" ]] || mv -- "$backup/$addon" "$addons/"
            echo "Install failed; old files are in $backup" >&2; exit 1
        fi
    done
    rmdir "$pending"
    if [[ -z "$(ls -A "$backup")" ]]; then rmdir "$backup"; else echo "Previous versions: $backup"; fi
    echo "Installed OpenMap and OpenMap_MiniMap in $addons"
    found=1
done
(( found )) || { echo "No WoW Forever directory found. Set THOR_WOW_DIR to its absolute path on the Thor." >&2; exit 1; }
REMOTE
printf -v remote_cmd 'bash -c %q -- %q' "$remote" "${THOR_WOW_DIR:-}"
printf 'Uploading extracted addons to %s...\n' "$host"
tar -C "$stage" -cf - OpenMap OpenMap_MiniMap | ssh "$host" "$remote_cmd"
echo "Done. Launch WoW and enable both addons at character selection."
