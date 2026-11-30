--[[
    ARCEUS FLY V3 - FLY + VEHICLE BOOST V4
    Single LocalScript. The interface contains only Fly and Vehicle Boost.

    Install in StarterPlayer > StarterPlayerScripts.

    Fly:
      W/A/S/D = horizontal movement relative to camera
      Space = ascend
      LeftControl = descend
      +/- buttons = flight speed level

    Vehicle Boost:
      - Detects Humanoid.SeatPart and Humanoid.Seated state continuously.
      - Shows the detected vehicle/seat name even while Boost is OFF.
      - Boost slider: 0% to 300% EXTRA speed (100% = 2x the base target).
      - Standard VehicleSeat: adjusts MaxSpeed/Torque where locally writable.
      - Client-simulated assembly: adds a smooth forward/reverse velocity assist.
      - Generic custom vehicle seats: attempts velocity assist when a vehicle-like
        model is detected and a valid unanchored assembly root is available.
      - Restores changed VehicleSeat properties on disable, dismount or respawn.

    LocalScript limitation:
      A LocalScript cannot force a server-owned vehicle or override a server
      vehicle controller that continuously resets its speed/physics. In those
      games the detection and percentage UI still work, but the server may
      reject or correct the local boost.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
if not player then
    return
end

local playerGui = player:WaitForChild("PlayerGui")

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

--// GUI ----------------------------------------------------------------------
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
frame.Position = UDim2.new(0.08, 0, 0.30, 0)
frame.Size = UDim2.fromOffset(306, 415)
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
title.Size = UDim2.fromOffset(180, 19)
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
subtitle.Size = UDim2.fromOffset(210, 13)
subtitle.Font = Enum.Font.GothamMedium
subtitle.Text = "FLIGHT  /  VEHICLE BOOST"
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
    "FlyToggle",
    "✦  FLY OFF",
    UDim2.fromOffset(13, 12),
    UDim2.fromOffset(280, 42),
    COLORS.button
)

local speedCaption = Instance.new("TextLabel")
speedCaption.Name = "SpeedCaption"
speedCaption.BackgroundTransparency = 1
speedCaption.Position = UDim2.fromOffset(15, 64)
speedCaption.Size = UDim2.fromOffset(62, 36)
speedCaption.Font = Enum.Font.GothamBold
speedCaption.Text = "FLY SPEED"
speedCaption.TextColor3 = COLORS.muted
speedCaption.TextSize = 9
speedCaption.TextXAlignment = Enum.TextXAlignment.Left
speedCaption.Parent = body

local minusButton = makeButton(
    "Minus",
    "−",
    UDim2.fromOffset(81, 62),
    UDim2.fromOffset(39, 38),
    COLORS.button
)
minusButton.TextSize = 20

local speedLabel = Instance.new("TextLabel")
speedLabel.Name = "Speed"
speedLabel.Position = UDim2.fromOffset(128, 62)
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
    "Plus",
    "+",
    UDim2.fromOffset(185, 62),
    UDim2.fromOffset(39, 38),
    COLORS.button
)
plusButton.TextSize = 20

local speedUnit = Instance.new("TextLabel")
speedUnit.BackgroundTransparency = 1
speedUnit.Position = UDim2.fromOffset(232, 62)
speedUnit.Size = UDim2.fromOffset(58, 38)
speedUnit.Font = Enum.Font.GothamMedium
speedUnit.Text = "LEVEL"
speedUnit.TextColor3 = COLORS.muted
speedUnit.TextSize = 9
speedUnit.Parent = body

local upButton = makeButton(
    "AscendButton",
    "▲  UP",
    UDim2.fromOffset(13, 105),
    UDim2.fromOffset(136, 32),
    COLORS.button
)
upButton.TextSize = 10

local downButton = makeButton(
    "DescendButton",
    "▼  DOWN",
    UDim2.fromOffset(157, 105),
    UDim2.fromOffset(136, 32),
    COLORS.button
)
downButton.TextSize = 10

