--[[
    ╔══════════════════════════════════════════════════════╗
    ║         SPURHUB — STEAL AN EGG MODULE  v2.0          ║
    ║         Game : Steal an Egg                          ║
    ║         PlaceId : 107778070777162                    ║
    ║         Author  : ErdevaHub / SpurHub                ║
    ╚══════════════════════════════════════════════════════╝

    Features
    ──────────────────────────────────────────────────────
    AUTO STEAL
      • Auto Steal Eggs         – loop steal all eggs
      • Auto Capture Egg        – contest egg capture
      • Contest Free Range      – studs filter for contest
      • Avoid Traps             – skip eggs near trap holders
      • Target Priority         – Nearest | Random
      • Return To               – Plot Spawn | Last Position
      • Return to Plot          – teleport after steal
      • Anti AFK
      • Auto Execute            – re-run on respawn

    OP STUFFS
      • God Mode                – max walk speed
      • Instant Steal           – teleport to egg
      • Guide Speed             – custom walkspeed %
      • Anti Treadmill

    EVENTS
      • Auto Scramble Collect
      • Auto Sammy Event Collect

    FILTER
      • Areas / Categories / Rarities / Mutations
]]

-- ══════════════════════════════════════════════════════════
-- SERVICES
-- ══════════════════════════════════════════════════════════
local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")
local workspace         = game:GetService("Workspace")

local player = Players.LocalPlayer
local char   = player.Character or player.CharacterAdded:Wait()
local hrp    = char:WaitForChild("HumanoidRootPart")
local hum    = char:WaitForChild("Humanoid")

-- ══════════════════════════════════════════════════════════
-- REMOTE HELPERS
-- ══════════════════════════════════════════════════════════
local function WaitPath(root, parts, timeout)
    timeout = timeout or 5
    local cur = root
    for _, p in ipairs(parts) do
        local ok = cur:FindFirstChild(p)
        if not ok then
            local t0 = tick()
            repeat task.wait(0.1) ok = cur:FindFirstChild(p) until ok or tick()-t0 > timeout
        end
        if not ok then return nil end
        cur = ok
    end
    return cur
end

local NET_RE = WaitPath(ReplicatedStorage, {"Packages","Networking","RE"})
local NET_RF = WaitPath(ReplicatedStorage, {"Packages","Networking","RF"})

local function GetRE(path)
    if not NET_RE then return nil end
    local cur = NET_RE
    for _, p in ipairs(path:split("/")) do
        cur = cur:FindFirstChild(p)
        if not cur then return nil end
    end
    return cur
end

local function GetRF(path)
    if not NET_RF then return nil end
    local cur = NET_RF
    for _, p in ipairs(path:split("/")) do
        cur = cur:FindFirstChild(p)
        if not cur then return nil end
    end
    return cur
end

-- ══════════════════════════════════════════════════════════
-- REMOTES
-- ══════════════════════════════════════════════════════════
local RE = {
    AskStealEgg    = GetRE("BeanstalkEvent/AskStealEgg"),
    AskClaimReward = GetRE("BeanstalkEvent/AskClaimReward"),
    FieldEggCarry  = GetRE("EggWorld/FieldEggCarry"),
    FieldEggGone   = GetRE("EggWorld/FieldEggGone"),
    ScrambleDrops  = GetRE("Scramble/Drops"),
    SammyCollect   = GetRE("SammyEvent/AskCollectPickup"),
    EggCapture     = GetRE("EggCapture/StandingsRefreshed"),
}

local RF = {
    AskFieldEggCarry    = GetRF("EggWorld/AskFieldEggCarry"),
    AskFieldEggDrop     = GetRF("EggWorld/AskFieldEggDrop"),
    AskFieldEggSnapshot = GetRF("EggWorld/AskFieldEggSnapshot"),
    SammyFetch          = GetRF("SammyEvent/FetchPickups"),
    AskLiveSnapshot     = GetRF("EggWorld/AskLiveSnapshot"),
}

-- ══════════════════════════════════════════════════════════
-- FLAGS
-- ══════════════════════════════════════════════════════════
local Flags = {
    -- Auto Steal
    AutoSteal       = false,
    InstantSteal    = true,
    AvoidTraps      = true,
    ReturnToPlot    = true,
    AutoCapture     = false,
    ContestRange    = 45,       -- studs
    Priority        = "Nearest",-- "Nearest" | "Random"
    ReturnTo        = "Plot Spawn",-- "Plot Spawn" | "Last Position"
    AntiAFK         = true,
    AutoExecute     = true,
    MyPlotNumber    = 7,

    -- OP Stuffs
    GodMode         = false,
    AntiTreadmill   = true,
    GuideSpeed      = 100,      -- % of base speed (16 studs/s)

    -- Events
    AutoScramble    = false,
    AutoSammy       = false,

    -- Filter
    FilterArea      = "All",
    FilterCategory  = "All",
    FilterRarity    = "All",
    FilterMutation  = "All",

    -- Internal
    MaxRange        = 0,        -- 0 = unlimited
}

local RARITY_ORDER = {
    Common=1, Uncommon=2, Rare=3, Epic=4, Legendary=5, Mythical=6, Godly=7
}
local RARITIES    = {"All","Common","Uncommon","Rare","Epic","Legendary","Mythical","Godly"}
local MUTATIONS   = {"All","None","Shiny","Rainbow","Prismatic"}
local CATEGORIES  = {"All","Normal","Giant","Titan"}
local AREAS       = {"All","Field","Farm","Forest","Cave","Mountain"}

local IsRunning   = true
local lastPos     = hrp.CFrame
local eggsStolen  = 0

-- ══════════════════════════════════════════════════════════
-- UTILITY
-- ══════════════════════════════════════════════════════════
local function FlatDist(a, b)
    return Vector3.new(a.X-b.X, 0, a.Z-b.Z).Magnitude
end

local function SafeTP(pos)
    if hrp and pos then
        lastPos = hrp.CFrame
        hrp.CFrame = CFrame.new(pos + Vector3.new(0,3,0))
        task.wait(0.1)
    end
end

local function FireRE(remote, ...)
    if remote then pcall(function() remote:FireServer(...) end) end
end

