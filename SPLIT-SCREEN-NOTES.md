# Split-Screen Co-op Notes (Postponed)

Status: **postponed, not part of the shipping fork build.** Phases A and B were implemented and verified locally in the `vodka-port2` worktree, then parked before Phase C and before any release packaging or push.

- Fork repo: `~/Games/vodka-coop-port/4PlayersCoop`
- Host patch worktree: `~/Games/vodka-coop-port/vodka-port2`
- Host branch: `spike-split-render` in `vodka-port2` (not merged into `coop-port`; kept local because the host repo has no fork remote)
- Published fork branch: `split-screen` in `JihacK/4PlayersCoop` (split probe source, these notes, and the host split patch)
- Host split patch: `patches/vodka-continued-1.1.3-split-screen.patch`, applying on top of `vodka-continued-1.1.3` plus `patches/vodka-continued-1.1.3-coop.patch`
- Test install: `~/Games/vodka-coop` (main `~/Games/vodka` remains untouched)
- Last deployed test executable: `25d9ce5aa859dbbd8d1d149f62bc71c07c66997e5096a886f8512f853f3aad` (Phase B2)
- Plugin camera source: fork commit `3c122bf` (`probe: synthesize and publish P2 camera for split-screen`), rebased onto upstream v2.2.0 on 2026-12-30
- Phase A plugin artifact hash used in tests: `1db52eb5a9d3f055a23e6d4b298917a905a1f6ba73acbb158124a979662bebb5`
- Evidence logs/captures were in `/tmp/opencode/phaseA-evidence`, `phaseB1-evidence`, `phaseB-evidence`; those temporary files are not retained in the repo.

## Implemented design

### Phase A — real split activation and P2 camera

Commit `bbfb2f15` (parent spike `1c8efe19`, based on `fe81cfbd`).

- Gated split rendering on a live two-player co-op state (`story_probe.asi` P2 spawned) plus environment variable `LARP_SPLIT=1`.
- Runs the title's render pass twice per frame: pass 1 for P1, pass 2 for P2.
- Composites top/bottom split only when pass 2 ran that frame; otherwise falls back to single view.
- Bypasses DLSS/FG/warp/framesharpen while split in this phase.
- P2's pose comes from the plugin's real synthesized third-person camera:
  - `probe/story_probe.cpp`: `SplitP2Camera` + `P2CameraWriter`
  - `probe/coop_input_bridge.{h,cpp}`: seqlock-protected `P2Camera` fields appended to the 176-byte shared input page (P2 sequence/active/FOV/4x4 pose at offsets 96..175).
- Verified Phase A: true top/bottom split (P1 top, P2 bottom), one clean FG pause at activation, zero `getTaggedResource` errors, zero panics. With P2 spawned but `LARP_SPLIT` not set, the game stayed normal single view with DLSS-G running.

### Phase B1 — per-player DLSS Super Resolution

Commit `bd79af52`.

- `crates/larp-gpu/src/dlss.rs` gives split pass 2 its own NGX SR feature slot (`Context.feature_p2`), temporal history, and dispatch counter (`sr_dispatches_p2`).
- Pass 1/non-split uses the primary stream; pass 2 uses the P2 stream.
- Ray Reconstruction stays on the P1 stream and is skipped for pass 2.
- P2 stream is released when split is no longer active.
- Verified: `DLSS: first frame evaluated stream="P2 split" input=960x544 output=1920x1080`, P1 keeps its own stream, ~30–33 real fps, no errors/panics.

### Phase B2 — per-player DLSS-G frame generation

Commit `00748832`.

- Uses Streamline 2.14.16 multi-viewport DLSS-G: viewport 0 = P1 top half, viewport 1 = P2 bottom half.
- Per-viewport rendering inputs:
  - Centre-band depth/motion-vector copies (`960x272`, format 19/34) cropped from rows `h/4..3h/4`, with doubled vertical motion-vector scale.
  - Two `1920x540` HUD-less band textures copied from each view before UI planes.
  - Per-player cropped camera constants from `View::band()` (half vertical FOV, doubled aspect ratio, clip-space Y scaled by 2 / inverse halved).
  - Per-viewport back-buffer rectangle tag, options, state query, and temporal history.
