-- Insert opens / closes the menu (you can rebind it in the Settings tab).

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local HttpService = game:GetService("HttpService")
local Stats = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------

local function safeCall(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, err = pcall(fn, ...)
    if not ok then
        warn("[menu] callback error: " .. tostring(err))
    end
end

local function getGuiParent()
    local ok, ui = pcall(function()
        return gethui and gethui()
    end)
    if ok and ui then
        return ui
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local function shade(c, d)
    return Color3.fromRGB(
        math.clamp(math.floor(c.R * 255 + d + 0.5), 0, 255),
        math.clamp(math.floor(c.G * 255 + d + 0.5), 0, 255),
        math.clamp(math.floor(c.B * 255 + d + 0.5), 0, 255)
    )
end

local function esc(s)
    return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function getPing()
    local ok, v = pcall(function()
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and type(v) == "number" then
        return math.floor(v + 0.5)
    end
    return 0
end

----------------------------------------------------------------------
-- signal
----------------------------------------------------------------------

local Signal = {}
Signal.__index = Signal

function Signal.new()
    return setmetatable({ _handlers = {} }, Signal)
end

function Signal:Connect(fn)
    local entry = { fn = fn }
    table.insert(self._handlers, entry)
    return {
        Disconnect = function()
            entry.fn = nil
            local i = table.find(self._handlers, entry)
            if i then
                table.remove(self._handlers, i)
            end
        end,
    }
end

function Signal:Fire(...)
    for _, entry in ipairs(table.clone(self._handlers)) do
        if entry.fn then
            task.spawn(entry.fn, ...)
        end
    end
end

----------------------------------------------------------------------
-- LocalPlayer
----------------------------------------------------------------------

local LP = {
    Player = LocalPlayer,
    Character = nil,
    Humanoid = nil,
    Root = nil,
    Events = {
        CharacterAdded = Signal.new(),
        CharacterRemoving = Signal.new(),
        Died = Signal.new(),
        HealthChanged = Signal.new(),
    },
    _conns = {},
    _charConns = {},
}

function LP:_clearChar()
    for _, c in ipairs(self._charConns) do
        c:Disconnect()
    end
    table.clear(self._charConns)
end

function LP:_setup(char)
    self:_clearChar()
    self.Character = char
    self.Humanoid = nil
    self.Root = nil

    task.spawn(function()
        local hum = char:WaitForChild("Humanoid", 10)
        local root = char:WaitForChild("HumanoidRootPart", 10)
        if self.Character ~= char or not hum then return end

        self.Humanoid = hum
        self.Root = root

        local last = hum.Health
        table.insert(self._charConns, hum.HealthChanged:Connect(function(h)
            local prev = last
            last = h
            self.Events.HealthChanged:Fire(h, prev, hum.MaxHealth)
        end))
        table.insert(self._charConns, hum.Died:Connect(function()
            self.Events.Died:Fire()
        end))

        self.Events.CharacterAdded:Fire(char, hum, root)
    end)
end

function LP:Init()
    table.insert(self._conns, LocalPlayer.CharacterAdded:Connect(function(char)
        self:_setup(char)
    end))
    table.insert(self._conns, LocalPlayer.CharacterRemoving:Connect(function(char)
        self.Events.CharacterRemoving:Fire(char)
        self:_clearChar()
        self.Character, self.Humanoid, self.Root = nil, nil, nil
    end))
    if LocalPlayer.Character then
        self:_setup(LocalPlayer.Character)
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
    return self.Root and self.Root.Position or Vector3.zero
end

function LP:GetSpeed()
    if not self.Root then return 0 end
    local v = self.Root.AssemblyLinearVelocity
    return Vector3.new(v.X, 0, v.Z).Magnitude
end

function LP:GetTool()
    if not self.Character then return nil end
    return self.Character:FindFirstChildOfClass("Tool")
end

function LP:GetCamera()
    return workspace.CurrentCamera
end

function LP:Reset()
    if self.Humanoid then
        self.Humanoid.Health = 0
    end
end

function LP:OnCharacter(fn)
    if self.Humanoid then
        task.spawn(fn, self.Character, self.Humanoid, self.Root)
    end
    return self.Events.CharacterAdded:Connect(fn)
end

function LP:Destroy()
    for _, c in ipairs(self._conns) do
        c:Disconnect()
    end
    table.clear(self._conns)
    self:_clearChar()
end

LP:Init()

----------------------------------------------------------------------
-- library
----------------------------------------------------------------------

local Library = {
    Flags = {},
    Options = {},
    Keybinds = {},
    Slots = {},

    Theme = {
        Accent = Color3.fromRGB(159, 202, 43),
        Background = Color3.fromRGB(34, 34, 34),
        Text = Color3.fromRGB(215, 215, 215),
    },

    Presets = {
        ["Skeet Green"] = Color3.fromRGB(159, 202, 43),
        ["Ocean"] = Color3.fromRGB(56, 160, 255),
        ["Violet"] = Color3.fromRGB(150, 100, 255),
        ["Crimson"] = Color3.fromRGB(235, 64, 82),
        ["Amber"] = Color3.fromRGB(255, 184, 48),
        ["Mint"] = Color3.fromRGB(64, 230, 170),
    },
    PresetOrder = { "Skeet Green", "Ocean", "Violet", "Crimson", "Amber", "Mint" },

    Font = Enum.Font.Gotham,
    FontNames = { "Gotham", "GothamMedium", "Code", "RobotoMono", "SourceSans", "Ubuntu", "Arial", "Nunito" },

    Scale = 1,
    Opacity = 1,
    Open = false,
    Unloaded = false,
    NotifyMode = "Island",
    MenuKey = "Insert",

    Rainbow = false,
    RainbowSpeed = 0.3,

    WatermarkEnabled = true,
    WatermarkText = "skeet",
    KeybindListEnabled = true,

    FPS = 60,
    Listening = nil,

    _baseAccent = Color3.fromRGB(159, 202, 43),
    _conns = {},
    _unload = {},
    _events = {},
    _bound = {},
    _themed = {},
    _fonted = {},
    _draggables = {},
    _kbCounter = 0,
    _notifId = 0,
    _tipToken = 0,
}

local ThemeFn = {
    AC = function() return Library.Theme.Accent end,
    BG = function() return Library.Theme.Background end,
    BG2 = function() return shade(Library.Theme.Background, -9) end,
    BG3 = function() return shade(Library.Theme.Background, 10) end,
    BD = function() return shade(Library.Theme.Background, 26) end,
    BD2 = function() return shade(Library.Theme.Background, -24) end,
    TC = function() return Library.Theme.Text end,
    SC = function() return Library.Theme.Text:Lerp(Library.Theme.Background, 0.45) end,
}

function Library:Bind(inst, prop, key)
    inst[prop] = ThemeFn[key]()
    table.insert(self._bound, { inst, prop, key })
end

function Library:Themed(fn)
    fn()
    table.insert(self._themed, fn)
end

function Library:Refresh(onlyAccent)
    for i = #self._bound, 1, -1 do
        local b = self._bound[i]
        if not onlyAccent and self.Gui and not b[1]:IsDescendantOf(self.Gui) then
            table.remove(self._bound, i)
        elseif not onlyAccent or b[3] == "AC" then
            b[1][b[2]] = ThemeFn[b[3]]()
        end
    end
    for _, fn in ipairs(self._themed) do
        fn()
    end
end

function Library:Connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(self._conns, c)
    return c
end

function Library:OnUnload(fn)
    table.insert(self._unload, fn)
end

function Library:OnEvent(name, fn)
    self._events[name] = self._events[name] or Signal.new()
    return self._events[name]:Connect(fn)
end

function Library:Event(name, ...)
    local s = self._events[name]
    if s then
        s:Fire(...)
    end
end

function Library:SetAccent(c, auto)
    self.Theme.Accent = c
    if not auto then
        self._baseAccent = c
    end
    self:Refresh(true)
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
    if not c then return end
    self:SetAccent(c)
    local opt = self.Options.AccentColor
    if opt then
        opt:Set(c, true)
    end
end

function Library:SetFont(name)
    local ok, font = pcall(function()
        return Enum.Font[name]
    end)
    if not ok or not font then return end
    self.Font = font
    for _, t in ipairs(self._fonted) do
        if t.Parent then
            t.Font = font
        end
    end
    if self.Island then
        self.Island:Apply()
    end
end

function Library:SetScale(s)
    self.Scale = s
    if self.MainScale then
        self.MainScale.Scale = s
    end
end

function Library:SetOpacity(v)
    self.Opacity = v
    if self.Main and self.Open then
        self.Main.GroupTransparency = 1 - v
    end
end

----------------------------------------------------------------------
-- instance helpers
----------------------------------------------------------------------

local function create(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do
        o[k] = v
    end
    if parent then
        o.Parent = parent
    end
    return o
end

local function stroke(inst, key, thickness)
    local s = Instance.new("UIStroke")
    s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    s.Thickness = thickness or 1
    Library:Bind(s, "Color", key or "BD")
    s.Parent = inst
    return s
end

local function fontOnly(inst)
    inst.Font = Library.Font
    table.insert(Library._fonted, inst)
end

local function applyText(inst, key)
    fontOnly(inst)
    Library:Bind(inst, "TextColor3", key or "TC")
end

local function newText(props, parent, key)
    local t = Instance.new("TextLabel")
    t.BackgroundTransparency = 1
    t.BorderSizePixel = 0
    t.TextSize = 12
    t.TextXAlignment = Enum.TextXAlignment.Left
    for k, v in pairs(props) do
        t[k] = v
    end
    t.Parent = parent
    applyText(t, key)
    return t
end

----------------------------------------------------------------------
-- drag
----------------------------------------------------------------------

function Library:Drag(obj, onMove, onEnd)
    obj.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
            and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end
        onMove(UserInputService:GetMouseLocation())

        local moveConn, endConn
        moveConn = UserInputService.InputChanged:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseMovement
                or i.UserInputType == Enum.UserInputType.Touch then
                onMove(UserInputService:GetMouseLocation())
            end
        end)
        endConn = UserInputService.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1
                or i.UserInputType == Enum.UserInputType.Touch then
                moveConn:Disconnect()
                endConn:Disconnect()
                if onEnd then
                    onEnd()
                end
            end
        end)
    end)
end

