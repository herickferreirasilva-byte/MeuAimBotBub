-- Grok Aimbot + ESP + Movement para Delta Executor
-- Funcionalidades: Aimbot suave (só inimigos, visível, FOV, head/body), ESP (box, nome+HP, barra), WalkSpeed, SuperJump, Fly (WASD), Noclip
-- Detecta times automaticamente (só mira inimigos se o jogo tiver teams)
-- GUI arrastável no canto superior esquerdo

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")
local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer
local Mouse = LocalPlayer:GetMouse()

-- Variáveis
local AimbotEnabled = false
local ESPEnabled = false
local WalkSpeedEnabled = false
local SuperJumpEnabled = false
local FlyEnabled = false
local NoclipEnabled = false
local TargetPart = "Head"  -- "Head" ou "HumanoidRootPart" (Body)
local FOVSize = 120
local Prediction = true
local TeamCheck = true  -- Auto-detect

-- Drawing para ESP e FOV
local ESP = {}
local fovCircle = Drawing.new("Circle")
fovCircle.NumSides = 100
fovCircle.Thickness = 2
fovCircle.Radius = FOVSize
fovCircle.Color = Color3.new(1, 0, 0)
fovCircle.Transparency = 0.5
fovCircle.Filled = false
fovCircle.Visible = false

-- Conexões
local espConnection
local aimConnection
local noclipConnection
local flyConnection
local bodyVelocity, bodyAngularVelocity

-- Função para adicionar ESP
local function addESP(Player)
    if Player == LocalPlayer then return end
    local Box = Drawing.new("Square")
    Box.Color = Color3.new(0, 1, 0)
    Box.Thickness = 2
    Box.Filled = false
    Box.Transparency = 1

    local NameTag = Drawing.new("Text")
    NameTag.Size = 18
    NameTag.Center = true
    NameTag.Outline = true
    NameTag.Font = 2
    NameTag.Color = Color3.new(1, 1, 1)

    local HealthBarOutline = Drawing.new("Square")
    HealthBarOutline.Size = Vector2.new(4, 1)
    HealthBarOutline.Color = Color3.new(0, 0, 0)
    HealthBarOutline.Filled = true
    HealthBarOutline.Transparency = 0.5
    HealthBarOutline.Thickness = 1

    local HealthBar = Drawing.new("Square")
    HealthBar.Size = Vector2.new(2, 1)
    HealthBar.Color = Color3.new(0, 1, 0)
    HealthBar.Filled = true
    HealthBar.Transparency = 1
    HealthBar.Thickness = 1

    ESP[Player] = {Box = Box, NameTag = NameTag, HealthBarOutline = HealthBarOutline, HealthBar = HealthBar}
end

-- Atualizar ESP
local function updateESP()
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    fovCircle.Position = center
    fovCircle.Radius = FOVSize
    fovCircle.Visible = AimbotEnabled

    for Player, Drawings in pairs(ESP) do
        if Player.Character and Player.Character:FindFirstChild("HumanoidRootPart") and Player.Character:FindFirstChild("Humanoid") and Player.Character:FindFirstChild("Head") then
            local Character = Player.Character
            local Humanoid = Character.Humanoid
            local RootPart = Character.HumanoidRootPart
            local Head = Character.Head

            local HeadPos = Camera:WorldToViewportPoint(Head.Position + Vector3.new(0, 0.5, 0))
            local LegPos = Camera:WorldToViewportPoint(RootPart.Position - Vector3.new(0, 4, 0))
            local Width = math.abs(HeadPos.X - LegPos.X) / 2
            local Height = math.abs(HeadPos.Y - LegPos.Y)

            -- Box
            Drawings.Box.Size = Vector2.new(Width * 2.2, Height)
            Drawings.Box.Position = Vector2.new(HeadPos.X - Width * 1.1, LegPos.Y)
            Drawings.Box.Visible = true

            -- Nome + HP
            Drawings.NameTag.Text = Player.Name .. " [" .. math.floor(Humanoid.Health) .. "/" .. Humanoid.MaxHealth .. "]"
            Drawings.NameTag.Position = Vector2.new(HeadPos.X, HeadPos.Y - 25)
            Drawings.NameTag.Visible = true

            -- Barra de vida
            local HealthPercent = Humanoid.Health / Humanoid.MaxHealth
            Drawings.HealthBarOutline.Position = Vector2.new(HeadPos.X + Width * 1.15, LegPos.Y - 3)
            Drawings.HealthBarOutline.Size = Vector2.new(4, Height + 6)
            Drawings.HealthBarOutline.Visible = true

            Drawings.HealthBar.Position = Vector2.new(HeadPos.X + Width * 1.17, LegPos.Y + 3 + (1 - HealthPercent) * Height)
            Drawings.HealthBar.Size = Vector2.new(2, HealthPercent * Height)
            Drawings.HealthBar.Color = Color3.fromHSV(0.3 + (1 - HealthPercent) * 0.3, 1, 1)
            Drawings.HealthBar.Visible = true
        else
            Drawings.Box.Visible = false
            Drawings.NameTag.Visible = false
            Drawings.HealthBarOutline.Visible = false
            Drawings.HealthBar.Visible = false
        end
    end
