--[[
    ARCEUS FLY - V3 ENTITY HITBOX + VEHICLE BOOST

    Install this single LocalScript in:
      StarterPlayer > StarterPlayerScripts

    Controls:
      W / A / S / D : Fly horizontally relative to camera direction
      Space         : Ascend
      LeftControl   : Descend
      + / -         : Change flight speed
      FLY button    : Toggle flight
      INVISIBLE     : Hide your character on THIS CLIENT only
      ENTITY SCAN   : Detect NPC/Entity models within 50m, show full names,
                      distances, bounding hitboxes and a sorted list
      VEHICLE BOOST : VehicleSeat settings + local assembly velocity assist
      Header button : Collapse / expand the GUI

    Local-only limitations:
      - Entity boxes, names and distances are visible only to you.
      - Any non-player Model containing a Humanoid is detected, even when its
        name is custom. Tagged, attributed, AnimationController-based, or
        models inside common NPC/Entity folders are also recognized.
      - This cannot stop server-controlled AI or prevent server-authoritative
        damage/death.
      - Vehicle boost needs a standard VehicleSeat and client-owned vehicle
        physics. Server-owned or custom vehicle controllers may override it.
      - 1 metre is approximated as 0.28 Roblox studs.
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
frame.Position = UDim2.new(0.08, 0, 0.12, 0)
frame.Size = UDim2.fromOffset(306, 485)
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
subtitle.Text = "FLIGHT  /  ENTITY HITBOX  /  VEHICLE"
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
    "MonsterGuardToggle", "ENTITY SCANNER  •  ON",
    UDim2.fromOffset(13, 115), UDim2.fromOffset(280, 34), COLORS.button
)

local monsterStatus = Instance.new("TextLabel")
monsterStatus.Name = "MonsterStatus"
monsterStatus.BackgroundColor3 = COLORS.panelInner
monsterStatus.BorderSizePixel = 0
monsterStatus.Position = UDim2.fromOffset(13, 157)
monsterStatus.Size = UDim2.fromOffset(280, 34)
monsterStatus.Font = Enum.Font.GothamBold
monsterStatus.Text = "SCANNING NPC / ENTITY MODELS WITHIN 50M"
monsterStatus.TextColor3 = COLORS.muted
monsterStatus.TextSize = 9
monsterStatus.TextWrapped = true
monsterStatus.Parent = body
addCorner(monsterStatus, 8)


local vehicleButton = makeButton(
    "VehicleBoostToggle", "VEHICLE BOOST  •  OFF",
    UDim2.fromOffset(13, 201), UDim2.fromOffset(280, 34), COLORS.button
)

local vehicleStatus = Instance.new("TextLabel")
vehicleStatus.Name = "VehicleStatus"
vehicleStatus.BackgroundColor3 = COLORS.panelInner
vehicleStatus.BorderSizePixel = 0
vehicleStatus.Position = UDim2.fromOffset(13, 241)
vehicleStatus.Size = UDim2.fromOffset(280, 29)
vehicleStatus.Font = Enum.Font.GothamMedium
vehicleStatus.Text = "VEHICLE BOOST  •  SIT IN A VEHICLESEAT"
vehicleStatus.TextColor3 = COLORS.muted
vehicleStatus.TextSize = 9
vehicleStatus.TextWrapped = true
vehicleStatus.Parent = body
addCorner(vehicleStatus, 8)

local monsterListTitle = Instance.new("TextLabel")
monsterListTitle.Name = "MonsterListTitle"
monsterListTitle.BackgroundTransparency = 1
monsterListTitle.Position = UDim2.fromOffset(14, 277)
monsterListTitle.Size = UDim2.fromOffset(280, 17)
monsterListTitle.Font = Enum.Font.GothamBold
monsterListTitle.Text = "ENTITIES IN RANGE  •  50M"
monsterListTitle.TextColor3 = COLORS.text
monsterListTitle.TextSize = 9
monsterListTitle.TextXAlignment = Enum.TextXAlignment.Left
monsterListTitle.Parent = body

local monsterList = Instance.new("ScrollingFrame")
monsterList.Name = "MonsterList"
monsterList.Position = UDim2.fromOffset(13, 297)
monsterList.Size = UDim2.fromOffset(280, 119)
monsterList.BackgroundColor3 = COLORS.panelInner
monsterList.BorderSizePixel = 0
monsterList.ScrollBarThickness = 4
monsterList.ScrollBarImageColor3 = COLORS.purple
monsterList.ScrollingDirection = Enum.ScrollingDirection.Y
monsterList.CanvasSize = UDim2.new(0, 0, 0, 0)
monsterList.AutomaticCanvasSize = Enum.AutomaticSize.None
monsterList.ClipsDescendants = true
monsterList.Parent = body
addCorner(monsterList, 8)

local monsterListLayout = Instance.new("UIListLayout")
monsterListLayout.Name = "ListLayout"
monsterListLayout.Padding = UDim.new(0, 4)
monsterListLayout.SortOrder = Enum.SortOrder.LayoutOrder
monsterListLayout.Parent = monsterList

local monsterEmptyLabel = Instance.new("TextLabel")
monsterEmptyLabel.Name = "EmptyMessage"
monsterEmptyLabel.LayoutOrder = -1
monsterEmptyLabel.BackgroundTransparency = 1
monsterEmptyLabel.Position = UDim2.fromOffset(8, 0)
monsterEmptyLabel.Size = UDim2.new(1, -16, 0, 34)
monsterEmptyLabel.Font = Enum.Font.GothamMedium
monsterEmptyLabel.Text = "No NPC / Entity model detected within 50m"
monsterEmptyLabel.TextColor3 = COLORS.muted
monsterEmptyLabel.TextSize = 9
monsterEmptyLabel.Parent = monsterList

monsterListLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    monsterList.CanvasSize = UDim2.new(
        0, 0, 0, monsterListLayout.AbsoluteContentSize.Y + 6
    )
end)

