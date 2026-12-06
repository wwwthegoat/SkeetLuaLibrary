local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local HttpService = game:GetService("HttpService")
local Stats = game:GetService("Stats")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local MB1 = Enum.UserInputType.MouseButton1
local MB2 = Enum.UserInputType.MouseButton2
local MB3 = Enum.UserInputType.MouseButton3
-- small helpers

local function clamp(n, a, b)
return math.max(a, math.min(b, n))
end

local function round(n, dec)
local m = 10 ^ (dec or 0)
return math.floor(n * m + 0.5) / m
end

local function shift(c, d)
return Color3.fromRGB(
clamp(math.floor(c.R * 255 + d), 0, 255),
clamp(math.floor(c.G * 255 + d), 0, 255),
clamp(math.floor(c.B * 255 + d), 0, 255)
)
end

local function toHex(c)
return string.format("%02X%02X%02X",
math.floor(c.R * 255 + 0.5),
math.floor(c.G * 255 + 0.5),
math.floor(c.B * 255 + 0.5))
end

local function fromHex(str)
local s = str:gsub("#", "")
s = s:gsub("%s", "")
if #s ~= 6 then return nil end
local r = tonumber(s:sub(1, 2), 16)
local g = tonumber(s:sub(3, 4), 16)
local b = tonumber(s:sub(5, 6), 16)
if r and g and b then
return Color3.fromRGB(r, g, b)
end
return nil
end

local function esc(s)
s = tostring(s)
s = s:gsub("&", "&")
s = s:gsub("<", "<")
s = s:gsub(">", ">")
return s
end

local function mouseLoc()
return UserInputService:GetMouseLocation()
end

local function inside(gui, pos)
local p, s = gui.AbsolutePosition, gui.AbsoluteSize
return pos.X >= p.X and pos.X <= p.X + s.X and pos.Y >= p.Y and pos.Y <= p.Y + s.Y
end

local function call(fn, ...)
if fn then
local ok, err = pcall(fn, ...)
if not ok then
warn("[menu] callback error: " .. tostring(err))
end
end
end

local function tween(o, t, props, style, dir)
local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
tw:Play()
return tw
end

local ShortKeys = {
LeftShift = "LShift", RightShift = "RShift",
LeftControl = "LCtrl", RightControl = "RCtrl",
LeftAlt = "LAlt", RightAlt = "RAlt",
Return = "Enter", Backspace = "Bksp",
Insert = "Ins", Delete = "Del",
}

local function keyName(key)
if not key then return "None" end
if key == MB2 then return "MB2" end
if key == MB3 then return "MB3" end
return ShortKeys[key.Name] or key.Name
end

local function matchInput(input, key)
if not key then return false end
if key.EnumType == Enum.KeyCode then
return input.KeyCode == key
end
return input.UserInputType == key
end

local function NewSignal()
local s = { handlers = {} }
function s:Connect(fn)
local h = { fn = fn }
table.insert(self.handlers, h)
return {
Disconnect = function()
local i = table.find(self.handlers, h)
if i then table.remove(self.handlers, i) end
end,
}
end
function s:Fire(...)
for _, h in ipairs(table.clone(self.handlers)) do
task.spawn(h.fn, ...)
end
end
return s
end
-- LocalPlayer handler

local LP = {
Player = LocalPlayer,
Character = nil,
Humanoid = nil,
Root = nil,
Events = {
CharacterAdded = NewSignal(),
CharacterRemoving = NewSignal(),
Died = NewSignal(),
HealthChanged = NewSignal(),
},
Conns = {},
CharConns = {},
}

function LP:ClearChar()
for _, c in ipairs(self.CharConns) do
c:Disconnect()
end
table.clear(self.CharConns)
end

function LP:Setup(char)
self:ClearChar()
self.Character = char
self.Humanoid = char:WaitForChild("Humanoid", 10)
self.Root = char:WaitForChild("HumanoidRootPart", 10)
local hum = self.Humanoid
if hum then
local last = hum.Health
table.insert(self.CharConns, hum.HealthChanged:Connect(function(h)
local old = last
last = h
self.Events.HealthChanged:Fire(h, old)
end))
table.insert(self.CharConns, hum.Died:Connect(function()
self.Events.Died:Fire()
end))
end
self.Events.CharacterAdded:Fire(char)
end

