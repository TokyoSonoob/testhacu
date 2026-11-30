--[[
    ARCEUS FLY - FIXED V3
    Roblox Studio LocalScript

    Installation:
      Place this file as a LocalScript in StarterPlayer > StarterPlayerScripts.

    This is a client-side flight controller intended for an experience you own
    or are authorized to develop. A LocalScript does not grant server-side
    movement permissions and should not be used to bypass another game's rules.

    Controls:
      W / A / S / D : Move relative to the camera
      Space         : Ascend
      LeftControl   : Descend
      UP / DOWN     : Nudge the character by 2 studs
      + / -         : Change flight speed
      FLY           : Toggle flight
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
if not player then
    return
end

local playerGui = player:WaitForChild("PlayerGui")

-- Remove a previous copy so rerunning the LocalScript does not duplicate the GUI.
local previousGui = playerGui:FindFirstChild("ArceusFlyGui")
if previousGui then
    previousGui:Destroy()
end

--// GUI -----------------------------------------------------------------------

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
frame.BackgroundColor3 = Color3.fromRGB(163, 255, 137)
frame.BorderSizePixel = 0
frame.Position = UDim2.new(0.1, 0, 0.38, 0)
frame.Size = UDim2.fromOffset(270, 98)
frame.Parent = gui

local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 9)
frameCorner.Parent = frame

local frameStroke = Instance.new("UIStroke")
frameStroke.Color = Color3.fromRGB(64, 170, 150)
frameStroke.Thickness = 1.5
frameStroke.Parent = frame

local title = Instance.new("TextLabel")
title.Name = "Title"
title.Active = true
title.BackgroundColor3 = Color3.fromRGB(242, 60, 255)
title.BorderSizePixel = 0
title.Position = UDim2.fromOffset(0, 0)
title.Size = UDim2.new(1, 0, 0, 26)
title.Font = Enum.Font.GothamBold
title.Text = "ARCEUS FLY"
title.TextColor3 = Color3.fromRGB(20, 20, 20)
title.TextSize = 14
title.Parent = frame

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0, 9)
titleCorner.Parent = title

local function makeButton(name, text, position, size, color)
    local button = Instance.new("TextButton")
    button.Name = name
    button.Position = position
    button.Size = size
    button.BackgroundColor3 = color
    button.BorderSizePixel = 0
    button.AutoButtonColor = true
    button.Font = Enum.Font.GothamBold
    button.Text = text
    button.TextColor3 = Color3.fromRGB(15, 15, 15)
    button.TextSize = 13
    button.TextWrapped = true
    button.Parent = frame

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = button

    return button
end

local upButton = makeButton(
    "UP",
    "UP",
    UDim2.fromOffset(8, 33),
    UDim2.fromOffset(52, 26),
    Color3.fromRGB(79, 255, 152)
)

local downButton = makeButton(
    "DOWN",
    "DOWN",
    UDim2.fromOffset(8, 64),
    UDim2.fromOffset(52, 26),
    Color3.fromRGB(215, 255, 121)
)

local minusButton = makeButton(
    "Minus",
    "-",
    UDim2.fromOffset(66, 33),
    UDim2.fromOffset(34, 57),
    Color3.fromRGB(123, 255, 247)
)

local speedLabel = Instance.new("TextLabel")
speedLabel.Name = "Speed"
speedLabel.Position = UDim2.fromOffset(106, 33)
speedLabel.Size = UDim2.fromOffset(54, 57)
speedLabel.BackgroundColor3 = Color3.fromRGB(255, 145, 75)
speedLabel.BorderSizePixel = 0
speedLabel.Font = Enum.Font.GothamBold
speedLabel.TextColor3 = Color3.fromRGB(20, 20, 20)
speedLabel.TextScaled = true
speedLabel.TextWrapped = true
speedLabel.Parent = frame

local speedCorner = Instance.new("UICorner")
speedCorner.CornerRadius = UDim.new(0, 6)
speedCorner.Parent = speedLabel

local plusButton = makeButton(
    "Plus",
    "+",
    UDim2.fromOffset(166, 33),
    UDim2.fromOffset(34, 57),
    Color3.fromRGB(133, 145, 255)
)

local flyButton = makeButton(
    "FlyToggle",
    "FLY OFF",
    UDim2.fromOffset(206, 33),
    UDim2.fromOffset(56, 57),
    Color3.fromRGB(255, 249, 74)
)

-- Make the panel draggable with mouse or touch.
local dragging = false
local dragInput = nil
local dragStart = nil
local startPosition = nil

