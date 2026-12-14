-- Loaded from ~/.config/caelestia/hypr-user.lua (installed by dots/install.sh).
-- Lives outside ~/.config/hypr so Caelestia updates never conflict with it.

-- KuroCat: floating desktop pet, pinned to every workspace, bottom-right corner.
-- Caelestia centres floating windows by default, so the move rule is required.
-- Rules can't place a window past the screen edge, so bin/kurocat-toggle does the final nudge.
hl.window_rule({
    name             = "kurocat",
    match            = { class = "(?i)^kurocat$", title = "^KuroCat$" },
    float            = true,
    pin              = true,
    no_initial_focus = true,
    no_follow_mouse  = true,
    border_size      = 0,
    no_blur          = true,
    no_shadow        = true,
    move             = "(monitor_w-window_w-10) (monitor_h-window_h-14)", -- fallback; kurocat-toggle nudges it the rest of the way
})

-- Super+K toggles KuroCat (replaces Caelestia's show-all-panels bind).
hl.unbind("SUPER + K")
hl.bind("SUPER + K", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/kurocat-toggle"), { description = "Toggle KuroCat" })

-- Optional hardware tweaks, installed only with `install.sh --nvidia`.
pcall(require, "dots-nvidia")
