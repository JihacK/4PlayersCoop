# Sharing Wanted Level Notes (Postponed)

Status: **postponed, not implemented.** This is the planned/design note for sharing GTA VI wanted level across co-op players, parked together with the broader clone/police/wanted feature work.

## Current behavior and relevant code

Only P1 is a real game player; P2–P4 are spawned peds/clones managed by `story_probe.asi`.

- `probe/story_probe.cpp` calls `SET_RELATIONSHIP_GROUP_AFFECTS_WANTED_LEVEL(playerRel, false)` for clone relationship groups, so the shared relationship group does not escalate wanted level.
- While Friendly Fire is enabled, close-range clone combat triggers a 600 ms crime grace window and calls `SUPPRESS_CRIME_THIS_FRAME(player, 0, 0, 0, 0)` to avoid P1 getting wanted stars for scuffles/damage to allied clones.
- `SUPPRESS_CRIME_THIS_FRAME` is also used because clone combat/damage can otherwise attribute crimes to P1.
- Current documentation already lists this as a limitation: police response, wanted levels, and some ambient behavior have no dedicated co-op rules.
- Existing code symbols to inspect when resuming: `apply_clone_relationship`, `suppressCrimeUntil`, `hasRelAffectsWanted`, `hasSuppressCrime`, clone tick loop, F8 menu/settings loader (`load_coop_setting`), and `runtime/shvi/natives/1794606036.json`.

There is no shared wanted-level state, no per-player wanted tracking, no police targeting coordination, and no UI/setting for it today.

## Intended feature

Make co-op feel like a crew sharing one wanted level:

- When any player commits a crime (shooting, hitting/killing NPCs, stealing/damaging vehicles, explosions, etc.), the co-op crew's wanted level rises consistently.
- Wanted stars shown/active are shared across P1–P4; clearing or losing police clears the shared level.
- Police respond appropriately to the crew: ideally the actual offender, or the crew when sharing is enabled; avoid four independent police systems spawning duplicate responses.
- Friendly fire and co-op scuffles must not add wanted stars.
- Player spawn/despawn/death/revive, vehicle occupancy changes, and save/load must not desync wanted state.
- Scripted/mission wanted levels (setpieces that set or clear wanted level) must keep working.
- Prefer a config switch in `runtime/shvi/coop.ini`, e.g. `wanted_sharing = on|off`, with sensible default decided before shipping.

## Open design questions

1. **Shared crew level vs independent levels:** “sharing wanted level” implies one shared crew level. Confirm whether all players should be treated as wanted equally or whether only the offender should be chased while others share the stars.
2. **Police targeting:** Should police chase the offender, the nearest crew member, or all wanted players? Is it acceptable for all clones to become valid police targets?
3. **Default setting/name:** On by default or opt-in? `wanted_sharing` key name and whether it can be toggled from the F8 menu.
4. **PvP/Friendly Fire:** Keep current suppression; decide if deliberate PvP (when Friendly Fire is on) should ever raise wanted level.
5. **Missions/scripts:** How to detect and defer to scripted wanted-level changes instead of fighting them each tick.

## Native API research needed

The GTA VI native table at `runtime/shvi/natives/1794606036.json` lists candidate natives, but confidence varies and signatures must be verified in-game/against the runtime before relying on them. Notably, many wanted/crime natives take an **entity** argument rather than a player index, which is promising for clones but needs behaviour testing.

Candidates from the table (confidence as recorded in the JSON):

- `GET_PLAYER_WANTED_LEVEL` — verified-medium
- `CLEAR_PLAYER_WANTED_LEVEL` — verified-medium
- `SET_MAX_WANTED_LEVEL` — verified-high
- `SET_POLICE_IGNORE_PLAYER` — inferred-high
- `GET_WANTED_SCORE` — corroborated
- `REPORT_CRIME` — corroborated
- `REPORT_POLICE_SPOTTED_PLAYER` — corroborated
- `CANCEL_ALL_POLICE_REPORTS` — corroborated
- `SUPPRESS_CRIME_THIS_FRAME` — corroborated
- `IS_PLAYER_WANTED_LEVEL_GREATER` — corroborated
- `GET_WANTED_LEVEL_THRESHOLD` — corroborated
- `SET_VEHICLE_INFLUENCES_WANTED_LEVEL` — corroborated
- `RESET_WANTED_LEVEL_DIFFICULTY` — corroborated
- `SET_RELATIONSHIP_GROUP_AFFECTS_WANTED_LEVEL` — inferred-medium
- `VI_RAISE_PLAYER_WANTED_LEVEL` — inferred-medium (likely useful for raising level)
- `SET_WANTED_LEVEL_DIFFICULTY`, `TASK_POLICE` — inferred-medium
- `_SET_DISABLE_PLAYER_WANTED_LEVEL` — guide (unverified)
- `_GET_CRIME_DISPATCH_TYPE_FOR_PLAYER`, `_CREATE_LAW_DISPATCH_RESPONSE_FOR_COORDS`, `_SET_CUSTOM_LAW_DISPATCH_RESPONSE`, `_ENABLE_DISPATCH_LAW_2` — guide (unverified)
- `GET_MAX_WANTED_LEVEL`, `NUM_CRIMES_SUPPRESSED`, `_SET_MAX_WANTED_LEVEL_2` — corroborated/guide