function Library:MakeDraggable(handle, target, always)
    if not always then
        table.insert(self._draggables, handle)
    end
    handle.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
            and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end
        if not always and not self.Open then return end

        local startMouse = UserInputService:GetMouseLocation()
        local startPos = target.Position
        local moveConn, endConn

        moveConn = UserInputService.InputChanged:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseMovement
                or i.UserInputType == Enum.UserInputType.Touch then
                local d = UserInputService:GetMouseLocation() - startMouse
                target.Position = UDim2.new(
                    startPos.X.Scale, startPos.X.Offset + d.X,
                    startPos.Y.Scale, startPos.Y.Offset + d.Y
                )
            end
        end)
        endConn = UserInputService.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1
                or i.UserInputType == Enum.UserInputType.Touch then
                moveConn:Disconnect()
                endConn:Disconnect()
            end
        end)
    end)
end

----------------------------------------------------------------------
-- popups / tooltips
----------------------------------------------------------------------

function Library:ClosePopup()
    local p = self._popup
    if not p then return end
    self._popup = nil
    if p.OnClose then
        pcall(p.OnClose)
    end
    p.Blocker:Destroy()
    p.Frame:Destroy()
end

function Library:OpenPopup(anchor, width, height)
    self:ClosePopup()

    local blocker = create("TextButton", {
        Name = "Blocker",
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 1,
    }, self.Overlay)
    blocker.MouseButton1Click:Connect(function() self:ClosePopup() end)
    blocker.MouseButton2Click:Connect(function() self:ClosePopup() end)

    local frame = create("Frame", {
        Name = "Popup",
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(width, height),
        ZIndex = 2,
        Active = true,
    }, self.Overlay)
    self:Bind(frame, "BackgroundColor3", "BG3")
    stroke(frame, "BD2")
    create("UIScale", { Scale = self.Scale }, frame)

    local s = self.Scale
    local vp = workspace.CurrentCamera.ViewportSize
    local pos = anchor.AbsolutePosition
    local x = math.clamp(pos.X, 4, math.max(4, vp.X - width * s - 4))
    local y = pos.Y + anchor.AbsoluteSize.Y + 2
    if y + height * s > vp.Y - 4 then
        y = math.max(4, pos.Y - height * s - 2)
    end
    frame.Position = UDim2.fromOffset(x, y)

    self._popup = { Frame = frame, Blocker = blocker }
    return frame
end

function Library:Tip(obj, text)
    obj.MouseEnter:Connect(function()
        self._tipToken += 1
        local token = self._tipToken
        task.delay(0.45, function()
            if self._tipToken ~= token or self.Unloaded or not self.Open then return end
            local tip = self._tip
            if not tip then return end
            local b = TextService:GetTextSize(text, 12, self.Font, Vector2.new(260, 300))
            tip.Text = text
            tip.Font = self.Font
            tip.Size = UDim2.fromOffset(b.X + 14, b.Y + 8)
            local m = UserInputService:GetMouseLocation()
            tip.Position = UDim2.fromOffset(m.X + 14, m.Y + 14)
            tip.Visible = true
        end)
    end)
    obj.MouseLeave:Connect(function()
        self._tipToken += 1
        if self._tip then
            self._tip.Visible = false
        end
    end)
end

----------------------------------------------------------------------
-- notifications / watermark / keybind list
----------------------------------------------------------------------

function Library:_cornerNotify(text, dur, color)
    local holder = self.NotifyHolder
    if not holder then return end
    color = color or self.Theme.Accent
    self._notifId += 1

    local f = create("Frame", {
        Size = UDim2.fromOffset(0, 24),
        AutomaticSize = Enum.AutomaticSize.X,
        BorderSizePixel = 0,
        BackgroundColor3 = ThemeFn.BG2(),
        BackgroundTransparency = 1,
        LayoutOrder = self._notifId,
    }, holder)
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, f)

    local bar = create("Frame", {
        Size = UDim2.new(0, 3, 1, 0),
        BorderSizePixel = 0,
        BackgroundColor3 = color,
        BackgroundTransparency = 1,
        LayoutOrder = 1,
    }, f)

    local lbl = create("TextLabel", {
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
        Text = text,
        TextSize = 12,
        Font = self.Font,
        TextColor3 = self.Theme.Text,
        TextTransparency = 1,
        LayoutOrder = 2,
    }, f)
    create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 10) }, lbl)

    local ti = TweenInfo.new(0.2)
    TweenService:Create(f, ti, { BackgroundTransparency = 0.05 }):Play()
    TweenService:Create(bar, ti, { BackgroundTransparency = 0 }):Play()
    TweenService:Create(lbl, ti, { TextTransparency = 0 }):Play()

    task.delay(dur, function()
        if not f.Parent then return end
        TweenService:Create(f, ti, { BackgroundTransparency = 1 }):Play()
        TweenService:Create(bar, ti, { BackgroundTransparency = 1 }):Play()
        TweenService:Create(lbl, ti, { TextTransparency = 1 }):Play()
        task.wait(0.25)
        f:Destroy()
    end)
end

function Library:Notify(text, dur, color)
    dur = dur or 3
    local island = self.Island
    local mode = self.NotifyMode
    local useIsland = (mode == "Island" or mode == "Both") and island and island.Config.Enabled

    if useIsland then
        island:Push(text, dur, color)
    end
    if mode == "Corner" or mode == "Both" or not useIsland then
        self:_cornerNotify(text, dur, color)
    end
end

function Library:UpdateKeybindList()
    local kl = self.KeybindFrame
    if not kl then return end

    for _, c in ipairs(kl:GetChildren()) do
        if c.Name == "Entry" then
            c:Destroy()
        end
    end

    local active = {}
    for _, kb in pairs(self.Keybinds) do
        if kb.State then
            table.insert(active, kb)
        end
    end
    table.sort(active, function(a, b)
        return a.Name < b.Name
    end)

    for i, kb in ipairs(active) do
        local e = newText({
            Name = "Entry",
            Size = UDim2.new(1, 0, 0, 16),
            Text = kb.Name .. "  [" .. kb.Mode:lower() .. "]",
            LayoutOrder = 10 + i,
        }, kl)
        create("UIPadding", { PaddingLeft = UDim.new(0, 8) }, e)
    end

    kl.Visible = self.KeybindListEnabled and (#active > 0 or self.Open)
end

----------------------------------------------------------------------
-- keybinds
----------------------------------------------------------------------

local function inputName(input)
    local t = input.UserInputType
    if t == Enum.UserInputType.Keyboard then
        return input.KeyCode.Name
    elseif t == Enum.UserInputType.MouseButton2 then
        return "MouseButton2"
    elseif t == Enum.UserInputType.MouseButton3 then
        return "MouseButton3"
    end
    return nil
end

local function normKey(k)
    if typeof(k) == "EnumItem" then
        return k.Name
    end
    if type(k) == "string" and k ~= "" then
        return k
    end
    return "None"
end

local function keyLabel(name)
    if name == "MouseButton2" then return "M2" end
    if name == "MouseButton3" then return "M3" end
    return name
end

function Library:_onInput(input, gpe, began)
    local name = inputName(input)
    if not name then return end

    if began then
        if self.Listening then return end
        if name == self.MenuKey and not gpe then
            self:Toggle()
            return
        end
        if gpe then return end
        for _, kb in pairs(self.Keybinds) do
            if kb.Key == name and kb.Mode ~= "Always" then
                if kb.Mode == "Toggle" then
                    kb:SetState(not kb.State)
                else
                    kb:SetState(true)
                end
            end
        end
    else
        for _, kb in pairs(self.Keybinds) do
            if kb.Key == name and kb.Mode == "Hold" then
                kb:SetState(false)
            end
        end
    end
end

local function addonBox(r)
    local box = r:FindFirstChild("Addons")
    if box then return box end
    box = create("Frame", {
        Name = "Addons",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
    }, r)
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Padding = UDim.new(0, 5),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, box)
    return box
end

