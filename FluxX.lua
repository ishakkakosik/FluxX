-- Console logging
print("=============================")
print("     Fluxx Private v1.5.9    ")
print("      One Tap Special Fix    ")
print("=============================")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- Global script state settings
getgenv().FluxxSettings = {
    WalkSpeed = 16,
    JumpPower = 50,
    
    -- Combat & Aim
    SilentAim = false,
    WallCheck = false,
    FovRadius = 180,
    ShowFov = false,
    AutoFire = false,
    
    -- Weapon Mods
    NoReload = false,
    
    -- Bullet Tracers
    BulletTracers = false,
    TracerColor = Color3.fromRGB(255, 90, 90),
    TracerDuration = 0.4,
    
    -- Custom ESP
    EspEnabled = false,
    EspPlayers = false,
    EspBots = false,
    EspBoxes = false,
    EspHighlights = false,
    EspTracers = false,
    EspNames = false,
    EspMaxDistance = 1000,
    EspColor = Color3.fromRGB(255, 90, 90),
    EspAlpha = 0.85,
    
    -- Environment & View
    TimeOfDay = 12,
    XrayEnabled = false,
    XrayTransparency = 0.7,
    XrayMaterial = Enum.Material.Glass
}

local Running = true
local espObjects = {}
local originalMaterials = {}
local lastTracerTime = 0

-- Кэшированные переменные для быстрого доступа Аима
local SelectedTargetChar = nil
local SelectedTargetPart = nil
local CachedBots = {}

-- ==========================================
-- [ Helper Functions ]
-- ==========================================
local function isTargetVisible(targetChar, targetPart)
    if not getgenv().FluxxSettings.WallCheck then return true end
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    
    if root and targetPart then
        local raycastParams = RaycastParams.new()
        raycastParams.FilterType = Enum.RaycastFilterType.Exclude
        raycastParams.FilterDescendantsInstances = {char, targetChar, Camera}
        raycastParams.IgnoreWater = true
        
        local raycastResult = workspace:Raycast(root.Position, targetPart.Position - root.Position, raycastParams)
        return raycastResult == nil
    end
    return false
end

-- Оптимизированный фоновый сбор ботов
task.spawn(function()
    while Running do
        if getgenv().FluxxSettings.EspBots or getgenv().FluxxSettings.SilentAim then
            local bots = {}
            local char = LocalPlayer.Character
            pcall(function()
                for _, obj in ipairs(workspace:GetChildren()) do
                    if obj:IsA("Model") and obj ~= char and not Players:GetPlayerFromCharacter(obj) then
                        local hum = obj:FindFirstChildOfClass("Humanoid")
                        if hum and hum.Health > 0 and obj:FindFirstChild("Head") then
                            table.insert(bots, obj)
                        end
                    end
                end
            end)
            CachedBots = bots
        else
            table.clear(CachedBots)
        end
        task.wait(1)
    end
end)