function LP:Init()
table.insert(self.Conns, LocalPlayer.CharacterAdded:Connect(function(c)
task.spawn(self.Setup, self, c)
end))
table.insert(self.Conns, LocalPlayer.CharacterRemoving:Connect(function(c)
self.Events.CharacterRemoving:Fire(c)
self:ClearChar()
self.Character, self.Humanoid, self.Root = nil, nil, nil
end))
if LocalPlayer.Character then
task.spawn(self.Setup, self, LocalPlayer.Character)
end
end

function LP:IsAlive()
return self.Humanoid ~= nil and self.Humanoid.Health > 0
end

function LP:GetHealth()
if self.Humanoid then
return self.Humanoid.Health, self.Humanoid.MaxHealth
end
return 0, 100
end

function LP:GetPosition()
if self.Root then return self.Root.Position end
return Vector3.zero
end

function LP:GetSpeed()
if self.Root then
local v = self.Root.AssemblyLinearVelocity
return Vector3.new(v.X, 0, v.Z).Magnitude
end
return 0
end

function LP:GetTool()
if self.Character then
return self.Character:FindFirstChildOfClass("Tool")
end
return nil
end

function LP:GetCamera()
return Workspace.CurrentCamera
end

function LP:Reset()
if self.Humanoid then
self.Humanoid.Health = 0
end
end

function LP:OnCharacter(fn)
if self.Character then
task.spawn(fn, self.Character)
end
return self.Events.CharacterAdded:Connect(fn)
end

function LP:Destroy()
self:ClearChar()
for _, c in ipairs(self.Conns) do
c:Disconnect()
end
table.clear(self.Conns)
end

LP:Init()
-- library core

local Fonts = {
["Code"] = Enum.Font.Code,
["Gotham"] = Enum.Font.Gotham,
["Gotham Medium"] = Enum.Font.GothamMedium,
["Source Sans"] = Enum.Font.SourceSans,
["Ubuntu"] = Enum.Font.Ubuntu,
["Roboto Mono"] = Enum.Font.RobotoMono,
["Arial"] = Enum.Font.Arial,
}
local FontOrder = { "Code", "Gotham", "Gotham Medium", "Source Sans", "Ubuntu", "Roboto Mono", "Arial" }

local Library = {
LP = LP,
Theme = {
Accent = Color3.fromRGB(150, 200, 40),
Background = Color3.fromRGB(30, 30, 30),
Text = Color3.fromRGB(215, 215, 215),
},
Presets = {
["Skeet Green"] = Color3.fromRGB(150, 200, 40),
["Ocean"] = Color3.fromRGB(50, 150, 255),
["Violet"] = Color3.fromRGB(150, 100, 255),
["Crimson"] = Color3.fromRGB(230, 60, 70),
["Amber"] = Color3.fromRGB(255, 170, 40),
["Mint"] = Color3.fromRGB(60, 230, 170),
},
PresetOrder = { "Skeet Green", "Ocean", "Violet", "Crimson", "Amber", "Mint" },
Flags = {},
Options = {},
Keybinds = {},
Slots = {},
Bound = {},
Texts = {},
Hooks = {},
Conns = {},
EventMap = {},
KBEntries = {},
Font = Enum.Font.Code,
Scale = 1,
Opacity = 1,
Visible = false,
NotifyMode = "Island",
MenuKey = Enum.KeyCode.Insert,
Rainbow = false,
RainbowSpeed = 0.2,
Unloaded = false,
WatermarkText = "skeet",
ShowWatermark = true,
ShowKeybindList = true,
FPS = 60,
}

function Library:Resolve(key)
local t = self.Theme
if key == "AC" then return t.Accent
elseif key == "BG" then return t.Background
elseif key == "SC" then return shift(t.Background, 10)
elseif key == "DK" then return shift(t.Background, -12)
elseif key == "BR" then return shift(t.Background, 32)
elseif key == "TC" then return t.Text
elseif key == "DM" then return t.Text:Lerp(t.Background, 0.45)
end
return Color3.new(1, 0, 1)
end