local separator = Instance.new("Frame")
separator.Name = "Separator"
separator.Position = UDim2.fromOffset(13, 146)
separator.Size = UDim2.fromOffset(280, 1)
separator.BackgroundColor3 = COLORS.purpleDark
separator.BackgroundTransparency = 0.35
separator.BorderSizePixel = 0
separator.Parent = body

local vehicleTitle = Instance.new("TextLabel")
vehicleTitle.Name = "VehicleTitle"
vehicleTitle.BackgroundTransparency = 1
vehicleTitle.Position = UDim2.fromOffset(15, 154)
vehicleTitle.Size = UDim2.fromOffset(276, 17)
vehicleTitle.Font = Enum.Font.GothamBold
vehicleTitle.Text = "VEHICLE BOOST"
vehicleTitle.TextColor3 = COLORS.text
vehicleTitle.TextSize = 10
vehicleTitle.TextXAlignment = Enum.TextXAlignment.Left
vehicleTitle.Parent = body

local vehicleStatus = Instance.new("TextLabel")
vehicleStatus.Name = "VehicleStatus"
vehicleStatus.BackgroundColor3 = COLORS.panelInner
vehicleStatus.BorderSizePixel = 0
vehicleStatus.Position = UDim2.fromOffset(13, 175)
vehicleStatus.Size = UDim2.fromOffset(280, 28)
vehicleStatus.Font = Enum.Font.GothamMedium
vehicleStatus.Text = "NOT DRIVING  •  ENTER A VEHICLE"
vehicleStatus.TextColor3 = COLORS.muted
vehicleStatus.TextSize = 9
vehicleStatus.TextWrapped = true
vehicleStatus.Parent = body
addCorner(vehicleStatus, 8)

local vehicleSpeedStatus = Instance.new("TextLabel")
vehicleSpeedStatus.Name = "VehicleSpeedStatus"
vehicleSpeedStatus.BackgroundColor3 = COLORS.panelInner
vehicleSpeedStatus.BorderSizePixel = 0
vehicleSpeedStatus.Position = UDim2.fromOffset(13, 208)
vehicleSpeedStatus.Size = UDim2.fromOffset(280, 38)
vehicleSpeedStatus.Font = Enum.Font.GothamMedium
vehicleSpeedStatus.Text = "SPEED: -- studs/s  |  -- km/h\nMAX TARGET: -- studs/s  |  -- km/h"
vehicleSpeedStatus.TextColor3 = COLORS.text
vehicleSpeedStatus.TextSize = 8
vehicleSpeedStatus.TextXAlignment = Enum.TextXAlignment.Left
vehicleSpeedStatus.TextYAlignment = Enum.TextYAlignment.Center
vehicleSpeedStatus.TextWrapped = true
vehicleSpeedStatus.Parent = body
addCorner(vehicleSpeedStatus, 8)

local boostValueLabel = Instance.new("TextLabel")
boostValueLabel.Name = "BoostValue"
boostValueLabel.BackgroundTransparency = 1
boostValueLabel.Position = UDim2.fromOffset(15, 252)
boostValueLabel.Size = UDim2.fromOffset(276, 18)
boostValueLabel.Font = Enum.Font.GothamBold
boostValueLabel.Text = "BOOST POWER  +100%"
boostValueLabel.TextColor3 = COLORS.purple
boostValueLabel.TextSize = 10
boostValueLabel.TextXAlignment = Enum.TextXAlignment.Left
boostValueLabel.Parent = body

local boostTrack = Instance.new("Frame")
boostTrack.Name = "BoostSlider"
boostTrack.Active = true
boostTrack.Position = UDim2.fromOffset(17, 275)
boostTrack.Size = UDim2.fromOffset(272, 9)
boostTrack.BackgroundColor3 = Color3.fromRGB(54, 51, 75)
boostTrack.BorderSizePixel = 0
boostTrack.Parent = body
addCorner(boostTrack, 6)

local boostFill = Instance.new("Frame")
boostFill.Name = "Fill"
boostFill.Size = UDim2.new(1 / 3, 0, 1, 0)
boostFill.BackgroundColor3 = COLORS.purple
boostFill.BorderSizePixel = 0
boostFill.Parent = boostTrack
addCorner(boostFill, 6)