-- ==========================================
-- [ BULLET TRACER ]
-- ==========================================
local function createBulletTracer(startPos, endPos)
    if not getgenv().FluxxSettings.BulletTracers then return end
    
    local now = os.clock()
    if now - lastTracerTime < 0.02 then return end
    lastTracerTime = now
    
    local tracerPart = Instance.new("Part")
    tracerPart.Name = "Fluxx_TracerPart"
    tracerPart.Transparency = 1
    tracerPart.Anchored = true
    tracerPart.CanCollide = false
    tracerPart.Position = startPos
    tracerPart.Parent = workspace
    
    local att0 = Instance.new("Attachment")
    att0.Parent = tracerPart
    
    local att1 = Instance.new("Attachment")
    att1.WorldPosition = endPos
    att1.Parent = tracerPart
    
    local beam = Instance.new("Beam")
    beam.Attachment0 = att0
    beam.Attachment1 = att1
    beam.Color = ColorSequence.new(getgenv().FluxxSettings.TracerColor)
    beam.LightEmission = 1
    beam.LightInfluence = 0
    beam.Width0 = 0.08
    beam.Width1 = 0.08
    beam.FaceCamera = true
    beam.Parent = tracerPart
    
    local tweenInfo = TweenInfo.new(getgenv().FluxxSettings.TracerDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local tween = TweenService:Create(beam, tweenInfo, {
        Width0 = 0,
        Width1 = 0
    })
    
    tween:Play()
    task.spawn(function()
        task.wait(getgenv().FluxxSettings.TracerDuration)
        tracerPart:Destroy()
    end)
end

-- ==========================================
-- [ MOVEMENT SYSTEM ]
-- ==========================================
local function handleBypassMovement(deltaTime)
    if not Running then return end
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    
    if root and hum and hum.Health > 0 then
        if hum.WalkSpeed ~= 16 then hum.WalkSpeed = 16 end
        local moveDirection = hum.MoveDirection
        if moveDirection.Magnitude > 0 and getgenv().FluxxSettings.WalkSpeed > 16 then
            local speedMultiplier = (getgenv().FluxxSettings.WalkSpeed - 16) * deltaTime
            root.CFrame = root.CFrame + (moveDirection * speedMultiplier)
        end
    end
end

local JumpConnection
JumpConnection = UserInputService.JumpRequest:Connect(function()
    if not Running then JumpConnection:Disconnect() return end
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    
    if root and hum and hum.FloorMaterial ~= Enum.Material.Air then
        if getgenv().FluxxSettings.JumpPower > 50 then
            task.spawn(function()
                local jumpHeight = (getgenv().FluxxSettings.JumpPower * 0.08)
                for i = 1, 10 do
                    if not Running or not root then break end
                    root.CFrame = root.CFrame + Vector3.new(0, jumpHeight / 10, 0)
                    task.wait(0.01)
                end
            end)
        end
    end
end)

RunService.Heartbeat:Connect(handleBypassMovement)

-- ==========================================
-- [ SILENT AIM CACHE & UPDATE LOOP ]
-- ==========================================
local FovCircle = Drawing.new("Circle")
FovCircle.Thickness = 1
FovCircle.NumSides = 64
FovCircle.Filled = false

local function updateFovCircle()
    if not Running then 
        FovCircle.Visible = false 
        return 
    end
    FovCircle.Visible = getgenv().FluxxSettings.ShowFov
    FovCircle.Radius = getgenv().FluxxSettings.FovRadius
    FovCircle.Color = getgenv().FluxxSettings.EspColor
    FovCircle.Position = UserInputService:GetMouseLocation()
end

local function updateNearestTarget()
    if not getgenv().FluxxSettings.SilentAim then 
        SelectedTargetChar = nil
        SelectedTargetPart = nil
        return 
    end
    
    local targetChar = nil
    local targetPart = nil
    local mousePos = UserInputService:GetMouseLocation()
    local maxDist = getgenv().FluxxSettings.FovRadius
    
    if getgenv().FluxxSettings.EspPlayers or getgenv().FluxxSettings.SilentAim then
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and player.Character then
                local tChar = player.Character
                local hum = tChar:FindFirstChildOfClass("Humanoid")
                local part = tChar:FindFirstChild("Head")
                
                if hum and hum.Health > 0 and part then
                    if isTargetVisible(tChar, part) then
                        local screenPos, onScreen = Camera:WorldToViewportPoint(part.Position)
                        if onScreen then
                            local dist = (mousePos - Vector2.new(screenPos.X, screenPos.Y)).Magnitude
                            if dist < maxDist then
                                maxDist = dist
                                targetChar = tChar
                                targetPart = part
                            end
                        end
                    end
                end
            end
        end
    end
    
    if getgenv().FluxxSettings.EspBots and not targetChar then
        for _, bot in ipairs(CachedBots) do
            if bot.Parent then
                local part = bot:FindFirstChild("Head")
                local hum = bot:FindFirstChildOfClass("Humanoid")
                
                if part and hum and hum.Health > 0 then
                    if isTargetVisible(bot, part) then
                        local screenPos, onScreen = Camera:WorldToViewportPoint(part.Position)
                        if onScreen then
                            local dist = (mousePos - Vector2.new(screenPos.X, screenPos.Y)).Magnitude
                            if dist < maxDist then
                                maxDist = dist
                                targetChar = bot
                                targetPart = part
                            end
                        end
                    end
                end
            end
        end
    end
    
    SelectedTargetChar = targetChar
    SelectedTargetPart = targetPart
end

local function getPotentialTargets()
    local targets = {}
    local char = LocalPlayer.Character
    
    if getgenv().FluxxSettings.EspPlayers then
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and player.Character then
                local tChar = player.Character
                if tChar:FindFirstChildOfClass("Humanoid") and tChar:FindFirstChildOfClass("Humanoid").Health > 0 then
                    table.insert(targets, {Char = tChar, IsBot = false})
                end
            end
        end
    end
    
    if getgenv().FluxxSettings.EspBots then
        for _, bot in ipairs(CachedBots) do
            if bot.Parent then
                table.insert(targets, {Char = bot, IsBot = true})
            end
        end
    end
    return targets
end

-- ==========================================
-- [ METATABLE BYPASS ]
-- ==========================================
local oldIndex
local oldNewIndex

pcall(function()
    oldIndex = hookmetamethod(game, "__index", function(self, index)
        if not checkcaller() and Running then
            local idxLower = tostring(index):lower()
            
            if getgenv().FluxxSettings.SilentAim and SelectedTargetChar and SelectedTargetPart then
                if index == "Hit" then
                    return SelectedTargetPart.CFrame
                elseif index == "Target" then
                    return SelectedTargetPart
                end
            end
            
            if getgenv().FluxxSettings.NoReload then
                if idxLower == "reloadtime" or idxLower == "reloadspeed" or idxLower == "reloadduration" or idxLower == "reloaddelay" or idxLower == "reload" or idxLower == "firerate" or idxLower == "cooldown" then
                    return 0
                elseif idxLower == "reloading" or idxLower == "isreloading" then
                    return false
                end
            end
        end
        return oldIndex(self, index)
    end)
    
    oldNewIndex = hookmetamethod(game, "__newindex", function(self, index, value)
        if not checkcaller() and Running then
            local idxLower = tostring(index):lower()
            if getgenv().FluxxSettings.NoReload then
                if idxLower == "reloadtime" or idxLower == "reloadspeed" or idxLower == "reloadduration" or idxLower == "reloaddelay" or idxLower == "reload" or idxLower == "firerate" or idxLower == "cooldown" then
                    value = 0
                elseif idxLower == "reloading" or idxLower == "isreloading" then
                    value = false
                end
            end
        end
        return oldNewIndex(self, index, value)
    end)
end)

-- ГЛУБОКИЙ ХАК ДЛЯ ПЕРЕХВАТА ОРУЖЕЙНЫХ МОДУЛЕЙ ONE TAP (Через сборщик мусора движка)
task.spawn(function()
    while Running do
        task.wait(0.3)
        if getgenv().FluxxSettings.NoReload and getgc then
            pcall(function()
                for _, v in pairs(getgc(true)) do
                    if typeof(v) == "table" then
                        -- Ищем структуры данных оружия в One Tap
                        if v.FireRate or v.Cooldown or v.ReloadTime or v.ShootDelay then
                            rawset(v, "FireRate", 0.01)
                            rawset(v, "Cooldown", 0)
                            rawset(v, "ReloadTime", 0)
                            rawset(v, "ShootDelay", 0)
                            if v.MaxAmmo or v.ClipSize then
                                rawset(v, "Ammo", v.MaxAmmo or 99)
                                rawset(v, "CurrentAmmo", v.MaxAmmo or 99)
                            end
                        end
                    end
                end
            end)
        end
    end
end)

-- Сканирование объектов интерфейса и патронов в инвентаре
task.spawn(function()
    while Running do
        task.wait(0.1)
        if getgenv().FluxxSettings.NoReload then
            pcall(function()
                local char = LocalPlayer.Character
                local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
                local items = {}
                
                if char then
                    for _, v in ipairs(char:GetChildren()) do
                        if v:IsA("Tool") then table.insert(items, v) end
                    end
                end
                if backpack then
                    for _, v in ipairs(backpack:GetChildren()) do
                        if v:IsA("Tool") then table.insert(items, v) end
                    end
                end
                
                for _, tool in ipairs(items) do
                    -- Обнуление атрибутов задержки
                    for attrName, _ in pairs(tool:GetAttributes()) do
                        local al = attrName:lower()
                        if al:find("reload") or al:find("delay") or al:find("cooldown") or al:find("rate") then
                            tool:SetAttribute(attrName, 0)
                        end
                    end

                    -- Прямой сброс Value-объектов
                    for _, val in ipairs(tool:GetDescendants()) do
                        if val:IsA("ValueBase") then
                            local nameLower = val.Name:lower()
                            if nameLower:find("reload") or nameLower:find("delay") or nameLower:find("cooldown") then
                                if val:IsA("BoolValue") then val.Value = false else val.Value = 0 end
                            elseif nameLower == "ammo" or nameLower == "currentammo" or nameLower == "clip" then
                                val.Value = 999
                            end
                        end
                    end
                end
                
                -- Визуальный хак полоски задержки на экране (белый прогресс-бар)
                local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
                if playerGui then
                    for _, gui in ipairs(playerGui:GetDescendants()) do
                        if gui:IsA("Frame") and (gui.Name:lower():find("reload") or gui.Name:lower():find("cooldown") or gui.Name:lower():find("progress")) then
                            if gui.Size.X.Scale > 0 then
                                gui.Size = UDim2.new(0, 0, gui.Size.Y.Scale, gui.Size.Y.Offset)
                            end
                        end
                    end
                end
            end)
        end
    end
end)

-- FastCast Hooks (Bullet Tracer Trigger)
local FastCastRedux
local oldFire
pcall(function()
    FastCastRedux = require(game:GetService("ReplicatedStorage").Common.Components.FastCastRedux)
    oldFire = FastCastRedux.Fire
    
    FastCastRedux.Fire = function(self, origin, direction, velocity, behavior)
        local finalDestination = origin + direction
        
        if getgenv().FluxxSettings.SilentAim and SelectedTargetChar and SelectedTargetPart then
            local targetPos = SelectedTargetPart.Position
            direction = (targetPos - origin).Unit * direction.Magnitude
            if typeof(velocity) == "Vector3" then
                velocity = (targetPos - origin).Unit * velocity.Magnitude
            end
            finalDestination = targetPos
        end
        
        task.spawn(function()
            createBulletTracer(origin, finalDestination)
        end)
        
        return oldFire(self, origin, direction, velocity, behavior)
    end
end)

-- Высокоскоростной AutoFire
local isClicking = false
task.spawn(function()
    while Running do
        task.wait()
        if getgenv().FluxxSettings.SilentAim and getgenv().FluxxSettings.AutoFire then
            if SelectedTargetChar and SelectedTargetPart then
                if not isClicking then
                    isClicking = true
                    if mouse1press then mouse1press() end
                end
            else
                if isClicking then
                    isClicking = false
                    if mouse1release then mouse1release() end
                end
            end
        else
            if isClicking then
                isClicking = false
                if mouse1release then mouse1release() end
            end
        end
    end
end)

-- ==========================================
-- [ ESP SYSTEM ]
-- ==========================================
local function createEsp(playerModel, isBot)
    if not Running then return end
    if espObjects[playerModel] then return end

    local highlight = Instance.new("Highlight")
    highlight.Name = "Fluxx_ESP"
    highlight.FillColor = getgenv().FluxxSettings.EspColor
    highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
    highlight.FillTransparency = 1 - getgenv().FluxxSettings.EspAlpha
    highlight.Adornee = playerModel
    highlight.Parent = playerModel

    local root = playerModel:WaitForChild("HumanoidRootPart", 5)
    local head = playerModel:WaitForChild("Head", 5)
    if not root or not head then return end

    local boxArray = {}
    if Drawing then
        local box = Drawing.new("Square")
        box.Visible = false
        box.Color = getgenv().FluxxSettings.EspColor
        box.Thickness = 1
        box.Filled = false
        boxArray.Box = box
    end

    local attachment0 = Instance.new("Attachment")
    attachment0.Name = "Fluxx_Attachment"
    attachment0.Parent = root

    local tracerBeam = Instance.new("Beam")
    tracerBeam.Name = "Fluxx_Tracer"
    tracerBeam.Texture = ""
    tracerBeam.Color = ColorSequence.new(getgenv().FluxxSettings.EspColor)
    tracerBeam.Width0 = 0.02
    tracerBeam.Width1 = 0.02
    tracerBeam.FaceCamera = true
    tracerBeam.Attachment0 = attachment0
    tracerBeam.Parent = root

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "Fluxx_Billboard"
    billboard.Size = UDim2.new(0, 150, 0, 40)
    billboard.StudsOffset = Vector3.new(0, 3, 0)
    billboard.AlwaysOnTop = true
    billboard.Adornee = head
    
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.TextStrokeTransparency = 0
    label.Font = Enum.Font.SourceSansBold
    label.TextSize = 13
    label.Text = isBot and "[BOT] " .. playerModel.Name or playerModel.Name
    label.Parent = billboard
    billboard.Parent = head

    espObjects[playerModel] = {
        Highlight = highlight,
        Tracer = tracerBeam,
        Billboard = billboard,
        Label = label,
        Root = root,
        BoxDraw = boxArray,
        IsBot = isBot   }
end

local function removeEsp(playerModel)
    if espObjects[playerModel] then
        pcall(function()
            if espObjects[playerModel].Highlight then espObjects[playerModel].Highlight:Destroy() end
            if espObjects[playerModel].Tracer then espObjects[playerModel].Tracer:Destroy() end
            if espObjects[playerModel].Billboard then espObjects[playerModel].Billboard:Destroy() end
            if espObjects[playerModel].BoxDraw and espObjects[playerModel].BoxDraw.Box then
                espObjects[playerModel].BoxDraw.Box.Visible = false
                espObjects[playerModel].BoxDraw.Box:Destroy()
            end
        end)
        espObjects[playerModel] = nil
    end
end

RunService.RenderStepped:Connect(function()
    if not Running then return end
    
    updateFovCircle()
    updateNearestTarget()
    
    local localRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not localRoot then return end
    
    local currentTargets = getPotentialTargets()
    local targetSet = {}
    
    for _, data in ipairs(currentTargets) do
        targetSet[data.Char] = true
        if not espObjects[data.Char] then
            createEsp(data.Char, data.IsBot)
        end
    end
    
    for model, _ in pairs(espObjects) do
        if not targetSet[model] or not model.Parent then
            removeEsp(model)
        end
    end
    
    for model, data in pairs(espObjects) do
        if data.Root and localRoot then
            local distance = math.floor((localRoot.Position - data.Root.Position).Magnitude)
            local isVisible = getgenv().FluxxSettings.EspEnabled and (distance <= getgenv().FluxxSettings.EspMaxDistance)
            
            data.Highlight.Enabled = isVisible and getgenv().FluxxSettings.EspHighlights
            data.Highlight.FillColor = getgenv().FluxxSettings.EspColor
            data.Highlight.FillTransparency = 1 - getgenv().FluxxSettings.EspAlpha
            
            data.Tracer.Enabled = isVisible and getgenv().FluxxSettings.EspTracers
            data.Tracer.Color = ColorSequence.new(getgenv().FluxxSettings.EspColor)
            if localRoot:FindFirstChild("Fluxx_MyAttachment") then
                data.Tracer.Attachment1 = localRoot.Fluxx_MyAttachment
            else
                local myAtt = Instance.new("Attachment")
                myAtt.Name = "Fluxx_MyAttachment"
                myAtt.Position = Vector3.new(0, -3, 0)
                myAtt.Parent = localRoot
                data.Tracer.Attachment1 = myAtt
            end
            
            data.Billboard.Enabled = isVisible and getgenv().FluxxSettings.EspNames
            local nameTag = data.IsBot and "[BOT] " .. model.Name or model.Name
            data.Label.Text = string.format("%s\n[%d studs]", nameTag, distance)
            data.Label.TextColor3 = getgenv().FluxxSettings.EspColor

            if data.BoxDraw and data.BoxDraw.Box then
                local box = data.BoxDraw.Box
                local head = model:FindFirstChild("Head")
                if head and isVisible and getgenv().FluxxSettings.EspBoxes then
                    local headPos, headOnScreen = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 0.5, 0))
                    local legPos, legOnScreen = Camera:WorldToViewportPoint(data.Root.Position - Vector3.new(0, 3, 0))
                    
                    if headOnScreen and legOnScreen then
                        local height = math.abs(headPos.Y - legPos.Y)
                        local width = height / 1.5
                        box.Size = Vector2.new(width, height)
                        box.Position = Vector2.new(headPos.X - width / 2, headPos.Y)
                        box.Color = getgenv().FluxxSettings.EspColor
                        box.Visible = true
                    else
                        box.Visible = false
                    end
                else
                    box.Visible = false
                end
            else
                if data.BoxDraw and data.BoxDraw.Box then data.BoxDraw.Box.Visible = false end
            end
        end
    end