end

-- Get closest enemy
local function getClosestEnemy()
    local closest, closestDist = nil, FOVSize
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

    for _, Player in pairs(Players:GetPlayers()) do
        if Player ~= LocalPlayer and Player.Character and Player.Character:FindFirstChild(TargetPart) and Player.Character:FindFirstChild("Humanoid") then
            local Character = Player.Character
            local Humanoid = Character.Humanoid
            if Humanoid.Health <= 0 then continue end

            -- Team check
            if LocalPlayer.Team and Player.Team and LocalPlayer.Team == Player.Team then continue end

            local Part = Character[TargetPart]
            local RootPart = Character.HumanoidRootPart

            local ScreenPos, OnScreen = Camera:WorldToViewportPoint(Part.Position)
            if OnScreen then
                local Dist = (Vector2.new(ScreenPos.X, ScreenPos.Y) - center).Magnitude
                if Dist < closestDist then
                    -- Raycast para visibilidade
                    local Origin = Camera.CFrame.Position
                    local Direction = (Part.Position - Origin)
                    local RaycastParams = RaycastParams.new()
                    RaycastParams.FilterType = Enum.RaycastFilterType.Blacklist
                    RaycastParams.FilterDescendantsInstances = {LocalPlayer.Character}
                    local RaycastResult = Workspace:Raycast(Origin, Direction, RaycastParams)

                    local Visible = true
                    if RaycastResult then
                        Visible = RaycastResult.Instance:IsDescendantOf(Character)
                    end

                    if Visible then
                        closest = Part
                        closestDist = Dist
                    end
                end
            end
        end
    end
    return closest
end

-- GUI
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "GrokAimbot"
ScreenGui.Parent = CoreGui
ScreenGui.ResetOnSpawn = false

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 280, 0, 450)
MainFrame.Position = UDim2.new(0, 20, 0, 20)
MainFrame.BackgroundColor3 = Color3.new(0.1, 0.1, 0.1)
MainFrame.BorderSizePixel = 0
MainFrame.Parent = ScreenGui

local UICorner = Instance.new("UICorner")
UICorner.CornerRadius = UDim.new(0, 12)
UICorner.Parent = MainFrame

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, 0, 0, 50)
Title.BackgroundTransparency = 1
Title.Text = "🎯 Grok Aimbot + ESP"
Title.TextColor3 = Color3.new(1, 1, 1)
Title.TextScaled = true
Title.Font = Enum.Font.GothamBold
Title.Parent = MainFrame

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 30, 0, 30)
CloseBtn.Position = UDim2.new(1, -40, 0, 10)
CloseBtn.BackgroundColor3 = Color3.new(0.8, 0.2, 0.2)
CloseBtn.Text = "✕"
CloseBtn.TextColor3 = Color3.new(1,1,1)
CloseBtn.TextScaled = true
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.Parent = MainFrame

local CloseCorner = Instance.new("UICorner")
CloseCorner.CornerRadius = UDim.new(0, 6)
CloseCorner.Parent = CloseBtn