local boostKnob = Instance.new("Frame")
boostKnob.Name = "Knob"
boostKnob.AnchorPoint = Vector2.new(0.5, 0.5)
boostKnob.Position = UDim2.new(1 / 3, 0, 0.5, 0)
boostKnob.Size = UDim2.fromOffset(17, 17)
boostKnob.BackgroundColor3 = COLORS.text
boostKnob.BorderSizePixel = 0
boostKnob.Parent = boostTrack
addCorner(boostKnob, 9)
addStroke(boostKnob, COLORS.purple, 0.1)

local boostMinLabel = Instance.new("TextLabel")
boostMinLabel.BackgroundTransparency = 1
boostMinLabel.Position = UDim2.fromOffset(15, 287)
boostMinLabel.Size = UDim2.fromOffset(45, 13)
boostMinLabel.Font = Enum.Font.GothamMedium
boostMinLabel.Text = "0%"
boostMinLabel.TextColor3 = COLORS.muted
boostMinLabel.TextSize = 8
boostMinLabel.TextXAlignment = Enum.TextXAlignment.Left
boostMinLabel.Parent = body

local boostMaxLabel = Instance.new("TextLabel")
boostMaxLabel.BackgroundTransparency = 1
boostMaxLabel.Position = UDim2.fromOffset(245, 287)
boostMaxLabel.Size = UDim2.fromOffset(46, 13)
boostMaxLabel.Font = Enum.Font.GothamMedium
boostMaxLabel.Text = "300%"
boostMaxLabel.TextColor3 = COLORS.muted
boostMaxLabel.TextSize = 8
boostMaxLabel.TextXAlignment = Enum.TextXAlignment.Right
boostMaxLabel.Parent = body

local vehicleButton = makeButton(
    "VehicleBoostToggle",
    "VEHICLE BOOST  •  OFF",
    UDim2.fromOffset(13, 308),
    UDim2.fromOffset(280, 37),
    COLORS.button
)

local hint = Instance.new("TextLabel")
hint.Name = "Hint"
hint.BackgroundColor3 = COLORS.panelInner
hint.BorderSizePixel = 0
hint.Position = UDim2.fromOffset(13, 352)
hint.Size = UDim2.fromOffset(280, 18)
hint.Font = Enum.Font.GothamMedium
hint.Text = "WASD MOVE  •  ▲ UP / ▼ DOWN  •  +/- SPEED"
hint.TextColor3 = COLORS.muted
hint.TextSize = 8
hint.Parent = body
addCorner(hint, 8)

--// COLLAPSE / EXPAND --------------------------------------------------------
local expanded = true
local expandedSize = UDim2.fromOffset(306, 415)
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

--// FLIGHT CONTROLLER --------------------------------------------------------
local MIN_SPEED_LEVEL = 1
local MAX_SPEED_LEVEL = 10
local speedLevel = 1

local currentCharacter = nil
local currentHumanoid = nil
local currentRoot = nil
local diedConnection = nil
local seatedConnection = nil
local keyState = {}
local guiAscendHeld = false
local guiDescendHeld = false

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

