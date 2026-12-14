-- Opt-in tweaks for NVIDIA / hybrid-graphics laptops (install.sh --nvidia).
-- Software cursor: avoids invisible or glitching cursors on NVIDIA.
hl.env("WLR_NO_HARDWARE_CURSORS", "1")

-- Let XWayland apps render at native resolution instead of being upscaled
-- (sharper on fractional scaling, but some X11 apps may look small).
hl.config({
    xwayland = {
        force_zero_scaling     = true,
        use_nearest_neighbor   = false,
        create_abstract_socket = true,
    },
})