function Library:Bind(inst, prop, key)
table.insert(self.Bound, { inst, prop, key })
inst[prop] = self:Resolve(key)
end

function Library:Refresh()
for _, b in ipairs(self.Bound) do
b[1][b[2]] = self:Resolve(b[3])
end
for _, h in ipairs(self.Hooks) do
h()
end
end

function Library:Sweep()
local gui = self.Gui
for i = #self.Bound, 1, -1 do
if not self.Bound[i][1]:IsDescendantOf(gui) then
table.remove(self.Bound, i)
end
end
for i = #self.Texts, 1, -1 do
if not self.Texts[i]:IsDescendantOf(gui) then
table.remove(self.Texts, i)
end
end
end

function Library:Connect(signal, fn)
local c = signal:Connect(fn)
table.insert(self.Conns, c)
return c
end

function Library:Event(name)
if not self.EventMap[name] then
self.EventMap[name] = NewSignal()
end
return self.EventMap[name]
end

local function New(class, props, bind)
local o = Instance.new(class)
local isText = class == "TextLabel" or class == "TextButton" or class == "TextBox"
if o:IsA("GuiObject") then
o.BorderSizePixel = 0
end
if isText then
o.BackgroundTransparency = 1
o.Font = Library.Font
o.TextSize = 13
table.insert(Library.Texts, o)
end
if class == "TextButton" then
o.AutoButtonColor = false
end
props = props or {}
for k, v in pairs(props) do
if k ~= "Parent" then
o[k] = v
end
end
if props.Parent then
o.Parent = props.Parent
end
if isText and not props.TextColor3 and not (bind and bind.TextColor3) then
Library:Bind(o, "TextColor3", "TC")
end
if bind then
for prop, key in pairs(bind) do
Library:Bind(o, prop, key)
end
end
return o
end

local function Stroke(parent, key, thickness)
return New("UIStroke", {
Thickness = thickness or 1,
ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
Parent = parent,
}, { Color = key or "BR" })
end

local function Corner(parent, r)
return New("UICorner", { CornerRadius = UDim.new(0, r), Parent = parent })
end

local function Pad(parent, l, r, t, b)
return New("UIPadding", {
PaddingLeft = UDim.new(0, l or 0),
PaddingRight = UDim.new(0, r or 0),
PaddingTop = UDim.new(0, t or 0),
PaddingBottom = UDim.new(0, b or 0),
Parent = parent,
})
end

local function MakeDraggable(handle, target)
handle.InputBegan:Connect(function(input)
if input.UserInputType ~= MB1 then return end
local start = mouseLoc()
local origin = target.Position
local con
con = RunService.RenderStepped:Connect(function()
if not UserInputService:IsMouseButtonPressed(MB1) or not target:IsDescendantOf(Library.Gui) then
con:Disconnect()
return
end
local d = mouseLoc() - start
target.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
end)
end)
end

local function DragArea(area, fn)
area.InputBegan:Connect(function(input)
if input.UserInputType ~= MB1 then return end
local con
con = RunService.RenderStepped:Connect(function()
if not area:IsDescendantOf(Library.Gui) or not UserInputService:IsMouseButtonPressed(MB1) then
con:Disconnect()
return
end
fn(mouseLoc())
end)
fn(mouseLoc())
end)
end

-- theme setters

function Library:SetAccent(c, silent)
self.Theme.Accent = c
self:Refresh()
if not silent then
if self.Island then self.Island:Update() end
local o = self.Options.AccentColor
if o then o:Set(c, true) end
end
end

function Library:SetBackground(c)
self.Theme.Background = c
self:Refresh()
end

function Library:SetTextColor(c)
self.Theme.Text = c
self:Refresh()
end

function Library:ApplyPreset(name)
local c = self.Presets[name]
if c then
self:SetAccent(c)
end
end

function Library:SetFont(name)
local f = Fonts[name] or name
if typeof(f) ~= "EnumItem" then return end
self.Font = f
for _, o in ipairs(self.Texts) do
if o.Parent then
o.Font = f
end
end
if self.Island then self.Island:Update() end
end

