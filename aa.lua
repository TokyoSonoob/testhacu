--[[
    ARCEUS FLY - V3 LOCAL MONSTER GUARD

    Install this single LocalScript in:
      StarterPlayer > StarterPlayerScripts

    Controls:
      W / A / S / D : Fly horizontally relative to camera direction
      Space         : Ascend
      LeftControl   : Descend
      + / -         : Change flight speed
      FLY button    : Toggle flight
      INVISIBLE     : Hide your character on THIS CLIENT only
      MONSTER GUARD : Detect named/tagged Monster or Zombie models within 3m
      Header button : Collapse / expand the GUI

    Local-only limitations:
      - Monster detection, highlights and warnings are visible only to you.
      - This script cannot stop a server-controlled Monster AI or prevent
        server-authoritative damage/death.
      - Monster identification uses names, attributes, CollectionService tags
        and ancestor folder names. Edit MONSTER_NAME_KEYWORDS below if needed.
      - 3 metres is treated as approximately 10.7 Roblox studs.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
if not player then
    return
end

local playerGui = player:WaitForChild("PlayerGui")

-- Remove an older copy before creating the new interface.
local previousGui = playerGui:FindFirstChild("ArceusFlyGui")
if previousGui then
    previousGui:Destroy()
end

--// THEME --------------------------------------------------------------------
local COLORS = {
    panel = Color3.fromRGB(15, 16, 27),
    panelTop = Color3.fromRGB(23, 23, 40),
    panelInner = Color3.fromRGB(27, 27, 44),
    purple = Color3.fromRGB(151, 96, 255),
    purpleDark = Color3.fromRGB(91, 55, 171),
    text = Color3.fromRGB(245, 243, 255),
    muted = Color3.fromRGB(160, 157, 180),
    green = Color3.fromRGB(75, 210, 145),
    red = Color3.fromRGB(242, 102, 123),
    button = Color3.fromRGB(38, 37, 57),
}

local gui = Instance.new("ScreenGui")
gui.Name = "ArceusFlyGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 50
gui.Parent = playerGui

local frame = Instance.new("Frame")
frame.Name = "MainFrame"
frame.Active = true
frame.BackgroundColor3 = COLORS.panel
frame.BorderSizePixel = 0
frame.Position = UDim2.new(0.08, 0, 0.36, 0)
frame.Size = UDim2.fromOffset(306, 280)
frame.ClipsDescendants = true
frame.Parent = gui

local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 13)
frameCorner.Parent = frame

local frameStroke = Instance.new("UIStroke")
frameStroke.Color = COLORS.purpleDark
frameStroke.Thickness = 1.5
frameStroke.Transparency = 0.12
frameStroke.Parent = frame

local topBar = Instance.new("Frame")
topBar.Name = "TopBar"
topBar.Active = true
topBar.BackgroundColor3 = COLORS.panelTop
topBar.BorderSizePixel = 0
topBar.Size = UDim2.new(1, 0, 0, 43)
topBar.Parent = frame

local topCorner = Instance.new("UICorner")
topCorner.CornerRadius = UDim.new(0, 13)
topCorner.Parent = topBar

local title = Instance.new("TextLabel")
title.Name = "Title"
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(14, 5)
title.Size = UDim2.fromOffset(160, 19)
title.Font = Enum.Font.GothamBold
title.Text = "ARCEUS FLY"
title.TextColor3 = COLORS.text
title.TextSize = 15
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = topBar

local subtitle = Instance.new("TextLabel")
subtitle.Name = "Subtitle"
subtitle.BackgroundTransparency = 1
subtitle.Position = UDim2.fromOffset(15, 24)
subtitle.Size = UDim2.fromOffset(170, 13)
subtitle.Font = Enum.Font.GothamMedium
subtitle.Text = "FLIGHT  /  LOCAL MONSTER GUARD"
subtitle.TextColor3 = COLORS.muted
subtitle.TextSize = 8
subtitle.TextXAlignment = Enum.TextXAlignment.Left
subtitle.Parent = topBar

local collapseButton = Instance.new("TextButton")
collapseButton.Name = "Collapse"
collapseButton.Position = UDim2.new(1, -39, 0, 7)
collapseButton.Size = UDim2.fromOffset(28, 28)
collapseButton.BackgroundColor3 = COLORS.button
collapseButton.BorderSizePixel = 0
collapseButton.Font = Enum.Font.GothamBold
collapseButton.Text = "−"
collapseButton.TextColor3 = COLORS.text
collapseButton.TextSize = 18
collapseButton.AutoButtonColor = true
collapseButton.Parent = topBar
local collapseCorner = Instance.new("UICorner")
collapseCorner.CornerRadius = UDim.new(0, 8)
collapseCorner.Parent = collapseButton

local body = Instance.new("Frame")
body.Name = "Body"
body.BackgroundTransparency = 1
body.Position = UDim2.fromOffset(0, 43)
body.Size = UDim2.new(1, 0, 1, -43)
body.Parent = frame

local function addCorner(object, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius or 9)
    corner.Parent = object
    return corner
end

local function addStroke(object, color, transparency)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color or COLORS.purple
    stroke.Thickness = 1
    stroke.Transparency = transparency or 0.45
    stroke.Parent = object
    return stroke
end

local function makeButton(name, text, position, size, background)
    local button = Instance.new("TextButton")
    button.Name = name
    button.Position = position
    button.Size = size
    button.BackgroundColor3 = background or COLORS.button
    button.BorderSizePixel = 0
    button.AutoButtonColor = true
    button.Font = Enum.Font.GothamBold
    button.Text = text
    button.TextColor3 = COLORS.text
    button.TextSize = 12
    button.TextWrapped = true
    button.Parent = body
    addCorner(button, 9)
    addStroke(button, COLORS.purple, 0.62)
    return button
end

local flyButton = makeButton(
    "FlyToggle", "✦  FLY OFF",
    UDim2.fromOffset(13, 12), UDim2.fromOffset(135, 43), COLORS.button
)

local invisibleButton = makeButton(
    "InvisibleToggle", "◉  INVISIBLE OFF",
    UDim2.fromOffset(158, 12), UDim2.fromOffset(135, 43), COLORS.button
)

local speedCaption = Instance.new("TextLabel")
speedCaption.Name = "SpeedCaption"
speedCaption.BackgroundTransparency = 1
speedCaption.Position = UDim2.fromOffset(15, 72)
speedCaption.Size = UDim2.fromOffset(62, 34)
speedCaption.Font = Enum.Font.GothamBold
speedCaption.Text = "SPEED"
speedCaption.TextColor3 = COLORS.muted
speedCaption.TextSize = 10
speedCaption.TextXAlignment = Enum.TextXAlignment.Left
speedCaption.Parent = body

local minusButton = makeButton(
    "Minus", "−", UDim2.fromOffset(81, 68), UDim2.fromOffset(39, 38), COLORS.button
)
minusButton.TextSize = 20

local speedLabel = Instance.new("TextLabel")
speedLabel.Name = "Speed"
speedLabel.Position = UDim2.fromOffset(128, 68)
speedLabel.Size = UDim2.fromOffset(49, 38)
speedLabel.BackgroundColor3 = COLORS.panelInner
speedLabel.BorderSizePixel = 0
speedLabel.Font = Enum.Font.GothamBold
speedLabel.TextColor3 = COLORS.text
speedLabel.TextSize = 15
speedLabel.Text = "1"
speedLabel.Parent = body
addCorner(speedLabel, 9)
addStroke(speedLabel, COLORS.purple, 0.55)

local plusButton = makeButton(
    "Plus", "+", UDim2.fromOffset(185, 68), UDim2.fromOffset(39, 38), COLORS.button
)
plusButton.TextSize = 20

local speedUnit = Instance.new("TextLabel")
speedUnit.BackgroundTransparency = 1
speedUnit.Position = UDim2.fromOffset(232, 68)
speedUnit.Size = UDim2.fromOffset(58, 38)
speedUnit.Font = Enum.Font.GothamMedium
speedUnit.Text = "LEVEL"
speedUnit.TextColor3 = COLORS.muted
speedUnit.TextSize = 9
speedUnit.Parent = body

local monsterButton = makeButton(
    "MonsterGuardToggle", "MONSTER GUARD  •  ON",
    UDim2.fromOffset(13, 115), UDim2.fromOffset(280, 34), COLORS.button
)

local monsterStatus = Instance.new("TextLabel")
monsterStatus.Name = "MonsterStatus"
monsterStatus.BackgroundColor3 = COLORS.panelInner
monsterStatus.BorderSizePixel = 0
monsterStatus.Position = UDim2.fromOffset(13, 157)
monsterStatus.Size = UDim2.fromOffset(280, 36)
monsterStatus.Font = Enum.Font.GothamBold
monsterStatus.Text = "SCANNING FOR MONSTERS WITHIN 3M"
monsterStatus.TextColor3 = COLORS.muted
monsterStatus.TextSize = 9
monsterStatus.TextWrapped = true
monsterStatus.Parent = body
addCorner(monsterStatus, 8)


local hint = Instance.new("TextLabel")
hint.Name = "Hint"
hint.BackgroundColor3 = COLORS.panelInner
hint.BorderSizePixel = 0
hint.Position = UDim2.fromOffset(13, 203)
hint.Size = UDim2.fromOffset(280, 20)
hint.Font = Enum.Font.GothamMedium
hint.Text = "WASD MOVE  •  SPACE UP  •  CTRL DOWN"
hint.TextColor3 = COLORS.muted
hint.TextSize = 8
hint.Parent = body
addCorner(hint, 8)

local function setHint(text, color)
    hint.Text = text
    hint.TextColor3 = color or COLORS.muted
end

--// COLLAPSE / EXPAND --------------------------------------------------------
local expanded = true
local expandedSize = UDim2.fromOffset(306, 280)
local collapsedSize = UDim2.fromOffset(306, 43)
local collapseTween

collapseButton.Activated:Connect(function()
    expanded = not expanded
    if collapseTween then
        collapseTween:Cancel()
    end

    if expanded then
        body.Visible = true
        collapseButton.Text = "−"
        collapseTween = TweenService:Create(
            frame,
            TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Size = expandedSize}
        )
        collapseTween:Play()
    else
        collapseButton.Text = "+"
        collapseTween = TweenService:Create(
            frame,
            TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Size = collapsedSize}
        )
        collapseTween:Play()
        collapseTween.Completed:Once(function()
            if not expanded and body.Parent then
                body.Visible = false
            end
        end)
    end