- Pairing fix for the title's present thread:
  - Pass 1 inputs are staged in `SPLIT_STAGE`; pass 2 pairs them into one `FramePair` published at pass 2's list submission.
  - With split active and DLSS-G wanted, `queue::present` skips the present between pass 1 and pass 2 (`dlssfg::skip_split_present`), so only complete frames are presented and tagged.
  - Streamline DLSS-G therefore receives complete paired frames with both P1 and P2 inputs.
- Verified (Phase B2 build):
  - `DLSS frame generation: running status=0x0 presented_each=2 most_generated=1 hudless=true` sustained while focused.
  - 4648/4648 trace presents carried `p1=true p2=true`.
  - Live overlay read 26–27 FPS shown from 13–14 real FPS in split; captures showed distinct P1/P2 views.
  - Single-player FG stayed at `presented_each=2` before P2 spawn.
  - Zero panics, zero `getTaggedResource`, zero `slSetConstants`/`slSetTagForFrame` failures.
  - `setDynamicMFGParams` errors are pre-existing baseline Streamline/Wine noise.

## Known issues and risks

### Flickering / freezing of the top or bottom view (unresolved, reported)

This was the next thing being investigated when the feature was postponed. Likely causes, in rough order of suspicion:

1. **Present pacing / torn mid-frame presents.**
   - Split renders two full passes (~65–75 ms together) while the title's present thread still presents at ~30 Hz.
   - The present between pass 1 and pass 2 is skipped only when split is active **and DLSS-G is wanted**. With FG off/paused, FSR FG, or a timing miss in `skip_split_present`, the mid-render present can show a new top half with an old bottom half (or vice versa), which looks like flicker/tearing.
   - Pairing state (`SPLIT_STAGE`, `SUBMITTED`, `pending_pair`, `PENDING_ANY`) is heuristic around pass submission vs present; a late/failed pass 2 or a skipped-present race could leave one view stale or frozen for a frame.
2. **Incomplete split redirect coverage for clears/copies.**
   - Pass 2 redirects scene render-target binds, but clears/copies/texture snapshots also touch the shared scene targets. Only RTV bind coverage was audited before postponing; an unredirected clear/copy could wipe or mix one half.
3. **Streamline multi-viewport assumptions.**
   - Per-viewport `kBufferTypeBackbuffer` tagging uses a null resource with lifecycle 0 and an extent rectangle; this shape was not verified against the official SDK runtime. Wrong tag/lifecycle or back-buffer sub-rect handling can make DLSS-G generate from a half-updated view.
   - `slDLSSGSetOptions`/state/constants per viewport are version-sensitive and running on Streamline 2.14.16-rc2 + Wine/Proton.
4. **DLSS-G pacing and sync-present warnings.**
   - Occasional baseline `Couldn't lock the mutex on sync present - will skip the present` and `Frame rate over 100.00ms, reseting frame timer` warnings were seen around FG transitions/hitches; skipping a present can present as a brief freeze.
5. **VRAM pressure on 8 GB GPU.**
   - Test laptop is an RTX 4060 Laptop with 8 GB. Card usage rose from ~6938 MB single view to ~7229 MB split+second DLSS+two-viewport FG (+~290 MB); the game already showed a “VRAM nearly full” advisor alert before split at current settings. Texture streaming thinning still runs, but the extra headroom cost can cause hitches/flicker.
6. **HUD/UI not split yet (Phase C pending).**
   - HUD-less bands are copied before UI planes, and UI/HUD rendering is still shared across both views. A shared/imGui or title HUD element can draw at the wrong scale/position on one half or appear/disappear between presents.
7. **First-activation and transient states.**
   - Activation frame logs one `no_p2_texture` pause while the P2 texture is created by the first pass-2 RTV redirect; later frames are fine. DLSS-G also showed one-time pauses/re-arm after focus loss, which should be excluded when diagnosing.