local function makeKeybind(parent, opts, linked)
    opts = opts or {}
    local KB = {
        Type = "Keybind",
        Flag = opts.Flag,
        Key = normKey(opts.Default),
        Mode = opts.Mode or "Toggle",
        State = false,
        Callback = opts.Callback,
        Changed = opts.ChangedCallback,
        NoTrigger = opts.NoTrigger == true,
        Name = opts.Name or opts.Flag or "Keybind",
        Linked = linked,
        NoSave = opts.NoSave,
        _lastBind = 0,
    }
    if linked then
        KB.State = linked.Value
    end

    local btn = create("TextButton", {
        Size = UDim2.fromOffset(0, 14),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        TextSize = 11,
        Text = "",
    }, parent)
    fontOnly(btn)

    local function paint(listening)
        btn.Text = listening and "[...]" or ("[" .. keyLabel(KB.Key) .. "]")
        btn.TextColor3 = listening and Library.Theme.Accent or ThemeFn.SC()
    end
    Library:Themed(function()
        paint(Library.Listening == KB)
    end)

    function KB:SetKey(name, silent)
        self.Key = normKey(name)
        paint(false)
        if not silent then
            safeCall(self.Changed, self.Key)
        end
    end

    function KB:SetState(s, silent)
        s = s and true or false
        if self.Mode == "Always" then
            s = true
        end
        if self.State == s then return end
        self.State = s
        if self.Flag then
            Library.Flags[self.Flag] = s
        end
        if not silent and self.Linked and self.Linked.Value ~= s then
            self.Linked:Set(s)
        end
        safeCall(self.Callback, s)
        Library:UpdateKeybindList()
        if not self.NoTrigger then
            Library:Event("Keybind", self.Name, s)
        end
    end

    function KB:SetMode(m)
        if m ~= "Toggle" and m ~= "Hold" and m ~= "Always" then return end
        if self.Mode == m then return end
        self.Mode = m
        if m == "Always" then
            self:SetState(true)
        else
            self:SetState(false)
        end
        Library:UpdateKeybindList()
    end

    function KB:Trigger()
        if self.Mode == "Always" then return end
        self:SetState(not self.State)
    end

    btn.MouseButton1Click:Connect(function()
        if Library.Listening then return end
        Library.Listening = KB
        paint(true)

        local conn
        conn = UserInputService.InputBegan:Connect(function(input)
            local name = inputName(input)
            if not name or name == "Unknown" then return end
            conn:Disconnect()
            KB._lastBind = os.clock()
            if name == "Escape" then
                name = KB.NoTrigger and KB.Key or "None"
            end
            Library.Listening = nil
            KB:SetKey(name)
        end)
    end)

    btn.MouseButton2Click:Connect(function()
        if Library.Listening or os.clock() - KB._lastBind < 0.3 then return end
        if KB.NoTrigger then return end
        local modes = { "Toggle", "Hold", "Always" }
        local frame = Library:OpenPopup(btn, 72, #modes * 18 + 4)
        for i, m in ipairs(modes) do
            local b = create("TextButton", {
                Position = UDim2.fromOffset(2, 2 + (i - 1) * 18),
                Size = UDim2.new(1, -4, 0, 18),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Text = m,
                TextSize = 12,
                Font = Library.Font,
                AutoButtonColor = false,
                TextColor3 = (KB.Mode == m) and Library.Theme.Accent or Library.Theme.Text,
            }, frame)
            b.MouseButton1Click:Connect(function()
                KB:SetMode(m)
                Library:ClosePopup()
            end)
        end
    end)

    Library._kbCounter += 1
    if not KB.NoTrigger then
        Library.Keybinds[KB.Flag or ("kb" .. Library._kbCounter)] = KB
    end
    if KB.Flag then
        Library.Options[KB.Flag] = KB
        Library.Flags[KB.Flag] = KB.State
    end
    if KB.Mode == "Always" then
        KB.State = false
        KB:SetState(true)
    end

    return KB
end

----------------------------------------------------------------------
-- color picker
----------------------------------------------------------------------

local function makeColorPicker(parent, opts)
    opts = opts or {}
    local CP = {
        Type = "ColorPicker",
        Flag = opts.Flag,
        Value = opts.Default or Color3.fromRGB(255, 255, 255),
        Callback = opts.Callback,
        NoSave = opts.NoSave,
    }
    local h, s, v = CP.Value:ToHSV()

    local swatch = create("TextButton", {
        Size = UDim2.fromOffset(22, 10),
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        BackgroundColor3 = CP.Value,
    }, parent)
    stroke(swatch, "BD2")

    if CP.Flag then
        Library.Options[CP.Flag] = CP
        Library.Flags[CP.Flag] = CP.Value
    end

    local view = nil

    local function commit(silent)
        CP.Value = Color3.fromHSV(h, s, v)
        swatch.BackgroundColor3 = CP.Value
        if CP.Flag then
            Library.Flags[CP.Flag] = CP.Value
        end
        if view then
            view()
        end
        if not silent then
            safeCall(CP.Callback, CP.Value)
        end
    end

    function CP:Set(c, silent)
        h, s, v = c:ToHSV()
        commit(silent)
    end

    swatch.MouseButton1Click:Connect(function()
        local frame = Library:OpenPopup(swatch, 180, 172)
        Library._popup.OnClose = function()
            view = nil
        end

        local white = Color3.new(1, 1, 1)
        local black = Color3.new(0, 0, 0)

        local sv = create("Frame", {
            Position = UDim2.fromOffset(8, 8),
            Size = UDim2.fromOffset(164, 110),
            BorderSizePixel = 0,
        }, frame)
        stroke(sv, "BD2")

        local wf = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = white, BorderSizePixel = 0 }, sv)
        create("UIGradient", { Transparency = NumberSequence.new(0, 1) }, wf)

        local bf = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = black, BorderSizePixel = 0 }, sv)
        create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }, bf)

        local svCursor = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(6, 6),
            BackgroundColor3 = white,
            BorderSizePixel = 0,
        }, sv)
        create("UIStroke", { Color = black, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, svCursor)

        local svBtn = create("TextButton", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "",
        }, sv)

        local hue = create("Frame", {
            Position = UDim2.fromOffset(8, 126),
            Size = UDim2.fromOffset(164, 12),
            BorderSizePixel = 0,
            BackgroundColor3 = white,
        }, frame)
        stroke(hue, "BD2")
        create("UIGradient", {
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
                ColorSequenceKeypoint.new(1 / 6, Color3.fromRGB(255, 255, 0)),
                ColorSequenceKeypoint.new(2 / 6, Color3.fromRGB(0, 255, 0)),
                ColorSequenceKeypoint.new(3 / 6, Color3.fromRGB(0, 255, 255)),
                ColorSequenceKeypoint.new(4 / 6, Color3.fromRGB(0, 0, 255)),
                ColorSequenceKeypoint.new(5 / 6, Color3.fromRGB(255, 0, 255)),
                ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
            }),
        }, hue)

        local hueCursor = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0),
            Size = UDim2.new(0, 3, 1, 0),
            BackgroundColor3 = white,
            BorderSizePixel = 0,
        }, hue)
        create("UIStroke", { Color = black, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, hueCursor)

        local hueBtn = create("TextButton", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "",
        }, hue)

        local hex = create("TextBox", {
            Position = UDim2.fromOffset(8, 146),
            Size = UDim2.fromOffset(164, 18),
            BorderSizePixel = 0,
            Text = "#" .. CP.Value:ToHex(),
            ClearTextOnFocus = false,
            TextSize = 12,
        }, frame)
        Library:Bind(hex, "BackgroundColor3", "BG")
        applyText(hex)
        stroke(hex, "BD2")

        view = function()
            sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
            svCursor.Position = UDim2.fromScale(s, 1 - v)
            hueCursor.Position = UDim2.fromScale(h, 0)
            hex.Text = "#" .. CP.Value:ToHex()
        end
        view()

        Library:Drag(svBtn, function(pos)
            s = math.clamp((pos.X - sv.AbsolutePosition.X) / sv.AbsoluteSize.X, 0, 1)
            v = 1 - math.clamp((pos.Y - sv.AbsolutePosition.Y) / sv.AbsoluteSize.Y, 0, 1)
            commit()
        end)
        Library:Drag(hueBtn, function(pos)
            h = math.clamp((pos.X - hue.AbsolutePosition.X) / hue.AbsoluteSize.X, 0, 1)
            commit()
        end)

        hex.FocusLost:Connect(function()
            local ok, c = pcall(Color3.fromHex, hex.Text)
            if ok and typeof(c) == "Color3" then
                CP:Set(c)
            elseif view then
                view()
            end
        end)
    end)

    return CP
end

----------------------------------------------------------------------
-- init
----------------------------------------------------------------------

function Library:Init()
    local gui = create("ScreenGui", {
        Name = "SkeetMenu_" .. HttpService:GenerateGUID(false):sub(1, 6),
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 1000,
    })
    gui.Parent = getGuiParent()
    self.Gui = gui

    self.HudLayer = create("Frame", {
        Name = "Hud", BackgroundTransparency = 1, BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1), ZIndex = 2,
    }, gui)

    self.NotifyLayer = create("Frame", {
        Name = "Notifications", BackgroundTransparency = 1, BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1), ZIndex = 50,
    }, gui)

    self.Overlay = create("Frame", {
        Name = "Overlay", BackgroundTransparency = 1, BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1), ZIndex = 100,
    }, gui)

    self.Modal = create("TextButton", {
        Name = "Modal", Size = UDim2.fromOffset(0, 0), BackgroundTransparency = 1,
        Text = "", Modal = false,
    }, gui)

    self.NotifyHolder = create("Frame", {
        Name = "Stack",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -14, 1, -14),
        Size = UDim2.fromOffset(300, 400),
        BackgroundTransparency = 1,
    }, self.NotifyLayer)
    create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        VerticalAlignment = Enum.VerticalAlignment.Bottom,
        HorizontalAlignment = Enum.HorizontalAlignment.Right,
        Padding = UDim.new(0, 5),
    }, self.NotifyHolder)

    local tip = create("TextLabel", {
        Name = "Tooltip", Visible = false, BorderSizePixel = 0, ZIndex = 10,
        TextSize = 12, TextWrapped = true, Text = "",
    }, self.Overlay)
    self:Bind(tip, "BackgroundColor3", "BG3")
    applyText(tip)
    stroke(tip, "BD2")
    self._tip = tip

    local wm = create("Frame", {
        Name = "Watermark",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -12, 0, 12),
        Size = UDim2.fromOffset(0, 22),
        AutomaticSize = Enum.AutomaticSize.X,
        BorderSizePixel = 0,
    }, self.HudLayer)
    self:Bind(wm, "BackgroundColor3", "BG2")
    stroke(wm, "BD")
    local wmLine = create("Frame", { Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0 }, wm)
    self:Bind(wmLine, "BackgroundColor3", "AC")
    self.WatermarkFrame = wm
    self.WatermarkLabel = newText({
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Text = "",
    }, wm)
    create("UIPadding", {
        PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 2),
    }, self.WatermarkLabel)
    self:MakeDraggable(wm, wm, false)

    local kl = create("Frame", {
        Name = "KeybindList",
        Position = UDim2.new(0, 12, 0.5, -40),
        Size = UDim2.fromOffset(140, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BorderSizePixel = 0,
        Visible = false,
    }, self.HudLayer)
    self:Bind(kl, "BackgroundColor3", "BG2")
    stroke(kl, "BD")
    create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, kl)
    local klLine = create("Frame", { Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0, LayoutOrder = 0 }, kl)
    self:Bind(klLine, "BackgroundColor3", "AC")
    newText({
        Size = UDim2.new(1, 0, 0, 18), Text = "keybinds",
        TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 1,
    }, kl)
    self.KeybindFrame = kl
    self:MakeDraggable(kl, kl, false)

    self.Island:Build(self.HudLayer)
    self:Themed(function()
        self.Island:_paintAccent()
    end)

    self:Connect(UserInputService.InputBegan, function(input, gpe)
        self:_onInput(input, gpe, true)
    end)
    self:Connect(UserInputService.InputEnded, function(input, gpe)
        self:_onInput(input, gpe, false)
    end)

    local acc, rbAcc, hue = 0, 0, 0
    self:Connect(RunService.Heartbeat, function(dt)
        self.FPS = self.FPS + (1 / math.max(dt, 1e-4) - self.FPS) * 0.1

        if self.Rainbow then
            hue = (hue + dt * self.RainbowSpeed * 0.5) % 1
            rbAcc += dt
            if rbAcc >= 1 / 30 then
                rbAcc = 0
                self:SetAccent(Color3.fromHSV(hue, 0.7, 1), true)
            end
        end

        acc += dt
        if acc >= 0.25 then
            acc = 0
            self:_hudTick()
        end
    end)
end

function Library:_hudTick()
    local wm = self.WatermarkFrame
    if wm then
        wm.Visible = self.WatermarkEnabled
        if self.WatermarkEnabled then
            self.WatermarkLabel.Text = string.format(
                "%s  |  %s  |  %d fps  |  %d ms",
                self.WatermarkText, LocalPlayer.DisplayName, math.floor(self.FPS + 0.5), getPing()
            )
        end
    end
    if self.Island then
        self.Island:Update()
    end
end

