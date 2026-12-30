# Shared Wanted Level Notes

Status: **implemented on the `wanted-sharing` branch; offline regression checks pass, in-game validation pending.** This note records the design, binary evidence, lifecycle rules, tests, and remaining runtime unknowns for sharing GTA VI wanted state across the co-op crew. Windows builds remain **not tested on windows**.

## Configuration and menu

- `runtime/shvi/coop.ini` has `wanted_sharing = on|off`, defaulting to `on`.
- The F8 Co-op Menu root has a **Shared Wanted Level** row with an `ON`/`OFF` tag. Toggling it saves `wanted_sharing` to `coop.ini` immediately and updates the reconciler without clearing the game's current wanted stars.
- If any required wanted native is unavailable, the menu/status log reports that and the reconciler stays inactive. Turning the option off restores untouched solo wanted behavior.

## Binary and native evidence

GTA VI build `1794606036` exposes wanted state as a single local-player state rather than independent per-entity state:

- `GET_PLAYER_WANTED_LEVEL(Ped)` returns `int`. Its wrapper (`0x3e885a0`) routes through `0x526e340` to `0x53c100`; the entity argument is ignored and the local-player singleton is resolved.
- `VI_RAISE_PLAYER_WANTED_LEVEL(Ped, int)` returns `void`. Its wrapper (`0x3e91db0`) forwards the level through `0x3e952c0` to `0x2367480`.
- `CLEAR_PLAYER_WANTED_LEVEL(Ped)` returns `void`. Its wrapper (`0x3e83400`) routes to `0x3eb8530` and also resolves the local-player state.
- `GET_WANTED_SCORE(Ped)` (`0x3e88620` -> `0x3eaf350`) ignores its entity argument and reads global player wanted score.
- `GET_MAX_WANTED_LEVEL()` takes no arguments. `SUPPRESS_CRIME_THIS_FRAME(Ped, uint, int, int, int)` and `REPORT_CRIME(int)` are the other relevant corroborated natives.
- Wrappers and signatures match `sdk/include/shvi/natives_full.hpp` and `runtime/shvi/natives/1794606036.json`.

Because the three wanted-level natives target the local protagonist regardless of the passed entity, clones cannot maintain independent engine wanted levels. The implementation therefore treats P1's engine wanted state as the authoritative crew state instead of polling or mirroring fake per-clone values. The exact runtime difference between `VI_RAISE_PLAYER_WANTED_LEVEL` raising stars immediately versus only wanted score/threshold remains unverified without an in-game test.

## Implemented behavior

### Pure state machine (`probe/coop_wanted.h`)

`coop_wanted::Reconciler` is a testable header-only state machine:

- `parse()` reads `wanted_sharing`; only explicit `off` disables it.
- `attack_crime_level(attack, validTarget, crewTarget)` returns one star of crime pressure only for an actual attack on a valid non-crew target.
- On first active tick with gameplay and a live crew, the reconciler syncs its shared level from `GET_PLAYER_WANTED_LEVEL`, clamped to `GET_MAX_WANTED_LEVEL`.
- External engine changes are accepted as authoritative: rises are treated as scripted/mission or already-raised state, and drops are treated as scripted clears, arrests, evades, or mission drops. A drop cancels any pending clone-crime raise and opens a 600 ms crime grace window so stale clone crime state cannot immediately restore stars.
- Clone crime pressure requests a one-shot `VI_RAISE_PLAYER_WANTED_LEVEL` when it would raise the shared level above both the current shared and engine levels. Repeated ticks do not spam the native. A pending request waits up to 1200 ms for the engine to mirror; a timeout enters the same 600 ms grace window instead of retrying a stale event forever.
- During friendly-fire suppression, the pre-scuffle wanted level is captured as the baseline. If the engine rises above it, the reconciler issues `CLEAR_PLAYER_WANTED_LEVEL` followed by `VI_RAISE_PLAYER_WANTED_LEVEL(baseline)` and retries at most every 500 ms until the engine settles. A scripted drop below the baseline during or after the scuffle wins and becomes the new baseline.
- If suppression ends while the engine is still elevated, rollback remains active until the engine mirrors the baseline, so the stale elevated value is not mistaken for a fresh scripted rise.
- Disabling the option, losing gameplay/loading/arrest, or losing the last live clone resets internal state. When gameplay and a live crew return, the reconciler resyncs from the engine without applying stale pending requests.

### Plugin integration (`probe/story_probe.cpp`)