Unknowns to answer with runtime probes:

- Is wanted level state per entity (P1 vs each clone), or only meaningful for the real player? Can clones have their own wanted level at all?
- Do crimes committed by clone peds get attributed to P1, to the clone, or ignored? What changes if `SET_RELATIONSHIP_GROUP_AFFECTS_WANTED_LEVEL` is true for clone groups?
- Does dispatch target only P1, or can it target clone entities passed to law natives/tasks?
- What does `VI_RAISE_PLAYER_WANTED_LEVEL` do for an entity argument? Does it raise stars immediately or only score?
- How do wanted stars HUD, police scanner/audio, and mission scripts read the shared state?

## Possible implementation approaches

### A. Native shared/global wanted level

Let the engine own a single wanted level:

- Re-enable relation-group wanted effects or report crimes against the relevant entity, then mirror/raise the shared wanted level on all relevant entities.
- Use `REPORT_CRIME` / `VI_RAISE_PLAYER_WANTED_LEVEL` / `SET_PLAYER_WANTED_LEVEL` equivalents (verify actual setters in native table/runtime).
- Ensure police target desired entities and deduplicate dispatch.

Pros: least state duplication; HUD/scripts likely follow engine state. Cons: engine may only truly support P1; multi-entity sync may be partial.

### B. Plugin-managed shared wanted aggregator

Track P1 and each live clone in `story_probe.cpp`:

- Sample each entity's wanted level/score every tick.
- Compute shared level and wanted centre (offender/last crime location or crew centroid) with hysteresis so stars do not flicker.
- Apply/clear wanted level and police ignore/target flags to all players as supported.
- Keep existing friendly-fire crime suppression; avoid duplicating native reports each frame.

Pros: full control and fallback if engine per-clone state is limited. Cons: can fight mission scripts and native dispatch; needs careful edge-case handling.

### C. Hybrid (likely best starting point)

- Let natives detect/report crimes naturally where possible.
- Add a lightweight shared-state reconciliation layer: choose the highest active wanted level/score across P1+clones, mirror it to the crew, and steer police targeting to the offender/crew.
- Defer to scripted/mission sets/clears and avoid re-raising during cooldown.

## Suggested implementation plan

1. **Runtime research/probe (no gameplay changes):**
   - Log each tick: P1/clones wanted level, wanted score, max wanted, whether each native exists, and dispatch state.
   - Test scenarios: clone shoots/kills NPC; P1 shoots/kills NPC; clone hits/damages ped; clone fires near police; clone drives recklessly; friendly fire between players; mission setpiece with scripted stars; clear via evade/pay-and-spray/Lester-style clear.
   - Compare single-player vs co-op with `SET_RELATIONSHIP_GROUP_AFFECTS_WANTED_LEVEL` true/false on clone groups.
   - Record logs/captures in a persistent evidence folder before deciding model A/B/C.

2. **Config and shared state:**
   - Add `wanted_sharing` setting (default TBD) loaded from `coop.ini`; expose in F8 menu if useful.
   - Maintain shared wanted level + centre + last-change timestamp in plugin; only reconcile when levels/entities diverge.
   - Guard native availability with `has(...)`; log once if unsupported.

3. **Police/dispatch behavior:**
   - Verify whether police chase clone peds or only P1; if only P1, use `SET_POLICE_IGNORE_PLAYER` / `TASK_POLICE` / law dispatch APIs only after behaviour checks.
   - Avoid duplicate police units per clone unless shared target behavior is unworkable.
   - Keep `SUPPRESS_CRIME_THIS_FRAME` friendly-fire safety and do not suppress real crimes against NPCs.

4. **Edge cases:**
   - Clone spawn/despawn, death/revive, driving/passenger state, teleport near/far from P1.
   - Save/load and restarting Story Mode.
   - Mission scripts that set/clear wanted level: detect changes from outside plugin and yield rather than fighting them.
   - Clearing wanted when all players evade or use in-game clear; avoid stars reappearing from stale clone state.
   - Interaction with shared camera, passenger combat, carjacking, and split-screen if that is ever resumed.

5. **Verification criteria:**
   - Any player's real crime raises the same displayed wanted level for the crew.
   - Police respond once and target appropriately; all players can evade/clear normally.
   - Friendly fire/scuffles never add stars.
   - Clear → all clear; no stale stars after death/despawn/revive.
   - Mission/scripted stars behave normally.
   - No panics, native errors, tick-time regressions, or log spam; test with default input, keyboard, and controllers.

## Files likely touched on resume

- `probe/story_probe.cpp` — relationship setup, crime suppression, clone tick loop, wanted reconciliation, logging.
- `probe/coop_menu.h` — optional F8 menu toggle if settings are exposed there.
- `runtime/shvi/natives/1794606036.json` — reference only (do not hand-edit unless regenerating from source).
- `CHANGELOG.md` / `README.md` — document feature and remove the “no dedicated co-op rules” limitation once implemented and verified.
- `probe/build/coop_regression.cpp` — add regression checks for any pure wanted-state logic/helpers.
