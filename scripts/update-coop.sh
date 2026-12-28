#!/usr/bin/env bash
set -euo pipefail

PORT_DIR="${COOP_PORT_DIR:-$HOME/Games/vodka-coop-port/vodka-port2}"
COOP_DIR="${COOP_DIR:-$HOME/Games/vodka-coop}"
BRANCH="${COOP_BRANCH:-coop-port}"
STATE_DIR="${COOP_UPDATER_STATE:-$HOME/Games/vodka-coop-port/updater}"
LOG="$STATE_DIR/update.log"
BASE_FILE="$STATE_DIR/base-tag"
LOCK_FILE="$STATE_DIR/lock"

mkdir -p "$STATE_DIR"
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
    echo "another update is already running" >&2
    exit 0
fi

log() {
    printf '[%s] %s\n' "$(date -Is)" "$*" | tee -a "$LOG"
}

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send "VODKA co-op updater" "$1" || true
    fi
}

cd "$PORT_DIR"

if ! git diff --quiet || ! git diff --cached --quiet; then
    log "ERROR: working tree is dirty in $PORT_DIR; refusing to update"
    notify "Update skipped: dirty worktree"
    exit 1
fi

if ! git show-ref --verify --quiet "refs/heads/$BRANCH"; then
    log "ERROR: branch $BRANCH not found in $PORT_DIR"
    exit 1
fi

if [ "$(git rev-parse --abbrev-ref HEAD)" != "$BRANCH" ]; then
    git switch "$BRANCH" >>"$LOG" 2>&1
fi

if ! GIT_TERMINAL_PROMPT=0 timeout 120 git fetch --tags --prune --quiet origin >>"$LOG" 2>&1; then
    log "WARN: could not fetch tags from origin; keeping current build"
    exit 0
fi

latest=$(git tag -l 'vodka-continued-*' | grep -Ev -- '-(alpha|beta|rc)(\.|$)' | sort -V | tail -n1 || true)
if [ -z "$latest" ]; then
    log "WARN: no stable vodka-continued tag found"
    exit 0
fi

if [ -f "$BASE_FILE" ]; then
    current_base=$(cat "$BASE_FILE")
else
    current_base=$(git tag --points-at "$BRANCH^" | grep '^vodka-continued-' | sort -V | tail -n1 || true)
fi

if [ -z "$current_base" ] || [ "$current_base" = "$latest" ]; then
    log "Already up to date on $latest"
    exit 0
fi

newest=$(printf '%s\n%s\n' "$current_base" "$latest" | sort -V | tail -n1)
if [ "$newest" != "$latest" ]; then
    log "Current base $current_base is newer than latest tag $latest; nothing to do"
    exit 0
fi

old_head=$(git rev-parse "$BRANCH")
log "Updating $BRANCH from $current_base to $latest"

if ! git rebase --onto "$latest" "$current_base" "$BRANCH" >>"$LOG" 2>&1; then
    git rebase --abort >>"$LOG" 2>&1 || true
    log "ERROR: rebase onto $latest conflicted; kept existing source and executable"
    notify "Update to $latest failed (rebase conflict); current build kept"
    exit 1
fi

export PATH="$HOME/.cargo/bin:$HOME/.local/opt/dxc/usr/bin:$PATH"
export LD_LIBRARY_PATH="$HOME/.local/opt/dxc/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export DXC="$HOME/.local/opt/dxc/usr/bin/dxc"
export RUSTUP_TOOLCHAIN=1.98.1
export RUSTFLAGS="-C target-cpu=x86-64-v3"

log "Building $latest ..."
if ! cargo xwin build --locked --release --target x86_64-pc-windows-msvc -p larp >>"$LOG" 2>&1; then
    log "ERROR: build failed for $latest; rolling source back to $current_base"
    git reset --hard "$old_head" >>"$LOG" 2>&1
    notify "Update to $latest failed (build); current build kept"
    exit 1
fi

built="$PORT_DIR/target/x86_64-pc-windows-msvc/release/vodka.exe"
if [ ! -f "$built" ]; then
    log "ERROR: build completed without producing $built"
    git reset --hard "$old_head" >>"$LOG" 2>&1
    exit 1
fi

staged="$COOP_DIR/vodka-coop.exe.new"
cp -f "$built" "$staged"
chmod 755 "$staged"
if [ -f "$COOP_DIR/vodka-coop.exe" ]; then
    cp -p "$COOP_DIR/vodka-coop.exe" "$COOP_DIR/vodka-coop.exe.bak"
fi
mv -f "$staged" "$COOP_DIR/vodka-coop.exe"
printf '%s\n' "$latest" > "$BASE_FILE.tmp"
mv -f "$BASE_FILE.tmp" "$BASE_FILE"

log "Updated vodka-coop.exe to $latest ($(git rev-parse --short HEAD))"
notify "Updated VODKA co-op to $latest"