local function isPressInput(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

upButton.InputBegan:Connect(function(input)
    if isPressInput(input) then
        guiAscendHeld = true
        upButton.BackgroundColor3 = COLORS.purpleDark
    end
end)

upButton.InputEnded:Connect(function(input)
    if isPressInput(input) then
        guiAscendHeld = false
        upButton.BackgroundColor3 = COLORS.button
    end
end)

downButton.InputBegan:Connect(function(input)
    if isPressInput(input) then
        guiDescendHeld = true
        downButton.BackgroundColor3 = COLORS.purpleDark
    end
end)

downButton.InputEnded:Connect(function(input)
    if isPressInput(input) then
        guiDescendHeld = false
        downButton.BackgroundColor3 = COLORS.button
    end
end)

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
    guiAscendHeld = false
    guiDescendHeld = false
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
    local lookVector = camera.CFrame.LookVector
    local flatLook = Vector3.new(lookVector.X, 0, lookVector.Z)

    if flatLook.Magnitude < 0.001 then
        local rootLook = currentRoot and currentRoot.CFrame.LookVector
            or Vector3.new(0, 0, -1)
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
    if keyState[Enum.KeyCode.Space] or guiAscendHeld then
        direction += Vector3.yAxis
    end
    if keyState[Enum.KeyCode.LeftControl] or guiDescendHeld then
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

        if direction.Magnitude == 0 and humanoid.MoveDirection.Magnitude > 0 then
            local move = humanoid.MoveDirection
            direction = Vector3.new(move.X, 0, move.Z)
        end

        if direction.Magnitude > 1 then
            direction = direction.Unit
        end

        linearVelocity.VectorVelocity = direction * getFlightSpeed()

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

--// VEHICLE DETECTION + BOOST -----------------------------------------------
local MIN_BOOST_PERCENT = 0
local MAX_BOOST_PERCENT = 300
local BOOST_STEP = 10
local boostPercent = 100
local vehicleBoostEnabled = false

local vehicleState = {
    seatPart = nil,
    controlSeat = nil,
    model = nil,
    root = nil,
    isVehicle = false,
    isCustom = false,
    original = nil,
    baseSpeed = 50,
    baseSpeedSource = "estimated",
    baseSpeedIsEstimated = true,
    lastSpeed = 0,
}

local vehicleStatusAccumulator = 0
local vehicleSettingsAccumulator = 0

local function updateBoostSliderUI()
    local ratio = boostPercent / MAX_BOOST_PERCENT
    boostFill.Size = UDim2.new(ratio, 0, 1, 0)
    boostKnob.Position = UDim2.new(ratio, 0, 0.5, 0)
    boostValueLabel.Text = string.format("BOOST POWER  +%d%%", boostPercent)
end

local function restoreVehicleProperties()
    local seat = vehicleState.controlSeat
    local original = vehicleState.original

    if seat and seat.Parent and original then
        pcall(function()
            seat.MaxSpeed = original.MaxSpeed
            seat.Torque = original.Torque
            seat.TurnSpeed = original.TurnSpeed
        end)
    end
end

local function restoreVehicleTuning()
    restoreVehicleProperties()

    vehicleState.controlSeat = nil
    vehicleState.original = nil
    vehicleState.root = nil
    vehicleState.baseSpeed = 50
    vehicleState.baseSpeedSource = "estimated"
    vehicleState.baseSpeedIsEstimated = true
    vehicleState.isVehicle = false
    vehicleState.isCustom = false
end

local function getModelName(seatPart, model)
    if model and model.Name then
        return model.Name
    end
    if seatPart and seatPart.Name then
        return seatPart.Name
    end
    return "Vehicle"
end

local function modelLooksLikeVehicle(model, seatPart)
    if not model then
        return seatPart and seatPart:IsA("VehicleSeat")
    end

    local name = string.lower(model.Name)
    local vehicleWords = {
        "car", "vehicle", "truck", "bus", "bike", "motor",
        "boat", "plane", "ship", "jeep", "kart", "buggy",
        "train", "aircraft", "scooter", "van", "รถ",
    }

    for _, word in ipairs(vehicleWords) do
        if string.find(name, word, 1, true) then
            return true
        end
    end

    if seatPart and (
        string.find(string.lower(seatPart.Name), "driver", 1, true)
        or string.find(string.lower(seatPart.Name), "pilot", 1, true)
        or string.find(string.lower(seatPart.Name), "vehicle", 1, true)
    ) then
        return true
    end

    local wheelOrEngineNames = {
        "wheel", "wheels", "engine", "chassis", "axle", "tire", "tyre",
    }

    for _, descendant in ipairs(model:GetDescendants()) do
        local descendantName = string.lower(descendant.Name)
        for _, word in ipairs(wheelOrEngineNames) do
            if string.find(descendantName, word, 1, true) then
                return true
            end
        end
    end

    local partCount = 0
    for _, descendant in ipairs(model:GetDescendants()) do
        if descendant:IsA("BasePart") then
            partCount += 1
            if partCount >= 6 then
                break
            end
        end
    end

    return partCount >= 6 and seatPart and seatPart:IsA("Seat")
end

local function readNumericVehicleSpeed(model, seatPart, controlSeat)
    if controlSeat then
        local ok, value = pcall(function()
            return controlSeat.MaxSpeed
        end)
        if ok and typeof(value) == "number" and value > 0 then
            return value, "VehicleSeat.MaxSpeed"
        end
    end

    local objects = {seatPart, model}
    for _, object in ipairs(objects) do
        if object then
            local ok, value = pcall(function()
                return object:GetAttribute("MaxSpeed")
            end)
            if ok and typeof(value) == "number" and value > 0 then
                return value, "MaxSpeed attribute"
            end
        end
    end

    if model then
        for _, descendant in ipairs(model:GetDescendants()) do
            if descendant:IsA("NumberValue") then
                local valueName = string.lower(descendant.Name)
                if (valueName == "maxspeed" or valueName == "maxvelocity"
                    or valueName == "speedlimit") and descendant.Value > 0 then
                    return descendant.Value, descendant.Name
                end
            end
        end
    end

    return nil
end

local function restoreDetectedVehicle()
    restoreVehicleTuning()
    vehicleState.seatPart = nil
    vehicleState.model = nil
    vehicleState.lastSpeed = 0
end

local function setDetectedSeat(seatPart)
    if seatPart == vehicleState.seatPart then
        return
    end

    restoreDetectedVehicle()

    if not seatPart or not seatPart.Parent then
        return
    end

    if not seatPart:IsA("Seat") and not seatPart:IsA("VehicleSeat") then
        return
    end

    vehicleState.seatPart = seatPart
    vehicleState.model = seatPart:FindFirstAncestorOfClass("Model")

    local model = vehicleState.model
    local controlSeat = nil

    if seatPart:IsA("VehicleSeat") then
        controlSeat = seatPart
    elseif model then
        controlSeat = model:FindFirstChildWhichIsA("VehicleSeat", true)
    end

    local isVehicle = controlSeat ~= nil or modelLooksLikeVehicle(model, seatPart)
    vehicleState.isVehicle = isVehicle
    vehicleState.isCustom = isVehicle and controlSeat == nil

    if not isVehicle then
        return
    end

    vehicleState.controlSeat = controlSeat

    local root = nil
    if controlSeat then
        root = controlSeat.AssemblyRootPart
    end
    if not root then
        root = seatPart.AssemblyRootPart
    end
    if not root and model then
        root = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
    end
    if not root then
        root = seatPart
    end

    vehicleState.root = root

    local baseSpeed, speedSource = readNumericVehicleSpeed(model, seatPart, controlSeat)
    local isEstimated = false

    if not baseSpeed or baseSpeed <= 0 then
        local currentSpeed = root.AssemblyLinearVelocity.Magnitude
        baseSpeed = math.max(40, currentSpeed)
        speedSource = "estimated from current vehicle speed"
        isEstimated = true
    end

    if controlSeat then
        local ok, original = pcall(function()
            return {
                MaxSpeed = controlSeat.MaxSpeed,
                Torque = controlSeat.Torque,
                TurnSpeed = controlSeat.TurnSpeed,
            }
        end)

        if ok and original then
            vehicleState.original = original
            if typeof(original.MaxSpeed) == "number" and original.MaxSpeed > 0 then
                baseSpeed = original.MaxSpeed
                speedSource = "VehicleSeat.MaxSpeed"
                isEstimated = false
            end
        end
    end

    vehicleState.baseSpeed = math.max(1, baseSpeed)
    vehicleState.baseSpeedSource = speedSource or "estimated"
    vehicleState.baseSpeedIsEstimated = isEstimated
end

local function applyVehicleSeatSettings()
    local seat = vehicleState.controlSeat
    local original = vehicleState.original

    if not vehicleBoostEnabled or boostPercent <= 0 or not seat
        or not seat.Parent or not original then
        if seat and seat.Parent and original then
            pcall(function()
                seat.MaxSpeed = original.MaxSpeed
                seat.Torque = original.Torque
                seat.TurnSpeed = original.TurnSpeed
            end)
        end
        return
    end

    local multiplier = 1 + (boostPercent / 100)

    pcall(function()
        if original.MaxSpeed > 0 then
            seat.MaxSpeed = original.MaxSpeed * multiplier
        end
        if original.Torque > 0 then
            seat.Torque = original.Torque * multiplier
        end
        if original.TurnSpeed > 0 then
            seat.TurnSpeed = original.TurnSpeed * (1 + boostPercent / 300)
        end
    end)
end

local function getVehicleThrottle()
    local controlSeat = vehicleState.controlSeat
    local throttle = 0

    if controlSeat then
        pcall(function()
            throttle = controlSeat.ThrottleFloat
        end)

        if math.abs(throttle) < 0.01 then
            pcall(function()
                throttle = controlSeat.Throttle
            end)
        end
    end

    if math.abs(throttle) < 0.01 then
        if UserInputService:IsKeyDown(Enum.KeyCode.W)
            or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
            throttle = 1
        elseif UserInputService:IsKeyDown(Enum.KeyCode.S)
            or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
            throttle = -1
        end
    end

    return math.clamp(tonumber(throttle) or 0, -1, 1)
end

local STUDS_PER_SECOND_TO_KMH = 1.008

local function updateVehicleSpeedReadout()
    local seatPart = vehicleState.seatPart
    local root = vehicleState.root

    if not seatPart or not seatPart.Parent or not vehicleState.isVehicle
        or not root or not root.Parent then
        vehicleSpeedStatus.Text = "SPEED: -- studs/s  |  -- km/h\nMAX TARGET: -- studs/s  |  -- km/h"
        vehicleSpeedStatus.TextColor3 = COLORS.muted
        return
    end

    local actualSpeed = root.AssemblyLinearVelocity.Magnitude
    local multiplier = 1 + (boostPercent / 100)
    local calculatedMax = vehicleState.baseSpeed * multiplier
    local estimatedMark = vehicleState.baseSpeedIsEstimated and "~" or ""

    vehicleState.lastSpeed = actualSpeed

    vehicleSpeedStatus.Text = string.format(
        "SPEED  %.1f st/s  |  %.1f km/h\nMAX TARGET  %s%.1f st/s  |  %.1f km/h",
        actualSpeed,
        actualSpeed * STUDS_PER_SECOND_TO_KMH,
        estimatedMark,
        calculatedMax,
        calculatedMax * STUDS_PER_SECOND_TO_KMH
    )
    vehicleSpeedStatus.TextColor3 =
        vehicleBoostEnabled and COLORS.green or COLORS.text
end

local function updateVehicleStatus()
    updateVehicleSpeedReadout()
    local seatPart = vehicleState.seatPart

    if not seatPart or not seatPart.Parent then
        if vehicleBoostEnabled then
            vehicleStatus.Text = "BOOST ON  •  WAITING FOR VEHICLE"
            vehicleStatus.TextColor3 = COLORS.purple
        else
            vehicleStatus.Text = "NOT DRIVING  •  ENTER A VEHICLE"
            vehicleStatus.TextColor3 = COLORS.muted
        end
        return
    end

    local vehicleName = getModelName(seatPart, vehicleState.model)

    if not vehicleState.isVehicle then
        vehicleStatus.Text = "SEAT DETECTED: " .. vehicleName .. "  •  NOT A VEHICLE"
        vehicleStatus.TextColor3 = COLORS.red
        return
    end

    if vehicleBoostEnabled then
        vehicleStatus.Text = string.format(
            "DRIVING: %s  •  BOOST +%d%%",
            vehicleName,
            boostPercent
        )
        vehicleStatus.TextColor3 = COLORS.green
    else
        vehicleStatus.Text = "DRIVING: " .. vehicleName .. "  •  BOOST OFF"
        vehicleStatus.TextColor3 = COLORS.muted
    end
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

local function updateVehicleBoost(deltaTime)
    if not vehicleBoostEnabled or not vehicleState.isVehicle
        or not vehicleState.seatPart or not vehicleState.root then
        return
    end

    local root = vehicleState.root
    local seatPart = vehicleState.seatPart

    if not root.Parent or root.Anchored or not seatPart.Parent then
        return
    end

    if boostPercent <= 0 then
        return
    end

    local throttle = getVehicleThrottle()
    if math.abs(throttle) < 0.01 then
        return
    end

    local directionPart = vehicleState.controlSeat or seatPart
    local forward = directionPart.CFrame.LookVector
    if forward.Magnitude < 0.001 then
        return
    end
    forward = forward.Unit

    local velocity = root.AssemblyLinearVelocity
    local forwardSpeed = velocity:Dot(forward)
    local targetSpeed = vehicleState.baseSpeed * (1 + boostPercent / 100)
    local targetSignedSpeed = targetSpeed * throttle

    -- Faster ramp toward the displayed target maximum. This remains a
    -- client-side assist and is subject to the game's network ownership.
    local acceleration = math.max(220, vehicleState.baseSpeed * 4)
    local maxStep = acceleration * math.max(deltaTime, 0)
    local deltaSpeed = math.clamp(
        targetSignedSpeed - forwardSpeed,
        -maxStep,
        maxStep
    )

    if math.abs(deltaSpeed) > 0.001 then
        pcall(function()
            local lateralAndVertical = velocity - (forward * forwardSpeed)
            root.AssemblyLinearVelocity =
                lateralAndVertical + forward * (forwardSpeed + deltaSpeed)
        end)
    end

    vehicleState.lastSpeed = root.AssemblyLinearVelocity.Magnitude
end

local function refreshVehicleBoost()
    if vehicleBoostEnabled and vehicleState.isVehicle then
        applyVehicleSeatSettings()
    end
    updateVehicleStatus()
end

local function setBoostPercent(value)
    local snapped = math.floor((value / BOOST_STEP) + 0.5) * BOOST_STEP
    boostPercent = math.clamp(snapped, MIN_BOOST_PERCENT, MAX_BOOST_PERCENT)
    updateBoostSliderUI()

    if vehicleBoostEnabled then
        applyVehicleSeatSettings()
    end
    updateVehicleStatus()
end

local sliderDragging = false

local function setBoostFromScreenX(screenX)
    local width = math.max(1, boostTrack.AbsoluteSize.X)
    local left = boostTrack.AbsolutePosition.X
    local ratio = math.clamp((screenX - left) / width, 0, 1)
    setBoostPercent(ratio * MAX_BOOST_PERCENT)
end

boostTrack.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        sliderDragging = true
        setBoostFromScreenX(input.Position.X)
    end
end)