function Library:Toggle(state)
    if state == nil then
        state = not self.Open
    end
    self.Open = state
    self:ClosePopup()
    if self._tip then
        self._tip.Visible = false
    end
    if self.Modal then
        self.Modal.Modal = state
    end
    for _, h in ipairs(self._draggables) do
        h.Active = state
    end

    local main = self.Main
    if main then
        local ti = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        if state then
            main.Visible = true
            TweenService:Create(main, ti, { GroupTransparency = 1 - self.Opacity }):Play()
        else
            local tw = TweenService:Create(main, ti, { GroupTransparency = 1 })
            tw.Completed:Connect(function()
                if not self.Open then
                    main.Visible = false
                end
            end)
            tw:Play()
        end
    end
    self:UpdateKeybindList()
end

----------------------------------------------------------------------
-- window / tabs / sections
----------------------------------------------------------------------

function Library:CreateWindow(opts)
    opts = opts or {}
    local Window = { Tabs = {}, Active = nil }
    local size = opts.Size or Vector2.new(660, 500)

    local main = create("CanvasGroup", {
        Name = "Main",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(size.X, size.Y),
        BorderSizePixel = 0,
        Visible = false,
        GroupTransparency = 1,
        ZIndex = 10,
    }, self.Gui)
    self:Bind(main, "BackgroundColor3", "BG")
    stroke(main, "BD2")
    self.MainScale = create("UIScale", { Scale = self.Scale }, main)
    self.Main = main
    self.Window = Window

    local line = create("Frame", {
        Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1),
    }, main)
    local grad = create("UIGradient", {}, line)
    self:Themed(function()
        local a = Library.Theme.Accent
        grad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, shade(a, -70)),
            ColorSequenceKeypoint.new(0.5, a),
            ColorSequenceKeypoint.new(1, shade(a, -70)),
        })
    end)

    local top = create("Frame", {
        Name = "Top", BackgroundTransparency = 1,
        Position = UDim2.fromOffset(0, 2), Size = UDim2.new(1, 0, 0, 24), Active = true,
    }, main)
    local titleLabel = newText({
        Text = opts.Title or "skeet",
        Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -20, 1, 0),
    }, top)
    self:MakeDraggable(top, main, true)

    function Window:SetTitle(t)
        titleLabel.Text = t
    end

    local tabBar = create("Frame", {
        Name = "Tabs", Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 0, 28), BorderSizePixel = 0,
    }, main)
    self:Bind(tabBar, "BackgroundColor3", "BG2")
    create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        SortOrder = Enum.SortOrder.LayoutOrder,
        VerticalAlignment = Enum.VerticalAlignment.Center,
    }, tabBar)
    local sep = create("Frame", {
        Position = UDim2.fromOffset(0, 54), Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0,
    }, main)
    self:Bind(sep, "BackgroundColor3", "BD")

    local content = create("Frame", {
        Name = "Content", BackgroundTransparency = 1,
        Position = UDim2.fromOffset(10, 64), Size = UDim2.new(1, -20, 1, -74),
    }, main)

    function Window:Select(tab)
        self.Active = tab
        for _, t in ipairs(self.Tabs) do
            t.Page.Visible = (t == tab)
            t.Underline.Visible = (t == tab)
            t.Restyle()
        end
        Library:ClosePopup()
    end

    function Window:AddTab(name)
        local Tab = { Name = name }

        local btn = create("TextButton", {
            Size = UDim2.new(0, 0, 1, 0),
            AutomaticSize = Enum.AutomaticSize.X,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Text = name,
            TextSize = 12,
            AutoButtonColor = false,
            LayoutOrder = #self.Tabs + 1,
        }, tabBar)
        fontOnly(btn)
        create("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16) }, btn)

        local underline = create("Frame", {
            AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0),
            Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0, Visible = false,
        }, btn)
        Library:Bind(underline, "BackgroundColor3", "AC")

        local page = create("Frame", {
            BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false,
        }, content)

        local function column(pos, size)
            local sf = create("ScrollingFrame", {
                BackgroundTransparency = 1, BorderSizePixel = 0,
                Position = pos, Size = size,
                ScrollBarThickness = 3, CanvasSize = UDim2.new(),
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                ScrollingDirection = Enum.ScrollingDirection.Y,
            }, page)
            Library:Bind(sf, "ScrollBarImageColor3", "AC")
            create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, sf)
            create("UIPadding", { PaddingRight = UDim.new(0, 6) }, sf)
            return sf
        end
        local left = column(UDim2.new(0, 0, 0, 0), UDim2.new(0.5, -5, 1, 0))
        local right = column(UDim2.new(0.5, 5, 0, 0), UDim2.new(0.5, -5, 1, 0))
        local orders = { Left = 0, Right = 0 }

        Tab.Page, Tab.Underline, Tab.Button = page, underline, btn
        Tab.Restyle = function()
            btn.TextColor3 = (Window.Active == Tab) and Library.Theme.Text or ThemeFn.SC()
        end
        Library:Themed(Tab.Restyle)

        btn.MouseButton1Click:Connect(function()
            Window:Select(Tab)
        end)

        function Tab:AddSection(secName, side)
            side = (side == "Right") and "Right" or "Left"
            local col = (side == "Right") and right or left
            orders[side] += 1

            local Section = {}
            local frame = create("Frame", {
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BorderSizePixel = 0,
                LayoutOrder = orders[side],
            }, col)
            Library:Bind(frame, "BackgroundColor3", "BG2")
            stroke(frame, "BD")
            create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, frame)

            local title = newText({
                Size = UDim2.new(1, 0, 0, 22), Text = secName, LayoutOrder = 0,
            }, frame)
            create("UIPadding", { PaddingLeft = UDim.new(0, 8) }, title)

            local holder = create("Frame", {
                BackgroundTransparency = 1, BorderSizePixel = 0,
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1,
            }, frame)
            create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 7) }, holder)
            create("UIPadding", {
                PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8),
                PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 9),
            }, holder)

            local order = 0
            local function item(h)
                order += 1
                return create("Frame", {
                    BackgroundTransparency = 1, BorderSizePixel = 0,
                    Size = UDim2.new(1, 0, 0, h), LayoutOrder = order,
                }, holder)
            end

            local function tipFor(target, o)
                if o and o.Tooltip then
                    Library:Tip(target, o.Tooltip)
                end
            end

            function Section:AddLabel(text)
                order += 1
                local L = {}
                local lbl = newText({
                    Size = UDim2.new(1, 0, 0, 14), AutomaticSize = Enum.AutomaticSize.Y,
                    TextWrapped = true, Text = text or "", TextYAlignment = Enum.TextYAlignment.Top,
                    LayoutOrder = order,
                }, holder, "SC")
                function L:SetText(t)
                    lbl.Text = t
                end
                return L
            end

            function Section:AddDivider()
                order += 1
                local d = create("Frame", {
                    Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, LayoutOrder = order,
                }, holder)
                Library:Bind(d, "BackgroundColor3", "BD")
            end

            function Section:AddToggle(o)
                o = o or {}
                local T = {
                    Type = "Toggle", Flag = o.Flag, Value = (o.Default == true),
                    Callback = o.Callback, Name = o.Name or "Toggle", NoSave = o.NoSave,
                }
                local r = item(16)
                local btn2 = create("TextButton", {
                    Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
                }, r)
                local box = create("Frame", {
                    Position = UDim2.new(0, 0, 0.5, -5), Size = UDim2.fromOffset(10, 10), BorderSizePixel = 0,
                }, r)
                stroke(box, "BD2")
                newText({
                    Text = T.Name, Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -18, 1, 0),
                }, r)

                Library:Themed(function()
                    box.BackgroundColor3 = T.Value and Library.Theme.Accent or ThemeFn.BG3()
                end)

                if T.Flag then
                    Library.Options[T.Flag] = T
                    Library.Flags[T.Flag] = T.Value
                end

                function T:Set(v, silent)
                    v = v and true or false
                    if self.Value == v then return end
                    self.Value = v
                    if self.Flag then
                        Library.Flags[self.Flag] = v
                    end
                    box.BackgroundColor3 = v and Library.Theme.Accent or ThemeFn.BG3()
                    if self._kb and self._kb.Mode ~= "Always" and self._kb.State ~= v then
                        self._kb:SetState(v, true)
                    end
                    if not silent then
                        safeCall(self.Callback, v)
                    end
                end

                function T:AddKeybind(ko)
                    ko = ko or {}
                    ko.Name = ko.Name or T.Name
                    local kb = makeKeybind(addonBox(r), ko, T)
                    T._kb = kb
                    return kb
                end

                function T:AddColorPicker(co)
                    return makeColorPicker(addonBox(r), co)
                end

                btn2.MouseButton1Click:Connect(function()
                    T:Set(not T.Value)
                end)
                tipFor(btn2, o)
                return T
            end

            function Section:AddSlider(o)
                o = o or {}
                local min, max = o.Min or 0, o.Max or 100
                local inc = o.Increment or o.Rounding or 1
                local decimals = 0
                local frac = tostring(inc):match("%.(%d+)")
                if frac then
                    decimals = #frac
                end

                local S = {
                    Type = "Slider", Flag = o.Flag, Min = min, Max = max,
                    Callback = o.Callback, Suffix = o.Suffix or "", NoSave = o.NoSave,
                }
                S.Value = math.clamp(o.Default or min, min, max)

                local r = item(30)
                newText({ Text = o.Name or "Slider", Size = UDim2.new(0.7, 0, 0, 14) }, r)
                local valLabel = newText({
                    Size = UDim2.new(0.3, 0, 0, 14), Position = UDim2.fromScale(0.7, 0),
                    TextXAlignment = Enum.TextXAlignment.Right,
                }, r, "SC")

                local bar = create("TextButton", {
                    Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 9),
                    BorderSizePixel = 0, Text = "", AutoButtonColor = false,
                }, r)
                Library:Bind(bar, "BackgroundColor3", "BG3")
                stroke(bar, "BD2")
                local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BorderSizePixel = 0 }, bar)
                Library:Bind(fill, "BackgroundColor3", "AC")

                local function render()
                    local a = (S.Value - min) / math.max(max - min, 1e-9)
                    fill.Size = UDim2.fromScale(math.clamp(a, 0, 1), 1)
                    valLabel.Text = tostring(S.Value) .. S.Suffix
                end

                function S:Set(v, silent)
                    v = tonumber(v)
                    if not v then return end
                    v = math.clamp(v, min, max)
                    v = math.floor((v - min) / inc + 0.5) * inc + min
                    v = tonumber(string.format("%." .. decimals .. "f", v))
                    v = math.clamp(v, min, max)
                    local changed = (v ~= self.Value)
                    self.Value = v
                    if self.Flag then
                        Library.Flags[self.Flag] = v
                    end
                    render()
                    if changed and not silent then
                        safeCall(self.Callback, v)
                    end
                end

                if S.Flag then
                    Library.Options[S.Flag] = S
                    Library.Flags[S.Flag] = S.Value
                end
                render()

                Library:Drag(bar, function(pos)
                    local a = math.clamp((pos.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
                    S:Set(min + (max - min) * a)
                end)
                tipFor(r, o)
                return S
            end

            function Section:AddDropdown(o)
                o = o or {}
                local DD = {
                    Type = "Dropdown", Flag = o.Flag, Multi = (o.Multi == true),
                    Options = o.Options or {}, Callback = o.Callback, NoSave = o.NoSave,
                }

                local function toMap(v)
                    local m = {}
                    if type(v) == "table" then
                        for k, val in pairs(v) do
                            if type(k) == "number" then
                                m[val] = true
                            elseif val then
                                m[k] = true
                            end
                        end
                    end
                    return m
                end

                if DD.Multi then
                    DD.Value = toMap(o.Default)
                else
                    DD.Value = o.Default or DD.Options[1]
                end

                local r = item(38)
                newText({ Text = o.Name or "Dropdown", Size = UDim2.new(1, 0, 0, 14) }, r)
                local box = create("TextButton", {
                    Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 20),
                    BorderSizePixel = 0, Text = "", AutoButtonColor = false,
                }, r)
                Library:Bind(box, "BackgroundColor3", "BG3")
                stroke(box, "BD2")
                local valueLabel = newText({
                    Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -24, 1, 0),
                    TextTruncate = Enum.TextTruncate.AtEnd,
                }, box)
                newText({
                    Text = "v", Size = UDim2.fromOffset(14, 20), Position = UDim2.new(1, -16, 0, 0),
                    TextXAlignment = Enum.TextXAlignment.Center, TextSize = 11,
                }, box, "SC")

                local function display()
                    if DD.Multi then
                        local t = {}
                        for _, name in ipairs(DD.Options) do
                            if DD.Value[name] then
                                table.insert(t, name)
                            end
                        end
                        valueLabel.Text = (#t > 0) and table.concat(t, ", ") or "None"
                    else
                        valueLabel.Text = tostring(DD.Value or "None")
                    end
                end

                function DD:Set(v, silent)
                    if self.Multi then
                        self.Value = toMap(v)
                    else
                        self.Value = v
                    end
                    if self.Flag then
                        Library.Flags[self.Flag] = self.Value
                    end
                    display()
                    if not silent then
                        safeCall(self.Callback, self.Value)
                    end
                end

                function DD:SetOptions(list)
                    self.Options = list or {}
                    if not self.Multi and not table.find(self.Options, self.Value) then
                        self.Value = self.Options[1]
                        if self.Flag then
                            Library.Flags[self.Flag] = self.Value
                        end
                    end
                    display()
                end

                if DD.Flag then
                    Library.Options[DD.Flag] = DD
                    Library.Flags[DD.Flag] = DD.Value
                end
                display()

                box.MouseButton1Click:Connect(function()
                    local n = #DD.Options
                    if n == 0 then return end
                    local width = box.AbsoluteSize.X / Library.Scale
                    local height = math.min(n, 8) * 18 + 4
                    local frame = Library:OpenPopup(box, width, height)

                    local list = create("ScrollingFrame", {
                        BackgroundTransparency = 1, BorderSizePixel = 0,
                        Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4),
                        ScrollBarThickness = 2, CanvasSize = UDim2.new(),
                        AutomaticCanvasSize = Enum.AutomaticSize.Y,
                    }, frame)
                    create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, list)

                    local buttons = {}
                    local function paint()
                        for name, b in pairs(buttons) do
                            local sel
                            if DD.Multi then
                                sel = DD.Value[name] == true
                            else
                                sel = (DD.Value == name)
                            end
                            b.TextColor3 = sel and Library.Theme.Accent or Library.Theme.Text
                        end
                    end

                    for i, name in ipairs(DD.Options) do
                        local b = create("TextButton", {
                            LayoutOrder = i, Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1,
                            BorderSizePixel = 0, Text = name, TextSize = 12, Font = Library.Font,
                            TextXAlignment = Enum.TextXAlignment.Left, AutoButtonColor = false,
                        }, list)
                        create("UIPadding", { PaddingLeft = UDim.new(0, 6) }, b)
                        buttons[name] = b

                        b.MouseButton1Click:Connect(function()
                            if DD.Multi then
                                local m = table.clone(DD.Value)
                                m[name] = (not m[name]) or nil
                                DD:Set(m)
                                paint()
                            else
                                DD:Set(name)
                                Library:ClosePopup()
                            end
                        end)
                    end
                    paint()
                end)

                tipFor(box, o)
                return DD
            end

            function Section:AddButton(o)
                o = o or {}
                local r = item(22)
                local b = create("TextButton", {
                    Size = UDim2.fromScale(1, 1), BorderSizePixel = 0,
                    Text = o.Text or o.Name or "Button", AutoButtonColor = false, TextSize = 12,
                }, r)
                Library:Bind(b, "BackgroundColor3", "BG3")
                applyText(b)
                stroke(b, "BD2")

                b.MouseEnter:Connect(function()
                    b.BackgroundColor3 = shade(Library.Theme.Background, 18)
                end)
                b.MouseLeave:Connect(function()
                    b.BackgroundColor3 = ThemeFn.BG3()
                end)
                b.MouseButton1Click:Connect(function()
                    b.TextColor3 = Library.Theme.Accent
                    TweenService:Create(b, TweenInfo.new(0.25), { TextColor3 = Library.Theme.Text }):Play()
                    safeCall(o.Callback)
                end)
                tipFor(b, o)
                return b
            end

            function Section:AddTextbox(o)
                o = o or {}
                local T = {
                    Type = "Textbox", Flag = o.Flag, Value = tostring(o.Default or ""),
                    Callback = o.Callback, NoSave = o.NoSave,
                }
                local r = item(38)
                newText({ Text = o.Name or "Textbox", Size = UDim2.new(1, 0, 0, 14) }, r)
                local box = create("TextBox", {
                    Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 20),
                    BorderSizePixel = 0, Text = T.Value, PlaceholderText = o.Placeholder or "",
                    ClearTextOnFocus = false, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
                }, r)
                create("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, box)
                Library:Bind(box, "BackgroundColor3", "BG3")
                Library:Bind(box, "PlaceholderColor3", "SC")
                applyText(box)
                stroke(box, "BD2")

                function T:Set(v, silent)
                    self.Value = tostring(v)
                    box.Text = self.Value
                    if self.Flag then
                        Library.Flags[self.Flag] = self.Value
                    end
                    if not silent then
                        safeCall(self.Callback, self.Value)
                    end
                end

                if T.Flag then
                    Library.Options[T.Flag] = T
                    Library.Flags[T.Flag] = T.Value
                end

                box.FocusLost:Connect(function()
                    if o.Numeric and not tonumber(box.Text) then
                        box.Text = T.Value
                        return
                    end
                    T:Set(box.Text)
                end)
                tipFor(box, o)
                return T
            end

            function Section:AddKeybind(o)
                o = o or {}
                local r = item(16)
                newText({ Text = o.Name or "Keybind", Size = UDim2.new(1, -60, 1, 0) }, r)
                local kb = makeKeybind(addonBox(r), o, nil)
                tipFor(r, o)
                return kb
            end

            function Section:AddColorPicker(o)
                o = o or {}
                local r = item(16)
                newText({ Text = o.Name or "Color", Size = UDim2.new(1, -40, 1, 0) }, r)
                local cp = makeColorPicker(addonBox(r), o)
                tipFor(r, o)
                return cp
            end

            return Section
        end

        table.insert(Window.Tabs, Tab)
        if not Window.Active then
            Window:Select(Tab)
        end
        return Tab
    end

    return Window
end

----------------------------------------------------------------------
-- config
----------------------------------------------------------------------

function Library:SaveConfig()
    local data = {}
    for flag, opt in pairs(self.Options) do
        if not opt.NoSave then
            local t = opt.Type
            if t == "Toggle" or t == "Slider" or t == "Textbox" or t == "Dropdown" then
                data[flag] = opt.Value
            elseif t == "ColorPicker" then
                data[flag] = "#" .. opt.Value:ToHex()
            elseif t == "Keybind" then
                data[flag] = { Key = opt.Key, Mode = opt.Mode }
            end
        end
    end
    return HttpService:JSONEncode(data)
end

function Library:LoadConfig(json)
    local ok, data = pcall(function()
        return HttpService:JSONDecode(json)
    end)
    if not ok or type(data) ~= "table" then
        return false
    end
    for flag, value in pairs(data) do
        local opt = self.Options[flag]
        if opt and not opt.NoSave then
            local t = opt.Type
            pcall(function()
                if t == "Toggle" or t == "Slider" or t == "Textbox" or t == "Dropdown" then
                    opt:Set(value)
                elseif t == "ColorPicker" then
                    opt:Set(Color3.fromHex(value))
                elseif t == "Keybind" and type(value) == "table" then
                    opt:SetKey(value.Key)
                    opt:SetMode(value.Mode)
                end
            end)
        end
    end
    return true
end

function Library:SaveSlot(n)
    local json = self:SaveConfig()
    self.Slots[n] = json
    pcall(function()
        writefile("skeetmenu_slot" .. n .. ".json", json)
    end)
end

function Library:LoadSlot(n)
    local json = self.Slots[n]
    if not json then
        local ok, res = pcall(function()
            return readfile("skeetmenu_slot" .. n .. ".json")
        end)
        if ok then
            json = res
        end
    end
    if not json then
        return false
    end
    return self:LoadConfig(json)
end

function Library:Unload()
    if self.Unloaded then return end
    self.Unloaded = true
    for _, fn in ipairs(self._unload) do
        pcall(fn)
    end
    for _, c in ipairs(self._conns) do
        c:Disconnect()
    end
    LP:Destroy()
    if self.Gui then
        self.Gui:Destroy()
    end
end

----------------------------------------------------------------------
-- dynamic island
----------------------------------------------------------------------

local Island = {
    Config = {
        Enabled = true,
        Position = "Top Center",
        YOffset = 12,
        Height = 28,
        Scale = 1,
        Roundness = 100,
        PadX = 14,
        Transparency = 0.05,
        Background = Color3.fromRGB(12, 12, 12),
        TextColor = Color3.fromRGB(235, 235, 235),
        UseAccent = true,
        CustomAccent = Color3.fromRGB(255, 255, 255),
        Animation = "Spring",
        Speed = 1,
        Compact = false,
        HoverExpand = true,
        Outline = true,
        Widgets = {
            Custom = true, Name = false, FPS = true, Ping = true,
            Health = false, Speed = false, Time = true, Binds = false,
        },
        CustomText = "skeet",
        Divider = "|",
        Events = { Damage = true, Spawn = true, Death = true, Keybind = true },
    },
    Widgets = {},
    WidgetOrder = {},
    Hovered = false,
    _token = 0,
    _msg = nil,
}
Library.Island = Island

function Island:AddWidget(name, fn, noLabel)
    if not self.Widgets[name] then
        table.insert(self.WidgetOrder, name)
    end
    self.Widgets[name] = { Fn = fn, NoLabel = noLabel == true }
end

function Island:_accent()
    if self.Config.UseAccent then
        return Library.Theme.Accent
    end
    return self.Config.CustomAccent
end

function Island:_paintAccent()
    if not self.Frame then return end
    local a = self:_accent()
    self.Stroke.Color = a
    self.Dot.BackgroundColor3 = a
end

function Island:Build(parent)
    local c = self.Config
    local f = create("Frame", {
        Name = "Island",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 12),
        Size = UDim2.fromOffset(120, 28),
        BorderSizePixel = 0,
        ClipsDescendants = true,
        BackgroundColor3 = c.Background,
    }, parent)
    self.Frame = f
    self.Corner = create("UICorner", { CornerRadius = UDim.new(0.5, 0) }, f)
    self.Stroke = create("UIStroke", {
        Thickness = 1, Transparency = 0.35, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, f)
    self.Label = create("TextLabel", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), RichText = true,
        Text = "", Font = Library.Font, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center,
        TextColor3 = c.TextColor,
    }, f)
    self.Dot = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(8, 8), BorderSizePixel = 0, Visible = false,
    }, f)
    create("UICorner", { CornerRadius = UDim.new(1, 0) }, self.Dot)

    f.MouseEnter:Connect(function()
        self.Hovered = true
        self:Refresh()
    end)
    f.MouseLeave:Connect(function()
        self.Hovered = false
        self:Refresh()
    end)

    LP.Events.HealthChanged:Connect(function(h, last)
        if c.Events.Damage and h < last - 0.5 then
            self:Push("-" .. math.floor(last - h + 0.5) .. " HP", 1.5, Color3.fromRGB(235, 64, 82))
        end
    end)
    LP.Events.Died:Connect(function()
        if c.Events.Death then
            self:Push("You died", 2.5, Color3.fromRGB(235, 64, 82))
        end
    end)
    LP.Events.CharacterAdded:Connect(function()
        if self._ready and c.Events.Spawn then
            self:Push("Spawned", 1.5)
        end
    end)
    Library:OnEvent("Keybind", function(name, state)
        if c.Events.Keybind then
            self:Push(name .. (state and " ON" or " OFF"), 1.4,
                state and Library.Theme.Accent or Color3.fromRGB(150, 150, 150))
        end
    end)
    task.delay(2.5, function()
        self._ready = true
    end)
