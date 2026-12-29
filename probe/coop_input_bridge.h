#pragma once

#include <cstdint>
#include <filesystem>
#include <string>

namespace coop_input {

enum class Route : std::uint32_t { Legacy, Keyboard, Muted, Controller1 };

struct Snapshot {
    std::uint32_t connected = 0;
    struct Pad {
        std::uint64_t buttonsAndSticks = 0;
        std::uint32_t look = 0;
    } pads[4];
};

// Synthesized split-screen camera for slot 0 (P2), written by the plugin and
// read by the host. Appended past the v1 page so old/new combinations still
// see the original fields unchanged.
struct P2Camera {
    bool active = false;
    float fovDegrees = 56.0f;
    float pose[4][4]{}; // rows: right, forward, up, position
};

class Bridge {
public:
    bool Read(Snapshot& snapshot);
    void SetRoute(Route route) const;
    void SetCameraRoute(Route route) const;
    void SetPassengerCombat(bool active) const;
    void SetP2Camera(const P2Camera& camera) const;

private:
    void* page_ = nullptr;
};

std::filesystem::path PreferencesPath();
bool SavePreferences(const std::filesystem::path& path, const std::string& contents);
bool GameHasFocus();

} // namespace coop_input