end)

--// DRAG WINDOW --------------------------------------------------------------
local dragging = false
local dragInput = nil
local dragStart = nil
local startPosition = nil

topBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPosition = frame.Position

        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

topBar.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        dragInput = input
    end
end)

local dragConnection = UserInputService.InputChanged:Connect(function(input)
    if dragging and dragInput and input == dragInput and dragStart and startPosition then
        local delta = input.Position - dragStart
        frame.Position = UDim2.new(
            startPosition.X.Scale,
            startPosition.X.Offset + delta.X,
            startPosition.Y.Scale,
            startPosition.Y.Offset + delta.Y
        )
    end
end)

--// FLIGHT CONTROLLER (V3) ---------------------------------------------------
local MIN_SPEED_LEVEL = 1
local MAX_SPEED_LEVEL = 10
local speedLevel = 1

local currentCharacter = nil
local currentHumanoid = nil
local currentRoot = nil
local diedConnection = nil
local keyState = {}

local flight = {
    active = false,
    humanoid = nil,
    root = nil,
    originalPlatformStand = nil,
    originalAutoRotate = nil,
    originalWalkSpeed = nil,
    originalJumpPower = nil,
    originalJumpHeight = nil,
    attachment = nil,
    linearVelocity = nil,
    alignOrientation = nil,
    heartbeatConnection = nil,
}