local hint = Instance.new("TextLabel")
hint.Name = "Hint"
hint.BackgroundColor3 = COLORS.panelInner
hint.BorderSizePixel = 0
hint.Position = UDim2.fromOffset(13, 419)
hint.Size = UDim2.fromOffset(280, 20)
hint.Font = Enum.Font.GothamMedium
hint.Text = "WASD MOVE  •  SPACE UP  •  CTRL DOWN  •  + / - SPEED"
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
local expandedSize = UDim2.fromOffset(306, 485)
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

--// LOCAL VEHICLE SPEED BOOST -----------------------------------------------
local VEHICLE_BOOST_MULTIPLIER = 1.75
local VEHICLE_ACCELERATION = 90 -- studs/s^2; smooth local velocity ramp

local vehicleBoostEnabled = false
local vehicleBoostSeat = nil
local vehicleBoostRoot = nil
local vehicleOriginalValues = nil
local vehicleMonitorAccumulator = 0
local vehicleMonitorConnection = nil

local function restoreVehicleBoost()
    local oldSeat = vehicleBoostSeat
    local oldValues = vehicleOriginalValues

    if oldSeat and oldSeat.Parent and oldValues then
        pcall(function()
            oldSeat.MaxSpeed = oldValues.MaxSpeed
            oldSeat.Torque = oldValues.Torque
            oldSeat.TurnSpeed = oldValues.TurnSpeed
        end)
    end

    vehicleBoostSeat = nil
    vehicleBoostRoot = nil
    vehicleOriginalValues = nil
end

local function updateVehicleButton()
    if vehicleBoostEnabled then
        vehicleButton.Text = "VEHICLE BOOST  •  ON"
        vehicleButton.TextColor3 = COLORS.green
        vehicleButton.BackgroundColor3 = Color3.fromRGB(37, 78, 67)
    else
        vehicleButton.Text = "VEHICLE BOOST  •  OFF"
        vehicleButton.TextColor3 = COLORS.text
        vehicleButton.BackgroundColor3 = COLORS.button
    end
end

local function getVehicleThrottle(seat)
    local throttle = 0

    pcall(function()
        throttle = seat.ThrottleFloat
    end)

    if math.abs(throttle) < 0.01 then
        pcall(function()
            throttle = seat.Throttle
        end)
    end

    return math.clamp(tonumber(throttle) or 0, -1, 1)
end