local function InvokeRF(remote, ...)
    if remote then
        local ok, r = pcall(function() return remote:InvokeServer(...) end)
        if ok then return r end
    end
    return nil
end

local function TriggerPP(prompt)
    if not prompt then return end
    -- Method 1: executor built-in
    pcall(function() fireproximityprompt(prompt) end)
    -- Method 2: hold begin/end
    pcall(function()
        prompt:InputHoldBegin()
        task.wait((prompt.HoldDuration or 0) + 0.05)
        prompt:InputHoldEnd()
    end)
end

local function GetMyPlotPos()
    local plots = workspace:FindFirstChild("Plots")
    if not plots then return nil end
    for _, plot in ipairs(plots:GetChildren()) do
        if tonumber(plot.Name) == Flags.MyPlotNumber then
            local base = plot:FindFirstChild("Base")
                or plot:FindFirstChild("Baseplate")
                or plot:FindFirstChildWhichIsA("BasePart")
            if base then return base.Position end
        end
    end
    return nil
end

local function HasTrapNearby(pos, radius)
    radius = radius or 12
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player and p.Character then
            local r = p.Character:FindFirstChild("HumanoidRootPart")
            if r and FlatDist(r.Position, pos) < radius then
                local tool = p.Character:FindFirstChildOfClass("Tool")
                if tool and tool.Name:lower():find("trap") then return true end
            end
        end
    end
    return false
end

local function ApplySpeed()
    local c = player.Character
    if not c then return end
    local h = c:FindFirstChild("Humanoid")
    if not h then return end
    if Flags.GodMode then
        h.WalkSpeed = 100
    else
        h.WalkSpeed = math.floor(16 * (Flags.GuideSpeed / 100) + 0.5)
    end
end

-- ══════════════════════════════════════════════════════════
-- STEAL LOGIC
-- ══════════════════════════════════════════════════════════
local function PassesFilter(part)
    -- Area / Category / Rarity / Mutation filter
    -- We read attributes from parent egg model when available
    local model = part.Parent
    if not model then return true end

    if Flags.FilterRarity ~= "All" then
        local rarity = model:GetAttribute("Rarity") or model:GetAttribute("rarity")
        if rarity and rarity ~= Flags.FilterRarity then return false end
    end
    if Flags.FilterMutation ~= "All" then
        local mut = model:GetAttribute("Mutation") or model:GetAttribute("mutation")
        if mut and mut ~= Flags.FilterMutation then return false end
    end
    if Flags.FilterCategory ~= "All" then
        local cat = model:GetAttribute("Category") or model:GetAttribute("category")
        if cat and cat ~= Flags.FilterCategory then return false end
    end
    if Flags.FilterArea ~= "All" then
        local area = model:GetAttribute("Area") or model:GetAttribute("area")
        if area and area ~= Flags.FilterArea then return false end
    end
    return true
end

local function GetStealableEggs()
    local result = {}
    local myPos  = hrp and hrp.Position or Vector3.new(0,0,0)
    for _, part in ipairs(workspace:GetDescendants()) do
        if part:IsA("BasePart") and part.Name == "SmartPromptPart" then
            local prompt = part:FindFirstChildOfClass("ProximityPrompt")
            if prompt and prompt.ActionText == "Steal" and prompt.ObjectText == "Egg" and prompt.Enabled then
                local dist = FlatDist(myPos, part.Position)
                if (Flags.MaxRange == 0 or dist <= Flags.MaxRange) and PassesFilter(part) then
                    table.insert(result, {part=part, prompt=prompt, pos=part.Position, dist=dist})
                end
            end
        end
    end

    if Flags.Priority == "Nearest" then
        table.sort(result, function(a,b) return a.dist < b.dist end)
    else
        for i = #result, 2, -1 do
            local j = math.random(1, i)
            result[i], result[j] = result[j], result[i]
        end
    end
    return result
end

local function TryStealOne(entry)
    local part   = entry.part
    local prompt = entry.prompt
    local pos    = entry.pos

    if Flags.AvoidTraps and HasTrapNearby(pos) then return false, "trap" end
    if not prompt or not prompt.Parent or not prompt.Enabled then return false, "gone" end

    -- Teleport
    if Flags.InstantSteal then
        SafeTP(pos)
        task.wait(0.15)
    else
        SafeTP(Vector3.new(pos.X, pos.Y, pos.Z))
        task.wait(0.25)
    end

    -- Fire remotes
    if RE.AskStealEgg then FireRE(RE.AskStealEgg, part) task.wait(0.15) end
    TriggerPP(prompt)
    task.wait(0.25)
    if RF.AskFieldEggCarry then InvokeRF(RF.AskFieldEggCarry) task.wait(0.15) end

    eggsStolen += 1
    return true, "ok"
end

local function ReturnToPlot()
    if not Flags.ReturnToPlot then return end
    if Flags.ReturnTo == "Last Position" then
        SafeTP(lastPos.Position)
    else
        local plotPos = GetMyPlotPos()
        if plotPos then
            SafeTP(plotPos)
            task.wait(0.25)
            if RF.AskFieldEggDrop then InvokeRF(RF.AskFieldEggDrop) end
        end
    end
end

-- Contest Capture
local function TryCaptureContest()
    if not Flags.AutoCapture then return end
    for _, part in ipairs(workspace:GetDescendants()) do
        if part:IsA("BasePart") and part.Name == "SmartPromptPart" then
            local prompt = part:FindFirstChildOfClass("ProximityPrompt")
            if prompt and prompt.ActionText == "Capture" and prompt.Enabled then
                if FlatDist(hrp.Position, part.Position) <= Flags.ContestRange then
                    SafeTP(part.Position)
                    task.wait(0.1)
                    TriggerPP(prompt)
                    task.wait(0.2)
                end
            end
        end
    end
end

