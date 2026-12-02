-- -----------------------------------------------------
-- Custom / personal Hyprland configuration.
-- Additions here override anything required earlier.
-- -----------------------------------------------------

local mainMod = "SUPER"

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
-- Move the current workspace to the next/previous monitor
hl.bind(mainMod .. " + SHIFT + period", hl.dsp.workspace.move({ monitor = "r" }), { description = "Move current workspace to next monitor" })
hl.bind(mainMod .. " + SHIFT + comma", hl.dsp.workspace.move({ monitor = "l" }), { description = "Move current workspace to previous monitor" })