local function updateVehicleBoost()
    if not vehicleBoostEnabled then
        restoreVehicleBoost()
        vehicleStatus.Text = "BOOST OFF  •  ORIGINAL SETTINGS RESTORED"
        vehicleStatus.TextColor3 = COLORS.muted
        return
    end

    local seat = currentHumanoid and currentHumanoid.SeatPart
    if not seat then
        restoreVehicleBoost()
        vehicleStatus.Text = "SIT IN A VEHICLE TO ENABLE BOOST"
        vehicleStatus.TextColor3 = COLORS.muted
        return
    end

    if not seat:IsA("VehicleSeat") then
        restoreVehicleBoost()
        vehicleStatus.Text = "NOT A STANDARD VEHICLESEAT"
        vehicleStatus.TextColor3 = COLORS.red
        return
    end

    if vehicleBoostSeat ~= seat then
        restoreVehicleBoost()

        local ok, values = pcall(function()
            return {
                MaxSpeed = seat.MaxSpeed,
                Torque = seat.Torque,
                TurnSpeed = seat.TurnSpeed,
            }
        end)

        if not ok or not values then
            vehicleStatus.Text = "CANNOT READ VEHICLE SETTINGS"
            vehicleStatus.TextColor3 = COLORS.red
            return
        end

        local root = seat.AssemblyRootPart or seat
        if not root or not root:IsA("BasePart") or root.Anchored then
            vehicleStatus.Text = "VEHICLE ROOT IS MISSING OR ANCHORED"
            vehicleStatus.TextColor3 = COLORS.red
            return
        end

        vehicleBoostSeat = seat
        vehicleBoostRoot = root
        vehicleOriginalValues = {
            MaxSpeed = values.MaxSpeed,
            Torque = values.Torque,
            TurnSpeed = values.TurnSpeed,
            BaseTargetSpeed = math.max(
                1,
                values.MaxSpeed,
                math.abs(root.AssemblyLinearVelocity:Dot(seat.CFrame.LookVector))
            ),
        }

        local settingsApplied = pcall(function()
            seat.MaxSpeed = math.max(1, values.MaxSpeed * VEHICLE_BOOST_MULTIPLIER)
            seat.Torque = math.max(1, values.Torque * VEHICLE_BOOST_MULTIPLIER)
            seat.TurnSpeed = math.max(1, values.TurnSpeed * 1.15)
        end)

        if not settingsApplied then
            restoreVehicleBoost()
            vehicleStatus.Text = "VEHICLE SETTINGS ARE NOT LOCALLY WRITABLE"
            vehicleStatus.TextColor3 = COLORS.red
            return
        end
    end

    local root = vehicleBoostRoot
    local seatRoot = seat.AssemblyRootPart or seat
    if not root or not root.Parent or root ~= seatRoot then
        vehicleBoostRoot = seatRoot
        root = seatRoot
    end

    local speed = 0
    if root and root.Parent then
        speed = root.AssemblyLinearVelocity:Dot(seat.CFrame.LookVector)
    end

    vehicleStatus.Text = string.format(
        "LOCAL BOOST  %.2fX  •  SPEED %.1f STUD/S",
        VEHICLE_BOOST_MULTIPLIER,
        math.abs(speed)
    )
    vehicleStatus.TextColor3 = COLORS.green
end

local function applyVehicleBoost(deltaTime)
    if not vehicleBoostEnabled or not vehicleBoostSeat
        or not vehicleBoostRoot or not vehicleOriginalValues then
        return
    end

    local seat = vehicleBoostSeat
    local root = vehicleBoostRoot

    if not seat.Parent or not root.Parent then
        restoreVehicleBoost()
        return
    end

    if currentHumanoid and currentHumanoid.SeatPart ~= seat then
        restoreVehicleBoost()
        return
    end

    local throttle = getVehicleThrottle(seat)
    if math.abs(throttle) < 0.01 then
        return
    end

    local forward = seat.CFrame.LookVector
    if forward.Magnitude < 0.001 then
        return
    end
    forward = forward.Unit

    local velocity = root.AssemblyLinearVelocity
    local forwardSpeed = velocity:Dot(forward)
    local direction = throttle > 0 and 1 or -1
    local targetSpeed = vehicleOriginalValues.BaseTargetSpeed * VEHICLE_BOOST_MULTIPLIER
    local targetSignedSpeed = targetSpeed * direction

    local maxStep = VEHICLE_ACCELERATION * math.max(deltaTime, 0)
    local deltaSpeed = math.clamp(
        targetSignedSpeed - forwardSpeed,
        -maxStep,
        maxStep
    )

    if math.abs(deltaSpeed) < 0.001 then
        return
    end

    -- Change only the forward/reverse velocity component. Preserve vertical
    -- velocity and lateral drift so normal vehicle physics still applies.
    local ok = pcall(function()
        root.AssemblyLinearVelocity = velocity + forward * deltaSpeed
    end)

    if not ok then
        vehicleStatus.Text = "LOCAL VEHICLE VELOCITY IS NOT WRITABLE"
        vehicleStatus.TextColor3 = COLORS.red
    end
