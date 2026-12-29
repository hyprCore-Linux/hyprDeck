-- hyprDeck Hyprland gaming defaults. Loaded by require("hyprdeck-gaming").
-- Desktop chrome stays in hyprland.lua; this file only adds game rules.

hl.config({
    general = {
        -- Allow tearing for fullscreen games. Titles still need a tearing rule.
        allow_tearing = true,
    },
    misc = {
        -- 2 = VRR only while a window is fullscreen.
        vrr = 2,
    },
})

-- Steam client, overlay, and Big Picture.
hl.window_rule({
    match = {
        class = "^(steam)$",
    },
    idle_inhibit = "fullscreen",
})

hl.window_rule({
    match = {
        class = "^(steamwebhelper)$",
    },
    no_blur = true,
})

-- Proton / native Steam games: fullscreen + tearing when the title asks.
hl.window_rule({
    match = {
        class = "^(steam_app_.*)$",
    },
    fullscreen = true,
    immediate = true,
    idle_inhibit = "fullscreen",
    content = "game",
})

hl.window_rule({
    match = {
        class = "^(gamescope)$",
    },
    fullscreen = true,
    immediate = true,
    idle_inhibit = "fullscreen",
})
