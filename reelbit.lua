-- Reelbit: los atajos los escribe Reelbit en ~/.config/reelbit/hyprland.lua
-- (Ajustes > Atajos). Carga ese archivo en lugar de declarar F8 aquí.
pcall(dofile, os.getenv("HOME") .. "/.config/reelbit/hyprland.lua")
hl.window_rule({
    name = "reelbit",
    match = { class = "^reelbit$" },
    float = true,
    center = true
})