end

function Island:Apply()
    local f = self.Frame
    if not f then return end
    local c = self.Config

    f.Visible = c.Enabled
    f.BackgroundColor3 = c.Background
    f.BackgroundTransparency = c.Transparency
    self.Corner.CornerRadius = UDim.new(0.5 * c.Roundness / 100, 0)
    self.Stroke.Enabled = c.Outline
    self.Label.Font = Library.Font
    self.Label.TextColor3 = c.TextColor
    self:_paintAccent()

    local pos = c.Position
    local ax = pos:find("Left") and 0 or (pos:find("Right") and 1 or 0.5)
    local ay = pos:find("Bottom") and 1 or 0
    f.AnchorPoint = Vector2.new(ax, ay)
    f.Position = UDim2.new(
        ax, (ax == 0 and 14) or (ax == 1 and -14) or 0,
        ay, (ay == 0) and c.YOffset or -c.YOffset
    )

    self._lastW = nil
    self:Refresh(true)
end

function Island:_widgetText()
    local c = self.Config
    local dim = c.TextColor:Lerp(c.Background, 0.45):ToHex()
    local richParts, plainParts = {}, {}

    for _, name in ipairs(self.WidgetOrder) do
        if c.Widgets[name] then
            local w = self.Widgets[name]
            if w then
                local ok, value, suffix, color = pcall(w.Fn)
                if ok and value ~= nil and tostring(value) ~= "" then
                    local vc = (color or c.TextColor):ToHex()
                    local r, p = "", ""
                    if not w.NoLabel then
                        r = '<font color="#' .. dim .. '">' .. esc(name) .. "</font> "
                        p = name .. " "
                    end
                    r ..= '<font color="#' .. vc .. '">' .. esc(value) .. "</font>"
                    p ..= tostring(value)
                    if suffix and suffix ~= "" then
                        r ..= ' <font color="#' .. dim .. '">' .. esc(suffix) .. "</font>"
                        p ..= " " .. suffix
                    end
                    table.insert(richParts, r)
                    table.insert(plainParts, p)
                end
            end
        end
    end

    local sepR, sepP
    if c.Divider == "None" then
        sepR, sepP = "   ", "   "
    else
        sepR = ' <font color="#' .. dim .. '">' .. esc(c.Divider) .. "</font> "
        sepP = " " .. c.Divider .. " "
    end
    return table.concat(richParts, sepR), table.concat(plainParts, sepP)