local function getFlightSpeed()
    return 16 + ((speedLevel - 1) * 8)
end

local function updateSpeedLabel()
    speedLabel.Text = tostring(speedLevel)
end

local function updateFlyButton()
    if flight.active then
        flyButton.Text = "✦  FLY ON"
        flyButton.BackgroundColor3 = Color3.fromRGB(37, 78, 67)
        flyButton.TextColor3 = COLORS.green
    else
        flyButton.Text = "✦  FLY OFF"
        flyButton.BackgroundColor3 = COLORS.button
        flyButton.TextColor3 = COLORS.text
    end
end

local function clearKeyState()
    table.clear(keyState)
end

local function stopFlight()
    local oldHumanoid = flight.humanoid
    local oldPlatformStand = flight.originalPlatformStand
    local oldAutoRotate = flight.originalAutoRotate
    local oldWalkSpeed = flight.originalWalkSpeed
    local oldJumpPower = flight.originalJumpPower
    local oldJumpHeight = flight.originalJumpHeight

    flight.active = false

    if flight.heartbeatConnection then
        flight.heartbeatConnection:Disconnect()
        flight.heartbeatConnection = nil
    end

    if flight.linearVelocity then
        flight.linearVelocity:Destroy()
        flight.linearVelocity = nil
    end

    if flight.alignOrientation then
        flight.alignOrientation:Destroy()
        flight.alignOrientation = nil
    end

    if flight.attachment then
        flight.attachment:Destroy()
        flight.attachment = nil
    end

    flight.root = nil
    flight.humanoid = nil
    flight.originalPlatformStand = nil
    flight.originalAutoRotate = nil
    flight.originalWalkSpeed = nil
    flight.originalJumpPower = nil
    flight.originalJumpHeight = nil
    clearKeyState()

    if oldHumanoid and oldHumanoid.Parent then
        if oldPlatformStand ~= nil then
            oldHumanoid.PlatformStand = oldPlatformStand
        end
        if oldAutoRotate ~= nil then
            oldHumanoid.AutoRotate = oldAutoRotate
        end
        if oldWalkSpeed ~= nil then
            oldHumanoid.WalkSpeed = oldWalkSpeed
        end
        if oldJumpPower ~= nil then
            oldHumanoid.JumpPower = oldJumpPower
        end
        if oldJumpHeight ~= nil then
            oldHumanoid.JumpHeight = oldJumpHeight
        end

        if oldHumanoid.Health > 0 and oldPlatformStand == false then
            oldHumanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
    end

    updateFlyButton()