-- ══════════════════════════════════════════════════════════
-- AUTO STEAL LOOP
-- ══════════════════════════════════════════════════════════
local function AutoStealLoop()
    while IsRunning and Flags.AutoSteal do
        char = player.Character
        if char then
            hrp = char:FindFirstChild("HumanoidRootPart") or hrp
            hum = char:FindFirstChild("Humanoid") or hum
            ApplySpeed()

            TryCaptureContest()

            local eggs = GetStealableEggs()
            if #eggs == 0 then
                task.wait(1.5)
            else
                local stolen = 0
                for _, entry in ipairs(eggs) do
                    if not Flags.AutoSteal or not IsRunning then break end
                    local ok = TryStealOne(entry)
                    if ok then stolen += 1; task.wait(0.7)
                    else task.wait(0.3) end
                end
                if stolen > 0 then ReturnToPlot() end
                task.wait(0.5)
            end
        else
            task.wait(1)
        end
    end
end

-- ══════════════════════════════════════════════════════════
-- AUTO SCRAMBLE
-- ══════════════════════════════════════════════════════════
if RE.ScrambleDrops then
    RE.ScrambleDrops.OnClientEvent:Connect(function(drops)
        if not Flags.AutoScramble then return end
        if type(drops) ~= "table" then return end
        for _, drop in ipairs(drops) do
            local pos = drop.Position or (drop.Part and drop.Part.Position)
            if pos then SafeTP(pos) task.wait(0.1) end
        end
    end)
end

-- ══════════════════════════════════════════════════════════
-- AUTO SAMMY
-- ══════════════════════════════════════════════════════════
task.spawn(function()
    while IsRunning do
        if Flags.AutoSammy and RF.SammyFetch then
            local pickups = InvokeRF(RF.SammyFetch)
            if type(pickups) == "table" then
                for _, p in ipairs(pickups) do
                    if not Flags.AutoSammy then break end
                    local pos = p.Position or (p.Part and p.Part.Position)
                    if pos then
                        SafeTP(pos)
                        task.wait(0.1)
                        if RE.SammyCollect then FireRE(RE.SammyCollect, p.Id or p) end
                        task.wait(0.2)
                    end
                end
            end
        end
        task.wait(3)
    end
end)

-- ══════════════════════════════════════════════════════════
-- ANTI AFK
-- ══════════════════════════════════════════════════════════
task.spawn(function()
    while IsRunning do
        if Flags.AntiAFK then
            pcall(function()
                local vu = player.VirtualUser
                if vu then vu:SetKeyDown("w"); task.wait(0.1); vu:SetKeyUp("w") end
            end)
        end
        task.wait(60)
    end
end)
pcall(function()
    local GC = getconnections or get_signal_cons
    if GC then
        for _, conn in ipairs(GC(player.Idled)) do
            if conn.Disable then conn:Disable() end
        end
    end
end)

-- ══════════════════════════════════════════════════════════
-- ANTI TREADMILL
-- ══════════════════════════════════════════════════════════
task.spawn(function()
    while IsRunning do
        if Flags.AntiTreadmill then
            pcall(function()
                local c = player.Character
                if not c then return end
                for _, bv in ipairs(c:GetDescendants()) do
                    if bv:IsA("BodyVelocity") then bv.Velocity = Vector3.new(0,0,0) end
                end
            end)
        end
        task.wait(0.3)
    end
end)

-- ══════════════════════════════════════════════════════════
-- CHARACTER RESPAWN
-- ══════════════════════════════════════════════════════════
player.CharacterAdded:Connect(function(newChar)
    char = newChar
    hrp  = newChar:WaitForChild("HumanoidRootPart")
    hum  = newChar:WaitForChild("Humanoid")
    task.wait(2)
    ApplySpeed()
    if Flags.AutoSteal and Flags.AutoExecute then
        task.spawn(AutoStealLoop)
    end
end)

-- ══════════════════════════════════════════════════════════
-- GUI
-- ══════════════════════════════════════════════════════════
pcall(function()
    local old = game:GetService("CoreGui"):FindFirstChild("SAE_HUB")
    if old then old:Destroy() end
end)

local CoreGui = game:GetService("CoreGui")
local Gui     = Instance.new("ScreenGui", CoreGui)
Gui.Name           = "SAE_HUB"
Gui.ResetOnSpawn   = false
Gui.IgnoreGuiInset = true
Gui.DisplayOrder   = 9999

local C = {
    Bg      = Color3.fromRGB(13, 14, 18),
    Top     = Color3.fromRGB(18, 20, 26),
    Card    = Color3.fromRGB(20, 22, 30),
    Card2   = Color3.fromRGB(16, 18, 24),
    Border  = Color3.fromRGB(32, 36, 48),
    Red     = Color3.fromRGB(235, 45, 65),
    RedGlow = Color3.fromRGB(255, 60, 80),
    Txt     = Color3.fromRGB(245, 245, 250),
    Sub     = Color3.fromRGB(135, 142, 160),
    Green   = Color3.fromRGB(46, 204, 113),
    Off     = Color3.fromRGB(36, 40, 54),
    Gold    = Color3.fromRGB(255, 200, 50),
    Accent  = Color3.fromRGB(120, 80, 255),
}