local sliderMoveConnection = UserInputService.InputChanged:Connect(function(input)
    if sliderDragging and (
        input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch
    ) then
        setBoostFromScreenX(input.Position.X)
    end
end)

local sliderEndConnection = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        sliderDragging = false
    end
end)

vehicleButton.Activated:Connect(function()
    vehicleBoostEnabled = not vehicleBoostEnabled
    updateVehicleButton()

    if vehicleBoostEnabled then
        applyVehicleSeatSettings()
    else
        -- Restore tuning but keep the detected seat and its original values.
        -- This allows the next ON toggle to re-apply the selected percentage.
        restoreVehicleProperties()
    end

    updateVehicleStatus()
end)

local function refreshDetectedSeat(seatPart)
    if seatPart ~= vehicleState.seatPart then
        setDetectedSeat(seatPart)

        if vehicleBoostEnabled and vehicleState.isVehicle then
            applyVehicleSeatSettings()
        end
    end

    updateVehicleStatus()
end

--// SLIDER INITIAL STATE -----------------------------------------------------
updateBoostSliderUI()
updateVehicleButton()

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

--// INPUT --------------------------------------------------------------------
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
    elseif isPressInput(input) then
        guiAscendHeld = false
        guiDescendHeld = false
        upButton.BackgroundColor3 = COLORS.button
        downButton.BackgroundColor3 = COLORS.button
    end