end)

-- ==========================================
-- [ VISUALS (Lighting, Xray) ]
-- ==========================================
local function updateTime()
    Lighting.TimeOfDay = string.format("%02d:00:00", getgenv().FluxxSettings.TimeOfDay)
end

local function toggleXray(state)
    for _, part in ipairs(workspace:GetDescendants()) do
        if part:IsA("BasePart") and not part:IsDescendantOf(LocalPlayer.Character) and not part.Parent:FindFirstChildOfClass("Humanoid") then
            if state then
                if not originalMaterials[part] then
                    originalMaterials[part] = { Transparency = part.Transparency, Material = part.Material }
                end
                part.Transparency = getgenv().FluxxSettings.XrayTransparency
                part.Material = getgenv().FluxxSettings.XrayMaterial
            else
                if originalMaterials[part] then
                    part.Transparency = originalMaterials[part].Transparency
                    part.Material = originalMaterials[part].Material
                end
            end
        end
    end
end

-- ==========================================
-- [ GUI CREATION & INTERFACE ]
-- ==========================================
local NullLib = loadstring(game:HttpGetAsync("https://raw.githubusercontent.com/ginzuss/nullui/refs/heads/main/NullUI.lua"))()

local Window = NullLib:CreateWindow({
    Name = "Fluxx",
    Title = "Fluxx Private",
    Subtitle = "Made by Fluxx",
    BadgeText = "v1.5.9",
    Icon = "https://i.postimg.cc/QxPqrLGq/image-Photoroom.png",
    ToggleKey = Enum.KeyCode.LeftControl,
    ConfigFolder = "FluxxConfigs",
    ConfigName = "DefaultConfig",
    TabPosition = "Bottom",
    ShowTabTitle = false,
    WelcomeNotification = false
})