local ScrollFrame = Instance.new("ScrollingFrame")
ScrollFrame.Size = UDim2.new(1, -10, 1, -70)
ScrollFrame.Position = UDim2.new(0, 5, 0, 55)
ScrollFrame.BackgroundTransparency = 1
ScrollFrame.ScrollBarThickness = 6
ScrollFrame.ScrollBarImageColor3 = Color3.new(0.5, 0.5, 0.5)
ScrollFrame.Parent = MainFrame

local UIListLayout = Instance.new("UIListLayout")
UIListLayout.Padding = UDim.new(0, 8)
UIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
UIListLayout.Parent = ScrollFrame

-- Função para criar toggle button
local LayoutOrder = 0
local function createToggle(name, varName)
    LayoutOrder = LayoutOrder + 1
    local Btn = Instance.new("TextButton")
    Btn.Name = varName
    Btn.Size = UDim2.new(1, -10, 0, 45)
    Btn.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
    Btn.Text = name .. ": OFF"
    Btn.TextColor3 = Color3.new(1,1,1)
    Btn.TextScaled = true
    Btn.Font = Enum.Font.Gotham
    Btn.LayoutOrder = LayoutOrder
    Btn.Parent = ScrollFrame

    local BtnCorner = Instance.new("UICorner")
    BtnCorner.CornerRadius = UDim.new(0, 8)
    BtnCorner.Parent = Btn

    local function updateBtn()
        local enabled = _G[varName] or false
        Btn.Text = name .. ": " .. (enabled and "ON" or "OFF")
        Btn.BackgroundColor3 = enabled and Color3.new(0, 0.8, 0) or Color3.new(0.3, 0.3, 0.3)
    end

    Btn.MouseButton1Click:Connect(function()
        _G[varName] = not (_G[varName] or false)
        updateBtn()
        if varName == "FlyEnabled" then handleFly() end
        if varName == "NoclipEnabled" then handleNoclip() end
    end)
    updateBtn()
    return Btn
end

-- Toggles
createToggle("Aimbot", "AimbotEnabled")
createToggle("ESP", "ESPEnabled")
createToggle("WalkSpeed (50)", "WalkSpeedEnabled")
createToggle("SuperJump (200)", "SuperJumpEnabled")
createToggle("Fly (WASD)", "FlyEnabled")
createToggle("Noclip", "NoclipEnabled")

-- Aim settings
local AimSettingsFrame = Instance.new("Frame")
AimSettingsFrame.Size = UDim2.new(1, -10, 0, 80)
AimSettingsFrame.BackgroundTransparency = 1
AimSettingsFrame.LayoutOrder = LayoutOrder + 1
AimSettingsFrame.Parent = ScrollFrame

local AimTitle = Instance.new("TextLabel")
AimTitle.Size = UDim2.new(1, 0, 0, 25)
AimTitle.BackgroundTransparency = 1
AimTitle.Text = "Aim Settings:"
AimTitle.TextColor3 = Color3.new(0.8, 0.8, 1)
AimTitle.TextScaled = true
AimTitle.Font = Enum.Font.GothamBold
AimTitle.Parent = AimSettingsFrame

local HeadBtn = Instance.new("TextButton")
HeadBtn.Size = UDim2.new(0.48, 0, 0.5, -5)
HeadBtn.Position = UDim2.new(0, 0, 0.3, 0)
HeadBtn.BackgroundColor3 = Color3.new(0, 0.8, 0)
HeadBtn.Text = "Head"
HeadBtn.TextColor3 = Color3.new(1,1,1)
HeadBtn.TextScaled = true
HeadBtn.Font = Enum.Font.Gotham
HeadBtn.Parent = AimSettingsFrame

local HeadCorner = Instance.new("UICorner")
HeadCorner.CornerRadius = UDim.new(0, 6)
HeadCorner.Parent = HeadBtn

local BodyBtn = Instance.new("TextButton")
BodyBtn.Size = UDim2.new(0.48, 0, 0.5, -5)
BodyBtn.Position = UDim2.new(0.52, 0, 0.3, 0)
BodyBtn.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
BodyBtn.Text = "Body"
BodyBtn.TextColor3 = Color3.new(1,1,1)
BodyBtn.TextScaled = true
BodyBtn.Font = Enum.Font.Gotham
BodyBtn.Parent = AimSettingsFrame

local BodyCorner = Instance.new("UICorner")
BodyCorner.CornerRadius = UDim.new(0, 6)
BodyCorner.Parent = BodyBtn