title.InputBegan:Connect(function(input)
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

title.InputChanged:Connect(function(input)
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

--// Character and flight state -----------------------------------------------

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
    attachment = nil,
    linearVelocity = nil,
    alignOrientation = nil,
    heartbeatConnection = nil,
}

local function getFlightSpeed()
    -- Level 1 = 16 studs/second; level 10 = 88 studs/second.
    return 16 + ((speedLevel - 1) * 8)
end

local function updateSpeedLabel()
    speedLabel.Text = "SPD\n" .. tostring(speedLevel)
end

local function updateFlyButton()
    if flight.active then
        flyButton.Text = "FLY ON"
        flyButton.BackgroundColor3 = Color3.fromRGB(110, 255, 125)
    else
        flyButton.Text = "FLY OFF"
        flyButton.BackgroundColor3 = Color3.fromRGB(255, 249, 74)
    end
end

local function clearKeyState()
    for keyCode in pairs(keyState) do
        keyState[keyCode] = nil
    end
end

local function stopFlight()
    local oldHumanoid = flight.humanoid
    local oldPlatformStand = flight.originalPlatformStand
    local oldAutoRotate = flight.originalAutoRotate

    -- Mark inactive first so a running Heartbeat callback cannot restart work.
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

    clearKeyState()

    if oldHumanoid and oldHumanoid.Parent then
        if oldPlatformStand ~= nil then
            oldHumanoid.PlatformStand = oldPlatformStand
        end

        if oldAutoRotate ~= nil then
            oldHumanoid.AutoRotate = oldAutoRotate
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
    local rightVector = camera.CFrame.RightVector

    if keyState[Enum.KeyCode.W] then
        direction += lookVector
    end
    if keyState[Enum.KeyCode.S] then
        direction -= lookVector
    end
    if keyState[Enum.KeyCode.D] then
        direction += rightVector
    end
    if keyState[Enum.KeyCode.A] then
        direction -= rightVector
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
        flyButton.Text = "NO PLAYER"
        task.delay(1, updateFlyButton)
        return false
    end

    -- Remove any stale controller before creating a new one.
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
    flight.attachment = attachment
    flight.linearVelocity = linearVelocity
    flight.alignOrientation = alignOrientation

    humanoid.AutoRotate = false
    humanoid.PlatformStand = true
    humanoid:ChangeState(Enum.HumanoidStateType.Physics)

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

        -- Fallback for the default mobile thumbstick / gamepad movement input.
        if direction.Magnitude == 0 and humanoid.MoveDirection.Magnitude > 0 then
            direction = humanoid.MoveDirection
        end

        if direction.Magnitude > 1 then
            direction = direction.Unit
        end

        linearVelocity.VectorVelocity = direction * getFlightSpeed()
        alignOrientation.CFrame = camera.CFrame.Rotation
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

--// Button actions ------------------------------------------------------------

local function nudgeCharacter(verticalOffset)
    if not currentRoot or not currentRoot.Parent then
        return
    end

    currentRoot.CFrame = currentRoot.CFrame + Vector3.new(0, verticalOffset, 0)
end

upButton.Activated:Connect(function()
    nudgeCharacter(2)
end)

downButton.Activated:Connect(function()
    nudgeCharacter(-2)
end)

plusButton.Activated:Connect(function()
    speedLevel = math.min(speedLevel + 1, MAX_SPEED_LEVEL)
    updateSpeedLabel()
end)

minusButton.Activated:Connect(function()
    speedLevel = math.max(speedLevel - 1, MIN_SPEED_LEVEL)
    updateSpeedLabel()
end)

flyButton.Activated:Connect(toggleFlight)

--// Keyboard controls ---------------------------------------------------------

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

--// Respawn handling ----------------------------------------------------------

local function setCharacter(character)
    stopFlight()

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

    updateFlyButton()
end

local characterAddedConnection = player.CharacterAdded:Connect(function(character)
    task.spawn(setCharacter, character)
end)

local characterRemovingConnection = player.CharacterRemoving:Connect(function(character)
    if character == currentCharacter then
        stopFlight()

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

--// Cleanup -------------------------------------------------------------------

local destroyingConnection = script.Destroying:Connect(function()
    stopFlight()

    if diedConnection then
        diedConnection:Disconnect()
        diedConnection = nil
    end

    dragConnection:Disconnect()
    inputBeganConnection:Disconnect()
    inputEndedConnection:Disconnect()
    focusReleasedConnection:Disconnect()
    characterAddedConnection:Disconnect()
    characterRemovingConnection:Disconnect()

    if gui and gui.Parent then
        gui:Destroy()
    end
end)