end)

local focusReleasedConnection = UserInputService.WindowFocusReleased:Connect(clearKeyState)

--// CHARACTER / VEHICLE DETECTION -------------------------------------------
local function setCharacter(character)
    stopFlight()

    if seatedConnection then
        seatedConnection:Disconnect()
        seatedConnection = nil
    end
    if diedConnection then
        diedConnection:Disconnect()
        diedConnection = nil
    end

    restoreDetectedVehicle()

    currentCharacter = character
    currentHumanoid = character:WaitForChild("Humanoid", 10)
    currentRoot = character:WaitForChild("HumanoidRootPart", 10)

    if not currentHumanoid or not currentRoot then
        currentHumanoid = nil
        currentRoot = nil
        vehicleStatus.Text = "CHARACTER NOT READY"
        vehicleStatus.TextColor3 = COLORS.red
        return
    end

    seatedConnection = currentHumanoid.Seated:Connect(function(active, seatPart)
        if active then
            refreshDetectedSeat(seatPart or currentHumanoid.SeatPart)
        else
            refreshDetectedSeat(nil)
        end
    end)

    diedConnection = currentHumanoid.Died:Connect(function()
        stopFlight()
        restoreDetectedVehicle()
        updateVehicleStatus()
    end)

    refreshDetectedSeat(currentHumanoid.SeatPart)
    updateFlyButton()
