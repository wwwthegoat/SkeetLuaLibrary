# SkeetLua

A clean, modern UI library for Roblox, inspired by classic skeet-style menus.

**Free to use.**  
Feel free to use this library in any of your projects.

---

### Credit

Please give credit when using this library.

- If you publish or share a script that uses SkeetLua, mention **Skeet**.
- If you sell or monetize anything that includes this library, you **must** credit me.

---

### Features

- Clean, minimal interface
- Tabs + Sections (Left / Right columns)
- Toggles, Sliders, Dropdowns, Buttons, Textboxes
- Keybinds (Toggle / Hold / Always) with live keybind list
- Color Pickers
- Config system (Save / Load slots + Export / Import JSON)
- Dynamic Island notifications
- Watermark + FPS / Ping display
- Fully themeable (Accent, Background, Text + Rainbow mode)
- Draggable elements
- Responsive UI Scale & Opacity

---

### Quick Start

```lua
local Library = loadstring(game:HttpGet("YOUR_RAW_LINK_HERE"))()

local Window = Library:CreateWindow({
    Title = "My Script",
    Size = Vector2.new(660, 500)
})

local Tab = Window:AddTab("Main")

local Section = Tab:AddSection("General", "Left")

Section:AddToggle({
    Name = "Example Toggle",
    Flag = "ExampleToggle",
    Default = false,
    Callback = function(value)
        print("Toggle:", value)
    end
})

Section:AddSlider({
    Name = "Example Slider",
    Flag = "ExampleSlider",
    Min = 0,
    Max = 100,
    Default = 50,
    Callback = function(value)
        print("Slider:", value)
    end
})

-- Open the menu (default key is Insert)
Library:Toggle(true)License / UsageYou are free to:
Use this library in personal and public scripts
Modify it
Share it
You are not allowed to:
Claim this library as your own
Sell or monetize it without proper credit
Please keep the credit if you redistribute or sell anything that uses
SkeetLua.Made with ❤️ by Wwwgoated.

Feel free to use it.
