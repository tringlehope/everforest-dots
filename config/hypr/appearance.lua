hl.config({
    debug = { vfr = true },
    general = {
        gaps_in          = 4,
        gaps_out         = 5,
        border_size     = 4,
        layout           = "dwindle",
        resize_on_border = true,
        col = {
            active_border   = "rgb(72836a)",
            inactive_border = "rgb(475258)",
        },
    },

    decoration = {
        rounding         = 20,
        rounding_power   = 2,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        shadow = { enabled = false },
        blur   = {
            enabled           = true,
            size              = 10,
            passes            = 4,
            ignore_opacity    = true,
            new_optimizations = true,
            xray              = false,
            contrast          = 1.05,
            brightness        = 0.85,
            noise             = 0.02,
        },
    },

    dwindle = {
        preserve_split = true,
        smart_split    = true,
    },

    scrolling = {
        follow_focus             = false,
        follow_min_visible       = 0.0,
        wrap_focus               = true,
        fullscreen_on_one_column = true,
    },

    binds = {
        scroll_event_delay = 0,
    },

    cursor = {
        no_hardware_cursors = true,
        no_warps = true,
        warp_on_change_workspace = 0,
    },

    misc = {
        force_default_wallpaper      = 0,
        disable_hyprland_logo        = true,
        animate_manual_resizes       = false,
        animate_mouse_windowdragging = false,
    },

    input = {
        kb_layout     = "us,ru",
        kb_options    = "grp:alt_shift_toggle",
        follow_mouse  = 1,
        mouse_refocus = false,
        accel_profile = "flat",
        sensitivity   = 0,
    },
})

hl.curve("md3_decel",   { type = "bezier", points = { {0.05, 0.7}, {0.1, 1.0} } })
hl.curve("easeOutExpo", { type = "bezier", points = { {0.16, 1.0}, {0.3, 1.0} } })

hl.animation({ leaf = "windows",     enabled = true, speed = 3.2, bezier = "easeOutExpo", style = "slide" })
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 3.2, bezier = "easeOutExpo", style = "slide" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 3.2, bezier = "easeOutExpo", style = "slide" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3.2, bezier = "easeOutExpo" })
hl.animation({ leaf = "fade",        enabled = true, speed = 3.2, bezier = "easeOutExpo" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 2.6, bezier = "easeOutExpo", style = "slidevert" })