end

vehicleButton.Activated:Connect(function()
    vehicleBoostEnabled = not vehicleBoostEnabled
    updateVehicleButton()

    if vehicleBoostEnabled then
        updateVehicleBoost()
    else
        restoreVehicleBoost()
        vehicleStatus.Text = "BOOST OFF  •  ORIGINAL SETTINGS RESTORED"
        vehicleStatus.TextColor3 = COLORS.muted
    end
end)

vehicleMonitorConnection = RunService.Heartbeat:Connect(function(deltaTime)
    if not vehicleBoostEnabled then
        return
    end

    vehicleMonitorAccumulator += deltaTime
    if vehicleMonitorAccumulator >= 0.25 then
        vehicleMonitorAccumulator = 0
        updateVehicleBoost()
    end

    applyVehicleBoost(deltaTime)
end)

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
    "monster", "zombie", "enemy", "infected", "undead", "mutant",
    "ghoul", "creature", "beast", "hostile", "demon", "skeleton",
    "vampire", "alien", "boss", "npc", "mob", "entity", "minion",
    "guard", "soldier", "bandit", "raider", "bot", "dummy",
}

local ENTITY_FOLDER_KEYWORDS = {
    "monster", "monsters", "zombie", "zombies",
    "enemy", "enemies", "infected", "undead",
    "npc", "npcs", "mob", "mobs", "entity", "entities",
    "boss", "bosses", "creature", "creatures",
}

local MONSTER_TAGS = {
    "Monster", "Zombie", "Enemy", "Hostile", "Infected",
    "NPC", "Entity", "Mob", "Boss", "Creature",
}

local MONSTER_BOOLEAN_ATTRIBUTES = {
    "IsMonster", "IsZombie", "IsEnemy", "IsHostile",
    "IsNPC", "IsEntity", "IsMob", "IsBoss",
}

local MONSTER_STRING_ATTRIBUTES = {
    "EntityType", "Type", "Faction", "NPCType", "Category", "Role",
}

local METERS_PER_STUD = 0.28
local MONSTER_RANGE_METERS = 50
local MONSTER_RANGE_STUDS = MONSTER_RANGE_METERS / METERS_PER_STUD
local MONSTER_SCAN_INTERVAL = 0.5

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

local function matchesEntityFolder(value)
    if value == nil then
        return false
    end

    local text = string.lower(tostring(value))
    for _, keyword in ipairs(ENTITY_FOLDER_KEYWORDS) do
        if text == keyword or string.find(text, keyword, 1, true) then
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

    if not model:IsDescendantOf(workspace) then
        return false
    end

    -- Broad recognition: custom-named NPCs are included when they use a
    -- Humanoid or AnimationController, even if their names say nothing
    -- about monsters, zombies, enemies, or NPCs.
    if model:FindFirstChildWhichIsA("Humanoid", true)
        or model:FindFirstChildWhichIsA("AnimationController", true) then
        return true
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

    -- Detect custom model names inside common entity/NPC containers.
    local ancestor = model.Parent
    for _ = 1, 6 do
        if not ancestor then
            break
        end

        if (ancestor:IsA("Folder") or ancestor:IsA("Model"))
            and matchesEntityFolder(ancestor.Name) then
            return true
        end

        ancestor = ancestor.Parent
    end

    return false
end

local monsterCandidates = {}
local monsterRows = {}

local function registerMonsterCandidate(instance)
    if instance and instance:IsA("Model") and isMonsterModel(instance) then
        monsterCandidates[instance] = true
    end
