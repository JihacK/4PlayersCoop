#pragma once

#include <algorithm>
#include <cstdint>
#include <string_view>

namespace coop_wanted {

inline constexpr const char* setting = "wanted_sharing";
inline constexpr bool kDefaultEnabled = true;
// After an external wanted-level drop (evade, arrest, scripted clear), a failed
// rollback, or a failed raise request, ignore clone crime events briefly so a
// stale event cannot immediately put stars back on the crew.
inline constexpr std::uint64_t kCrimeGraceMs = 600;
// One-shot raise requests wait for the engine to mirror the new level.
inline constexpr std::uint64_t kPendingCrimeMs = 1200;
inline constexpr std::uint64_t kRollbackRetryMs = 500;

inline bool parse(std::string_view value) {
    if (value == "on") return true;
    if (value == "off") return false;
    return kDefaultEnabled;
}

// Co-op attack crime signal. Only an actual attack (shot or melee) on a valid
// non-crew target counts. Friendly fire and co-op scuffles never raise wanted.
inline int attack_crime_level(bool attack, bool validTarget, bool crewTarget) {
    return attack && validTarget && !crewTarget ? 1 : 0;
}

struct Observation {
    bool gameplay = false;
    bool crewActive = false;
    int engineLevel = 0;
    int maxLevel = 5;
    bool suppressing = false;
    int crimeLevel = 0;
    std::uint64_t now = 0;
};

struct Commands {
    bool clear = false;
    int raiseTo = 0;
    bool rollback = false;
    bool scripted = false;
    bool appliedRaise = false;
    bool timedOut = false;
    bool changed = false;
    int level = 0;
    int engineLevel = 0;
};

// GTA VI build 1794606036 exposes one wanted state to the local protagonist:
// GET_PLAYER_WANTED_LEVEL, CLEAR_PLAYER_WANTED_LEVEL and
// VI_RAISE_PLAYER_WANTED_LEVEL resolve the local-player singleton and ignore
// the entity argument. Clones therefore share P1's engine wanted state and
// cannot maintain independent wanted levels. This state machine keeps that
// shared level coherent across clone crime requests, friendly-fire rollback,
// scripted changes, and clone/session lifecycle resets.
class Reconciler {
public:
    explicit Reconciler(bool enabled = kDefaultEnabled) : enabled_(enabled) {}

    void set_enabled(bool enabled) {
        if (enabled_ == enabled) return;
        enabled_ = enabled;
        reset();
    }

    bool enabled() const { return enabled_; }
    int level() const { return sharedLevel_; }
    int pending_raise() const { return pendingRaise_; }
    bool suppressing() const { return suppressing_; }
    bool rollback_pending() const { return rollbackActive_; }
    bool synced() const { return synced_; }

    void reset() {
        synced_ = false;
        sharedLevel_ = 0;
        lastEngine_ = 0;
        suppressing_ = false;
        suppressBase_ = 0;
        pendingRaise_ = 0;
        pendingRaiseAt_ = 0;
        crimeGraceUntil_ = 0;
        rollbackActive_ = false;
        rollbackAttempted_ = false;
        lastRollbackAt_ = 0;
    }

