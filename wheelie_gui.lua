-- Luau | Roblox executor (loadstring) | bike wheelie game, remotes observed via Cobalt on 2026-12-20

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local env = (getgenv and getgenv()) or _G
if env.__wheelie_gui then
    pcall(env.__wheelie_gui.unload)
end

local Config = {
    file = "wheelie_gui.json",
    min_interval = 0.25,
    max_interval = 60,
    max_time_string = 32,
}

-- Game-dependent values. Parent of every remote: ReplicatedStorage.
-- SendWheelieTime: seen in Cobalt as Event:FireServer("0:01", 1). Meaning of arg 2 is unknown.
-- SpawnBike / DespawnBike: name seen in the Cobalt outgoing list, args never opened -> nil = unset.
-- args = {} would mean "fire with zero arguments"; nil means "not captured yet".
local Remotes = {
    SendWheelieTime = { args = { "0:01", 1 } },
    SpawnBike = { args = nil },
    DespawnBike = { args = nil },
}

local State = {
    send_time = Remotes.SendWheelieTime.args[1],
    send_num = Remotes.SendWheelieTime.args[2],
    loop_interval = 1,
    menu_key = "Insert",
}
local loop_on = false
local loop_gen = 0

local connections = {}
local function track(conn)
    connections[#connections + 1] = conn
    return conn
end

local function is_finite(n)
    return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function clamp(n, lo, hi)
    return math.max(lo, math.min(hi, n))
end

local function valid_time_string(s)
    return type(s) == "string" and #s > 0 and #s <= Config.max_time_string
end

local function save_state()
    if not writefile then return end
    pcall(function()
        writefile(Config.file, HttpService:JSONEncode(State))
    end)
end

local function load_state()
    if not (isfile and readfile and isfile(Config.file)) then return end
    local ok, data = pcall(function()
        return HttpService:JSONDecode(readfile(Config.file))
    end)
    if not ok or type(data) ~= "table" then return end
    if valid_time_string(data.send_time) then State.send_time = data.send_time end
    if is_finite(data.send_num) then State.send_num = data.send_num end
    if is_finite(data.loop_interval) then
        State.loop_interval = clamp(data.loop_interval, Config.min_interval, Config.max_interval)
    end
    if type(data.menu_key) == "string" and Enum.KeyCode:FromName(data.menu_key) then
        State.menu_key = data.menu_key
    end
end
load_state()

local function resolve_remote(name)
    local obj = ReplicatedStorage:FindFirstChild(name)
    if not obj then
        return nil, name .. " not found in ReplicatedStorage"
    end
    if not (obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction")) then
        return nil, name .. " is a " .. obj.ClassName
    end
    return obj
end

local function fire_remote(name, args)
    local remote, err = resolve_remote(name)
    if not remote then return false, err end
    local ok, res
    if remote:IsA("RemoteEvent") then
        ok, res = pcall(remote.FireServer, remote, table.unpack(args))
    else
        ok, res = pcall(remote.InvokeServer, remote, table.unpack(args))
    end
    if not ok then return false, tostring(res) end
    return true
end

local status_label
local function set_status(msg)
    if status_label then status_label.Text = msg end
end

local function send_wheelie()
    if not valid_time_string(State.send_time) or not is_finite(State.send_num) then
        set_status("invalid time string or number")
        return false
    end
    local ok, err = fire_remote("SendWheelieTime", { State.send_time, State.send_num })
    if ok then
        set_status("sent SendWheelieTime(" .. State.send_time .. ", " .. tostring(State.send_num) .. ")")
    else
        set_status("failed: " .. tostring(err))
    end
    return ok
end

local function set_loop(on)
    loop_gen = loop_gen + 1
    loop_on = on
    if not on then return end
    local gen = loop_gen
    task.spawn(function()
        while loop_on and loop_gen == gen do
            if not send_wheelie() then
                loop_on = false
                break
            end
            task.wait(clamp(State.loop_interval, Config.min_interval, Config.max_interval))
        end
    end)
end

local function fire_gated(name)
    local entry = Remotes[name]
    if entry.args == nil then
        set_status(name .. " args unset, capture them in Cobalt first")
        return
    end
    local ok, err = fire_remote(name, entry.args)
    set_status(ok and ("sent " .. name) or ("failed: " .. tostring(err)))
end

-- GUI -----------------------------------------------------------------

local BG = Color3.fromRGB(22, 22, 26)
local PANEL = Color3.fromRGB(32, 32, 38)
local BTN = Color3.fromRGB(46, 46, 54)
local ACCENT = Color3.fromRGB(120, 90, 255)
local FG = Color3.fromRGB(235, 235, 240)
local FG_DIM = Color3.fromRGB(150, 150, 160)

local function new(class, props, parent)
    local inst = Instance.new(class)
    for k, v in pairs(props) do inst[k] = v end
    inst.Parent = parent
    return inst
end

local function corner(inst, r)
    return new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, inst)
end

local ui_parent
do
    local ok, res = pcall(function()
        return (gethui and gethui()) or game:GetService("CoreGui")
    end)
    ui_parent = ok and res or Players.LocalPlayer:WaitForChild("PlayerGui")
end

local gui = new("ScreenGui", {
    Name = "WheelieGui",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, ui_parent)

local window = new("Frame", {
    Size = UDim2.fromOffset(340, 250),
    Position = UDim2.fromOffset(16, 16),
    BackgroundColor3 = BG,
    BorderSizePixel = 0,
}, gui)
corner(window, 8)

local title = new("TextLabel", {
    Size = UDim2.new(1, 0, 0, 28),
    BackgroundColor3 = PANEL,
    BorderSizePixel = 0,
    Text = "  WHEELIE",
    TextColor3 = FG,
    TextXAlignment = Enum.TextXAlignment.Left,
    Font = Enum.Font.GothamBold,
    TextSize = 14,
}, window)
corner(title, 8)

local tabbar = new("Frame", {
    Size = UDim2.new(1, -16, 0, 26),
    Position = UDim2.fromOffset(8, 34),
    BackgroundTransparency = 1,
}, window)
new("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    Padding = UDim.new(0, 6),
}, tabbar)

status_label = new("TextLabel", {
    Size = UDim2.new(1, -16, 0, 22),
    Position = UDim2.new(0, 8, 1, -26),
    BackgroundTransparency = 1,
    Text = "ready",
    TextColor3 = FG_DIM,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd,
    Font = Enum.Font.Gotham,
    TextSize = 12,
}, window)

local order = 0
local function next_order()
    order = order + 1
    return order
end

local pages, tab_buttons = {}, {}
local function show_tab(name)
    for n, page in pairs(pages) do
        page.Visible = (n == name)
        tab_buttons[n].BackgroundColor3 = (n == name) and ACCENT or BTN
    end
end

local function add_tab(name)
    local btn = new("TextButton", {
        Size = UDim2.fromOffset(96, 26),
        BackgroundColor3 = BTN,
        Text = name,
        TextColor3 = FG,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
    }, tabbar)
    corner(btn)
    local page = new("Frame", {
        Size = UDim2.new(1, -16, 1, -98),
        Position = UDim2.fromOffset(8, 66),
        BackgroundTransparency = 1,
        Visible = false,
    }, window)
    new("UIListLayout", {
        Padding = UDim.new(0, 6),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, page)
    pages[name], tab_buttons[name] = page, btn
    track(btn.MouseButton1Click:Connect(function() show_tab(name) end))
    return page
end

local function add_label(page, text)
    return new("TextLabel", {
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundTransparency = 1,
        Text = text,
        TextColor3 = FG_DIM,
        TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        LayoutOrder = next_order(),
    }, page)
end

local function add_button(page, text, on_click)
    local b = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 28),
        BackgroundColor3 = BTN,
        Text = text,
        TextColor3 = FG,
        Font = Enum.Font.Gotham,
        TextSize = 14,
        LayoutOrder = next_order(),
    }, page)
    corner(b)
    track(b.MouseButton1Click:Connect(on_click))
    return b