end

local function getMovementDirection(camera)
    local direction = Vector3.zero

    -- Flatten the camera vectors: looking up/down will not tilt the avatar
    -- or change forward movement into a dive.
    local lookVector = camera.CFrame.LookVector
    local flatLook = Vector3.new(lookVector.X, 0, lookVector.Z)

    if flatLook.Magnitude < 0.001 then
        local rootLook = currentRoot and currentRoot.CFrame.LookVector or Vector3.new(0, 0, -1)
        flatLook = Vector3.new(rootLook.X, 0, rootLook.Z)
    end

    if flatLook.Magnitude < 0.001 then
        flatLook = Vector3.new(0, 0, -1)
    else
        flatLook = flatLook.Unit
    end

    local rightVector = camera.CFrame.RightVector
    local flatRight = Vector3.new(rightVector.X, 0, rightVector.Z)
    if flatRight.Magnitude < 0.001 then
        flatRight = Vector3.new(flatLook.Z, 0, -flatLook.X)
    else
        flatRight = flatRight.Unit
    end

    if keyState[Enum.KeyCode.W] then
        direction += flatLook
    end
    if keyState[Enum.KeyCode.S] then
        direction -= flatLook
    end
    if keyState[Enum.KeyCode.D] then
        direction += flatRight
    end
    if keyState[Enum.KeyCode.A] then
        direction -= flatRight
    end
    if keyState[Enum.KeyCode.Space] then
        direction += Vector3.yAxis
    end
    if keyState[Enum.KeyCode.LeftControl] then
        direction -= Vector3.yAxis
    end

    if direction.Magnitude > 1 then
        direction = direction.Unit
    end

    return direction
end