end

local function registerEntityFromDescendant(instance)
    if not instance then
        return
    end

    if instance:IsA("Model") then
        registerMonsterCandidate(instance)
    end

    -- Register the containing model when a Humanoid, root part, tag-bearing
    -- part, or AnimationController is inserted after the model is parented.
    local ancestor = instance:FindFirstAncestorOfClass("Model")
    if ancestor then
        registerMonsterCandidate(ancestor)
    end
end

-- Initial discovery pass. Includes custom-named NPCs using Humanoids.
for _, instance in ipairs(workspace:GetDescendants()) do
    if instance:IsA("Model") then
        registerMonsterCandidate(instance)
    end
end

local monsterCandidateAddedConnection = workspace.DescendantAdded:Connect(function(instance)
    task.defer(registerEntityFromDescendant, instance)
end)

local monsterCandidateRemovingConnection = workspace.DescendantRemoving:Connect(function(instance)
    if instance:IsA("Model") then
        monsterCandidates[instance] = nil
    end
end)

local function refreshTaggedMonsterCandidates()
    for _, tag in ipairs(MONSTER_TAGS) do
        for _, instance in ipairs(CollectionService:GetTagged(tag)) do
            registerEntityFromDescendant(instance)
        end
    end
end

local function removeMonsterRow(model)
    local row = monsterRows[model]
    if row then
        row:Destroy()
        monsterRows[model] = nil
    end
end

local function createMonsterRow(model)
    local row = Instance.new("Frame")
    row.Name = "EntityRow"
    row.Size = UDim2.new(1, -8, 0, 0)
    row.AutomaticSize = Enum.AutomaticSize.Y
    row.BackgroundColor3 = COLORS.button
    row.BorderSizePixel = 0
    row.LayoutOrder = 0
    row.Parent = monsterList
    addCorner(row, 6)

    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "EntityName"
    nameLabel.BackgroundTransparency = 1
    nameLabel.Position = UDim2.fromOffset(8, 4)
    nameLabel.Size = UDim2.new(1, -86, 0, 0)
    nameLabel.AutomaticSize = Enum.AutomaticSize.Y
    nameLabel.Font = Enum.Font.GothamMedium
    nameLabel.Text = model.Name
    nameLabel.TextColor3 = COLORS.text
    nameLabel.TextSize = 9
    nameLabel.TextXAlignment = Enum.TextXAlignment.Left
    nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
    nameLabel.Parent = row

    local distanceLabel = Instance.new("TextLabel")
    distanceLabel.Name = "Distance"
    distanceLabel.BackgroundTransparency = 1
    distanceLabel.AnchorPoint = Vector2.new(1, 0.5)
    distanceLabel.Position = UDim2.new(1, -8, 0.5, 0)
    distanceLabel.Size = UDim2.fromOffset(70, 24)
    distanceLabel.Font = Enum.Font.GothamBold
    distanceLabel.Text = "-- m"
    distanceLabel.TextColor3 = COLORS.green
    distanceLabel.TextSize = 9
    distanceLabel.TextXAlignment = Enum.TextXAlignment.Right
    distanceLabel.Parent = row

    local entry = {
        row = row,
        nameLabel = nameLabel,
        distanceLabel = distanceLabel,
    }
    monsterRows[model] = entry
    return entry
end

