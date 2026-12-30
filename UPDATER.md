# Manual co-op updater

`scripts/update-coop.sh` rebuilds `vodka-coop.exe` when VODKA Continued publishes a new stable release. It runs when you call it. This fork does not install a timer or background service.

## What the updater does

The script checks the latest stable `vodka-continued-*` tag, rebases the `coop-port` branch onto that tag, builds the Windows executable with `cargo-xwin`, and replaces the live executable only after the build succeeds. It leaves the previous executable at `vodka-coop.exe.bak`.

The script updates `vodka-coop.exe` only. It does not update `story_probe.asi`, `shvi_core.dll`, `coop.ini`, `natives/1794606036.json`, saves, or settings. Check those files when a new host changes the ScriptHook VI ABI or input bridge.

## Requirements

- Linux machine with Git, Bash, Rust 1.98.1, `cargo-xwin`, and the DirectX Shader Compiler (`dxc`) used by VODKA Continued
- A VODKA Continued source checkout on the `coop-port` branch, with the co-op port commit applied on top of a stable tag
- A co-op runtime folder such as `~/Games/vodka-coop` containing `vodka-coop.exe`
- Network access to fetch tags, and enough disk space for the Rust build

The default paths are `~/Games/vodka-coop-port/vodka-port2` for the source checkout and `~/Games/vodka-coop` for the runtime folder. Set the environment variables below to use other paths.

| Variable | Default | Purpose |
| --- | --- | --- |
| `COOP_PORT_DIR` | `~/Games/vodka-coop-port/vodka-port2` | VODKA Continued source checkout on branch `coop-port` |
| `COOP_DIR` | `~/Games/vodka-coop` | Folder containing `vodka-coop.exe` |
| `COOP_BRANCH` | `coop-port` | Branch the script rebases and builds |
| `COOP_UPDATER_STATE` | `~/Games/vodka-coop-port/updater` | Folder for `update.log`, `lock`, and `base-tag` |

The script also reads these tool paths from the environment or its defaults: `~/.cargo/bin`, `~/.local/opt/dxc/usr/bin/dxc`, and `~/.local/opt/dxc/usr/lib`. Adjust those paths in the script if your toolchain lives elsewhere.

## One-time setup

Start from a VODKA Continued checkout and a `coop-port` branch. The branch must contain the host co-op patch as a commit above the upstream tag. The checked-out branch must be clean.

```bash
git clone https://git.gtahub.st/ClemEsBot1/vodka-continued.git \
  "$HOME/Games/vodka-coop-port/vodka-port2"
cd "$HOME/Games/vodka-coop-port/vodka-port2"
git checkout -b coop-port vodka-continued-1.1.4
git apply /path/to/4PlayersCoop/patches/vodka-continued-1.1.4-coop.patch
git add -A
git commit -m "Port 4PlayersCoop to VODKA Continued"
mkdir -p "$HOME/Games/vodka-coop-port/updater"
printf 'vodka-continued-1.1.4\n' > "$HOME/Games/vodka-coop-port/updater/base-tag"
```

If you already have a working co-op port branch, keep its existing base tag in `updater/base-tag`. The script uses that file to compare the current base against the latest upstream tag.

## Run an update

Run the script manually from the fork checkout or from any folder:

```bash
~/Games/vodka-coop-port/4PlayersCoop/scripts/update-coop.sh
```

With custom paths:

```bash
COOP_PORT_DIR="$HOME/src/vodka-continued-coop" \
COOP_DIR="$HOME/Games/vodka-coop" \
~/Games/vodka-coop-port/4PlayersCoop/scripts/update-coop.sh
```

The script prints one status line per step. Check the exit code before launching the game.

## What the script checks

The updater follows this order and stops on errors:

1. Refuses to run when the source worktree has uncommitted changes.
2. Switches to `COOP_BRANCH` when another branch is checked out.
3. Fetches tags and ignores pre-release tags with `alpha`, `beta`, or `rc`.
4. Stops when the current base matches the latest stable tag.
5. Rebases the branch onto the latest tag. A conflict leaves the current source and executable in place.
6. Builds with `cargo xwin build --locked --release --target x86_64-pc-windows-msvc -p larp` for Rust 1.98.1 and `x86-64-v3`.
7. Copies the new executable to `vodka-coop.exe.new`, saves the old executable as `vodka-coop.exe.bak`, and renames the new file into place.
8. Writes the new tag to `updater/base-tag` and sends a desktop notification when `notify-send` is available.

If the build fails, the script resets the source branch to its previous commit and leaves `vodka-coop.exe` untouched.

## Logs and rollback

The script appends output to `~/Games/vodka-coop-port/updater/update.log`. Keep the last section of that file when reporting an update failure.

To roll back the executable, copy the backup over the live file:

```bash
cp -p ~/Games/vodka-coop/vodka-coop.exe.bak ~/Games/vodka-coop/vodka-coop.exe
```

To roll back the source branch, reset it to the previous commit shown in `git reflog`. Then write the old tag to `updater/base-tag` so the next run uses the correct baseline.

## After each update

Test the updated build before relying on it. Launch co-op, press **F8**, and verify the Co-op menu opens. Confirm that P1 and P2 respond on their assigned devices, then check `shvi.log` for `story_probe: loaded` and `story_probe: P2 READY`.

The updater does not create a timer. Run it by hand when you want to check for a new VODKA Continued release.