local function startFlight()
    if flight.active then
        return true
    end

    local character = currentCharacter
    local humanoid = currentHumanoid
    local root = currentRoot

    if not character or not character.Parent
        or not humanoid or not humanoid.Parent
        or not root or not root.Parent
        or humanoid.Health <= 0 then
        flyButton.Text = "NO CHARACTER"
        task.delay(1, updateFlyButton)
        return false
    end

    stopFlight()

    local attachment = Instance.new("Attachment")
    attachment.Name = "ArceusFlyAttachment"
    attachment.Parent = root

    local linearVelocity = Instance.new("LinearVelocity")
    linearVelocity.Name = "ArceusFlyVelocity"
    linearVelocity.Attachment0 = attachment
    linearVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
    linearVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
    linearVelocity.VectorVelocity = Vector3.zero
    linearVelocity.ForceLimitsEnabled = false
    linearVelocity.Parent = root

    local alignOrientation = Instance.new("AlignOrientation")
    alignOrientation.Name = "ArceusFlyOrientation"
    alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
    alignOrientation.Attachment0 = attachment
    alignOrientation.Responsiveness = 20
    alignOrientation.MaxTorque = 1000000
    alignOrientation.RigidityEnabled = false
    alignOrientation.CFrame = root.CFrame.Rotation
    alignOrientation.Parent = root

    flight.active = true
    flight.humanoid = humanoid
    flight.root = root
    flight.originalPlatformStand = humanoid.PlatformStand
    flight.originalAutoRotate = humanoid.AutoRotate
    flight.originalWalkSpeed = humanoid.WalkSpeed
    flight.originalJumpPower = humanoid.JumpPower
    flight.originalJumpHeight = humanoid.JumpHeight
    flight.attachment = attachment
    flight.linearVelocity = linearVelocity
    flight.alignOrientation = alignOrientation

    -- Keep the avatar upright and animated instead of forcing Physics /
    -- PlatformStand, which previously made the character look like swimming.
    humanoid.PlatformStand = false
    humanoid.AutoRotate = false
    humanoid.WalkSpeed = 0
    humanoid.JumpPower = 0
    humanoid.JumpHeight = 0
    humanoid:ChangeState(Enum.HumanoidStateType.Freefall)

    flight.heartbeatConnection = RunService.Heartbeat:Connect(function()
        if not flight.active then
            return
        end

        if not humanoid.Parent or humanoid.Health <= 0 or not root.Parent then
            stopFlight()
            return
        end

        local camera = workspace.CurrentCamera
        if not camera then
            linearVelocity.VectorVelocity = Vector3.zero
            return
        end

        local direction = getMovementDirection(camera)

        -- Fallback for mobile thumbstick / gamepad, restricted to the
        -- horizontal plane so camera pitch cannot cause accidental diving.
        if direction.Magnitude == 0 and humanoid.MoveDirection.Magnitude > 0 then
            local move = humanoid.MoveDirection
            direction = Vector3.new(move.X, 0, move.Z)
        end

        if direction.Magnitude > 1 then
            direction = direction.Unit
        end

        linearVelocity.VectorVelocity = direction * getFlightSpeed()

        -- Face camera heading only; vertical travel remains Space / Ctrl.
        local look = camera.CFrame.LookVector
        local flatLook = Vector3.new(look.X, 0, look.Z)
        if flatLook.Magnitude < 0.001 then
            local rootLook = root.CFrame.LookVector
            flatLook = Vector3.new(rootLook.X, 0, rootLook.Z)
        end

        if flatLook.Magnitude > 0.001 then
            alignOrientation.CFrame = CFrame.lookAt(
                Vector3.zero,
                flatLook.Unit,
                Vector3.yAxis
            ).Rotation
        end
    end)

    updateFlyButton()
    return true
end

local function toggleFlight()
    if flight.active then
        stopFlight()
    else
        startFlight()
    end
end

--// LOCAL-ONLY INVISIBILITY --------------------------------------------------
-- LocalTransparencyModifier is client-side. Other players will still see
-- this character normally; this button does not claim server-side invisibility.
local invisible = false
local visibilityCache = {}
local visibilityDescendantAddedConnection = nil

local function applyLocalVisibilityToInstance(instance)
    if not invisible or not instance then
        return
    end

    if instance:IsA("BasePart") then
        if visibilityCache[instance] == nil then
            visibilityCache[instance] = {
                property = "LocalTransparencyModifier",
                value = instance.LocalTransparencyModifier,
            }
        end
        instance.LocalTransparencyModifier = 1
    elseif instance:IsA("Decal") or instance:IsA("Texture") then
        if visibilityCache[instance] == nil then
            visibilityCache[instance] = {
                property = "Transparency",
                value = instance.Transparency,
            }
        end
        instance.Transparency = 1
    end
end

local function restoreLocalVisibility()
    if visibilityDescendantAddedConnection then
        visibilityDescendantAddedConnection:Disconnect()
        visibilityDescendantAddedConnection = nil
    end

    for instance, saved in pairs(visibilityCache) do
        if instance and instance.Parent then
            pcall(function()
                instance[saved.property] = saved.value
            end)
        end
    end

    table.clear(visibilityCache)
end

local function applyLocalInvisibleToCharacter()
    if not currentCharacter or not currentCharacter.Parent then
        return
    end

    if visibilityDescendantAddedConnection then
        visibilityDescendantAddedConnection:Disconnect()
        visibilityDescendantAddedConnection = nil
    end

    for _, descendant in ipairs(currentCharacter:GetDescendants()) do
        applyLocalVisibilityToInstance(descendant)
    end

    visibilityDescendantAddedConnection = currentCharacter.DescendantAdded:Connect(function(descendant)
        task.defer(applyLocalVisibilityToInstance, descendant)
    end)
end

local function updateInvisibleButton()
    if invisible then
        invisibleButton.Text = "◉  INVISIBLE ON"
        invisibleButton.TextColor3 = COLORS.green
        invisibleButton.BackgroundColor3 = Color3.fromRGB(37, 78, 67)
    else
        invisibleButton.Text = "◉  INVISIBLE OFF"
        invisibleButton.TextColor3 = COLORS.text
        invisibleButton.BackgroundColor3 = COLORS.button
    end