function Library:SetScale(n)
self.Scale = n
if self.MainScale then self.MainScale.Scale = n end
if self.OverlayScale then self.OverlayScale.Scale = n end
end

function Library:SetOpacity(n)
self.Opacity = n
if self.Visible and self.Main then
self.Main.GroupTransparency = 1 - n
end
end

function Library:SetTitle(text)
if self.TitleLabel then
self.TitleLabel.Text = text
end
end

-- popups and tooltips

function Library:ClosePopup()
local p = self.ActivePopup
if p then
if p.Conn then p.Conn:Disconnect() end
p.Frame:Destroy()
self.ActivePopup = nil
self:Sweep()
end
end

function Library:Popup(anchor, size, build)
if self.ActivePopup and self.ActivePopup.Anchor == anchor then
self:ClosePopup()
return nil
end
self:ClosePopup()
local s = self.Scale
local frame = New("Frame", {
Size = UDim2.fromOffset(size.X, size.Y),
Parent = self.Overlay,
}, { BackgroundColor3 = "SC" })
Stroke(frame, "BR")

--Anxhor Baxkground

local pos = anchor.AbsolutePosition
local ax = pos.X
local ay = pos.Y + anchor.AbsoluteSize.Y + 2
local screen = self.Gui.AbsoluteSize
if ax + size.X * s > screen.X then
    ax = screen.X - size.X * s - 4
end
if ay + size.Y * s > screen.Y then
    ay = pos.Y - size.Y * s - 2
end
frame.Position = UDim2.fromOffset(ax / s, ay / s)

build(frame)

local popup = { Frame = frame, Anchor = anchor }
self.ActivePopup = popup
task.defer(function()
    if self.ActivePopup ~= popup then return end
    popup.Conn = UserInputService.InputBegan:Connect(function(input)
        if input.UserInputType == MB1 or input.UserInputType == MB2 then
            local m = mouseLoc()
            if not inside(frame, m) and not inside(anchor, m) then
                self:ClosePopup()
            end
        end
    end)
end)
return frame

end

function Library:MoveTip()
local m = mouseLoc()
local s = self.Scale
self.TipFrame.Position = UDim2.fromOffset((m.X + 14) / s, (m.Y + 14) / s)
end

function Library:Tip(obj, text)
if not text or text == "" then return end
obj.MouseEnter:Connect(function()
self.TipTarget = obj
task.delay(0.45, function()
if self.TipTarget == obj and self.Visible then
self.TipLabel.Text = text
self.TipFrame.Visible = true
self:MoveTip()
end
end)
end)
obj.MouseMoved:Connect(function()
if self.TipTarget == obj and self.TipFrame.Visible then
self:MoveTip()
end
end)
obj.MouseLeave:Connect(function()
if self.TipTarget == obj then
self.TipTarget = nil
self.TipFrame.Visible = false
end
end)
end

-- notifications

function Library:CornerNotify(text, duration, color)
local f = New("Frame", {
Size = UDim2.fromOffset(0, 24),
AutomaticSize = Enum.AutomaticSize.X,
BackgroundTransparency = 1,
Parent = self.NotifyHolder,
}, { BackgroundColor3 = "BG" })
New("UIListLayout", {
FillDirection = Enum.FillDirection.Horizontal,
SortOrder = Enum.SortOrder.LayoutOrder,
Parent = f,
})
local bar = New("Frame", {
Size = UDim2.new(0, 2, 1, 0),
BackgroundTransparency = 1,
LayoutOrder = 1,
Parent = f,
})
if color then
bar.BackgroundColor3 = color
else
self:Bind(bar, "BackgroundColor3", "AC")
end
local label = New("TextLabel", {
Size = UDim2.new(0, 0, 1, 0),
AutomaticSize = Enum.AutomaticSize.X,
Text = text,
TextTransparency = 1,
LayoutOrder = 2,
Parent = f,
})
Pad(label, 8, 8, 0, 0)

--------------------------------------------------------------------------------