local MainGuiFrame = Window.Frame or nil
if MainGuiFrame then
    local Stroke = Instance.new("UIStroke")
    Stroke.Color = Color3.fromRGB(255, 90, 90)
    Stroke.Thickness = 1.5
    Stroke.Parent = MainGuiFrame

    local MainCorner = Instance.new("UICorner")
    MainCorner.CornerRadius = UDim.new(0, 10)
    MainCorner.Parent = MainGuiFrame
end

local MainTab = Window:CreateTab({ Name = "Main", Icon = "house", Description = "Bypassed Physics & Weapon Mods" })
local VisualsTab = Window:CreateTab({ Name = "Visuals", Icon = "eye", Description = "ESP, Tracers & Environment" })
local ConfigTab = Window:CreateTab({ Name = "Configs", Icon = "settings-2", Description = "Profile & Keybinds" })

-- Movement Section
local MovementSection = MainTab:CreateSection({ Title = "Movement (CFrame Glide)", Side = "Left" })
MovementSection:AddSlider({
    Text = "Custom Speed", Flag = "WalkSpeed", Min = 16, Max = 120, Default = 16,
    Callback = function(value) getgenv().FluxxSettings.WalkSpeed = value end
})
MovementSection:AddSlider({
    Text = "Custom Jump Power", Flag = "JumpPower", Min = 50, Max = 200, Default = 50,
    Callback = function(value) getgenv().FluxxSettings.JumpPower = value end
})