To diagnose: run with `LARP_FG_TRACE=1`, compare split with DLSS-G enabled vs disabled (`frame_generation=0` / FSR FG), record which half freezes, and check present/pass trace for `p1=false`/`p2=false`, skipped-present counts, duplicate/missing `FramePair`s, clear/copy redirects, and VRAM usage at the moment of the artifact.

## Not done yet

- **Phase C (per-player HUD/input/pause):** not started. Split still shares HUD/keyboard focus/pause and UI behavior; input routing and per-player HUD ownership were planned for Phase C.
- No per-player Ray Reconstruction (RR stays on P1 stream; P2 is Super Resolution only).
- Only DLSS-G works for split frame generation; FSR/XeSS FG pauses to plain split.
- Split is experimental and gated behind `LARP_SPLIT=1`; default shipping behavior remains the existing shared-screen co-op.
- Runtime release packaging for split was not done; the deployed test executable is a local build only.
- Plugin source now includes upstream v2.2.0 probe changes plus the P2 camera commit `3c122bf`; the deployed test plugin binary is the older Phase A artifact and would need rebuilding from current source before further split testing.

## Resume checklist

1. Build host from the parked branch (clean stale `vodka-coop.exe`/`game_scarlett_master.exe` first):

   ```bash
   cd ~/Games/vodka-coop-port/vodka-port2
   PATH="$HOME/.cargo/bin:$HOME/.local/opt/dxc/usr/bin:$PATH" \
   LD_LIBRARY_PATH="$HOME/.local/opt/dxc/usr/lib" \
   DXC="$HOME/.local/opt/dxc/usr/bin/dxc" \
   RUSTUP_TOOLCHAIN=1.98.1 RUSTFLAGS="-C target-cpu=x86-64-v3" \
   cargo xwin build --locked --release --target x86_64-pc-windows-msvc -p larp
   ```

   Copy `target/x86_64-pc-windows-msvc/release/vodka.exe` to `~/Games/vodka-coop/vodka-coop.exe`.

2. Rebuild `story_probe.asi` from fork source at `86862d5` using the established `clang-cl`/`lld-link` workflow and deploy to `~/Games/vodka-coop/runtime/shvi/plugins/story_probe.asi` (keep a backup).

3. Launch via `~/Games/vodka-coop/play-vodka-coop.sh` with `LARP_SPLIT=1` (optionally `LARP_FG_TRACE=1`), focus the game window, load Story Mode, open F8 menu, create P2, and confirm `P2 READY`.

4. Reproduce the flicker/freeze issue and isolate it:
   - DLSS-G on vs off vs FSR FG.
   - Check pass 1/2 pairing trace and skipped-present race.
   - Audit clear/copy/texture-snapshot redirection in pass 2.
   - Test under lower VRAM settings and watch card memory logs.
   - Verify Streamline back-buffer sub-rect tag semantics.

5. Only after the artifact is understood, implement Phase C (per-player HUD, input routing, pause isolation) and decide whether split is ready for an opt-in release. Do not push or publish without explicit approval.

## Reference files

- `~/Games/vodka-coop-port/vodka-port2/crates/larp-gpu/src/dlssfg.rs` — FramePair pairing, band capture, HUD-less bands, per-viewport DLSS-G, trace.
- `~/Games/vodka-coop-port/vodka-port2/crates/larp-gpu/src/streamline.rs` — per-viewport constants/tags/options/state helpers.
- `~/Games/vodka-coop-port/vodka-port2/crates/larp-gpu/src/dlss.rs` — per-player SR feature slot/history.
- `~/Games/vodka-coop-port/vodka-port2/crates/larp-gpu/src/split.rs` — P2 resource/split active frame state.
- `~/Games/vodka-coop-port/vodka-port2/crates/larp-gpu/src/queue.rs` — skipped mid-render present.
- `~/Games/vodka-coop-port/vodka-port2/apps/larp/src/subrender.rs` — doubled render pass/camera setup.
- `probe/story_probe.cpp`, `probe/coop_input_bridge.{h,cpp}` — P2 camera synthesis/publication.
