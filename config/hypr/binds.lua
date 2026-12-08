local mainMod     = "SUPER"
local terminal    = "kitty"
local fileManager = "nautilus"

hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + C", hl.dsp.window.close())
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("~/.config/hypr/toggle_float_sync.sh"))
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch exit"))

hl.bind("SUPER + W", hl.dsp.exec_cmd("qs ipc call launcher toggle"))
hl.bind(mainMod .. " + A", hl.dsp.exec_cmd("qs ipc call layout toggle"))
hl.bind(mainMod .. " + D", hl.dsp.exec_cmd("qs ipc call dock togglePin"))

hl.bind(mainMod .. " + mouse_down", hl.dsp.exec_cmd("~/.config/hypr/ws_step.sh 1"))
hl.bind(mainMod .. " + mouse_up",   hl.dsp.exec_cmd("~/.config/hypr/ws_step.sh -1"))
hl.bind(mainMod .. " + SHIFT + mouse_down", hl.dsp.layout("move -320"))
hl.bind(mainMod .. " + SHIFT + mouse_up",   hl.dsp.layout("move 320"))

for i = 1, 9 do
    hl.bind(mainMod .. " + " .. i,           hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. i,   hl.dsp.window.move({ workspace = i }))
end
hl.bind(mainMod .. " + 0",           hl.dsp.focus({ workspace = "name:0" }))
hl.bind(mainMod .. " + SHIFT + 0",   hl.dsp.window.move({ workspace = "name:0" }))

hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Управление лентой Niri (scrolling) для Razer Basilisk V3
local lastSwap = 0
local function swapOnce(dir)
    return function()
        local f = io.open("/proc/uptime", "r")
        local now = f and tonumber(f:read("*a"):match("^([%d%.]+)")) or os.time()
        if f then f:close() end
        if now - lastSwap < 0.25 then return end
        lastSwap = now
        hl.dispatch(hl.dsp.focus({ direction = dir }))
    end
end

hl.bind(mainMod .. " + mouse_left",  swapOnce("left"))
hl.bind(mainMod .. " + mouse_right", swapOnce("right"))

-- Плавное перетаскивание ленты зажатием Super + колёсико (средняя кнопка)
hl.bind(mainMod .. " + mouse:274", hl.dsp.exec_cmd("~/.config/hypr/scroll-drag.sh"))
hl.bind(mainMod .. " + mouse:274", hl.dsp.exec_cmd("touch /tmp/hypr-scroll-stop"), { release = true })

-- Роллер громкости (Aula F75 и мультимедиа-клавиши)
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 2%+ && qs ipc call osd volume"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%- && qs ipc call osd volume"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle && qs ipc call osd volume"),     { locked = true })

-- Скриншот / запись области экрана
hl.bind("SUPER + SHIFT + S", hl.dsp.exec_cmd("qs ipc call capture start"))

hl.bind(mainMod .. " + Tab",   hl.dsp.exec_cmd("qs ipc call maxmode toggle"))
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),   { locked = true })