-- Weapon Modifications Section (One Tap FireRate Fix)
local WeaponSection = MainTab:CreateSection({ Title = "Weapon Enhancements", Side = "Left" })
WeaponSection:AddToggle({
    Text = "No Reload & Rapid Fire", Flag = "NoReload", Default = false,
    Callback = function(state) getgenv().FluxxSettings.NoReload = state end
})

-- Combat Section (Adjustable Aim System)
local CombatSection = MainTab:CreateSection({ Title = "Combat Engine", Side = "Right" })
local SilentAimToggle = CombatSection:AddToggle({
    Text = "Enable Silent Aim", Flag = "SilentAim", Default = false,
    Callback = function(state) getgenv().FluxxSettings.SilentAim = state end
})
CombatSection:AddToggle({
    Text = "Wall Check (Visible only)", Flag = "WallCheck", Default = false,
    Callback = function(state) getgenv().FluxxSettings.WallCheck = state end
})
local AutoFireToggle = CombatSection:AddToggle({
    Text = "Auto Fire", Flag = "AutoFire", Default = false,
    Callback = function(state) getgenv().FluxxSettings.AutoFire = state end
})
CombatSection:AddSlider({
    Text = "Aim FOV Radius", Flag = "FovRadius", Min = 10, Max = 600, Default = 180,
    Callback = function(value) getgenv().FluxxSettings.FovRadius = value end
})
CombatSection:AddToggle({
    Text = "Show FOV Circle", Flag = "ShowFov", Default = false,
    Callback = function(state) getgenv().FluxxSettings.ShowFov = state end
})