end

local function setLocalInvisible(enabled)
    invisible = enabled == true

    if invisible then
        applyLocalInvisibleToCharacter()
    else
        restoreLocalVisibility()
    end

    updateInvisibleButton()
end

invisibleButton.Activated:Connect(function()
    setLocalInvisible(not invisible)
end)

--// LOCAL MONSTER / ZOMBIE DETECTOR -----------------------------------------
-- This system only scans and highlights locally replicated NPC models.
-- It does not modify server AI, Humanoid health, damage, or authoritative CFrame.
local MONSTER_NAME_KEYWORDS = {
    "monster",
    "zombie",
    "enemy",
    "infected",
    "undead",
    "mutant",
    "ghoul",
    "creature",
    "beast",
    "hostile",
    "demon",
    "skeleton",
    "vampire",
    "alien",
    "boss",
}

local MONSTER_TAGS = {
    "Monster",
    "Zombie",
    "Enemy",
    "Hostile",
    "Infected",
}

local MONSTER_BOOLEAN_ATTRIBUTES = {
    "IsMonster",
    "IsZombie",
    "IsEnemy",
    "IsHostile",
}

local MONSTER_STRING_ATTRIBUTES = {
    "EntityType",
    "Type",
    "Faction",
}

local METERS_PER_STUD = 0.28
local MONSTER_RANGE_METERS = 3
local MONSTER_RANGE_STUDS = MONSTER_RANGE_METERS / METERS_PER_STUD
local MONSTER_SCAN_INTERVAL = 0.4

local monsterGuardEnabled = true
local trackedMonsters = {}
local monsterScanAccumulator = 0

local function matchesMonsterKeyword(value)
    if value == nil then
        return false
    end

    local text = string.lower(tostring(value))
    for _, keyword in ipairs(MONSTER_NAME_KEYWORDS) do
        if string.find(text, keyword, 1, true) then
            return true
        end
    end

    return false
end

local function isMonsterModel(model)
    if not model or not model:IsA("Model") then
        return false
    end

    if model == currentCharacter or Players:GetPlayerFromCharacter(model) then
        return false
    end

    for _, tag in ipairs(MONSTER_TAGS) do
        if CollectionService:HasTag(model, tag) then
            return true
        end
    end

    for _, attributeName in ipairs(MONSTER_BOOLEAN_ATTRIBUTES) do
        if model:GetAttribute(attributeName) == true then
            return true
        end
    end

    for _, attributeName in ipairs(MONSTER_STRING_ATTRIBUTES) do
        local attributeValue = model:GetAttribute(attributeName)
        if typeof(attributeValue) == "string" and matchesMonsterKeyword(attributeValue) then
            return true
        end
    end

    if matchesMonsterKeyword(model.Name) then
        return true
    end

    -- Also recognize custom model names stored inside folders such as
    -- Workspace.Monsters, Workspace.Zombies, or Workspace.Enemies.
    local ancestor = model.Parent
    for _ = 1, 4 do
        if not ancestor then
            break
        end

        if ancestor:IsA("Folder") and matchesMonsterKeyword(ancestor.Name) then
            return true
        end

        ancestor = ancestor.Parent
    end

    return false
end

local function getMonsterRoot(model)
    local root = model:FindFirstChild("HumanoidRootPart", true)
    if root and root:IsA("BasePart") then
        return root
    end

    if model.PrimaryPart and model.PrimaryPart:IsA("BasePart") then
        return model.PrimaryPart
    end

    return model:FindFirstChildWhichIsA("BasePart", true)
end

local function removeMonsterVisuals(model)
    local entry = trackedMonsters[model]
    if not entry then
        return
    end

    if entry.highlight then
        entry.highlight:Destroy()
    end

    if entry.billboard then
        entry.billboard:Destroy()
    end

    trackedMonsters[model] = nil
end

local function clearMonsterVisuals()
    for model in pairs(trackedMonsters) do
        removeMonsterVisuals(model)
    end
end