local function tw(obj, props, t)
    TweenService:Create(obj, TweenInfo.new(t or 0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

-- ── Main Window ──────────────────────────────────────────
local W, H = 520, 460
local Main = Instance.new("Frame", Gui)
Main.AnchorPoint     = Vector2.new(0.5, 0.5)
Main.Size            = UDim2.fromOffset(W, H)
Main.Position        = UDim2.new(0.5, 0, 0.5, 0)
Main.BackgroundColor3= C.Bg
Main.BorderSizePixel = 0
Main.ClipsDescendants= true
Instance.new("UICorner", Main).CornerRadius = UDim.new(0, 8)
local MainStroke = Instance.new("UIStroke", Main)
MainStroke.Color     = C.Red
MainStroke.Thickness = 1.2

-- ── TopBar ───────────────────────────────────────────────
local Top = Instance.new("Frame", Main)
Top.Size             = UDim2.new(1, 0, 0, 36)
Top.BackgroundColor3 = C.Top
Top.BorderSizePixel  = 0

local TopLine = Instance.new("Frame", Top)
TopLine.Size             = UDim2.new(1, 0, 0, 1)
TopLine.Position         = UDim2.new(0, 0, 1, -1)
TopLine.BackgroundColor3 = C.Border
TopLine.BorderSizePixel  = 0

-- Logo dot
local Dot = Instance.new("Frame", Top)
Dot.Size             = UDim2.fromOffset(8, 8)
Dot.Position         = UDim2.new(0, 10, 0.5, -4)
Dot.BackgroundColor3 = C.Red
Dot.BorderSizePixel  = 0
Instance.new("UICorner", Dot).CornerRadius = UDim.new(1, 0)

local Title = Instance.new("TextLabel", Top)
Title.Size             = UDim2.new(1, -90, 1, 0)
Title.Position         = UDim2.fromOffset(24, 0)
Title.BackgroundTransparency = 1
Title.Text             = "SpurHub  ·  Steal an Egg"
Title.TextColor3       = C.Txt
Title.TextSize         = 11
Title.Font             = Enum.Font.GothamBold
Title.TextXAlignment   = Enum.TextXAlignment.Left

-- Minimize
local MinBtn = Instance.new("TextButton", Top)
MinBtn.Size            = UDim2.fromOffset(22, 22)
MinBtn.Position        = UDim2.new(1, -56, 0.5, -11)
MinBtn.BackgroundColor3= Color3.fromRGB(24,27,36)
MinBtn.Text            = "–"
MinBtn.TextColor3      = C.Sub
MinBtn.TextSize        = 14
MinBtn.Font            = Enum.Font.GothamBold
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 5)
local MStroke = Instance.new("UIStroke", MinBtn)
MStroke.Color     = C.Border
MStroke.Thickness = 1

-- Close
local CloseBtn = Instance.new("TextButton", Top)
CloseBtn.Size            = UDim2.fromOffset(22, 22)
CloseBtn.Position        = UDim2.new(1, -28, 0.5, -11)
CloseBtn.BackgroundColor3= Color3.fromRGB(24,27,36)
CloseBtn.Text            = "✕"
CloseBtn.TextColor3      = C.Sub
CloseBtn.TextSize        = 11
CloseBtn.Font            = Enum.Font.GothamBold
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 5)
local CStroke = Instance.new("UIStroke", CloseBtn)
CStroke.Color     = C.Border
CStroke.Thickness = 1

CloseBtn.MouseEnter:Connect(function()  tw(CloseBtn, {BackgroundColor3=C.Red,     TextColor3=C.Txt}, 0.12) end)
CloseBtn.MouseLeave:Connect(function()  tw(CloseBtn, {BackgroundColor3=Color3.fromRGB(24,27,36), TextColor3=C.Sub}, 0.12) end)
CloseBtn.MouseButton1Click:Connect(function() IsRunning=false; Gui:Destroy() end)

MinBtn.MouseEnter:Connect(function()    tw(MinBtn, {BackgroundColor3=C.Border}, 0.12) end)
MinBtn.MouseLeave:Connect(function()    tw(MinBtn, {BackgroundColor3=Color3.fromRGB(24,27,36)}, 0.12) end)

local minimized = false
MinBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    local targetH = minimized and 36 or H
    tw(Main, {Size=UDim2.fromOffset(W, targetH)}, 0.2)
end)

-- ── Drag ─────────────────────────────────────────────────
local dragging, dragStart, startPos = false, nil, nil
Top.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging  = true
        dragStart = input.Position
        startPos  = Main.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local d = input.Position - dragStart
        Main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset+d.X, startPos.Y.Scale, startPos.Y.Offset+d.Y)
    end
end)

-- ── Tab Bar ──────────────────────────────────────────────
local TabBar = Instance.new("Frame", Main)
TabBar.Size             = UDim2.new(1, 0, 0, 28)
TabBar.Position         = UDim2.new(0, 0, 0, 36)
TabBar.BackgroundColor3 = C.Card2
TabBar.BorderSizePixel  = 0

local TabLine = Instance.new("Frame", TabBar)
TabLine.Size             = UDim2.new(1, 0, 0, 1)
TabLine.Position         = UDim2.new(0, 0, 1, -1)
TabLine.BackgroundColor3 = C.Border
TabLine.BorderSizePixel  = 0

local TabLayout = Instance.new("UIListLayout", TabBar)
TabLayout.FillDirection  = Enum.FillDirection.Horizontal
TabLayout.SortOrder      = Enum.SortOrder.LayoutOrder

local TABS = {"Eggs", "OP Stuffs", "Events", "Filter"}
local tabFrames, tabBtns, tabPages = {}, {}, {}
local activeTab = ""

-- Scrollable Body
local Body = Instance.new("Frame", Main)
Body.Size             = UDim2.new(1, 0, 1, -64)
Body.Position         = UDim2.new(0, 0, 0, 64)
Body.BackgroundTransparency = 1
Body.ClipsDescendants = true

local function MakePage()
    local sf = Instance.new("ScrollingFrame", Body)
    sf.Size                   = UDim2.new(1, 0, 1, 0)
    sf.BackgroundTransparency = 1
    sf.BorderSizePixel        = 0
    sf.ScrollBarThickness     = 2
    sf.ScrollBarImageColor3   = C.Red
    sf.CanvasSize             = UDim2.new(0,0,0,0)
    sf.AutomaticCanvasSize    = Enum.AutomaticSize.Y
    sf.Visible                = false

    local layout = Instance.new("UIListLayout", sf)
    layout.Padding   = UDim.new(0, 4)
    layout.SortOrder = Enum.SortOrder.LayoutOrder

    local pad = Instance.new("UIPadding", sf)
    pad.PaddingLeft   = UDim.new(0, 8)
    pad.PaddingRight  = UDim.new(0, 8)
    pad.PaddingTop    = UDim.new(0, 8)
    pad.PaddingBottom = UDim.new(0, 8)

    return sf
end

local function SetTab(name)
    activeTab = name
    for _, t in pairs(TABS) do
        local btn  = tabBtns[t]
        local page = tabPages[t]
        local on   = (t == name)
        tw(btn, {TextColor3 = on and C.Txt or C.Sub}, 0.12)
        if page then page.Visible = on end
    end
end