-- ESP Configuration Tabs
local EspSection = VisualsTab:CreateSection({ Title = "ESP Toggles & Filters", Side = "Left" })
local EspToggle = EspSection:AddToggle({
    Text = "Global ESP", Flag = "EspEnabled", Default = false,
    Callback = function(state) getgenv().FluxxSettings.EspEnabled = state end
})
EspSection:AddToggle({ Text = "Target Players", Flag = "EspPlayers", Default = false, Callback = function(state) getgenv().FluxxSettings.EspPlayers = state end })
EspSection:AddToggle({ Text = "Target Bots & NPCs", Flag = "EspBots", Default = false, Callback = function(state) getgenv().FluxxSettings.EspBots = state end })
EspSection:AddToggle({ Text = "Show 2D Boxes", Flag = "EspBoxes", Default = false, Callback = function(state) getgenv().FluxxSettings.EspBoxes = state end })
EspSection:AddToggle({ Text = "Show Highlights (Chams)", Flag = "EspHighlights", Default = false, Callback = function(state) getgenv().FluxxSettings.EspHighlights = state end })
EspSection:AddToggle({ Text = "Show Tracers (Lines)", Flag = "EspTracers", Default = false, Callback = function(state) getgenv().FluxxSettings.EspTracers = state end })
EspSection:AddToggle({ Text = "Show Names & Distance", Flag = "EspNames", Default = false, Callback = function(state) getgenv().FluxxSettings.EspNames = state end })
EspSection:AddSlider({
    Text = "Max Distance", Flag = "EspMaxDistance", Min = 50, Max = 5000, Default = 1000,
    Callback = function(value) getgenv().FluxxSettings.EspMaxDistance = value end
})