local function createMonsterVisuals(model, root)
    local highlight = Instance.new("Highlight")
    highlight.Name = "ArceusLocalMonsterHighlight"
    highlight.Adornee = model
    highlight.FillColor = COLORS.red
    highlight.OutlineColor = Color3.fromRGB(255, 170, 100)
    highlight.FillTransparency = 0.88
    highlight.OutlineTransparency = 0.05
    highlight.DepthMode = Enum.HighlightDepthMode.Occluded
    highlight.Parent = model

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "ArceusLocalMonsterDistance"
    billboard.Adornee = root
    billboard.Size = UDim2.fromOffset(150, 25)
    billboard.StudsOffset = Vector3.new(0, 3.2, 0)
    billboard.AlwaysOnTop = true
    billboard.LightInfluence = 0
    billboard.Parent = playerGui

    local label = Instance.new("TextLabel")
    label.Name = "DistanceLabel"
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundColor3 = Color3.fromRGB(36, 18, 27)
    label.BackgroundTransparency = 0.12
    label.BorderSizePixel = 0
    label.Font = Enum.Font.GothamBold
    label.TextColor3 = Color3.fromRGB(255, 220, 225)
    label.TextStrokeTransparency = 0.7
    label.TextSize = 10
    label.TextScaled = false
    label.TextWrapped = true
    label.Parent = billboard

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = label

    local stroke = Instance.new("UIStroke")
    stroke.Color = COLORS.red
    stroke.Thickness = 1
    stroke.Transparency = 0.2
    stroke.Parent = label

    local entry = {
        highlight = highlight,
        billboard = billboard,
        label = label,
        root = root,
    }

    trackedMonsters[model] = entry
    return entry
end

local function updateMonsterStatus(nearbyCount, nearestMeters)
    if not monsterGuardEnabled then
        monsterStatus.Text = "MONSTER GUARD OFF"
        monsterStatus.TextColor3 = COLORS.muted
        monsterStatus.BackgroundColor3 = COLORS.panelInner
        return
    end

    if nearbyCount > 0 then
        monsterStatus.Text = string.format(
            "WARNING  •  %d NEARBY  •  CLOSEST %.1fm",
            nearbyCount,
            nearestMeters or 0
        )
        monsterStatus.TextColor3 = Color3.fromRGB(255, 190, 195)
        monsterStatus.BackgroundColor3 = Color3.fromRGB(66, 27, 39)
    else
        monsterStatus.Text = "SAFE  •  NO MONSTER WITHIN 3.0m"
        monsterStatus.TextColor3 = COLORS.green
        monsterStatus.BackgroundColor3 = COLORS.panelInner
    end
end

local function updateMonsterButton()
    if monsterGuardEnabled then
        monsterButton.Text = "MONSTER GUARD  •  ON"
        monsterButton.TextColor3 = COLORS.green
        monsterButton.BackgroundColor3 = Color3.fromRGB(37, 78, 67)
    else
        monsterButton.Text = "MONSTER GUARD  •  OFF"
        monsterButton.TextColor3 = COLORS.text
        monsterButton.BackgroundColor3 = COLORS.button
    end
end

local function scanMonsters()
    if not monsterGuardEnabled then
        clearMonsterVisuals()
        updateMonsterStatus(0, nil)
        return
    end

    if not currentRoot or not currentRoot.Parent then
        clearMonsterVisuals()
        monsterStatus.Text = "WAITING FOR YOUR CHARACTER"
        monsterStatus.TextColor3 = COLORS.muted
        return
    end

    local seen = {}
    local nearbyCount = 0
    local nearestMeters = nil

    for _, instance in ipairs(workspace:GetDescendants()) do
        if instance:IsA("Model") and isMonsterModel(instance) then
            local humanoid = instance:FindFirstChildWhichIsA("Humanoid", true)
            local root = getMonsterRoot(instance)

            if root and root.Parent and (not humanoid or humanoid.Health > 0) then
                local distanceStuds = (root.Position - currentRoot.Position).Magnitude

                if distanceStuds <= MONSTER_RANGE_STUDS then
                    local distanceMeters = distanceStuds * METERS_PER_STUD
                    seen[instance] = true
                    nearbyCount += 1

                    if not nearestMeters or distanceMeters < nearestMeters then
                        nearestMeters = distanceMeters
                    end

                    local entry = trackedMonsters[instance]
                    if not entry or not entry.highlight or not entry.highlight.Parent
                        or not entry.billboard or not entry.billboard.Parent then
                        removeMonsterVisuals(instance)
                        entry = createMonsterVisuals(instance, root)
                    end

                    entry.root = root
                    entry.billboard.Adornee = root
                    entry.label.Text = string.format(
                        "%s  •  %.1fm",
                        string.sub(instance.Name, 1, 16),
                        distanceMeters
                    )
                end
            end
        end
    end

    for model in pairs(trackedMonsters) do
        if not seen[model] or not model.Parent then
            removeMonsterVisuals(model)
        end
    end

    updateMonsterStatus(nearbyCount, nearestMeters)
