-- -----------------------------------------------------
-- Custom / personal Hyprland configuration.
-- Additions here override anything required earlier.
-- -----------------------------------------------------

local mainMod = "SUPER"

-- Global shortcut that Whispering (voice-to-text) listens for.
local whispering = { mods = "CTRL SHIFT", key = "semicolon", window = "class:^(Whispering)$" }

-- -----------------------------------------------------
-- Environment
-- -----------------------------------------------------
hl.env("SDL_VIDEODRIVER", "wayland")

-- -----------------------------------------------------
-- Personal autostart
-- -----------------------------------------------------
hl.on("hyprland.start", function()
  -- Wallpaper daemon + redshift-alike
  hl.exec_cmd("hyprpaper")
  hl.exec_cmd("hyprsunset")

  -- Tray helpers
  hl.exec_cmd("nm-applet")
  hl.exec_cmd("blueman-applet")
  hl.exec_cmd("pasystray")

  -- XDG file-chooser portal (terminal-based)
  hl.exec_cmd("/usr/lib/xdg-desktop-portal-termfilechooser -r")

  -- Clipboard history (type-specific — replaces default cliphist autostart)
  hl.exec_cmd("wl-paste --type text --watch cliphist store")
  hl.exec_cmd("wl-paste --type image --watch cliphist store")

  -- Whispering (voice-to-text) + wake its global shortcut after startup
  -- Runs under XWayland, which does not scale: pass the focused monitor's scale.
  -- Only when it is installed (AUR package).
  hl.exec_cmd([[command -v whispering >/dev/null && GDK_BACKEND=x11 GDK_DPI_SCALE=$(hyprctl monitors -j | jq -r 'map(select(.focused))[0].scale') whispering]])
  hl.timer(function()
    hl.dispatch(hl.dsp.send_shortcut(whispering))
  end, { timeout = 5000, type = "oneshot" })
end)

-- -----------------------------------------------------
-- Input devices
-- https://wiki.hypr.land/Configuring/Advanced-and-Cool/Devices/
-- -----------------------------------------------------
hl.device({
  name = "epic-mouse-v1",
  sensitivity = -0.5,
})

-- -----------------------------------------------------
-- Personal keybindings
-- -----------------------------------------------------
hl.bind("CTRL + SHIFT + semicolon", hl.dsp.send_shortcut(whispering), { description = "Send the Whispering shortcut" })

-- Move the current workspace to the next/previous monitor
hl.bind(mainMod .. " + SHIFT + period", hl.dsp.workspace.move({ monitor = "r" }), { description = "Move current workspace to next monitor" })
hl.bind(mainMod .. " + SHIFT + comma", hl.dsp.workspace.move({ monitor = "l" }), { description = "Move current workspace to previous monitor" })