end

local function add_input(page, label, default, on_commit)
    local row = new("Frame", {
        Size = UDim2.new(1, 0, 0, 28),
        BackgroundTransparency = 1,
        LayoutOrder = next_order(),
    }, page)
    new("TextLabel", {
        Size = UDim2.new(0.5, -4, 1, 0),
        BackgroundTransparency = 1,
        Text = label,
        TextColor3 = FG_DIM,
        TextXAlignment = Enum.TextXAlignment.Left,
        Font = Enum.Font.Gotham,
        TextSize = 13,
    }, row)
    local box = new("TextBox", {
        Size = UDim2.new(0.5, 0, 1, 0),
        Position = UDim2.fromScale(0.5, 0),
        BackgroundColor3 = BTN,
        Text = tostring(default),
        TextColor3 = FG,
        ClearTextOnFocus = false,
        Font = Enum.Font.Gotham,
        TextSize = 14,
    }, row)
    corner(box)
    track(box.FocusLost:Connect(function() on_commit(box) end))
    return box
end

local function add_toggle(page, label, on_change)
    local on = false
    local b
    local function paint()
        b.Text = label .. ": " .. (on and "ON" or "OFF")
        b.BackgroundColor3 = on and ACCENT or BTN
    end
    b = add_button(page, label, function()
        on = not on
        paint()
        on_change(on)
    end)
    paint()
    return b