end

function Island:_content()
    local c = self.Config
    if self._msg then
        return "Message", self._msg.Rich, self._msg.Plain
    end
    local compact = c.Compact and not (c.HoverExpand and self.Hovered)
    if not compact then
        local rich, plain = self:_widgetText()
        if plain ~= "" then
            return "Widgets", rich, plain
        end
    end
    return "Compact", "", ""
end

function Island:Refresh(instant)
    local f = self.Frame
    local c = self.Config
    if not f or not c.Enabled then return end

    local sc = c.Scale
    local h = c.Height * sc
    local pad = c.PadX * sc
    local textSize = math.max(8, math.floor(c.Height * 0.43 * sc + 0.5))

    local view, rich, plain = self:_content()
    local w, hh
    if view == "Compact" then
        w, hh = math.floor(h * 1.5), math.floor(h * 0.55)
    else
        local tw = TextService:GetTextSize(plain, textSize, Library.Font, Vector2.new(4000, 200)).X
        w = math.max(math.floor(tw + pad * 2 + 4), math.floor(h * 1.5))
        hh = math.floor((view == "Message") and (h + 4 * sc) or h)
    end

    self.Label.Text = rich
    self.Label.TextSize = textSize
    self.Label.Font = Library.Font
    self.Label.TextColor3 = c.TextColor
    self.Dot.Visible = (view == "Compact")
    local dotSize = math.max(4, math.floor(hh * 0.4))
    self.Dot.Size = UDim2.fromOffset(dotSize, dotSize)

    local viewChanged = (view ~= self._lastView)
    local changed = viewChanged or hh ~= self._lastH or math.abs(w - (self._lastW or -100)) >= 4
    if not changed then return end

    self._lastView, self._lastW, self._lastH = view, w, hh
    local target = UDim2.fromOffset(w, hh)

    if self._tween then
        self._tween:Cancel()
        self._tween = nil
    end

    if instant or c.Animation == "Instant" then
        f.Size = target
    else
        local style = (c.Animation == "Spring") and Enum.EasingStyle.Back or Enum.EasingStyle.Quint
        local dur = 0.45 / math.max(c.Speed, 0.1)
        self._tween = TweenService:Create(f, TweenInfo.new(dur, style, Enum.EasingDirection.Out), { Size = target })
        self._tween:Play()
        if viewChanged then
            self.Label.TextTransparency = 1
            TweenService:Create(self.Label, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
        end
    end
end

function Island:Update()
    self:Refresh()
end

function Island:Push(text, dur, color)
    if not self.Frame or not self.Config.Enabled then return end
    self._token += 1
    local token = self._token
    local col = (color or self:_accent()):ToHex()
    self._msg = {
        Rich = '<font color="#' .. col .. '">●</font>  ' .. esc(text),
        Plain = "●  " .. tostring(text),
    }
    self:Refresh()
    task.delay(dur or 2.5, function()
        if self._token == token then
            self._msg = nil
            self:Refresh()
        end
    end)
end

function Island:Idle()
    self._token += 1
    self._msg = nil
    self:Refresh()
end

Island:AddWidget("Custom", function()
    return Island.Config.CustomText
end, true)

Island:AddWidget("Name", function()
    return LocalPlayer.DisplayName
end, true)

Island:AddWidget("FPS", function()
    return math.floor(Library.FPS + 0.5)
end)

Island:AddWidget("Ping", function()
    return getPing(), "ms"
end)

Island:AddWidget("Health", function()
    if not LP.Humanoid then return nil end
    local hp, max = LP:GetHealth()
    local a = math.clamp(hp / math.max(max, 1), 0, 1)
    return math.floor(hp + 0.5), "hp", Color3.fromRGB(235, 64, 82):Lerp(Color3.fromRGB(159, 202, 43), a)
end)

Island:AddWidget("Speed", function()
    if not LP.Root then return nil end
    return math.floor(LP:GetSpeed() + 0.5), "sps"
end)

Island:AddWidget("Time", function()
    return os.date("%H:%M")
end, true)

Island:AddWidget("Binds", function()
    local n = 0
    for _, kb in pairs(Library.Keybinds) do
        if kb.State then
            n += 1
        end
    end
    return n, "active"
end)

----------------------------------------------------------------------
-- settings tab
----------------------------------------------------------------------

function Library:AddSettingsTab(win)
    local tab = win:AddTab("Settings")

    local menu = tab:AddSection("Menu", "Left")
    menu:AddKeybind({
        Name = "Menu key", Flag = "MenuKey", Default = "Insert", Mode = "Toggle", NoTrigger = true,
        ChangedCallback = function(key)
            Library.MenuKey = key
        end,
    })
    menu:AddTextbox({
        Name = "Window title", Flag = "MenuTitle", Default = "skeet",
        Callback = function(t)
            win:SetTitle(t)
        end,
    })
    menu:AddSlider({
        Name = "UI scale", Flag = "MenuScale", Min = 70, Max = 150, Default = 100, Suffix = "%",
        Callback = function(v)
            Library:SetScale(v / 100)
        end,
    })
    menu:AddSlider({
        Name = "Opacity", Flag = "MenuOpacity", Min = 30, Max = 100, Default = 100, Suffix = "%",
        Callback = function(v)
            Library:SetOpacity(v / 100)
        end,
    })
    menu:AddDropdown({
        Name = "Font", Flag = "MenuFont", Options = Library.FontNames, Default = "Gotham",
        Callback = function(v)
            Library:SetFont(v)
        end,
    })
    menu:AddButton({
        Text = "Unload menu",
        Callback = function()
            Library:Unload()
        end,
    })

    local hud = tab:AddSection("HUD", "Left")
    hud:AddToggle({
        Name = "Watermark", Flag = "WatermarkOn", Default = true,
        Callback = function(v)
            Library.WatermarkEnabled = v
            Library:_hudTick()
        end,
    })
    hud:AddTextbox({
        Name = "Watermark text", Flag = "WatermarkText", Default = "skeet",
        Callback = function(t)
            Library.WatermarkText = t
            Library:_hudTick()
        end,
    })
    hud:AddToggle({
        Name = "Keybind list", Flag = "KeybindListOn", Default = true,
        Callback = function(v)
            Library.KeybindListEnabled = v
            Library:UpdateKeybindList()
        end,
    })
    hud:AddDropdown({
        Name = "Notifications", Flag = "NotifyMode", Options = { "Island", "Corner", "Both" }, Default = "Island",
        Callback = function(v)
            Library.NotifyMode = v
        end,
    })
    hud:AddButton({
        Text = "Test notification",
        Callback = function()
            Library:Notify("This is a test notification", 3)
        end,
    })

    local theme = tab:AddSection("Theme", "Right")
    theme:AddDropdown({
        Name = "Preset", Flag = "ThemePreset", Options = Library.PresetOrder, Default = "Skeet Green", NoSave = true,
        Callback = function(v)
            Library:ApplyPreset(v)
        end,
    })
    theme:AddColorPicker({
        Name = "Accent color", Flag = "AccentColor", Default = Library.Theme.Accent,
        Callback = function(c)
            Library:SetAccent(c)
        end,
    })
    theme:AddColorPicker({
        Name = "Background color", Flag = "BackgroundColor", Default = Library.Theme.Background,
        Callback = function(c)
            Library:SetBackground(c)
        end,
    })
    theme:AddColorPicker({
        Name = "Text color", Flag = "TextColor", Default = Library.Theme.Text,
        Callback = function(c)
            Library:SetTextColor(c)
        end,
    })
    theme:AddToggle({
        Name = "Rainbow accent", Flag = "RainbowOn", Default = false,
        Callback = function(v)
            Library.Rainbow = v
            if not v then
                Library:SetAccent(Library._baseAccent)
            end
        end,
    })
    theme:AddSlider({
        Name = "Rainbow speed", Flag = "RainbowSpeed", Min = 1, Max = 100, Default = 30, Suffix = "%",
        Callback = function(v)
            Library.RainbowSpeed = v / 100
        end,
    })

    local cfg = tab:AddSection("Config", "Right")
    local slotDD = cfg:AddDropdown({
        Name = "Slot", Flag = "ConfigSlot", Options = { "Slot 1", "Slot 2", "Slot 3" }, Default = "Slot 1", NoSave = true,
    })
    local function slotNumber()
        return tonumber(tostring(slotDD.Value):match("%d+")) or 1
    end
    cfg:AddButton({
        Text = "Save to slot",
        Callback = function()
            Library:SaveSlot(slotNumber())
            Library:Notify("Saved " .. slotDD.Value, 2)
        end,
    })
    cfg:AddButton({
        Text = "Load from slot",
        Callback = function()
            if Library:LoadSlot(slotNumber()) then
                Library:Notify("Loaded " .. slotDD.Value, 2)
            else
                Library:Notify(slotDD.Value .. " is empty", 2, Color3.fromRGB(235, 64, 82))
            end
        end,
    })
    local jsonBox = cfg:AddTextbox({
        Name = "Config JSON", Flag = "ConfigJson", Placeholder = "paste config here", NoSave = true,
    })
    cfg:AddButton({
        Text = "Export",
        Callback = function()
            local json = Library:SaveConfig()
            jsonBox:Set(json, true)
            pcall(function()
                setclipboard(json)
            end)
            Library:Notify("Config exported to the box", 2)
        end,
    })
    cfg:AddButton({
        Text = "Import",
        Callback = function()
            if Library:LoadConfig(jsonBox.Value) then
                Library:Notify("Config imported", 2)
            else
                Library:Notify("Invalid config", 2, Color3.fromRGB(235, 64, 82))
            end
        end,
    })

    return tab
end

----------------------------------------------------------------------
-- build
----------------------------------------------------------------------

Library:Init()
local Window = Library:CreateWindow({ Title = "skeet", Size = Vector2.new(660, 500) })

local function note(text)
    Library:Notify(text, 2)
end

Library.Island:AddWidget("Tool", function()
    local tool = LP:GetTool()
    return tool and tool.Name or nil
end, true)

----------------------------------------------------------------------
-- Main
----------------------------------------------------------------------

local mainTab = Window:AddTab("Main")

local general = mainTab:AddSection("General", "Left")

local masterToggle = general:AddToggle({
    Name = "Master switch", Flag = "Master", Tooltip = "Placeholder toggle with a keybind attached",
    Callback = function(v)
        note("Master switch: " .. tostring(v))
    end,
})
masterToggle:AddKeybind({ Flag = "MasterKey", Default = "F", Mode = "Toggle" })

local autoToggle = general:AddToggle({
    Name = "Auto action", Flag = "AutoAction",
    Callback = function(v)
        note("Auto action: " .. tostring(v))
    end,
})
autoToggle:AddColorPicker({
    Flag = "AutoColor", Default = Color3.fromRGB(159, 202, 43),
    Callback = function(c)
        note("Auto color: #" .. c:ToHex())
    end,
})

local silentToggle = general:AddToggle({
    Name = "Hold to activate", Flag = "HoldAction",
    Callback = function(v)
        note("Hold action: " .. tostring(v))
    end,
})
silentToggle:AddKeybind({ Flag = "HoldKey", Default = "MouseButton2", Mode = "Hold" })

general:AddDivider()

general:AddSlider({
    Name = "Strength", Flag = "Strength", Min = 0, Max = 100, Default = 50, Suffix = "%",
    Tooltip = "Any slider fires a callback while dragging",
    Callback = function(v)
        note("Strength: " .. v)
    end,
})
general:AddSlider({
    Name = "Smoothness", Flag = "Smoothness", Min = 0, Max = 5, Default = 1.5, Increment = 0.1,
    Callback = function(v)
        note("Smoothness: " .. v)
    end,
})
general:AddDropdown({
    Name = "Mode", Flag = "ActionMode", Options = { "Closest", "Lowest health", "Random" }, Default = "Closest",
    Callback = function(v)
        note("Mode: " .. v)
    end,
})
general:AddDropdown({
    Name = "Targets", Flag = "ActionTargets", Multi = true,
    Options = { "Players", "NPCs", "Items", "Vehicles" }, Default = { "Players" },
    Callback = function(map)
        local t = {}
        for k in pairs(map) do
            table.insert(t, k)
        end
        note("Targets: " .. (#t > 0 and table.concat(t, ", ") or "none"))
    end,
})
general:AddTextbox({
    Name = "Custom text", Flag = "CustomInput", Placeholder = "type something",
    Callback = function(t)
        note("Text: " .. t)
    end,
})
general:AddKeybind({
    Name = "Quick action key", Flag = "QuickKey", Default = "G", Mode = "Toggle",
    Callback = function(s)
        note("Quick action: " .. tostring(s))
    end,
})
general:AddButton({
    Text = "Run action",
    Callback = function()
        note("Button pressed")
    end,
})

local info = mainTab:AddSection("LocalPlayer", "Right")
local lblName = info:AddLabel("Name: -")
local lblHealth = info:AddLabel("Health: -")
local lblPos = info:AddLabel("Position: -")
local lblSpeed = info:AddLabel("Speed: -")
local lblTool = info:AddLabel("Tool: -")
info:AddButton({
    Text = "Reset character",
    Callback = function()
        LP:Reset()
    end,
})
info:AddButton({
    Text = "Copy position",
    Callback = function()
        local p = LP:GetPosition()
        local text = string.format("%.1f, %.1f, %.1f", p.X, p.Y, p.Z)
        local ok = pcall(function()
            setclipboard(text)
        end)
        note(ok and ("Copied " .. text) or ("Position: " .. text))
    end,
})

task.spawn(function()
    while not Library.Unloaded do
        lblName:SetText("Name: " .. LocalPlayer.DisplayName .. " (@" .. LocalPlayer.Name .. ")")
        if LP:IsAlive() then
            local hp, max = LP:GetHealth()
            local p = LP:GetPosition()
            local tool = LP:GetTool()
            lblHealth:SetText(string.format("Health: %d / %d", math.floor(hp + 0.5), math.floor(max + 0.5)))
            lblPos:SetText(string.format("Position: %.0f, %.0f, %.0f", p.X, p.Y, p.Z))
            lblSpeed:SetText(string.format("Speed: %.1f studs/s", LP:GetSpeed()))
            lblTool:SetText("Tool: " .. (tool and tool.Name or "none"))
        else
            lblHealth:SetText("Health: dead")
            lblPos:SetText("Position: -")
            lblSpeed:SetText("Speed: -")
            lblTool:SetText("Tool: -")
        end
        task.wait(0.2)
    end
end)

local camSec = mainTab:AddSection("Camera", "Right")
local fovBackup = nil
camSec:AddToggle({
    Name = "FOV override", Flag = "FovOverride",
    Callback = function(v)
        local cam = LP:GetCamera()
        if not cam then return end
        if v then
            fovBackup = cam.FieldOfView
        elseif fovBackup then
            cam.FieldOfView = fovBackup
        end
    end,
})
camSec:AddSlider({ Name = "Field of view", Flag = "FovValue", Min = 30, Max = 120, Default = 70, Suffix = "°" })
camSec:AddButton({
    Text = "Reset FOV",
    Callback = function()
        Library.Options.FovValue:Set(70)
    end,
})
Library:Connect(RunService.RenderStepped, function()
    if Library.Flags.FovOverride then
        local cam = LP:GetCamera()
        if cam then
            cam.FieldOfView = Library.Flags.FovValue or 70
        end
    end
end)
Library:OnUnload(function()
    local cam = LP:GetCamera()
    if cam and fovBackup and Library.Flags.FovOverride then
        cam.FieldOfView = fovBackup
    end
end)

----------------------------------------------------------------------
-- Visuals
----------------------------------------------------------------------

local visTab = Window:AddTab("Visuals")

local esp = visTab:AddSection("Player ESP", "Left")
esp:AddToggle({ Name = "Enable ESP", Flag = "EspOn", Callback = function(v) note("ESP: " .. tostring(v)) end })
esp:AddToggle({ Name = "Boxes", Flag = "EspBoxes", Callback = function(v) note("Boxes: " .. tostring(v)) end })
    :AddColorPicker({ Flag = "EspBoxColor", Default = Color3.fromRGB(255, 255, 255), Callback = function(c) note("Box color: #" .. c:ToHex()) end })
esp:AddToggle({ Name = "Names", Flag = "EspNames", Callback = function(v) note("Names: " .. tostring(v)) end })
    :AddColorPicker({ Flag = "EspNameColor", Default = Color3.fromRGB(255, 255, 255), Callback = function(c) note("Name color: #" .. c:ToHex()) end })
esp:AddToggle({ Name = "Health bar", Flag = "EspHealth", Callback = function(v) note("Health bar: " .. tostring(v)) end })
esp:AddToggle({ Name = "Tracers", Flag = "EspTracers", Callback = function(v) note("Tracers: " .. tostring(v)) end })
    :AddColorPicker({ Flag = "EspTracerColor", Default = Color3.fromRGB(159, 202, 43), Callback = function(c) note("Tracer color: #" .. c:ToHex()) end })
esp:AddSlider({
    Name = "Max distance", Flag = "EspDistance", Min = 100, Max = 5000, Default = 1500, Increment = 50, Suffix = " st",
    Callback = function(v) note("Max distance: " .. v) end,
})
esp:AddDropdown({
    Name = "Box style", Flag = "EspStyle", Options = { "Full", "Corner", "3D" }, Default = "Full",
    Callback = function(v) note("Box style: " .. v) end,
})

local world = visTab:AddSection("World", "Right")
world:AddToggle({ Name = "Fullbright", Flag = "Fullbright", Callback = function(v) note("Fullbright: " .. tostring(v)) end })
world:AddToggle({ Name = "No fog", Flag = "NoFog", Callback = function(v) note("No fog: " .. tostring(v)) end })
world:AddToggle({ Name = "Custom ambient", Flag = "Ambient", Callback = function(v) note("Ambient: " .. tostring(v)) end })
    :AddColorPicker({ Flag = "AmbientColor", Default = Color3.fromRGB(120, 120, 140), Callback = function(c) note("Ambient color: #" .. c:ToHex()) end })
world:AddSlider({
    Name = "Time of day", Flag = "TimeOfDay", Min = 0, Max = 24, Default = 14, Suffix = "h",
    Callback = function(v) note("Time of day: " .. v) end,
})
world:AddKeybind({ Name = "Toggle visuals", Flag = "VisualsKey", Default = "V", Mode = "Toggle", Callback = function(s) note("Visuals bind: " .. tostring(s)) end })

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------

local hudTab = Window:AddTab("HUD")
local isl = Library.Island
local cfg = isl.Config

local look = hudTab:AddSection("Island layout", "Left")
look:AddToggle({
    Name = "Enabled", Flag = "IslandEnabled", Default = cfg.Enabled,
    Callback = function(v) cfg.Enabled = v; isl:Apply() end,
})
look:AddDropdown({
    Name = "Position", Flag = "IslandPosition",
    Options = { "Top Left", "Top Center", "Top Right", "Bottom Left", "Bottom Center", "Bottom Right" },
    Default = cfg.Position,
    Callback = function(v) cfg.Position = v; isl:Apply() end,
})
look:AddSlider({
    Name = "Vertical offset", Flag = "IslandY", Min = 0, Max = 200, Default = cfg.YOffset, Suffix = " px",
    Callback = function(v) cfg.YOffset = v; isl:Apply() end,
})
look:AddSlider({
    Name = "Height", Flag = "IslandHeight", Min = 18, Max = 60, Default = cfg.Height, Suffix = " px",
    Callback = function(v) cfg.Height = v; isl:Apply() end,
})
look:AddSlider({
    Name = "Scale", Flag = "IslandScale", Min = 50, Max = 200, Default = cfg.Scale * 100, Suffix = "%",
    Callback = function(v) cfg.Scale = v / 100; isl:Apply() end,
})
look:AddSlider({
    Name = "Roundness", Flag = "IslandRound", Min = 0, Max = 100, Default = cfg.Roundness, Suffix = "%",
    Callback = function(v) cfg.Roundness = v; isl:Apply() end,
})
look:AddSlider({
    Name = "Horizontal padding", Flag = "IslandPad", Min = 4, Max = 40, Default = cfg.PadX, Suffix = " px",
    Callback = function(v) cfg.PadX = v; isl:Apply() end,
})
look:AddSlider({
    Name = "Transparency", Flag = "IslandTransparency", Min = 0, Max = 90, Default = cfg.Transparency * 100, Suffix = "%",
    Callback = function(v) cfg.Transparency = v / 100; isl:Apply() end,
})

local anim = hudTab:AddSection("Animation", "Left")
anim:AddDropdown({
    Name = "Style", Flag = "IslandAnim", Options = { "Spring", "Smooth", "Instant" }, Default = cfg.Animation,
    Callback = function(v) cfg.Animation = v end,
})
anim:AddSlider({
    Name = "Speed", Flag = "IslandSpeed", Min = 50, Max = 300, Default = cfg.Speed * 100, Suffix = "%",
    Callback = function(v) cfg.Speed = v / 100 end,
})
anim:AddToggle({
    Name = "Compact dot when idle", Flag = "IslandCompact", Default = cfg.Compact,
    Callback = function(v) cfg.Compact = v; isl:Refresh() end,
})
anim:AddToggle({
    Name = "Expand on hover", Flag = "IslandHover", Default = cfg.HoverExpand,
    Callback = function(v) cfg.HoverExpand = v end,
})

local colors = hudTab:AddSection("Island colors", "Right")
colors:AddColorPicker({
    Name = "Background", Flag = "IslandBg", Default = cfg.Background,
    Callback = function(c) cfg.Background = c; isl:Apply() end,
})
colors:AddColorPicker({
    Name = "Text", Flag = "IslandText", Default = cfg.TextColor,
    Callback = function(c) cfg.TextColor = c; isl:Apply() end,
})
colors:AddToggle({
    Name = "Use menu accent", Flag = "IslandUseAccent", Default = cfg.UseAccent,
    Callback = function(v) cfg.UseAccent = v; isl:Apply() end,
})
colors:AddColorPicker({
    Name = "Custom accent", Flag = "IslandAccent", Default = cfg.CustomAccent,
    Callback = function(c) cfg.CustomAccent = c; isl:Apply() end,
})
colors:AddToggle({
    Name = "Outline", Flag = "IslandOutline", Default = cfg.Outline,
    Callback = function(v) cfg.Outline = v; isl:Apply() end,
})

local content = hudTab:AddSection("Island content", "Right")
local widgetNames = table.clone(isl.WidgetOrder)
local enabledMap = {}
for _, name in ipairs(widgetNames) do
    if cfg.Widgets[name] then
        enabledMap[name] = true
    end
end
content:AddDropdown({
    Name = "Widgets", Flag = "IslandWidgets", Multi = true, Options = widgetNames, Default = enabledMap,
    Callback = function(map)
        for _, name in ipairs(widgetNames) do
            cfg.Widgets[name] = (map[name] == true)
        end
        isl:Refresh()
    end,
})
content:AddTextbox({
    Name = "Custom text", Flag = "IslandCustomText", Default = cfg.CustomText,
    Callback = function(t) cfg.CustomText = t; isl:Refresh() end,
})
content:AddDropdown({
    Name = "Divider", Flag = "IslandDivider", Options = { "|", "•", "·", "/", "None" }, Default = cfg.Divider,
    Callback = function(v) cfg.Divider = v; isl:Refresh() end,
})
content:AddDropdown({
    Name = "Pop up on", Flag = "IslandEvents", Multi = true,
    Options = { "Damage", "Spawn", "Death", "Keybind" }, Default = { "Damage", "Spawn", "Death", "Keybind" },
    Callback = function(map)
        for _, name in ipairs({ "Damage", "Spawn", "Death", "Keybind" }) do
            cfg.Events[name] = (map[name] == true)
        end
    end,
})
content:AddButton({
    Text = "Preview message",
    Callback = function() isl:Push("Island preview", 2) end,
})
content:AddButton({
    Text = "Preview error",
    Callback = function() isl:Push("Something went wrong", 2, Color3.fromRGB(235, 64, 82)) end,
})

----------------------------------------------------------------------
-- Misc
----------------------------------------------------------------------

local miscTab = Window:AddTab("Misc")

local move = miscTab:AddSection("Movement", "Left")
local wsBackup = nil
move:AddToggle({
    Name = "WalkSpeed override", Flag = "WsOverride",
    Callback = function(v)
        if v then
            wsBackup = LP.Humanoid and LP.Humanoid.WalkSpeed or 16
        elseif LP.Humanoid and wsBackup then
            LP.Humanoid.WalkSpeed = wsBackup
        end
    end,
})
move:AddSlider({ Name = "WalkSpeed", Flag = "WsValue", Min = 8, Max = 100, Default = 16 })
move:AddToggle({ Name = "Infinite jump", Flag = "InfJump", Callback = function(v) note("Infinite jump: " .. tostring(v)) end })
move:AddToggle({ Name = "Noclip", Flag = "Noclip", Callback = function(v) note("Noclip: " .. tostring(v)) end })
    :AddKeybind({ Flag = "NoclipKey", Default = "N", Mode = "Toggle" })

Library:Connect(RunService.Heartbeat, function()
    if Library.Flags.WsOverride and LP.Humanoid then
        LP.Humanoid.WalkSpeed = Library.Flags.WsValue or 16
    end
end)

Library:OnUnload(function()
    if Library.Flags.WsOverride and LP.Humanoid and wsBackup then
        LP.Humanoid.WalkSpeed = wsBackup
    end
end)

Library:Connect(UserInputService.JumpRequest, function()
    if Library.Flags.InfJump and LP.Humanoid then
        LP.Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
    end
end)

Library:Connect(RunService.Stepped, function()
    if Library.Flags.Noclip and LP.Character then
        for _, part in ipairs(LP.Character:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = false
            end
        end
    end
end)

Library:AddSettingsTab(Window)

Library:Toggle(true)
