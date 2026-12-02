--  _   _                  _                 _
-- | | | |_   _ _ __  _ __| | __ _ _ __   __| |
-- | |_| | | | | '_ \| '__| |/ _` | '_ \ / _` |
-- |  _  | |_| | |_) | |  | | (_| | | | | (_| |
-- |_| |_|\__, | .__/|_|  |_|\__,_|_| |_|\__,_|
--        |___/|_|
--
-- -----------------------------------------------------
-- Main entry. This file only requires other modules.
-- Add personal overrides to conf/my.lua or conf/custom.lua.
-- https://wiki.hypr.land/Configuring/Start/
-- -----------------------------------------------------

-- -----------------------------------------------------
-- Monitor
-- -----------------------------------------------------
require("conf.monitor")

-- -----------------------------------------------------
-- Keyboard
-- -----------------------------------------------------
require("conf.keyboard")

-- -----------------------------------------------------
-- Autostart
-- -----------------------------------------------------
require("conf.autostart")

-- -----------------------------------------------------
-- Window / Decoration / Layout / Misc
-- -----------------------------------------------------
require("conf.window")
require("conf.decoration")
require("conf.layout")
require("conf.misc")

-- -----------------------------------------------------
-- Keybindings / Windowrules
-- -----------------------------------------------------
require("conf.keybinding")
require("conf.windowrule")

-- -----------------------------------------------------
-- Animation
-- -----------------------------------------------------
require("conf.animation")

-- -----------------------------------------------------
-- XDG environment for portals
-- -----------------------------------------------------
hl.on("hyprland.start", function()
  -- Export the display to systemd, then start the user services that need it.
  -- Chrome picks Wayland over Xwayland only when XDG_SESSION_TYPE says wayland.
  hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE && systemctl --user reset-failed nfront-codex-chrome.service; systemctl --user start nfront-codex-chrome.service")
end)

-- -----------------------------------------------------
-- Personal configuration
-- -----------------------------------------------------
require("conf.my")

-- -----------------------------------------------------
-- Custom overrides
-- -----------------------------------------------------
require("conf.custom")