end

-- WHEELIE tab
local wheelie = add_tab("WHEELIE")
add_input(wheelie, "Time string", State.send_time, function(box)
    if valid_time_string(box.Text) then
        State.send_time = box.Text
        save_state()
    else
        box.Text = State.send_time
    end
end)
add_input(wheelie, "Number arg", State.send_num, function(box)
    local n = tonumber(box.Text)
    if is_finite(n) then
        State.send_num = n
        save_state()
    else
        box.Text = tostring(State.send_num)
    end
end)
add_button(wheelie, "Fire SendWheelieTime once", send_wheelie)
add_toggle(wheelie, "Loop", function(on)
    set_loop(on)
    if not on then set_status("loop stopped") end
end)
add_input(wheelie, "Loop interval (s)", State.loop_interval, function(box)
    local n = tonumber(box.Text)
    if is_finite(n) then
        State.loop_interval = clamp(n, Config.min_interval, Config.max_interval)
        save_state()
    end
    box.Text = tostring(State.loop_interval)
end)

-- BIKE tab
local bike = add_tab("BIKE")
add_label(bike, "Argument shapes for these two were not captured yet; buttons stay gated until Remotes.<Name>.args is set.")
for _, name in ipairs({ "SpawnBike", "DespawnBike" }) do
    local suffix = (Remotes[name].args == nil) and "  (args unset)" or ""
    add_button(bike, name .. suffix, function() fire_gated(name) end)
end

-- CONFIG tab
local cfg = add_tab("CONFIG")
add_input(cfg, "Menu key", State.menu_key, function(box)
    if Enum.KeyCode:FromName(box.Text) then
        State.menu_key = box.Text
        save_state()
    else
        box.Text = State.menu_key
    end
end)
add_button(cfg, "Scan remotes (F9 console)", function()
    local lines, count = {}, 0
    for _, inst in ipairs(ReplicatedStorage:GetChildren()) do
        if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") then
            count = count + 1
            lines[#lines + 1] = inst.ClassName .. " " .. inst.Name
        end
    end
    for name in pairs(Remotes) do
        local remote, err = resolve_remote(name)
        lines[#lines + 1] = "expected " .. name .. ": " .. (remote and "OK" or err)
    end
    print("[WheelieGui]\n" .. table.concat(lines, "\n"))
    set_status(count .. " remotes in ReplicatedStorage, details in console")
end)
add_button(cfg, "Save config", function()
    save_state()
    set_status(writefile and "saved " .. Config.file or "writefile unavailable")
end)

local unload
add_button(cfg, "Unload", function() unload() end)

show_tab("WHEELIE")

-- Drag (title bar), mouse and touch
local dragging, drag_start, start_pos = false, nil, nil
track(title.InputBegan:Connect(function(input)
    local t = input.UserInputType
    if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
        dragging, drag_start, start_pos = true, input.Position, window.Position
        track(input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end))
    end
end))
track(UserInputService.InputChanged:Connect(function(input)
    local t = input.UserInputType
    if dragging and (t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch) then
        local d = input.Position - drag_start
        window.Position = UDim2.new(start_pos.X.Scale, start_pos.X.Offset + d.X,
            start_pos.Y.Scale, start_pos.Y.Offset + d.Y)
    end
end))

-- Visibility: key on desktop, floating button on touch
track(UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode:FromName(State.menu_key) then
        window.Visible = not window.Visible
    end
end))
local fab = new("TextButton", {
    Size = UDim2.fromOffset(36, 36),
    Position = UDim2.new(0, 8, 0.5, -18),
    BackgroundColor3 = ACCENT,
    Text = "W",
    TextColor3 = FG,
    Font = Enum.Font.GothamBold,
    TextSize = 16,
}, gui)
corner(fab, 18)
track(fab.MouseButton1Click:Connect(function() window.Visible = not window.Visible end))

unload = function()
    loop_gen = loop_gen + 1
    loop_on = false
    for _, c in ipairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    gui:Destroy()
    env.__wheelie_gui = nil
end
env.__wheelie_gui = { unload = unload }
