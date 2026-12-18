hl.on("hyprland.start", function ()
    hl.exec_cmd("sh -c 'pkill -f mouse_remap.py; exec python3 ~/.config/hypr/mouse_remap.py >/tmp/mouse_remap.log 2>&1'")
end)