tween(f, 0.2, { BackgroundTransparency = 0.05 })
tween(bar, 0.2, { BackgroundTransparency = 0 })
tween(label, 0.2, { TextTransparency = 0 })
task.delay(duration, function()
    if not f.Parent then return end
    tween(f, 0.25, { BackgroundTransparency = 1 })
    tween(bar, 0.25, { BackgroundTransparency = 1 })
    local tw = tween(label, 0.25, { TextTransparency = 1 })
    tw.Completed:Connect(function()
        f:Destroy()
    end)
end)

end

function Library:Notify(text, duration, color)
duration = duration or 3
local mode = self.NotifyMode
local island = self.Island
local useIsland = (mode == "Island" or mode == "Both") and island and island.Config.Enabled
local useCorner = mode == "Corner" or mode == "Both" or not useIsland
if useIsland then
island:Push(text, duration, color)
end
if useCorner and self.NotifyHolder then
self:CornerNotify(text, duration, color)
end
end

function Library:OnKeybind(kb)
local island = self.Island
if island and island.Config.Events.Keybind then
island:Push(kb.Name .. (kb.State and " ON" or " OFF"), 1.5, kb.State and self.Theme.Accent or Color3.fromRGB(150, 150, 150))
end
end

-- keybind list and watermark

function Library:UpdateKeybindList()
local list = self.KBList
if not list then return end
local active = {}
for _, kb in ipairs(self.Keybinds) do
if kb.State and (kb.Key or kb.Mode == "Always") then
table.insert(active, kb)
end
end
for i, kb in ipairs(active) do
local e = self.KBEntries[i]
if not e then
e = New("TextLabel", {
Size = UDim2.new(1, 0, 0, 16),
TextSize = 12,
TextXAlignment = Enum.TextXAlignment.Left,
LayoutOrder = i + 1,
Parent = list,
})
Pad(e, 8, 8, 0, 0)
self.KBEntries[i] = e
end
e.Visible = true
local tag = kb.Mode == "Always" and "always" or keyName(kb.Key):lower()
e.Text = kb.Name .. " [" .. tag .. "]"
end
for i = #active + 1, #self.KBEntries do
self.KBEntries[i].Visible = false
end
list.Visible = self.ShowKeybindList
end

function Library:SetKeybindList(v)
self.ShowKeybindList = v
self:UpdateKeybindList()
end

function Library:SetWatermark(v)
self.ShowWatermark = v
if self.WatermarkFrame then
self.WatermarkFrame.Visible = v
end
end

function Library:UpdateWatermark()
if not self.WatermarkLabel then return end
local ping = 0
pcall(function()
ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5)
end)
self.WatermarkLabel.Text = string.format("%s | %s | %d fps | %dms",
self.WatermarkText, LocalPlayer.DisplayName, math.floor(self.FPS + 0.5), ping)
end

-- open and close

function Library:Toggle(state)
if state == nil then state = not self.Visible end
self.Visible = state
self:ClosePopup()
if self.TipFrame then self.TipFrame.Visible = false end
self.MenuToken = (self.MenuToken or 0) + 1
local token = self.MenuToken
local main = self.Main
self.ModalButton.Modal = state
if state then
main.Visible = true
main.GroupTransparency = 1
tween(main, 0.15, { GroupTransparency = 1 - self.Opacity })
else
local tw = tween(main, 0.12, { GroupTransparency = 1 })
tw.Completed:Connect(function()
if self.MenuToken == token then
main.Visible = false
end
end)
end
self:Event("MenuToggled"):Fire(state)
end

function Library:Unload()
self.Unloaded = true
for _, c in ipairs(self.Conns) do
c:Disconnect()
end
table.clear(self.Conns)
LP:Destroy()
if self.Gui then
self.Gui:Destroy()
end
end
-- config save and load

function Library:Serialize()
local data = {}
for flag, opt in pairs(self.Options) do
if not opt.NoSave then
local t = opt.Type
if t == "Color" then
data[flag] = { opt.Value.R, opt.Value.G, opt.Value.B }
elseif t == "Keybind" then
local k = opt.Key
data[flag] = {
Key = k and k.Name or nil,
Kind = k and (k.EnumType == Enum.KeyCode and "K" or "M") or nil,
Mode = opt.Mode,
}
elseif t == "Dropdown" then
if opt.Multi then
local list = {}
for _, name in ipairs(opt.Options) do
if opt.Value[name] then table.insert(list, name) end
end
data[flag] = list
else
data[flag] = opt.Value
end
else
data[flag] = opt.Value
end
end
end
return HttpService:JSONEncode(data)
end

