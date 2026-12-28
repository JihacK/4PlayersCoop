#!/usr/bin/env bash
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
game_dir="${1:-${GAME_DIR:-}}"
if [[ -z $game_dir && -f "$root/game-dir.txt" ]]; then
    game_dir=$(head -n 1 "$root/game-dir.txt" | tr -d '\r')
fi
if [[ -z $game_dir ]]; then
    echo "Usage: $0 /path/to/game/folder" >&2
    echo "Or set GAME_DIR, or put the game folder in game-dir.txt." >&2
    exit 2
fi
if [[ ! -f "$root/vodka-coop.exe" ]]; then
    echo "Missing $root/vodka-coop.exe. Extract the complete release package." >&2
    exit 1
fi
if [[ ! -f "$root/linux/run.sh" ]]; then
    echo "Missing linux/run.sh. Start from a VODKA Continued Linux install or copy its linux/ folder here." >&2
    exit 1
fi

cd -- "$root"
export PROTONPATH="${PROTONPATH:-$HOME/.local/share/Steam/compatibilitytools.d/Proton-GE Latest}"
export LARP_DLSS_PATH="${LARP_DLSS_PATH:-$root/dlss}"
export LARP_STREAMLINE_DIR="${LARP_STREAMLINE_DIR:-$root/streamline}"
export LARP_LAZY_PIPELINES="${LARP_LAZY_PIPELINES:-1}"
export LARP_PREPARE_MODE="${LARP_PREPARE_MODE:-full}"
export LARP_PIPELINE_WORKERS="${LARP_PIPELINE_WORKERS:-12}"
main_data="${XDG_DATA_HOME:-$HOME/.local/share}/vodka/data"
export LARP_LINUX_DATA="${LARP_LINUX_DATA:-$main_data}"
export LARP_LINUX_CACHE="${LARP_LINUX_CACHE:-$HOME/.cache/vodka}"
if [[ -f "$root/bindings.ini" ]]; then
    export LARP_MNK_BINDINGS="${LARP_MNK_BINDINGS:-$root/bindings.ini}"
fi
export VICTORY_SCRIPTHOOK=1
export VICTORY_SCRIPTHOOK_DIR="${VICTORY_SCRIPTHOOK_DIR:-$root/runtime}"
export LARP_NO_MODS=1
export LARP_DUALSENSE=auto
export LARP_DS_TRIGGERS=0
export LARP_DS_HAPTICS=0
export LARP_LOG=info
export NO_COLOR=1

is_online() {
    if command -v ping >/dev/null 2>&1 && timeout 2 ping -q -c 1 -W 1 1.1.1.1 >/dev/null 2>&1; then
        return 0
    fi
    return 1
}
if ! is_online; then
    export UMU_RUNTIME_UPDATE=0 UMU_HTTP_RETRIES=0 UMU_HTTP_TIMEOUT=1
    export PROTONFIXES_DISABLE=1 PROTONFIXES_DISABLE_UPSCALERS=1
fi

wrappers=()
command -v kde-inhibit >/dev/null 2>&1 && wrappers+=(kde-inhibit --power --screenSaver)
command -v systemd-inhibit >/dev/null 2>&1 && wrappers+=(systemd-inhibit --what=idle:sleep --who="GTA VI Co-op" --why="GTA VI co-op is running")
command -v game-performance >/dev/null 2>&1 && wrappers+=(game-performance)

set +e
if ((${#wrappers[@]})); then
    "${wrappers[@]}" bash linux/run.sh "$game_dir" -- --console series-s -- -skipToIIS
else
    bash linux/run.sh "$game_dir" -- --console series-s -- -skipToIIS
fi
status=$?
set -e
if ((status != 0)); then
    echo
    echo "VODKA co-op exited with status $status. Log: $LARP_LINUX_CACHE/last-run.log"
fi
exit "$status"