end

monsterButton.Activated:Connect(function()
    monsterGuardEnabled = not monsterGuardEnabled
    updateMonsterButton()

    if monsterGuardEnabled then
        scanMonsters()
    else
        clearMonsterVisuals()
        updateMonsterStatus(0, nil)
    end
end)

local monsterScanConnection = RunService.Heartbeat:Connect(function(deltaTime)
    if not monsterGuardEnabled then
        return
    end

    monsterScanAccumulator += deltaTime
    if monsterScanAccumulator >= MONSTER_SCAN_INTERVAL then
        monsterScanAccumulator = 0
        scanMonsters()
    end
end)

--// BUTTON ACTIONS -----------------------------------------------------------
plusButton.Activated:Connect(function()
    speedLevel = math.min(speedLevel + 1, MAX_SPEED_LEVEL)
    updateSpeedLabel()
end)

minusButton.Activated:Connect(function()
    speedLevel = math.max(speedLevel - 1, MIN_SPEED_LEVEL)
    updateSpeedLabel()
end)

flyButton.Activated:Connect(toggleFlight)
updateMonsterButton()
scanMonsters()

--// KEYBOARD INPUT -----------------------------------------------------------
local inputBeganConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if input.UserInputType ~= Enum.UserInputType.Keyboard then
        return
    end
    if gameProcessed or UserInputService:GetFocusedTextBox() then
        return
    end
    keyState[input.KeyCode] = true
end)

local inputEndedConnection = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Keyboard then
        keyState[input.KeyCode] = nil
    end
end)

local focusReleasedConnection = UserInputService.WindowFocusReleased:Connect(clearKeyState)

--// RESPAWN HANDLING ---------------------------------------------------------
local function setCharacter(character)
    stopFlight()
    restoreLocalVisibility()

    if diedConnection then
        diedConnection:Disconnect()
        diedConnection = nil
    end

    currentCharacter = character
    currentHumanoid = character:WaitForChild("Humanoid", 10)
    currentRoot = character:WaitForChild("HumanoidRootPart", 10)

    if not currentHumanoid or not currentRoot then
        currentHumanoid = nil
        currentRoot = nil
        return
    end

    diedConnection = currentHumanoid.Died:Connect(function()
        stopFlight()
    end)

    if invisible then
        applyLocalInvisibleToCharacter()
    end

    updateFlyButton()
end

local characterAddedConnection = player.CharacterAdded:Connect(function(character)
    task.spawn(setCharacter, character)
end)

local characterRemovingConnection = player.CharacterRemoving:Connect(function(character)
    if character == currentCharacter then
        stopFlight()
        restoreLocalVisibility()
        if diedConnection then
            diedConnection:Disconnect()
            diedConnection = nil
        end
        currentCharacter = nil
        currentHumanoid = nil
        currentRoot = nil
    end
end)

if player.Character then
    task.spawn(setCharacter, player.Character)
else
    local character = player.CharacterAdded:Wait()
    task.spawn(setCharacter, character)
end

updateSpeedLabel()
updateFlyButton()
updateInvisibleButton()

--// CLEANUP ------------------------------------------------------------------
local cleanedUp = false

local function cleanup(fromGui)
    if cleanedUp then
        return
    end
    cleanedUp = true

    stopFlight()
    restoreLocalVisibility()
    clearMonsterVisuals()

    if monsterScanConnection then
        monsterScanConnection:Disconnect()
        monsterScanConnection = nil
    end

    if diedConnection then
        diedConnection:Disconnect()
        diedConnection = nil
    end

    if visibilityDescendantAddedConnection then
        visibilityDescendantAddedConnection:Disconnect()
        visibilityDescendantAddedConnection = nil
    end

    if dragConnection then
        dragConnection:Disconnect()
    end
    if inputBeganConnection then
        inputBeganConnection:Disconnect()
    end
    if inputEndedConnection then
        inputEndedConnection:Disconnect()
    end
    if focusReleasedConnection then
        focusReleasedConnection:Disconnect()
    end
    if characterAddedConnection then
        characterAddedConnection:Disconnect()
    end
    if characterRemovingConnection then
        characterRemovingConnection:Disconnect()
    end

    if not fromGui and gui and gui.Parent then
        gui:Destroy()
    end
end

gui.Destroying:Connect(function()
    cleanup(true)
end)

script.Destroying:Connect(function()
    cleanup(false)
end)