- Loads `wanted_sharing` with the existing `coop.ini` helpers and gates availability on `GET_PLAYER_WANTED_LEVEL`, `GET_MAX_WANTED_LEVEL`, `VI_RAISE_PLAYER_WANTED_LEVEL`, and `CLEAR_PLAYER_WANTED_LEVEL`.
- Samples P1's engine wanted level and max wanted once per tick while sharing is enabled and clones are alive.
- Clone shots are classified from the existing `ShotOutcome` (`hit` for native-hit/suppressed shots, `fired` for infinite-ammo and assisted shots). A shot counts as a crime only when the pending shot had a valid target that still exists and is not a crew target.
- Unarmed melee/combat task issue (`TASK_COMBAT_PED`) is also classified against its target.
- Crew targets are P1, live clones, corpses awaiting revival/removal, and actors already in the cleanup queue, independent of the Friendly Fire setting. Friendly-fire/scuffle coverage therefore does not depend on allowing crew damage.
- Friendly-fire suppression remains driven by the existing close-range health/melee detection and `SUPPRESS_CRIME_THIS_FRAME` window; the reconciler uses that same suppression window to roll back unwanted stars.
- `wantedCrimeLevel` is accumulated from the clone tick and consumed on the next frame's reconciliation, then cleared. This keeps raised stars tied to actual clone attacks rather than persistent crime state.
- Lifecycle handling follows the live crew: spawn/despawn/death/revive that changes whether any clone is alive resets or resyncs through `crewActive = !clones.empty()`. Gameplay loss, protagonist transitions, loading/save reloads, arrest, and restoration all pass through the existing non-playing guard, which resets the reconciler. Individual clone replacement while other clones remain alive does not reset the shared state because the wanted state is engine-global and the remaining crew still shares it.
- Rollback and external-change transitions are logged with rate-limited rollback lines and external/applied-raise/timeout summaries.

### Menu (`probe/coop_menu.h`)

- Added `Operation::ToggleWantedSharing`, `View::wantedSharingEnabled` (default `true`), the root-level **Shared Wanted Level** row with ON/OFF tag, an eleventh wanted-star icon, updated row icon mapping, and root layout scaling for 17 selectable rows when first added. The layout now scales for 18 selectable rows after the P2-P4 Classic Walk row was added; groups are `P L A Y E R S`, `D I S P L A Y`, `G A M E P L A Y` (starting at row 9), and `A D V A N C E D` (starting at row 15).

## Verification

- `probe/build/coop_regression.cpp` adds `test_wanted_sharing`, covering:
  - config parsing and default-on behavior;
  - crime classification for attacks, invalid targets, and crew targets;
  - initial sync, external rises and drops, grace after drops;
  - one-shot raise, engine mirror, timeout, and retry after grace;
  - friendly-fire suppression rollback, retry cadence, suppression ending while elevated, scripted drops during/after suppression, baseline changes;
  - max-level clamping, crew/gameplay lifecycle resets, disable/re-enable sync, and invalid max-level flooring;
  - mock native availability and `native_call` wrappers for `GET_PLAYER_WANTED_LEVEL`, `GET_MAX_WANTED_LEVEL`, `VI_RAISE_PLAYER_WANTED_LEVEL`, `CLEAR_PLAYER_WANTED_LEVEL`, and crime suppression;
  - menu label, ON/OFF tag, toggle operation, and settings persistence.
- Existing menu layout and navigation tests were updated for the 17th row and shifted indices.
- Builds performed manually with `clang-cl` + `lld-link` against the ScriptHook VI headers and xwin SDK/CRT. `/EHa` is required in this clang-cl build so the trainer's SEH-guarded task reads keep working under Wine. `coop_regression.exe` passed all checks under Wine; `story_probe.asi` compiles and links. The installed runtime plugin was not overwritten during this verification.

## Remaining unknowns and limitations

- **Not tested in game yet.** No in-game run has verified that clone attacks plus the reconciler raise P1's displayed/engine wanted stars as intended, nor how quickly the engine mirrors `VI_RAISE_PLAYER_WANTED_LEVEL`.
- Whether clone peds naturally generate engine crimes that reach P1's wanted state is unverified; the reconciler adds explicit clone-crime raises so it does not rely on that assumption.
- Police dispatch, targeting, evasion, arrest, scanner/audio, and HUD behavior for clones remain engine/unverified behavior. There is no separate police-target coordination or per-clone wanted state.
- Only direct clone firearm attacks and unarmed melee/combat task issues are classified by the plugin. Vehicle crimes, explosions, fire, thrown weapons, reckless driving, and property damage by clones are not explicitly converted into shared wanted raises.
- `VI_RAISE_PLAYER_WANTED_LEVEL` exact semantics (immediate star increase versus score-only/threshold behavior) remain unverified in-game as noted above.
- Scripted/mission wanted changes are accepted when observed as engine changes, but a scripted wanted rise occurring during an active friendly-fire suppression window is treated as scuffle escalation and rolled back until suppression ends. This trade-off prioritizes the friendly-fire requirement; in-game mission testing is still needed.
- Windows binaries remain **not tested on windows**.
