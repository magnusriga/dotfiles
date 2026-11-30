-- Rules match monitors by description (`desc:`), so each rule follows its
-- panel across machines and survives DP port shuffles across reboots.
-- Any other output falls through to the generic rule at the bottom.
-- Layout L->R: LG (portrait), BenQ, laptop.
-- https://wiki.hypr.land/Configuring/Basics/Monitors/

hl.monitor({
  output = "desc:LG Electronics LG SDQHD",
  mode = "preferred",
  position = "0x0",
  scale = 1.6,
})

hl.monitor({
  output = "desc:BNQ BenQ RD280U",
  mode = "preferred",
  position = "1600x0",
  scale = 1.6,
  bitdepth = 10,
  cm = "hdr",
  sdrbrightness = 1.5,
})

-- Framework Laptop 13 internal panel (2880x1920).
hl.monitor({
  output = "desc:BOE NE135A1M-NY1",
  mode = "preferred",
  position = "auto",
  scale = 1.6,
})

-- Every other monitor: Hyprland picks position and scale.
hl.monitor({
  output = "",
  mode = "preferred",
  position = "auto",
  scale = "auto",
})