-- Bullet Tracers Section
local BulletTracersSection = VisualsTab:CreateSection({ Title = "Bullet Tracers", Side = "Right" })
BulletTracersSection:AddToggle({
    Text = "Enable Bullet Tracers", Flag = "BulletTracers", Default = false,
    Callback = function(state) getgenv().FluxxSettings.BulletTracers = state end
})
BulletTracersSection:AddSlider({
    Text = "Duration (Sec)", Flag = "TracerDuration", Min = 1, Max = 30, Default = 4,
    Callback = function(value) getgenv().FluxxSettings.TracerDuration = value / 10 end
})
BulletTracersSection:AddColorPicker({
    Text = "Tracer Color", Flag = "TracerColor", DefaultColor = Color3.fromRGB(255, 90, 90), DefaultAlpha = 1,
    Callback = function(color, _) 
        getgenv().FluxxSettings.TracerColor = color 
    end
})

-- Environment Controls
local WorldSection = VisualsTab:CreateSection({ Title = "World Settings", Side = "Right" })
local XrayToggle = WorldSection:AddToggle({
    Text = "Enable X-Ray", Flag = "XrayEnabled", Default = false,
    Callback = function(state) getgenv().FluxxSettings.XrayEnabled = state toggleXray(state) end
})
WorldSection:AddSlider({
    Text = "X-Ray Transparency", Flag = "XrayTrans", Min = 1, Max = 10, Default = 7,
    Callback = function(value) 
        getgenv().FluxxSettings.XrayTransparency = value / 10 
        if getgenv().FluxxSettings.XrayEnabled then toggleXray(true) end
    end
})
WorldSection:AddDropdown({
    Text = "X-Ray Shader Material", Flag = "XrayMat", Values = {"Glass", "Neon", "ForceField", "SmoothPlastic"}, Default = "Glass",
    Callback = function(value)
        getgenv().FluxxSettings.XrayMaterial = Enum.Material[value]
        if getgenv().FluxxSettings.XrayEnabled then toggleXray(true) end
    end
})
WorldSection:AddSlider({   Text = "Time of Day (Hours)", Flag = "TimeOfDay", Min = 0, Max = 24, Default = 12,
    Callback = function(value) getgenv().FluxxSettings.TimeOfDay = value updateTime() end
})
WorldSection:AddColorPicker({
    Text = "ESP Colors", Flag = "EspColor", DefaultColor = Color3.fromRGB(255, 90, 90), DefaultAlpha = 0.85,
    Callback = function(color, alpha) 
        getgenv().FluxxSettings.EspColor = color 
        getgenv().FluxxSettings.EspAlpha = alpha 
    end
})