local function updateMonsterRows(results)
    local seen = {}

    for index, item in ipairs(results) do
        local model = item.model
        seen[model] = true

        local entry = monsterRows[model]
        if not entry or not entry.row.Parent then
            removeMonsterRow(model)
            entry = createMonsterRow(model)
        end

        entry.row.LayoutOrder = index
        entry.nameLabel.Text = model.Name
        entry.distanceLabel.Text = string.format("%.1f m", item.distanceMeters)
        entry.distanceLabel.TextColor3 =
            item.distanceMeters <= 3 and COLORS.red or COLORS.green
    end

    for model in pairs(monsterRows) do
        if not seen[model] then
            removeMonsterRow(model)
        end
    end

    monsterEmptyLabel.Visible = (#results == 0)
    monsterList.CanvasPosition = Vector2.new(
        monsterList.CanvasPosition.X,
        math.min(
            monsterList.CanvasPosition.Y,
            math.max(0, monsterList.CanvasSize.Y.Offset - monsterList.AbsoluteSize.Y)
        )
    )
end

local METERS_PER_STUD = 0.28
local MONSTER_RANGE_METERS = 50
local MONSTER_RANGE_STUDS = MONSTER_RANGE_METERS / METERS_PER_STUD
local MONSTER_SCAN_INTERVAL = 0.75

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

local monsterCandidates = {}
local monsterRows = {}

local function registerMonsterCandidate(instance)
    if instance and instance:IsA("Model") and isMonsterModel(instance) then
        monsterCandidates[instance] = true
    end
end

-- One initial discovery pass. Later scans use this registry instead of
-- repeatedly traversing the entire Workspace.
for _, instance in ipairs(workspace:GetDescendants()) do
    if instance:IsA("Model") then
        registerMonsterCandidate(instance)
    end
end

local monsterCandidateAddedConnection = workspace.DescendantAdded:Connect(function(instance)
    if instance:IsA("Model") then
        task.defer(registerMonsterCandidate, instance)
    end
end)

local monsterCandidateRemovingConnection = workspace.DescendantRemoving:Connect(function(instance)
    if instance:IsA("Model") then
        monsterCandidates[instance] = nil
    end
end)

-- Include models which were tagged after the initial discovery pass.
local function refreshTaggedMonsterCandidates()
    for _, tag in ipairs(MONSTER_TAGS) do
        for _, instance in ipairs(CollectionService:GetTagged(tag)) do
            registerMonsterCandidate(instance)
        end
    end
end

local function removeMonsterRow(model)
    local row = monsterRows[model]
    if row then
        row:Destroy()
        monsterRows[model] = nil
    end
end

local function createMonsterRow(model)
    local row = Instance.new("Frame")
    row.Name = "MonsterRow"
    row.Size = UDim2.new(1, -8, 0, 24)
    row.BackgroundColor3 = COLORS.button
    row.BorderSizePixel = 0
    row.LayoutOrder = 0
    row.Parent = monsterList
    addCorner(row, 6)

    local nameLabel = Instance.new("TextLabel")
    nameLabel.Name = "MonsterName"
    nameLabel.BackgroundTransparency = 1
    nameLabel.Position = UDim2.fromOffset(8, 0)
    nameLabel.Size = UDim2.new(1, -86, 1, 0)
    nameLabel.Font = Enum.Font.GothamMedium
    nameLabel.Text = model.Name
    nameLabel.TextColor3 = COLORS.text
    nameLabel.TextSize = 9
    nameLabel.TextXAlignment = Enum.TextXAlignment.Left
    nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
    nameLabel.Parent = row

    local distanceLabel = Instance.new("TextLabel")
    distanceLabel.Name = "Distance"
    distanceLabel.BackgroundTransparency = 1
    distanceLabel.AnchorPoint = Vector2.new(1, 0)
    distanceLabel.Position = UDim2.new(1, -8, 0, 0)
    distanceLabel.Size = UDim2.fromOffset(70, 24)
    distanceLabel.Font = Enum.Font.GothamBold
    distanceLabel.Text = "-- m"
    distanceLabel.TextColor3 = COLORS.green
    distanceLabel.TextSize = 9
    distanceLabel.TextXAlignment = Enum.TextXAlignment.Right
    distanceLabel.Parent = row

    local entry = {
        row = row,
        nameLabel = nameLabel,
        distanceLabel = distanceLabel,
    }
    monsterRows[model] = entry
    return entry
end

local function updateMonsterRows(results)
    local seen = {}

    for index, item in ipairs(results) do
        local model = item.model
        seen[model] = true

        local entry = monsterRows[model]
        if not entry or not entry.row.Parent then
            removeMonsterRow(model)
            entry = createMonsterRow(model)
        end

        entry.row.LayoutOrder = index
        entry.nameLabel.Text = model.Name
        entry.distanceLabel.Text = string.format("%.1f m", item.distanceMeters)
        entry.distanceLabel.TextColor3 =
            item.distanceMeters <= 3 and COLORS.red or COLORS.green
    end

    for model in pairs(monsterRows) do
        if not seen[model] then
            removeMonsterRow(model)
        end
    end

    monsterEmptyLabel.Visible = (#results == 0)
    monsterList.CanvasPosition = Vector2.new(
        monsterList.CanvasPosition.X,
        math.min(
            monsterList.CanvasPosition.Y,
            math.max(0, monsterList.CanvasSize.Y.Offset - monsterList.AbsoluteSize.Y)
        )
    )
end

local function getMonsterRoot(model)
    local root = model:FindFirstChild("HumanoidRootPart", true)
    if root and root:IsA("BasePart") then
        return root
    end

    if model.PrimaryPart and model.PrimaryPart:IsA("BasePart") then
        return model.PrimaryPart
    end

    local torso = model:FindFirstChild("UpperTorso", true)
        or model:FindFirstChild("Torso", true)
    if torso and torso:IsA("BasePart") then
        return torso
    end

    return model:FindFirstChildWhichIsA("BasePart", true)
end

local function removeMonsterVisuals(model)
    local entry = trackedMonsters[model]
    if not entry then
        return
    end

    if entry.box then
        entry.box:Destroy()
    end

    if entry.highlight then
        entry.highlight:Destroy()
    end

    if entry.billboard then
        entry.billboard:Destroy()
    end

    trackedMonsters[model] = nil
end

local function getModelBounds(model, root)
    local ok, boxCFrame, boxSize = pcall(function()
        return model:GetBoundingBox()
    end)

    if ok and boxCFrame and boxSize then
        return root.CFrame:ToObjectSpace(boxCFrame), boxSize
    end

    return CFrame.identity, root.Size
end

local function createMonsterVisuals(model, root)
    local highlight = Instance.new("Highlight")
    highlight.Name = "ArceusEntityHighlight"
    highlight.Adornee = model
    highlight.FillColor = COLORS.red
    highlight.OutlineColor = Color3.fromRGB(255, 170, 100)
    highlight.FillTransparency = 0.94
    highlight.OutlineTransparency = 0.05
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.Parent = model

    local boxCFrame, boxSize = getModelBounds(model, root)

    local box = Instance.new("BoxHandleAdornment")
    box.Name = "ArceusEntityHitbox"
    box.Adornee = root
    box.CFrame = boxCFrame
    box.Size = boxSize
    box.AlwaysOnTop = true
    box.ZIndex = 8
    box.Transparency = 0.35
    box.Color3 = Color3.fromRGB(255, 80, 105)
    box.Parent = root

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "ArceusEntityNameDistance"
    billboard.Adornee = root
    billboard.Size = UDim2.fromOffset(260, 38)
    billboard.StudsOffset = Vector3.new(0, 3.5, 0)
    billboard.AlwaysOnTop = true
    billboard.LightInfluence = 0
    billboard.MaxDistance = MONSTER_RANGE_STUDS + 20
    billboard.Parent = playerGui

    local label = Instance.new("TextLabel")
    label.Name = "EntityNameDistance"
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundColor3 = Color3.fromRGB(36, 18, 27)
    label.BackgroundTransparency = 0.08
    label.BorderSizePixel = 0
    label.Font = Enum.Font.GothamBold
    label.TextColor3 = Color3.fromRGB(255, 235, 238)
    label.TextStrokeTransparency = 0.7
    label.TextSize = 9
    label.TextWrapped = true
    label.TextTruncate = Enum.TextTruncate.None
    label.Parent = billboard
    addCorner(label, 6)

    local stroke = Instance.new("UIStroke")
    stroke.Color = COLORS.red
    stroke.Thickness = 1
    stroke.Transparency = 0.15
    stroke.Parent = label

    local entry = {
        box = box,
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
        monsterStatus.Text = "ENTITY SCANNER OFF"
        monsterStatus.TextColor3 = COLORS.muted
        monsterStatus.BackgroundColor3 = COLORS.panelInner
        return
    end

    if nearbyCount > 0 then
        monsterStatus.Text = string.format(
            "%d ENTITY MODEL(S) IN 50M  •  NEAREST %.1fm",
            nearbyCount,
            nearestMeters or 0
        )
        monsterStatus.TextColor3 = Color3.fromRGB(255, 190, 195)
        monsterStatus.BackgroundColor3 = Color3.fromRGB(66, 27, 39)
    else
        monsterStatus.Text = "NO NPC / ENTITY MODEL WITHIN 50M"
        monsterStatus.TextColor3 = COLORS.green
        monsterStatus.BackgroundColor3 = COLORS.panelInner
    end
end

local function updateMonsterButton()
    if monsterGuardEnabled then
        monsterButton.Text = "ENTITY SCANNER  •  ON"
        monsterButton.TextColor3 = COLORS.green
        monsterButton.BackgroundColor3 = Color3.fromRGB(37, 78, 67)
    else
        monsterButton.Text = "ENTITY SCANNER  •  OFF"
        monsterButton.TextColor3 = COLORS.text
        monsterButton.BackgroundColor3 = COLORS.button
    end
end

local function scanMonsters()
    if not monsterGuardEnabled then
        clearMonsterVisuals()
        updateMonsterRows({})
        updateMonsterStatus(0, nil)
        return
    end

    if not currentRoot or not currentRoot.Parent then
        clearMonsterVisuals()
        updateMonsterRows({})
        monsterStatus.Text = "WAITING FOR YOUR CHARACTER"
        monsterStatus.TextColor3 = COLORS.muted
        return
    end

    refreshTaggedMonsterCandidates()

    local seen = {}
    local results = {}
    local nearestMeters = nil

    for model in pairs(monsterCandidates) do
        if not model.Parent or not isMonsterModel(model) then
            monsterCandidates[model] = nil
        else
            local humanoid = model:FindFirstChildWhichIsA("Humanoid", true)
            local root = getMonsterRoot(model)
            local isAlive = not humanoid or humanoid.Health > 0

            if root and root.Parent and isAlive then
                local distanceStuds = (root.Position - currentRoot.Position).Magnitude

                if distanceStuds <= MONSTER_RANGE_STUDS then
                    local distanceMeters = distanceStuds * METERS_PER_STUD
                    seen[model] = true

                    table.insert(results, {
                        model = model,
                        root = root,
                        distanceMeters = distanceMeters,
                    })

                    if not nearestMeters or distanceMeters < nearestMeters then
                        nearestMeters = distanceMeters
                    end
                end
            end
        end
    end

    table.sort(results, function(a, b)
        return a.distanceMeters < b.distanceMeters
    end)

    -- Show a hitbox, outline, full model name and distance for every
    -- detected entity within range. The list below is also sorted nearest-first.
    for _, item in ipairs(results) do
        local model = item.model
        local root = item.root
        local entry = trackedMonsters[model]

        if not entry or not entry.box or not entry.box.Parent
            or not entry.highlight or not entry.highlight.Parent
            or not entry.billboard or not entry.billboard.Parent then
            removeMonsterVisuals(model)
            entry = createMonsterVisuals(model, root)
        end

        entry.root = root
        entry.box.Adornee = root
        entry.box.CFrame, entry.box.Size = getModelBounds(model, root)
        entry.highlight.Adornee = model
        entry.billboard.Adornee = root
        entry.label.Text = string.format(
            "%s  •  %.1f m",
            model.Name,
            item.distanceMeters
        )
    end

    for model in pairs(trackedMonsters) do
        if not seen[model] or not model.Parent then
            removeMonsterVisuals(model)
        end
    end

    updateMonsterRows(results)
    updateMonsterStatus(#results, nearestMeters)
end

monsterButton.Activated:Connect(function()
    monsterGuardEnabled = not monsterGuardEnabled
    updateMonsterButton()

    if monsterGuardEnabled then
        scanMonsters()
    else
        clearMonsterVisuals()
        updateMonsterRows({})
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
updateVehicleButton()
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
    restoreVehicleBoost()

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
        restoreVehicleBoost()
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
    restoreVehicleBoost()
    clearMonsterVisuals()
    updateMonsterRows({})

    if vehicleMonitorConnection then
        vehicleMonitorConnection:Disconnect()
        vehicleMonitorConnection = nil
    end

    if monsterCandidateAddedConnection then
        monsterCandidateAddedConnection:Disconnect()
        monsterCandidateAddedConnection = nil
    end

    if monsterCandidateRemovingConnection then
        monsterCandidateRemovingConnection:Disconnect()
        monsterCandidateRemovingConnection = nil
    end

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