HeadBtn.MouseButton1Click:Connect(function()
    TargetPart = "Head"
    HeadBtn.BackgroundColor3 = Color3.new(0, 0.8, 0)
    BodyBtn.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
end)

BodyBtn.MouseButton1Click:Connect(function()
    TargetPart = "HumanoidRootPart"
    HeadBtn.BackgroundColor3 = Color3.new(0.3, 0.3, 0.3)
    BodyBtn.BackgroundColor3 = Color3.new(0, 0.8, 0)
end)

-- FOV
LayoutOrder = LayoutOrder + 1
local FOVFrame = Instance.new("Frame")
FOVFrame.Size = UDim2.new(1, -10, 0, 50)
FOVFrame.BackgroundTransparency = 1
FOVFrame.LayoutOrder = LayoutOrder
FOVFrame.Parent = ScrollFrame

local FOVLabel = Instance.new("TextLabel")
FOVLabel.Size = UDim2.new(0.4, 0, 1, 0)
FOVLabel.BackgroundTransparency = 1
FOVLabel.Text = "FOV:"
FOVLabel.TextColor3 = Color3.new(1,1,1)
FOVLabel.TextScaled = true
FOVLabel.Font = Enum.Font.Gotham
FOVLabel.Parent = FOVFrame

local FOVInput = Instance.new("TextBox")
FOVInput.Size = UDim2.new(0.6, 0, 1, 0)
FOVInput.Position = UDim2.new(0.4, 0, 0, 0)
FOVInput.BackgroundColor3 = Color3.new(0.2, 0.2, 0.2)
FOVInput.Text = tostring(FOVSize)
FOVInput.TextColor3 = Color3.new(1,1,1)
FOVInput.TextScaled = true
FOVInput.Font = Enum.Font.Gotham
FOVInput.Parent = FOVFrame

local FOVCorner = Instance.new("UICorner")
FOVCorner.CornerRadius = UDim.new(0, 6)
FOVCorner.Parent = FOVInput

FOVInput.FocusLost:Connect(function()
    local Num = tonumber(FOVInput.Text)
    if Num then
        FOVSize = math.clamp(Num, 20, 500)
    end
    FOVInput.Text = tostring(FOVSize)
end)

ScrollFrame.CanvasSize = UDim2.new(0, 0, 0, LayoutOrder * 55)

-- Drag GUI
local dragging, dragStart, startPos
MainFrame.InputBegan:Connect(function(Input)
    if Input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = Input.Position
        startPos = MainFrame.Position
    end
end)

UserInputService.InputChanged:Connect(function(Input)
    if dragging and Input.UserInputType == Enum.UserInputType.MouseMovement then
        local Delta = Input.Position - dragStart
        MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + Delta.X, startPos.Y.Scale, startPos.Y.Offset + Delta.Y)
    end
end)

UserInputService.InputEnded:Connect(function(Input)
    if Input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end)

CloseBtn.MouseButton1Click:Connect(function()
    ScreenGui:Destroy()
end)

-- Aimbot e ESP loops
espConnection = RunService.RenderStepped:Connect(updateESP)

local function toggleAimbot()
    AimbotEnabled = _G.AimbotEnabled or false
    if AimbotEnabled then
        aimConnection = RunService.Heartbeat:Connect(function()
            local Target = getClosestEnemy()
            if Target then
                local RootPart = Target.Parent.HumanoidRootPart
                local TargetPos = Target.Position
                if Prediction then
                    TargetPos = TargetPos + RootPart.AssemblyLinearVelocity * 0.13
                end
                local TargetCFrame = CFrame.lookAt(Camera.CFrame.Position, TargetPos)
                Camera.CFrame = Camera.CFrame:Lerp(TargetCFrame, 0.2)
            end
        end)
    else
        if aimConnection then
            aimConnection:Disconnect()
            aimConnection = nil
        end
    end
end

-- Movement handlers
local function handleWalkSpeed()
    WalkSpeedEnabled = _G.WalkSpeedEnabled or false
    if LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Humanoid") then
        LocalPlayer.Character.Humanoid.WalkSpeed = WalkSpeedEnabled and 50 or 16
    end
end