for i, name in ipairs(TABS) do
    local tabW = W / #TABS
    local btn  = Instance.new("TextButton", TabBar)
    btn.Size             = UDim2.new(0, tabW, 1, 0)
    btn.BackgroundTransparency = 1
    btn.Text             = name
    btn.TextColor3       = C.Sub
    btn.TextSize         = 9.5
    btn.Font             = Enum.Font.GothamBold
    btn.LayoutOrder      = i
    tabBtns[name]        = btn
    tabPages[name]       = MakePage()

    -- underline indicator
    local ind = Instance.new("Frame", btn)
    ind.Size             = UDim2.new(0.6, 0, 0, 2)
    ind.Position         = UDim2.new(0.2, 0, 1, -2)
    ind.BackgroundColor3 = C.Red
    ind.BorderSizePixel  = 0
    ind.Visible          = false
    Instance.new("UICorner", ind).CornerRadius = UDim.new(1,0)

    btn.MouseButton1Click:Connect(function()
        SetTab(name)
        for _, b in pairs(tabBtns) do
            local isOn = (b == btn)
            tw(b, {TextColor3 = isOn and C.Txt or C.Sub}, 0.12)
        end
        -- show underline for active
        for _, t2 in ipairs(TABS) do
            local b2 = tabBtns[t2]
            local lines = b2:GetChildren()
            for _, c2 in ipairs(lines) do
                if c2:IsA("Frame") then c2.Visible = (t2 == name) end
            end
        end
    end)
end

-- ── Component Builders ────────────────────────────────────
local function MakeSection(page, label)
    local f = Instance.new("Frame", page)
    f.Size                   = UDim2.new(1, 0, 0, 20)
    f.BackgroundTransparency = 1
    f.LayoutOrder            = 0

    local l = Instance.new("TextLabel", f)
    l.Size                   = UDim2.new(1, 0, 1, 0)
    l.BackgroundTransparency = 1
    l.Text                   = "── " .. label .. " ──"
    l.TextColor3             = C.Red
    l.TextSize               = 9
    l.Font                   = Enum.Font.GothamBold
    l.TextXAlignment         = Enum.TextXAlignment.Left
    return f
end

local toggleOrder = 0
local function MakeToggle(page, label, flagKey, icon, desc)
    toggleOrder += 1
    local f = Instance.new("Frame", page)
    f.Size             = UDim2.new(1, 0, 0, desc and 42 or 32)
    f.BackgroundColor3 = C.Card
    f.BorderSizePixel  = 0
    f.LayoutOrder      = toggleOrder
    Instance.new("UICorner", f).CornerRadius = UDim.new(0, 5)
    local fStroke = Instance.new("UIStroke", f)
    fStroke.Color     = C.Border
    fStroke.Thickness = 1

    local lbl = Instance.new("TextLabel", f)
    lbl.Size             = UDim2.new(1, -54, 0, 18)
    lbl.Position         = UDim2.fromOffset(10, desc and 5 or 0)
    lbl.BackgroundTransparency = 1
    lbl.Text             = (icon and icon.."  " or "") .. label
    lbl.TextColor3       = C.Sub
    lbl.TextSize         = 10
    lbl.Font             = Enum.Font.GothamBold
    lbl.TextXAlignment   = Enum.TextXAlignment.Left

    if desc then
        local sub = Instance.new("TextLabel", f)
        sub.Size             = UDim2.new(1, -54, 0, 14)
        sub.Position         = UDim2.fromOffset(10, 22)
        sub.BackgroundTransparency = 1
        sub.Text             = desc
        sub.TextColor3       = C.Sub
        sub.TextSize         = 8
        sub.Font             = Enum.Font.Gotham
        sub.TextXAlignment   = Enum.TextXAlignment.Left
    end

    local pill = Instance.new("Frame", f)
    pill.Size            = UDim2.fromOffset(32, 16)
    pill.AnchorPoint     = Vector2.new(1, 0.5)
    pill.Position        = UDim2.new(1, -10, 0.5, 0)
    pill.BackgroundColor3= C.Off
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)
    local pStroke = Instance.new("UIStroke", pill)
    pStroke.Color     = C.Border
    pStroke.Thickness = 1

    local knob = Instance.new("Frame", pill)
    knob.Size            = UDim2.fromOffset(12, 12)
    knob.AnchorPoint     = Vector2.new(0, 0.5)
    knob.Position        = UDim2.new(0, 2, 0.5, 0)
    knob.BackgroundColor3= C.Sub
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local function Refresh()
        local on = Flags[flagKey]
        tw(pill,    {BackgroundColor3 = on and C.Red or C.Off}, 0.15)
        tw(knob,    {Position = on and UDim2.new(1,-14,0.5,0) or UDim2.new(0,2,0.5,0), BackgroundColor3 = on and C.Txt or C.Sub}, 0.15)
        tw(lbl,     {TextColor3 = on and C.Txt or C.Sub}, 0.15)
        tw(fStroke, {Color = on and C.Red or C.Border}, 0.15)
    end

    local btn = Instance.new("TextButton", f)
    btn.Size               = UDim2.new(1, 0, 1, 0)
    btn.BackgroundTransparency = 1
    btn.Text               = ""
    btn.MouseButton1Click:Connect(function()
        Flags[flagKey] = not Flags[flagKey]
        Refresh()
        if flagKey == "AutoSteal" and Flags[flagKey] then
            task.spawn(AutoStealLoop)
        end
        if flagKey == "GodMode" or flagKey == "GuideSpeed" then ApplySpeed() end
    end)
    Refresh()
    return f
end

