# 4PlayersCoop for VODKA Continued

This fork is based on 4PlayersCoop v2.2.0 and targets VODKA Continued 1.1.4 on Linux and Windows. It adds local shared-screen co-op for up to four players, keeps the original 4PlayersCoop source by vyksav, and includes the host patch needed for VODKA Continued.

**Status:** Updated for VODKA Continued 1.1.4; Shared Wanted Level and P2-P4 Classic Walk manually tested on Linux. Not tested on Windows.

> **Warning: Back up your save file before installing or launching co-op.** This fork uses the same save folder as your VODKA Continued installation. A crash, mod bug, or host update can corrupt the shared save. Copy your saves folder to another location before your first launch. See `IMPORTANT-BACKUP-SAVES.txt` in the release archive.

[Install on Windows](#install-on-windows) · [Install on Linux](#install-on-linux) · [Manual updater](UPDATER.md) · [Controls](CONTROLS.md) · [Original project by vyksav](https://github.com/vyksav/4PlayersCoop)

![Shared-screen co-op in GTA VI Story Mode](docs/GTAVI-Coop-Image1.jpg)

## What this fork changes

- Adds `patches/vodka-continued-1.1.4-coop.patch` for VODKA Continued 1.1.4. The patch wires 4PlayersCoop into the VODKA Continued host, routes co-op input and camera ownership, isolates pause input, and prevents keyboard actions from leaking between players.
- Disables VODKA Continued’s first-person FOV override while ScriptHook VI owns the co-op camera.
- Keeps the bundled 4PlayersCoop runtime files (`shvi_core.dll`, `story_probe.asi`, `coop.ini`, and `natives/1794606036.json`).
- Adds **Shared Wanted Level** (`wanted_sharing = on|off` in `coop.ini`, default `on`; toggle in the F8 menu). The crew uses P1's engine wanted level; clone attacks on valid non-crew targets request a shared raise, friendly-fire scuffles are suppressed and rolled back, and scripted wanted changes remain authoritative. See [WANTED-LEVEL-SHARING-NOTES.md](WANTED-LEVEL-SHARING-NOTES.md) for binary evidence, lifecycle behavior, and unverified in-game caveats.
- Adds **P2-P4 Classic Walk** (`classic_walk = on|off` in `coop.ini`, default `off`; toggle in the F8 menu) so P2–P4 walk at a fixed pace at full stick deflection. Tap **L3** to toggle fixed jog pace; hold **L3**, **A/Cross**, or **Shift** to sprint. Sprinting with Classic Walk enabled uses a 9 m movement target. P1 and driving controls are unchanged.
- Adds `Play-Vodka-Coop.cmd` with `scripts/launch-vodka-coop.ps1` for Windows, and `play-vodka-coop.sh` for Linux.
- Adds `scripts/update-coop.sh` and [UPDATER.md](UPDATER.md) for manual updates when VODKA Continued publishes a new stable tag.

## Requirements

| Item | Requirement |
| --- | --- |
| Game | Your own GTA VI Xbox Series build `1.0.2.1` with `game_scarlett_master.exe` timestamp `1794606036` |
| Host | VODKA Continued 1.1.4 on Windows 10/11 x64 or Linux through Proton/umu |
| CPU | x86-64-v3 (AVX2) |
| Input | One device per player. Keyboard and mouse count as one device. Xbox/XInput and native USB/Bluetooth PlayStation controllers work at the same time. |
| Saves | Shared with VODKA Continued. Back up your save folder before installing or updating. |

The mod runs in offline Story Mode. It has no built-in network multiplayer. Use a desktop-streaming tool such as Parsec when remote players need to join, and assign each guest only their own input device.

## Install on Windows

1. Install VODKA Continued 1.1.4 for Windows and confirm that Story Mode starts with your game folder configured.
2. **Back up your VODKA Continued save folder before you continue.** The release archive also includes `IMPORTANT-BACKUP-SAVES.txt` with this warning.
3. Download the Windows release archive from [Releases](https://github.com/JihacK/4PlayersCoop/releases) and extract it into your VODKA Continued folder or a separate co-op folder. Keep `vodka-coop.exe` beside the VODKA Continued runtime DLLs and folders (`d3dcompiler_47.dll`, `SDL3.dll`, `dlss`, `streamline`, and `shader-replace` when present). Place the co-op files in this layout:

```text
Play-Vodka-Coop.cmd
IMPORTANT-BACKUP-SAVES.txt
scripts/launch-vodka-coop.ps1
vodka-coop.exe
runtime/
  shvi/
    shvi_core.dll
    coop.ini
    natives/1794606036.json
    plugins/story_probe.asi
```

4. The launcher uses the same data folder and save files as VODKA Continued. It reads the path from `launcher-config.json`, or uses `%APPDATA%\app.skuza.vodka\data` when no config file is found. You do not need to copy saves. Set `LARP_DATA_DIR` only when your data lives in a custom folder.
5. Close VODKA Continued and its launcher. Run `Play-Vodka-Coop.cmd` with the game folder as an argument, or create `game-dir.txt` next to the script with the game folder on the first line:

```bat
Play-Vodka-Coop.cmd "D:\Games\GTA VI\Game"
```

The launcher uses the folder you pass, otherwise it reads `launcher-config.json` from the co-op folder or `%APPDATA%\app.skuza.vodka`, then `game-dir.txt`. Run `Play-Vodka-Coop.cmd -Check` to validate paths and files before starting the game. Once you can move in Story Mode, press **F8** and select **P2 → Create P2**.

## Install on Linux

1. Install VODKA Continued 1.1.4 for Linux with a working Proton runtime and a configured game folder. Confirm that single-player Story Mode starts before adding co-op.
2. **Back up your VODKA Continued save folder before you continue.** The default save folder is `~/.local/share/vodka/data/7952987A/saves`. The release archive also includes `IMPORTANT-BACKUP-SAVES.txt` with this warning.
3. Download the Linux release archive from [Releases](https://github.com/JihacK/4PlayersCoop/releases) and extract it into a separate co-op folder so the co-op files stay apart from your main VODKA Continued install. Saves still use the main VODKA Continued data folder:

```bash
mkdir -p ~/Games/vodka-coop
tar -xzf 4PlayersCoop-*-Linux-x64.tar.gz -C ~/Games/vodka-coop --strip-components=1
```

4. The release archive includes `linux/`, `d3dcompiler_47.dll`, `SDL3.dll`, and `bindings.ini`. Copy or link the runtime folders from your VODKA Continued installation (`dlss`, `streamline`, and `shader-replace`):

```bash
ln -s ~/Games/vodka/dlss ~/Games/vodka-coop/dlss
ln -s ~/Games/vodka/streamline ~/Games/vodka-coop/streamline
ln -s ~/Games/vodka/shader-replace ~/Games/vodka-coop/shader-replace
```

5. The launcher uses the same data folder and save files as VODKA Continued. By default it points `LARP_LINUX_DATA` at `${XDG_DATA_HOME:-~/.local/share}/vodka/data`. Set `LARP_LINUX_DATA` only when your data lives in a custom folder.
6. Start the game with the Linux launcher in the co-op folder:

```bash
cd ~/Games/vodka-coop
./play-vodka-coop.sh "/path/to/game/folder"
```

The script finds the game folder from the first argument, `GAME_DIR`, or `game-dir.txt`. It sets the VODKA Continued environment and runs `linux/run.sh` with the co-op executable. On first launch, wait for Story Mode to load, press **F8**, and create P2. Confirm that the save you backed up is still intact before you continue playing.

Check the host log at `~/.cache/vodka/last-run.log` and the plugin log at `~/Games/vodka-coop/runtime/shvi/shvi.log`. A working launch logs `COOP camera`, `ScriptHook VI core`, `story_probe: loaded (actor lifecycle, co-op ABI 1.8)`, and `story_probe: P2 READY (device=KB)` or the device you assigned to P2.

## Build from source

The host patch in this repository applies to VODKA Continued 1.1.4:

```bash
git clone https://git.gtahub.st/ClemEsBot1/vodka-continued.git
cd vodka-continued
git checkout vodka-continued-1.1.4
git apply /path/to/4PlayersCoop/patches/vodka-continued-1.1.4-coop.patch
```

Build the host with Rust 1.98.1 for `x86_64-pc-windows-msvc`. On Linux, the updater uses `cargo-xwin` and a DXC binary for shader compilation. On Windows, use an x64 MSVC developer shell and `cargo build --release --target x86_64-pc-windows-msvc -p larp`. Set `RUSTFLAGS="-C target-cpu=x86-64-v3"` for both builds.

The plugin source lives in `probe/`. Build `story_probe.asi` from this fork with the ScriptHook VI SDK and ABI 1.8. See [BUILD.md](BUILD.md) for the upstream build flow and [UPDATER.md](UPDATER.md) for the Linux cross-build updater. The fork source change for the F8 menu is in `probe/coop_menu.h`.

## Manual updates

Run `scripts/update-coop.sh` manually when VODKA Continued publishes a new stable release. The script fetches tags, rebases the `coop-port` worktree, rebuilds `vodka-coop.exe` with `cargo-xwin`, and replaces the executable only after a successful build. It does not install a timer. See [UPDATER.md](UPDATER.md) for setup, environment variables, rollback, and log locations.

## Controls and F8 menu

P1 controls the protagonist. Each player from P2 to P4 controls a clone. Open the Co-op menu with **F8** or the controller shortcut shown in [CONTROLS.md](CONTROLS.md). Choose each player’s device on their page before creating clones. Only P1 and the keyboard player can pause the game. P2 to P4 controllers cannot trigger pause by accident. The **Shared Wanted Level** switch lives in the F8 menu's Gameplay section and saves to `coop.ini`.

## Known limitations

- Clones implement a subset of native GTA VI actions and some ambient behavior has no dedicated co-op rules.
- Shared Wanted Level uses GTA VI's single local-player wanted state and adds clone crime detection for direct shots and unarmed melee/combat tasks. Shared Wanted Level and Classic Walk were manually tested in-game on Linux; police dispatch/targeting is not separately coordinated, and vehicle/explosion/property crimes by clones are not explicitly converted into shared wanted raises. See [WANTED-LEVEL-SHARING-NOTES.md](WANTED-LEVEL-SHARING-NOTES.md). Windows builds are **not tested on windows**.
- The keyboard clone on foot uses P1’s camera frame for movement and auto-aim. Use a controller for each clone when each player needs independent stick look.
- Assign one device per player. Do not expose a DualShock 4 or DualSense through a virtual Xbox wrapper while using its native HID mode.
- VODKA Continued 1.1.4 is the targeted host. A new VODKA Continued tag can change host internals, so test the F8 menu, input ownership, and camera after each update.
- This project contains no game files and is not affiliated with Rockstar Games or Take-Two Interactive.

## Credits and source

Original 4PlayersCoop source, binaries, documentation, and gameplay design by [vyksav](https://github.com/vyksav/4PlayersCoop). The upstream source is available at [vyksav/4PlayersCoop](https://github.com/vyksav/4PlayersCoop), and release files are published on the [upstream releases page](https://github.com/vyksav/4PlayersCoop/releases).

VODKA Continued is maintained by ClemEsBot1 and contributors, based on VODKA by skuza. ScriptHook VI, MinHook, Dear ImGui, Zydis, Zycore, and the other bundled components retain their upstream licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and the `licenses/` folder.

This fork’s changes and corresponding source are in this repository. The project is licensed under [GPL-3.0-or-later](LICENSE).