function Library:Deserialize(json)
local ok, data = pcall(function()
return HttpService:JSONDecode(json)
end)
if not ok or type(data) ~= "table" then
return false
end
for flag, v in pairs(data) do
local opt = self.Options[flag]
if opt and not opt.NoSave then
pcall(function()
local t = opt.Type
if t == "Color" then
opt:Set(Color3.new(v[1], v[2], v[3]))
elseif t == "Keybind" then
local key = nil
if v.Key then
if v.Kind == "K" then
key = Enum.KeyCode[v.Key]
else
key = Enum.UserInputType[v.Key]
end
end
opt:SetKey(key)
if v.Mode then opt:SetMode(v.Mode) end
else
opt:Set(v)
end
end)
end
end
return true
end

function Library:SaveConfig(slot)
local json = self:Serialize()
self.Slots[slot] = json
if type(writefile) == "function" then
pcall(writefile, "skeet_menu_slot" .. slot .. ".json", json)
end
self:Notify("Config saved to slot " .. slot, 2)
end

function Library:LoadConfig(slot)
local json = self.Slots[slot]
if not json and type(isfile) == "function" and type(readfile) == "function" then
local file = "skeet_menu_slot" .. slot .. ".json"
local ok, exists = pcall(isfile, file)
if ok and exists then
local ok2, content = pcall(readfile, file)
if ok2 then json = content end
end
end
if not json then
self:Notify("Slot " .. slot .. " is empty", 2, Color3.fromRGB(230, 70, 70))
return
end
if self:Deserialize(json) then
self:Notify("Config loaded from slot " .. slot, 2)
else
self:Notify("Could not read config", 2, Color3.fromRGB(230, 70, 70))
end
end
-- dynamic island

local Island = {
Config = {
Enabled = true,
Position = "Top Center",
YOffset = 10,
Height = 30,
Scale = 1,
Roundness = 15,
PadX = 14,
Transparency = 0.1,
Background = Color3.fromRGB(12, 12, 12),
TextColor = Color3.fromRGB(235, 235, 235),
UseAccent = true,
CustomAccent = Color3.fromRGB(150, 200, 40),
Animation = "Spring",
Speed = 1,
Compact = true,
HoverExpand = true,
Outline = true,
CustomText = "skeet",
Divider = true,
Widgets = {
Custom = true, Name = false, FPS = true, Ping = true,
Health = true, Speed = false, Time = false, Binds = false,
},
Events = { Damage = true, Spawn = true, Death = true, Keybind = true },
},
WidgetOrder = {},
WidgetDefs = {},
Items = {},
Msg = nil,
MsgToken = 0,
Hover = false,
}
Library.Island = Island

function Island:AddWidget(name, fn)
if not self.WidgetDefs[name] then
table.insert(self.WidgetOrder, name)
end
self.WidgetDefs[name] = fn
if self.Config.Widgets[name] == nil then
self.Config.Widgets[name] = false
end
end

Island:AddWidget("Custom", function()
return Island.Config.CustomText
end)
Island:AddWidget("Name", function()
return LocalPlayer.DisplayName
end)
Island:AddWidget("FPS", function()
return tostring(math.floor(Library.FPS + 0.5)), "fps"
end)
Island:AddWidget("Ping", function()
local ping = 0
pcall(function()
ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5)
end)
local col = Color3.fromRGB(120, 220, 90)
if ping > 150 then
col = Color3.fromRGB(235, 70, 70)
elseif ping > 80 then
col = Color3.fromRGB(240, 200, 60)
end
return tostring(ping), "ms", col
end)
Island:AddWidget("Health", function()
local h, m = LP:GetHealth()
local frac = clamp(h / math.max(m, 1), 0, 1)
local col = Color3.fromRGB(235, 70, 70):Lerp(Color3.fromRGB(120, 220, 90), frac)
return tostring(math.floor(h + 0.5)), "hp", col
end)