    Commands update(const Observation& o) {
        Commands out;
        const int maxLevel = std::max(1, o.maxLevel);
        const int engine = std::clamp(o.engineLevel, 0, maxLevel);
        out.engineLevel = engine;

        if (!enabled_ || !o.gameplay || !o.crewActive) {
            reset();
            return out;
        }

        if (!synced_) {
            synced_ = true;
            sharedLevel_ = engine;
            lastEngine_ = engine;
            suppressing_ = o.suppressing;
            suppressBase_ = engine;
            pendingRaise_ = 0;
            pendingRaiseAt_ = 0;
            crimeGraceUntil_ = 0;
            rollbackActive_ = false;
            rollbackAttempted_ = false;
            lastRollbackAt_ = 0;
            out.level = sharedLevel_;
            return out;
        }

        if (o.suppressing && !suppressing_) {
            suppressing_ = true;
            suppressBase_ = sharedLevel_;
            pendingRaise_ = 0;
            pendingRaiseAt_ = 0;
            rollbackActive_ = engine > suppressBase_;
            rollbackAttempted_ = false;
            lastRollbackAt_ = 0;
        } else if (!o.suppressing && suppressing_) {
            suppressing_ = false;
            pendingRaise_ = 0;
            pendingRaiseAt_ = 0;
            if (engine <= suppressBase_) {
                rollbackActive_ = false;
                rollbackAttempted_ = false;
                lastRollbackAt_ = 0;
            }
        }

        const int oldShared = sharedLevel_;
        const auto issue_rollback = [&] {
            if (!rollbackAttempted_ || o.now >= lastRollbackAt_ + kRollbackRetryMs) {
                out.clear = true;
                out.raiseTo = suppressBase_;
                out.rollback = true;
                if (!rollbackAttempted_) {
                    out.changed = sharedLevel_ != oldShared;
                    crimeGraceUntil_ = o.now + kCrimeGraceMs;
                }
                rollbackAttempted_ = true;
                lastRollbackAt_ = o.now;
            }
            rollbackActive_ = true;
            sharedLevel_ = suppressBase_;
            out.level = sharedLevel_;
        };

        if (suppressing_) {
            if (engine < suppressBase_) {
                // A scripted clear or evade still wins during a scuffle.
                suppressBase_ = engine;
                sharedLevel_ = engine;
                lastEngine_ = engine;
                pendingRaise_ = 0;
                pendingRaiseAt_ = 0;
                rollbackActive_ = false;
                rollbackAttempted_ = false;
                lastRollbackAt_ = 0;
                crimeGraceUntil_ = o.now + kCrimeGraceMs;
                out.scripted = true;
                out.changed = sharedLevel_ != oldShared;
                out.level = sharedLevel_;
                return out;
            }
            if (engine > suppressBase_) {
                issue_rollback();
                return out;
            }
            sharedLevel_ = suppressBase_;
            lastEngine_ = engine;
            rollbackActive_ = false;
            rollbackAttempted_ = false;
            lastRollbackAt_ = 0;
            out.level = sharedLevel_;
            return out;
        }

        // A scuffle ended before the engine mirrored the baseline. Keep
        // rolling back until the engine settles, without mistaking the stale
        // elevated value for a fresh external raise.
        if (rollbackActive_) {
            if (engine < suppressBase_) {
                const int oldShared = sharedLevel_;
                suppressBase_ = engine;
                sharedLevel_ = engine;
                lastEngine_ = engine;
                pendingRaise_ = 0;
                pendingRaiseAt_ = 0;
                rollbackActive_ = false;
                rollbackAttempted_ = false;
                lastRollbackAt_ = 0;
                crimeGraceUntil_ = o.now + kCrimeGraceMs;
                out.scripted = true;
                out.changed = sharedLevel_ != oldShared;
                out.level = sharedLevel_;
                return out;
            }
            if (engine > suppressBase_) {
                issue_rollback();
                return out;
            }
            rollbackActive_ = false;
            rollbackAttempted_ = false;
            lastRollbackAt_ = 0;
            suppressBase_ = engine;
            sharedLevel_ = engine;
            lastEngine_ = engine;
            out.level = sharedLevel_;
            return out;
        }

        if (engine != lastEngine_) {
            const bool dropped = engine < lastEngine_;
            const bool hadPending = pendingRaise_ > 0;
            sharedLevel_ = engine;
            lastEngine_ = engine;
            pendingRaise_ = 0;
            pendingRaiseAt_ = 0;
            out.changed = sharedLevel_ != oldShared;
            out.appliedRaise = hadPending && !dropped;
            out.scripted = !out.appliedRaise;
            if (dropped) {
                // Engine clear/evade/mission drop: never re-raise from a stale request.
                crimeGraceUntil_ = o.now + kCrimeGraceMs;
                out.level = sharedLevel_;
                return out;
            }
        } else if (pendingRaise_ > 0 && o.now >= pendingRaiseAt_ + kPendingCrimeMs) {
            // One-shot raise was not mirrored. Expire it and enter a short
            // grace window instead of retrying the same stale event forever.
            pendingRaise_ = 0;
            pendingRaiseAt_ = 0;
            crimeGraceUntil_ = o.now + kCrimeGraceMs;
            out.timedOut = true;
        }

        const int wanted = std::clamp(o.crimeLevel, 0, maxLevel);
        if (wanted > 0 && o.now >= crimeGraceUntil_ &&
            wanted > sharedLevel_ && wanted > engine && wanted > pendingRaise_) {
            pendingRaise_ = wanted;
            pendingRaiseAt_ = o.now;
            out.raiseTo = wanted;
            out.changed = true;
        }
        out.level = sharedLevel_;
        return out;
    }

private:
    bool enabled_ = kDefaultEnabled;
    bool synced_ = false;
    int sharedLevel_ = 0;
    int lastEngine_ = 0;
    bool suppressing_ = false;
    int suppressBase_ = 0;
    int pendingRaise_ = 0;
    std::uint64_t pendingRaiseAt_ = 0;
    std::uint64_t crimeGraceUntil_ = 0;
    bool rollbackActive_ = false;
    bool rollbackAttempted_ = false;
    std::uint64_t lastRollbackAt_ = 0;
};

template<class Clear, class Raise>
void apply(const Commands& commands, Clear clear, Raise raise) {
    if (commands.clear) clear();
    if (commands.raiseTo > 0) raise(commands.raiseTo);
}

} // namespace coop_wanted