-- Profile & Hotkeys Manager
local ConfigSection = ConfigTab:CreateSection({ Title = "Configs Manager", Side = "Left" })
local BindsSection = ConfigTab:CreateSection({ Title = "Hotkeys & Binds", Side = "Right" })

BindsSection:AddKeybind({
    Text = "Toggle Silent Aim", Flag = "Bind_SilentAim", DefaultKey = Enum.KeyCode.Unknown, Mode = "Toggle",
    Callback = function() 
        local state = not getgenv().FluxxSettings.SilentAim
        SilentAimToggle:Set(state)
    end
})
BindsSection:AddKeybind({
    Text = "Toggle Auto Fire", Flag = "Bind_AutoFire", DefaultKey = Enum.KeyCode.Unknown, Mode = "Toggle",
    Callback = function() 
        local state = not getgenv().FluxxSettings.AutoFire
        AutoFireToggle:Set(state)
    end
})
BindsSection:AddKeybind({
    Text = "Toggle Global ESP", Flag = "Bind_ESP", DefaultKey = Enum.KeyCode.Unknown, Mode = "Toggle",
    Callback = function() 
        local state = not getgenv().FluxxSettings.EspEnabled
        EspToggle:Set(state)
    end
})
BindsSection:AddKeybind({
    Text = "Toggle X-Ray", Flag = "Bind_Xray", DefaultKey = Enum.KeyCode.Unknown, Mode = "Toggle",
    Callback = function() 
        local state = not getgenv().FluxxSettings.XrayEnabled
        XrayToggle:Set(state)
    end
})

local DestructSection = ConfigTab:CreateSection({ Title = "Danger Zone", Side = "Left" })
DestructSection:AddButton({
    Text = "Self Destruct", Icon = "trash-2",
    Callback = function()
        Running = false
        FovCircle.Visible = false
        FovCircle:Destroy()
        toggleXray(false)
        for model, _ in pairs(espObjects) do removeEsp(model) end
        Window:Destroy()
    end
})

ConfigSection:AddKeybind({
    Text = "Toggle UI Key", Flag = "UIToggleKeybind", DefaultKey = Enum.KeyCode.LeftControl, Mode = "Toggle",
    Callback = function(_, bindKey) if bindKey and bindKey ~= Enum.KeyCode.Unknown then Window.ToggleKey = bindKey end end
})

local ConfigNameBox = ConfigSection:AddTextbox({
    Placeholder = "Config name...", Flag = "ConfigNameInput", Default = Window.ConfigName or "DefaultConfig",
    Callback = function(text) local name = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "") if name ~= "" then Window.ConfigName = name end end
})

local function getCurrentConfigName()
    local typed = tostring(ConfigNameBox:Get() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if typed ~= "" then Window.ConfigName = typed end
    return Window.ConfigName
end

ConfigSection:AddButton({ Text = "Save Config", Icon = "save", Callback = function() Window:SaveConfig(getCurrentConfigName()) end })
ConfigSection:AddButton({ Text = "Load Config", Icon = "download", Callback = function() Window:LoadConfig(getCurrentConfigName()) end })

local function getConfigValues()
    local configs = Window:RefreshConfigs()
    if #configs == 0 then configs = {"None"} end
    return configs
end

local ConfigList = ConfigSection:AddDropdown({
    Text = "Config List", Flag = "ConfigList", Values = getConfigValues(), Default = Window.ConfigName or getConfigValues()[1],
    Callback = function(value) if tostring(value) == "None" then return end Window.ConfigName = tostring(value) ConfigNameBox:Set(Window.ConfigName, true) end
})

ConfigSection:AddButton({ Text = "Refresh Configs", Icon = "rotate-cw", Callback = function() ConfigList:SetValues(getConfigValues(), true) end })