local function MakeSlider(page, label, flagKey, minV, maxV, suffix)
    toggleOrder += 1
    local f = Instance.new("Frame", page)
    f.Size             = UDim2.new(1, 0, 0, 48)
    f.BackgroundColor3 = C.Card
    f.BorderSizePixel  = 0
    f.LayoutOrder      = toggleOrder
    Instance.new("UICorner", f).CornerRadius = UDim.new(0, 5)
    local fStroke = Instance.new("UIStroke", f)
    fStroke.Color     = C.Border
    fStroke.Thickness = 1

    local lbl = Instance.new("TextLabel", f)
    lbl.Size             = UDim2.new(0.7, 0, 0, 18)
    lbl.Position         = UDim2.fromOffset(10, 6)
    lbl.BackgroundTransparency = 1
    lbl.Text             = label
    lbl.TextColor3       = C.Sub
    lbl.TextSize         = 9.5
    lbl.Font             = Enum.Font.GothamBold
    lbl.TextXAlignment   = Enum.TextXAlignment.Left

    local valLbl = Instance.new("TextLabel", f)
    valLbl.Size            = UDim2.new(0.3, -10, 0, 18)
    valLbl.Position        = UDim2.new(0.7, 0, 0, 6)
    valLbl.BackgroundTransparency = 1
    valLbl.Text            = tostring(Flags[flagKey]) .. (suffix or "")
    valLbl.TextColor3      = C.Red
    valLbl.TextSize        = 9.5
    valLbl.Font            = Enum.Font.GothamBold
    valLbl.TextXAlignment  = Enum.TextXAlignment.Right

    -- Track
    local track = Instance.new("Frame", f)
    track.Size             = UDim2.new(1, -20, 0, 4)
    track.Position         = UDim2.new(0, 10, 0, 34)
    track.BackgroundColor3 = C.Off
    track.BorderSizePixel  = 0
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

    local fill = Instance.new("Frame", track)
    fill.Size             = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = C.Red
    fill.BorderSizePixel  = 0
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("TextButton", track)
    knob.Size             = UDim2.fromOffset(12, 12)
    knob.AnchorPoint      = Vector2.new(0.5, 0.5)
    knob.BackgroundColor3 = C.Txt
    knob.Text             = ""
    knob.BorderSizePixel  = 0
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local function SetValue(v)
        v = math.clamp(math.floor(v + 0.5), minV, maxV)
        Flags[flagKey] = v
        valLbl.Text    = tostring(v) .. (suffix or "")
        local pct      = (v - minV) / (maxV - minV)
        fill.Size      = UDim2.new(pct, 0, 1, 0)
        knob.Position  = UDim2.new(pct, 0, 0.5, 0)
        if flagKey == "GuideSpeed" or flagKey == "GodMode" then ApplySpeed() end
    end
    SetValue(Flags[flagKey])

    local sliding = false
    knob.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then sliding = true end
    end)
    UserInputService.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.MouseButton1 then sliding = false end
    end)
    UserInputService.InputChanged:Connect(function(inp)
        if sliding and inp.UserInputType == Enum.UserInputType.MouseMovement then
            local trackAbsPos  = track.AbsolutePosition
            local trackAbsSize = track.AbsoluteSize
            local pct = math.clamp((inp.Position.X - trackAbsPos.X) / trackAbsSize.X, 0, 1)
            SetValue(minV + pct * (maxV - minV))
        end
    end)
    return f
end