local function handleSuperJump()
    SuperJumpEnabled = _G.SuperJumpEnabled or false
    if LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Humanoid") then
        LocalPlayer.Character.Humanoid.JumpPower = SuperJumpEnabled and 200 or 50
    end
end

local function handleNoclip()
    NoclipEnabled = _G.NoclipEnabled or false
    if NoclipEnabled then
        if not noclipConnection then
            noclipConnection = RunService.Stepped:Connect(function()
                if LocalPlayer.Character then
                    for _, Part in pairs(LocalPlayer.Character:GetChildren()) do
                        if Part:IsA("BasePart") then
                            Part.CanCollide = false
                        end
                    end
                end
            end)
        end
    else
        if noclipConnection then
            noclipConnection:Disconnect()
            noclipConnection = nil
        end
    end
end

local function handleFly()
    FlyEnabled = _G.FlyEnabled or false
    if FlyEnabled then
        if LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") and not flyConnection then
            local RootPart = LocalPlayer.Character.HumanoidRootPart
            bodyVelocity = Instance.new("BodyVelocity")
            bodyVelocity.MaxForce = Vector3.new(4000, 4000, 4000)
            bodyVelocity.Velocity = Vector3.new(0, 0, 0)
            bodyVelocity.Parent = RootPart

            bodyAngularVelocity = Instance.new("BodyAngularVelocity")
            bodyAngularVelocity.MaxTorque = Vector3.new(4000, 4000, 4000)
            bodyAngularVelocity.AngularVelocity = Vector3.new(0, 0, 0)
            bodyAngularVelocity.Parent = RootPart

            flyConnection = RunService.Heartbeat:Connect(function()
                if not FlyEnabled or not LocalPlayer.Character or not LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then return end
                local RootPart = LocalPlayer.Character.HumanoidRootPart
                local Cam = Camera
                local Vel = Vector3.new(0, 0, 0)

                if UserInputService:IsKeyDown(Enum.KeyCode.W) then Vel = Vel + Cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then Vel = Vel - Cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then Vel = Vel - Cam.CFrame.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then Vel = Vel + Cam.CFrame.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.Space) then Vel = Vel + Vector3.new(0, 1, 0) end
                if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then Vel = Vel - Vector3.new(0, 1, 0) end

                bodyVelocity.Velocity = Vel * 50
            end)
        end
    else
        if bodyVelocity then bodyVelocity:Destroy() bodyVelocity = nil end
        if bodyAngularVelocity then bodyAngularVelocity:Destroy() bodyAngularVelocity = nil end
        if flyConnection then flyConnection:Disconnect() flyConnection = nil end
    end
end

-- Auto-update toggles (para aimbot/esp)
spawn(function()
    while true do
        wait(0.1)
        toggleAimbot()
        if ESPEnabled ~= (_G.ESPEnabled or false) then ESPEnabled = _G.ESPEnabled or false end
    end
end)

-- Character respawn handler
local function onCharacterAdded(Char)
    local Humanoid = Char:WaitForChild("Humanoid")
    local RootPart = Char:WaitForChild("HumanoidRootPart")

    -- WalkSpeed
    Humanoid:GetPropertyChangedSignal("WalkSpeed"):Connect(handleWalkSpeed)
    handleWalkSpeed()

    -- SuperJump
    Humanoid:GetPropertyChangedSignal("JumpPower"):Connect(handleSuperJump)
    handleSuperJump()

    -- Fly recreate if enabled
    handleFly()
end

LocalPlayer.CharacterAdded:Connect(onCharacterAdded)
if LocalPlayer.Character then onCharacterAdded(LocalPlayer.Character) end

-- Init ESP
for _, Player in pairs(Players:GetPlayers()) do
    addESP(Player)
end
Players.PlayerAdded:Connect(addESP)
Players.PlayerRemoving:Connect(function(Player)
    if ESP[Player] then
        for _, Drawing in pairs(ESP[Player]) do
            Drawing:Remove()
        end
        ESP[Player] = nil
    end
end)

-- Noclip always check
handleNoclip()

print("🚀 Grok Aimbot carregado! Abra a GUI no canto da tela. Delta compatível 100%!")

-- Controles extras: Fly usa WASD + Shift/Espaço