end

local characterAddedConnection = player.CharacterAdded:Connect(function(character)
    task.spawn(setCharacter, character)
end)

local characterRemovingConnection = player.CharacterRemoving:Connect(function(character)
    if character == currentCharacter then
        stopFlight()
        restoreDetectedVehicle()

        if seatedConnection then
            seatedConnection:Disconnect()
            seatedConnection = nil
        end
        if diedConnection then
            diedConnection:Disconnect()
            diedConnection = nil
        end

        currentCharacter = nil
        currentHumanoid = nil
        currentRoot = nil
        updateVehicleStatus()
    end
end)

if player.Character then
    task.spawn(setCharacter, player.Character)
else
    task.spawn(function()
        local character = player.CharacterAdded:Wait()
        setCharacter(character)
    end)
end

--// VEHICLE MONITOR ----------------------------------------------------------
local vehicleMonitorConnection = RunService.Heartbeat:Connect(function(deltaTime)
    if currentHumanoid then
        local actualSeat = currentHumanoid.SeatPart

        if not actualSeat and currentHumanoid.Sit and vehicleState.seatPart
            and vehicleState.seatPart.Parent then
            actualSeat = vehicleState.seatPart
        end

        if actualSeat ~= vehicleState.seatPart then
            refreshDetectedSeat(actualSeat)
        end
    end

    if vehicleBoostEnabled and vehicleState.isVehicle then
        vehicleSettingsAccumulator += deltaTime
        if vehicleSettingsAccumulator >= 0.35 then
            vehicleSettingsAccumulator = 0
            applyVehicleSeatSettings()
            updateVehicleStatus()
        end

        updateVehicleBoost(deltaTime)
    end

    vehicleStatusAccumulator += deltaTime
    if vehicleStatusAccumulator >= 0.1 then
        vehicleStatusAccumulator = 0
        updateVehicleStatus()
    end
end)

--// CLEANUP ------------------------------------------------------------------
local cleanedUp = false

local function cleanup(fromGui)
    if cleanedUp then
        return
    end
    cleanedUp = true

    stopFlight()
    restoreDetectedVehicle()

    if vehicleMonitorConnection then
        vehicleMonitorConnection:Disconnect()
        vehicleMonitorConnection = nil
    end
    if sliderMoveConnection then
        sliderMoveConnection:Disconnect()
        sliderMoveConnection = nil
    end
    if sliderEndConnection then
        sliderEndConnection:Disconnect()
        sliderEndConnection = nil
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
    if seatedConnection then
        seatedConnection:Disconnect()
        seatedConnection = nil
    end
    if diedConnection then
        diedConnection:Disconnect()
        diedConnection = nil
    end

    if not fromGui and gui.Parent then
        gui:Destroy()
    end
end

gui.Destroying:Connect(function()
    cleanup(true)
end)

script.Destroying:Connect(function()
    cleanup(false)
end)

updateSpeedLabel()
updateFlyButton()
updateVehicleStatus()