local function MakeDropdown(page, label, flagKey, options)
    toggleOrder += 1
    local f = Instance.new("Frame", page)
    f.Size             = UDim2.new(1, 0, 0, 32)
    f.BackgroundColor3 = C.Card
    f.BorderSizePixel  = 0
    f.LayoutOrder      = toggleOrder
    f.ClipsDescendants = false
    Instance.new("UICorner", f).CornerRadius = UDim.new(0, 5)
    local fStroke = Instance.new("UIStroke", f)
    fStroke.Color     = C.Border
    fStroke.Thickness = 1

    local lbl = Instance.new("TextLabel", f)
    lbl.Size             = UDim2.new(0.5, 0, 1, 0)
    lbl.Position         = UDim2.fromOffset(10, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text             = label
    lbl.TextColor3       = C.Sub
    lbl.TextSize         = 9.5
    lbl.Font             = Enum.Font.GothamBold
    lbl.TextXAlignment   = Enum.TextXAlignment.Left

    local valBtn = Instance.new("TextButton", f)
    valBtn.Size            = UDim2.new(0.48, 0, 0.75, 0)
    valBtn.Position        = UDim2.new(0.52, -4, 0.5, 0)
    valBtn.AnchorPoint     = Vector2.new(0, 0.5)
    valBtn.BackgroundColor3= C.Card2
    valBtn.Text            = Flags[flagKey] .. "  ▾"
    valBtn.TextColor3      = C.Txt
    valBtn.TextSize        = 9
    valBtn.Font            = Enum.Font.GothamBold
    Instance.new("UICorner", valBtn).CornerRadius = UDim.new(0, 4)
    local vStroke = Instance.new("UIStroke", valBtn)
    vStroke.Color     = C.Border
    vStroke.Thickness = 1

    -- Dropdown list
    local list = Instance.new("Frame", f)
    list.Size             = UDim2.new(0.48, 0, 0, #options * 22)
    list.Position         = UDim2.new(0.52, -4, 1, 2)
    list.BackgroundColor3 = C.Card2
    list.BorderSizePixel  = 0
    list.Visible          = false
    list.ZIndex           = 10
    Instance.new("UICorner", list).CornerRadius = UDim.new(0, 4)
    Instance.new("UIStroke", list).Color        = C.Red
    local listLayout = Instance.new("UIListLayout", list)
    listLayout.SortOrder = Enum.SortOrder.LayoutOrder

    for idx, opt in ipairs(options) do
        local ob = Instance.new("TextButton", list)
        ob.Size             = UDim2.new(1, 0, 0, 22)
        ob.BackgroundTransparency = 1
        ob.Text             = opt
        ob.TextColor3       = opt == Flags[flagKey] and C.Red or C.Sub
        ob.TextSize         = 9
        ob.Font             = Enum.Font.GothamBold
        ob.LayoutOrder      = idx
        ob.ZIndex           = 11
        ob.MouseButton1Click:Connect(function()
            Flags[flagKey]  = opt
            valBtn.Text     = opt .. "  ▾"
            list.Visible    = false
            for _, b in ipairs(list:GetChildren()) do
                if b:IsA("TextButton") then
                    tw(b, {TextColor3 = b.Text == opt and C.Red or C.Sub}, 0.1)
                end
            end
        end)
        ob.MouseEnter:Connect(function()   tw(ob, {BackgroundTransparency=0, BackgroundColor3=C.Off}, 0.1) end)
        ob.MouseLeave:Connect(function()   tw(ob, {BackgroundTransparency=1}, 0.1) end)
    end

    valBtn.MouseButton1Click:Connect(function()
        list.Visible = not list.Visible
    end)
    return f
end

local function MakeButton(page, label, callback, color)
    toggleOrder += 1
    local b = Instance.new("TextButton", page)
    b.Size             = UDim2.new(1, 0, 0, 30)
    b.BackgroundColor3 = color or C.Red
    b.Text             = label
    b.TextColor3       = Color3.fromRGB(255, 255, 255)
    b.TextSize         = 10
    b.Font             = Enum.Font.GothamBold
    b.BorderSizePixel  = 0
    b.LayoutOrder      = toggleOrder
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
    b.MouseEnter:Connect(function()  tw(b, {BackgroundColor3 = color and color:Lerp(C.Txt, 0.15) or C.RedGlow}, 0.12) end)
    b.MouseLeave:Connect(function()  tw(b, {BackgroundColor3 = color or C.Red}, 0.12) end)
    b.MouseButton1Click:Connect(function() pcall(callback, b) end)
    return b
end

local function MakeInfo(page, label, getValue)
    toggleOrder += 1
    local f = Instance.new("Frame", page)
    f.Size             = UDim2.new(1, 0, 0, 28)
    f.BackgroundColor3 = C.Card
    f.BorderSizePixel  = 0
    f.LayoutOrder      = toggleOrder
    Instance.new("UICorner", f).CornerRadius = UDim.new(0, 5)
    Instance.new("UIStroke", f).Color        = C.Border

    local lbl = Instance.new("TextLabel", f)
    lbl.Size             = UDim2.new(0.55, 0, 1, 0)
    lbl.Position         = UDim2.fromOffset(10, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text             = label
    lbl.TextColor3       = C.Sub
    lbl.TextSize         = 9.5
    lbl.Font             = Enum.Font.Gotham
    lbl.TextXAlignment   = Enum.TextXAlignment.Left

    local val = Instance.new("TextLabel", f)
    val.Size             = UDim2.new(0.45, -10, 1, 0)
    val.Position         = UDim2.new(0.55, 0, 0, 0)
    val.BackgroundTransparency = 1
    val.TextColor3       = C.Red
    val.TextSize         = 9.5
    val.Font             = Enum.Font.GothamBold
    val.TextXAlignment   = Enum.TextXAlignment.Right

    task.spawn(function()
        while f and f.Parent do
            val.Text = tostring(getValue())
            task.wait(0.5)
        end
    end)
end

local function MakePlotInput(page)
    -- Plot number input box
    toggleOrder += 1
    local f = Instance.new("Frame", page)
    f.Size             = UDim2.new(1, 0, 0, 32)
    f.BackgroundColor3 = C.Card
    f.BorderSizePixel  = 0
    f.LayoutOrder      = toggleOrder
    Instance.new("UICorner", f).CornerRadius = UDim.new(0, 5)
    Instance.new("UIStroke", f).Color        = C.Border

    local lbl = Instance.new("TextLabel", f)
    lbl.Size             = UDim2.new(0.6, 0, 1, 0)
    lbl.Position         = UDim2.fromOffset(10, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text             = "🏠  My Plot Number"
    lbl.TextColor3       = C.Sub
    lbl.TextSize         = 10
    lbl.Font             = Enum.Font.GothamBold
    lbl.TextXAlignment   = Enum.TextXAlignment.Left

    local input = Instance.new("TextBox", f)
    input.Size            = UDim2.new(0.3, 0, 0.65, 0)
    input.Position        = UDim2.new(0.68, 0, 0.5, 0)
    input.AnchorPoint     = Vector2.new(0, 0.5)
    input.BackgroundColor3= C.Card2
    input.Text            = tostring(Flags.MyPlotNumber)
    input.TextColor3      = C.Txt
    input.TextSize        = 10
    input.Font            = Enum.Font.GothamBold
    input.TextXAlignment  = Enum.TextXAlignment.Center
    input.PlaceholderText = "1-7"
    Instance.new("UICorner", input).CornerRadius = UDim.new(0, 4)
    Instance.new("UIStroke", input).Color        = C.Border

    input.FocusLost:Connect(function()
        local n = tonumber(input.Text)
        if n then Flags.MyPlotNumber = math.clamp(math.floor(n), 1, 20) end
        input.Text = tostring(Flags.MyPlotNumber)
    end)
end

-- ══════════════════════════════════════════════════════════
-- BUILD TAB: Eggs
-- ══════════════════════════════════════════════════════════
local function BuildEggsTab()
    local page = tabPages["Eggs"]
    toggleOrder = 0

    MakeSection(page, "Auto Steal")
    MakeToggle(page, "Auto Steal Eggs",    "AutoSteal",    "🥚",  "Automatically steals all eggs in range")
    MakeToggle(page, "Auto Capture Egg",   "AutoCapture",  "🏆",  "Capture contest eggs nearby")
    MakeSlider(page, "Contest Free Range", "ContestRange", 5, 200, " studs")
    MakeToggle(page, "Avoid Traps",        "AvoidTraps",   "🪤",  "Skip eggs near trap holders")

    MakeSection(page, "Target")
    MakeDropdown(page, "Priority",  "Priority",  {"Nearest","Random"})
    MakeDropdown(page, "Return To", "ReturnTo",  {"Plot Spawn","Last Position"})
    MakeToggle(page, "Return to Plot",  "ReturnToPlot", "🏠")
    MakeToggle(page, "Anti AFK",        "AntiAFK",      "💤")
    MakeToggle(page, "Auto Execute",    "AutoExecute",  "▶️",  "Re-run on respawn")
    MakePlotInput(page)

    MakeSection(page, "Live Stats")
    MakeInfo(page, "Eggs Stolen",  function() return eggsStolen end)
    MakeInfo(page, "Eggs Nearby",  function()
        local n = 0
        for _, p in ipairs(workspace:GetDescendants()) do
            if p:IsA("BasePart") and p.Name == "SmartPromptPart" then
                local pr = p:FindFirstChildOfClass("ProximityPrompt")
                if pr and pr.ActionText=="Steal" and pr.Enabled then n+=1 end
            end
        end
        return n
    end)
    MakeInfo(page, "Position", function()
        local c = player.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        return r and string.format("%.0f, %.0f, %.0f", r.Position.X, r.Position.Y, r.Position.Z) or "N/A"
    end)

    MakeSection(page, "Manual")
    MakeButton(page, "🥚  Steal Nearest Egg Now", function()
        local eggs = GetStealableEggs()
        if #eggs > 0 then TryStealOne(eggs[1]) end
    end)
    MakeButton(page, "🏠  Return to My Plot", function() ReturnToPlot() end)
    MakeButton(page, "📸  Field Egg Snapshot", function() InvokeRF(RF.AskFieldEggSnapshot) end, Color3.fromRGB(40, 60, 90))
end

-- ══════════════════════════════════════════════════════════
-- BUILD TAB: OP Stuffs
-- ══════════════════════════════════════════════════════════
local function BuildOPTab()
    local page = tabPages["OP Stuffs"]
    toggleOrder = 0

    MakeSection(page, "OP Stuffs")
    MakeToggle(page, "God Mode",       "GodMode",       "⚡", "WalkSpeed → 100")
    MakeToggle(page, "Instant Steal",  "InstantSteal",  "🔥", "Teleport to egg before steal")
    MakeSlider(page, "Guide Speed",    "GuideSpeed",    50, 300, "%")
    MakeToggle(page, "Anti Treadmill", "AntiTreadmill", "🏃", "Block treadmill slowdown")

    MakeSection(page, "Speed Info")
    MakeInfo(page, "Current WalkSpeed", function()
        local c = player.Character
        local h = c and c:FindFirstChild("Humanoid")
        return h and string.format("%.0f studs/s", h.WalkSpeed) or "N/A"
    end)

    MakeSection(page, "Actions")
    MakeButton(page, "⚡  Apply Speed Now", function() ApplySpeed() end)
    MakeButton(page, "🔄  Reset Speed (16)", function()
        Flags.GuideSpeed = 100
        local c = player.Character
        local h = c and c:FindFirstChild("Humanoid")
        if h then h.WalkSpeed = 16 end
    end, Color3.fromRGB(35, 38, 55))
end

-- ══════════════════════════════════════════════════════════
-- BUILD TAB: Events
-- ══════════════════════════════════════════════════════════
local function BuildEventsTab()
    local page = tabPages["Events"]
    toggleOrder = 0

    MakeSection(page, "Auto Events")
    MakeToggle(page, "Auto Scramble Collect", "AutoScramble", "🌀", "Collect scramble drops automatically")
    MakeToggle(page, "Auto Sammy Collect",    "AutoSammy",    "🐱", "Collect Sammy event pickups")

    MakeSection(page, "Info")
    MakeInfo(page, "Remotes Connected", function()
        local n = 0
        for _, v in pairs(RE) do if v then n+=1 end end
        for _, v in pairs(RF) do if v then n+=1 end end
        return n
    end)

    MakeSection(page, "Manual Triggers")
    MakeButton(page, "🌀  Trigger Scramble Collect Now", function()
        if RE.ScrambleDrops then
            for _, drop in ipairs(workspace:GetDescendants()) do
                if drop:IsA("BasePart") and drop.Name:lower():find("scramble") then
                    SafeTP(drop.Position) task.wait(0.1)
                end
            end
        end
    end, Color3.fromRGB(30, 50, 80))
    MakeButton(page, "🐱  Fetch Sammy Pickups Now", function()
        if RF.SammyFetch then
            local pickups = InvokeRF(RF.SammyFetch)
            if type(pickups) == "table" then
                for _, p in ipairs(pickups) do
                    local pos = p.Position or (p.Part and p.Part.Position)
                    if pos then
                        SafeTP(pos) task.wait(0.1)
                        if RE.SammyCollect then FireRE(RE.SammyCollect, p.Id or p) end
                        task.wait(0.2)
                    end
                end
            end
        end
    end, Color3.fromRGB(30, 50, 80))
end

-- ══════════════════════════════════════════════════════════
-- BUILD TAB: Filter
-- ══════════════════════════════════════════════════════════
local function BuildFilterTab()
    local page = tabPages["Filter"]
    toggleOrder = 0

    MakeSection(page, "Auto Steal Filter")
    MakeDropdown(page, "Areas",      "FilterArea",     AREAS)
    MakeDropdown(page, "Categories", "FilterCategory", CATEGORIES)
    MakeDropdown(page, "Rarities",   "FilterRarity",   RARITIES)
    MakeDropdown(page, "Mutations",  "FilterMutation", MUTATIONS)

    MakeSection(page, "Rarity Order (Reference)")
    for i, rarity in ipairs({"Common","Uncommon","Rare","Epic","Legendary","Mythical","Godly"}) do
        local colors = {
            Common=C.Sub, Uncommon=C.Green, Rare=Color3.fromRGB(80,130,255),
            Epic=Color3.fromRGB(180,80,255), Legendary=C.Gold, Mythical=C.Red, Godly=Color3.fromRGB(255,80,180)
        }
        toggleOrder += 1
        local f = Instance.new("Frame", page)
        f.Size             = UDim2.new(1, 0, 0, 22)
        f.BackgroundTransparency = 1
        f.LayoutOrder      = toggleOrder
        local l = Instance.new("TextLabel", f)
        l.Size             = UDim2.new(1, -10, 1, 0)
        l.Position         = UDim2.fromOffset(10, 0)
        l.BackgroundTransparency = 1
        l.Text             = i .. ".  " .. rarity
        l.TextColor3       = colors[rarity] or C.Sub
        l.TextSize         = 9.5
        l.Font             = Enum.Font.GothamBold
        l.TextXAlignment   = Enum.TextXAlignment.Left
    end

    MakeSection(page, "Actions")
    MakeButton(page, "🔄  Reset All Filters", function()
        Flags.FilterArea     = "All"
        Flags.FilterCategory = "All"
        Flags.FilterRarity   = "All"
        Flags.FilterMutation = "All"
    end, Color3.fromRGB(35, 38, 55))
end

-- ══════════════════════════════════════════════════════════
-- INIT
-- ══════════════════════════════════════════════════════════
BuildEggsTab()
BuildOPTab()
BuildEventsTab()
BuildFilterTab()
SetTab("Eggs")

print("[SpurHub - SAE] v2.0 loaded. PlaceId:", game.PlaceId)
