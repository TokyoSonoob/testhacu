--[[
    SEAMUWW V32 LOCAL - PARKED VEHICLE HOLD + LOCAL CUBE PLATFORM + PHYSICS SKY AUTOPILOT TO PLAYERS AND SAVED LOCATIONS / ระบบบิน / ยานพาหนะ / เครื่องมือ
    LocalScript ไฟล์เดียว: GUI SeaMuww พร้อมระบบบิน บูสต์รถ ทะลุด้านหน้า OnWater ค้นหาผู้เล่น และระบบขับรถบินด้วยฟิสิกส์จริง ความเร็วเป้าหมาย 200 กม./ชม. พร้อมตรวจสอบไมโครโฟน

    Install in StarterPlayer > StarterPlayerScripts. 

    Physics Sky Autopilot:
      - Only available while seated in a detected vehicle.
      - Uses LinearVelocity and AlignOrientation to physically fly the existing vehicle.
      - Accelerates smoothly toward 200 km/h, climbs to 300 studs above sampled ground,
        follows a terrain-aware route, then slows down and lands at the selected destination.
      - Does not use PivotTo, CFrame tweening, or per-frame position snapping for travel.
      - LocalScript-only: relies on Roblox automatic network ownership for the seated vehicle.
        A client script cannot force server network ownership; server-owned vehicles may rubber-band.
      - Keeps vehicle collision enabled and does not alter Humanoid movement states.

    Local Parking:
      - When enabled, freezes the latest driven vehicle locally after the player exits.
      - Pressing the same button again releases the local parking lock.
      - This cannot prevent server-side despawning or persist after leaving the server.

    Cube Platform:
      - Creates a 120 x 120 stud anchored, collidable platform just below the player's feet.
      - The platform is local to this client; press the button again to remove it.

    Fly:
      W/A/S/D = horizontal movement relative to camera
      Space / UP button = ascend
      LeftControl / DOWN button = descend
      When OnWater is enabled, the same controls adjust the vehicle's locked Y height.
      +/- buttons = flight speed level

    Vehicle Boost:
      - Driver: uses local throttle input and adjusts local VehicleSeat tuning.
      - Passenger: attempts bounded assist pulses only when measured forward
        acceleration suggests the driver is actively accelerating.
      - Passenger boost remains subject to Roblox network ownership/server
        authority and cannot force another player's server-owned vehicle.
      - Detects Humanoid.SeatPart and Humanoid.Seated state continuously.
      - Shows the detected vehicle/seat name even while Boost is OFF.
      - Boost slider: 0% to 300% EXTRA speed (100% = 2x the base target).
      - Standard VehicleSeat: adjusts MaxSpeed/Torque where locally writable.
      - Client-simulated assembly: adds a smooth forward/reverse velocity assist.
      - Generic custom vehicle seats: attempts velocity assist when a vehicle-like
        model is detected and a valid unanchored assembly root is available.

    Front Noclip:
      - Uses body/front overlap checks plus a vehicle-sized forward sweep.
      - Detects walls already touching the vehicle, not only distant ray hits.
      - Handles multiple obstacle parts in one update.
      - Keeps a wall disabled until the full vehicle body has cleared it.
      - Preserves the ground support part and does not cast downward.
      - Restores changed VehicleSeat properties on disable, dismount or respawn.

    LocalScript limitation:
      A LocalScript cannot force a server-owned vehicle or override a server
      vehicle controller that continuously resets its speed/physics. In those
      games the detection and percentage UI still work, but the server may
      reject or correct the local boost.
]]

local STATE = {}

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local VoiceChatService = game:GetService("VoiceChatService")

local player = Players.LocalPlayer
if not player then
    return
end

local playerGui = player:WaitForChild("PlayerGui")

for _, oldGuiName in ipairs({"SeaMuwwGui", "ArceusFlyGui"}) do
    local previousGui = playerGui:FindFirstChild(oldGuiName)
    if previousGui then
        previousGui:Destroy()
    end
end

--// THEME --------------------------------------------------------------------
local COLORS = {
    panel = Color3.fromRGB(8, 10, 22),
    panelTop = Color3.fromRGB(22, 18, 43),
    panelInner = Color3.fromRGB(18, 25, 47),
    purple = Color3.fromRGB(157, 92, 255),
    purpleDark = Color3.fromRGB(91, 58, 158),
    blue = Color3.fromRGB(69, 130, 255),
    cyan = Color3.fromRGB(91, 202, 255),
    text = Color3.fromRGB(244, 245, 255),
    muted = Color3.fromRGB(145, 151, 174),
    green = Color3.fromRGB(101, 225, 195),
    red = Color3.fromRGB(255, 112, 145),
    button = Color3.fromRGB(27, 25, 46),
    disabled = Color3.fromRGB(29, 29, 46),
    activeGreen = Color3.fromRGB(20, 55, 66),
    activeBlue = Color3.fromRGB(27, 43, 78),
    track = Color3.fromRGB(48, 41, 75),
}

--// GUI ----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "SeaMuwwGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 50
gui.Parent = playerGui

local frame = Instance.new("Frame")
frame.Name = "MainFrame"
frame.Active = true
frame.AnchorPoint = Vector2.new(0, 0)
frame.BackgroundColor3 = COLORS.panel
frame.BackgroundTransparency = 0.38
frame.BorderSizePixel = 0
frame.Position = UDim2.new(0.04, -16, 0.08, 12)
frame.Size = UDim2.fromOffset(340, 612)
frame.ClipsDescendants = true
frame.ZIndex = 1
frame.Parent = gui

local frameScale = Instance.new("UIScale")
frameScale.Scale = 0.94
frameScale.Parent = frame

do
    local scaleTween
    local viewportScaleConnection

    local function updateResponsiveScale()
        local camera = workspace.CurrentCamera
        if not camera then
            return
        end

        local viewport = camera.ViewportSize
        local targetScale = math.clamp(
            math.min(1, (viewport.X - 20) / 340, (viewport.Y - 20) / 612),
            0.72,
            1
        )

        if scaleTween then
            scaleTween:Cancel()
        end
        scaleTween = TweenService:Create(
            frameScale,
            TweenInfo.new(0.20, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
            {Scale = targetScale}
        )
        scaleTween:Play()
    end

    local function bindViewportCamera(camera)
        if viewportScaleConnection then
            viewportScaleConnection:Disconnect()
            viewportScaleConnection = nil
        end
        if camera then
            viewportScaleConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale)
        end
        updateResponsiveScale()
    end

    bindViewportCamera(workspace.CurrentCamera)
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
        bindViewportCamera(workspace.CurrentCamera)
    end)
end

local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 18)
frameCorner.Parent = frame

do
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(13, 11, 25)),
        ColorSequenceKeypoint.new(0.55, Color3.fromRGB(9, 12, 24)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 17, 32)),
    })
    gradient.Rotation = 28
    gradient.Parent = frame
    TweenService:Create(
        gradient,
        TweenInfo.new(12, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, true),
        {Rotation = 208}
    ):Play()
end

local frameStroke = Instance.new("UIStroke")
frameStroke.Color = COLORS.blue
frameStroke.Thickness = 1.7
frameStroke.Transparency = 0.16
frameStroke.Parent = frame

local glowStroke = Instance.new("UIStroke")
glowStroke.Color = COLORS.purple
glowStroke.Thickness = 4
glowStroke.Transparency = 0.72
glowStroke.Parent = frame
TweenService:Create(
    glowStroke,
    TweenInfo.new(1.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
    {Transparency = 0.42, Thickness = 6}
):Play()
TweenService:Create(
    frameStroke,
    TweenInfo.new(2.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
    {Color = COLORS.cyan, Transparency = 0.42, Thickness = 2.2}
):Play()

TweenService:Create(
    frame,
    TweenInfo.new(0.48, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
    {Position = UDim2.new(0.04, 0, 0.08, 0), BackgroundTransparency = 0.38}
):Play()

local topBar = Instance.new("Frame")
topBar.Name = "TopBar"
topBar.Active = true
topBar.BackgroundColor3 = COLORS.panelTop
topBar.BackgroundTransparency = 0.24
topBar.BorderSizePixel = 0
topBar.Size = UDim2.new(1, 0, 0, 54)
topBar.ZIndex = 4
topBar.Parent = frame

local topCorner = Instance.new("UICorner")
topCorner.CornerRadius = UDim.new(0, 18)
topCorner.Parent = topBar

do
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(42, 22, 72)),
        ColorSequenceKeypoint.new(0.52, Color3.fromRGB(25, 25, 61)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(18, 43, 78)),
    })
    gradient.Rotation = 0
    gradient.Parent = topBar
    TweenService:Create(
        gradient,
        TweenInfo.new(8, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, true),
        {Rotation = 180}
    ):Play()
end

local title = Instance.new("TextLabel")
title.Name = "Title"
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(16, 7)
title.Size = UDim2.fromOffset(190, 24)
title.Font = Enum.Font.GothamBold
title.Text = "SeaMuww  /  V32"
title.TextColor3 = COLORS.text
title.TextSize = 18
title.TextXAlignment = Enum.TextXAlignment.Left
title.ZIndex = 5
title.Parent = topBar

local subtitle = Instance.new("TextLabel")
subtitle.Name = "Subtitle"
subtitle.BackgroundTransparency = 1
subtitle.Position = UDim2.fromOffset(17, 31)
subtitle.Size = UDim2.fromOffset(210, 14)
subtitle.Font = Enum.Font.GothamMedium
subtitle.Text = "GLASS UI  •  FLIGHT  •  DRIVE"
subtitle.TextColor3 = COLORS.cyan
subtitle.TextSize = 8
subtitle.TextXAlignment = Enum.TextXAlignment.Left
subtitle.ZIndex = 5
subtitle.Parent = topBar

local statusDot = Instance.new("Frame")
statusDot.Name = "StatusDot"
statusDot.AnchorPoint = Vector2.new(0.5, 0.5)
statusDot.Position = UDim2.new(1, -69, 0, 24)
statusDot.Size = UDim2.fromOffset(7, 7)
statusDot.BackgroundColor3 = COLORS.cyan
statusDot.BorderSizePixel = 0
statusDot.ZIndex = 5
statusDot.Parent = topBar
local statusDotCorner = Instance.new("UICorner")
statusDotCorner.CornerRadius = UDim.new(1, 0)
statusDotCorner.Parent = statusDot
TweenService:Create(
    statusDot,
    TweenInfo.new(0.85, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
    {Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 0.42}
):Play()

local collapseButton = Instance.new("TextButton")
collapseButton.Name = "Collapse"
collapseButton.Position = UDim2.new(1, -43, 0, 12)
collapseButton.Size = UDim2.fromOffset(29, 29)
collapseButton.BackgroundColor3 = COLORS.button
collapseButton.BorderSizePixel = 0
collapseButton.Font = Enum.Font.GothamBold
collapseButton.Text = "−"
collapseButton.TextColor3 = COLORS.text
collapseButton.TextSize = 18
collapseButton.AutoButtonColor = false
collapseButton.ZIndex = 6
collapseButton.Parent = topBar

local collapseCorner = Instance.new("UICorner")
collapseCorner.CornerRadius = UDim.new(0, 9)
collapseCorner.Parent = collapseButton

do
    local accent = Instance.new("Frame")
    accent.Name = "AccentLine"
    accent.Position = UDim2.new(0, 14, 1, -2)
    accent.Size = UDim2.new(1, -28, 0, 2)
    accent.BackgroundColor3 = COLORS.purple
    accent.BorderSizePixel = 0
    accent.ZIndex = 6
    accent.Parent = topBar
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new(COLORS.purple, COLORS.cyan)
    gradient.Offset = Vector2.new(-1, 0)
    gradient.Parent = accent
    TweenService:Create(
        gradient,
        TweenInfo.new(2.3, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false),
        {Offset = Vector2.new(1, 0)}
    ):Play()
end

local body = Instance.new("Frame")
body.Name = "Body"
body.BackgroundTransparency = 1
body.Position = UDim2.fromOffset(0, 54)
body.Size = UDim2.new(1, 0, 1, -54)
body.ZIndex = 1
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

addStroke(collapseButton, COLORS.purple, 0.42)

do
    local function makeCard(name, position, size)
        local card = Instance.new("Frame")
        card.Name = name
        card.Position = position
        card.Size = size
        card.BackgroundColor3 = COLORS.panelInner
        card.BackgroundTransparency = 0.48
        card.BorderSizePixel = 0
        card.ZIndex = 1
        card.Parent = body
        addCorner(card, 13)
        addStroke(card, COLORS.purpleDark, 0.58)

        local gradient = Instance.new("UIGradient")
        gradient.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(24, 20, 43)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(15, 24, 43)),
        })
        gradient.Rotation = 22
        gradient.Parent = card
    end

    makeCard("FlightCard", UDim2.fromOffset(12, 10), UDim2.fromOffset(316, 142))
    makeCard("VehicleCard", UDim2.fromOffset(12, 160), UDim2.fromOffset(316, 266))
    makeCard("ToolsCard", UDim2.fromOffset(12, 428), UDim2.fromOffset(316, 128))
end

local function makeButton(name, text, position, size, background)
    local button = Instance.new("TextButton")
    button.Name = name
    button.Position = position
    button.Size = size
    button.BackgroundColor3 = background or COLORS.button
    button.BackgroundTransparency = 0.34
    button.BorderSizePixel = 0
    button.AutoButtonColor = false
    button.Font = Enum.Font.GothamMedium
    button.Text = text
    button.TextColor3 = COLORS.text
    button.TextSize = 11
    button.TextWrapped = true
    button.ZIndex = 3
    button.Parent = body
    addCorner(button, 9)

    local buttonStroke = addStroke(button, COLORS.blue, 0.68)
    buttonStroke.Thickness = 1.15
    local buttonScale = Instance.new("UIScale")
    buttonScale.Scale = 1
    buttonScale.Parent = button

    local function animateScale(target, duration)
        TweenService:Create(
            buttonScale,
            TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Scale = target}
        ):Play()
    end

    button.MouseEnter:Connect(function()
        animateScale(1.025, 0.13)
        TweenService:Create(
            button,
            TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {BackgroundTransparency = 0.16}
        ):Play()
        TweenService:Create(
            buttonStroke,
            TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Transparency = 0.16, Color = COLORS.cyan, Thickness = 1.8}
        ):Play()
    end)

    button.MouseLeave:Connect(function()
        animateScale(1, 0.14)
        TweenService:Create(
            button,
            TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {BackgroundTransparency = 0.34}
        ):Play()
        TweenService:Create(
            buttonStroke,
            TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Transparency = 0.68, Color = COLORS.blue, Thickness = 1.15}
        ):Play()
    end)

    button.Activated:Connect(function()
        animateScale(0.93, 0.07)
        task.delay(0.07, function()
            if button.Parent then
                local rebound = TweenService:Create(
                    buttonScale,
                    TweenInfo.new(0.20, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
                    {Scale = 1.035}
                )
                rebound:Play()
                rebound.Completed:Once(function()
                    if button.Parent then
                        animateScale(1, 0.12)
                    end
                end)
            end
        end)
    end)

    return button
end

-- Main cards keep the controls separated and easy to scan.

local flyButton = makeButton(
    "FlyToggle",
    "บิน  •  ปิด",
    UDim2.fromOffset(24, 22),
    UDim2.fromOffset(292, 40),
    COLORS.button
)
flyButton.TextSize = 13
do
    local accent = Instance.new("Frame")
    accent.Name = "Accent"
    accent.Position = UDim2.fromOffset(0, 0)
    accent.Size = UDim2.new(0, 4, 1, 0)
    accent.BackgroundColor3 = COLORS.purple
    accent.BorderSizePixel = 0
    accent.ZIndex = 4
    accent.Parent = flyButton
    addCorner(accent, 4)
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new(COLORS.purple, COLORS.blue)
    gradient.Rotation = 90
    gradient.Parent = accent
end

local speedCaption = Instance.new("TextLabel")
speedCaption.Name = "SpeedCaption"
speedCaption.BackgroundTransparency = 1
speedCaption.Position = UDim2.fromOffset(25, 73)
speedCaption.Size = UDim2.fromOffset(44, 29)
speedCaption.Font = Enum.Font.GothamBold
speedCaption.Text = "สปีด"
speedCaption.TextColor3 = COLORS.muted
speedCaption.TextSize = 10
speedCaption.TextXAlignment = Enum.TextXAlignment.Left
speedCaption.ZIndex = 3
speedCaption.Parent = body

local minusButton = makeButton(
    "Minus",
    "−",
    UDim2.fromOffset(75, 72),
    UDim2.fromOffset(38, 30),
    COLORS.button
)
minusButton.TextSize = 20

local speedLabel = Instance.new("TextLabel")
speedLabel.Name = "Speed"
speedLabel.Position = UDim2.fromOffset(120, 72)
speedLabel.Size = UDim2.fromOffset(56, 30)
speedLabel.BackgroundColor3 = COLORS.button
speedLabel.BackgroundTransparency = 0.30
speedLabel.BorderSizePixel = 0
speedLabel.Font = Enum.Font.GothamBold
speedLabel.TextColor3 = COLORS.text
speedLabel.TextSize = 16
speedLabel.Text = "1"
speedLabel.ZIndex = 3
speedLabel.Parent = body
addCorner(speedLabel, 9)
addStroke(speedLabel, COLORS.purple, 0.42)

local plusButton = makeButton(
    "Plus",
    "+",
    UDim2.fromOffset(184, 72),
    UDim2.fromOffset(38, 30),
    COLORS.button
)
plusButton.TextSize = 19

local speedUnit = Instance.new("TextLabel")
speedUnit.BackgroundTransparency = 1
speedUnit.Position = UDim2.fromOffset(232, 72)
speedUnit.Size = UDim2.fromOffset(65, 30)
speedUnit.Font = Enum.Font.GothamBold
speedUnit.Text = "LEVEL"
speedUnit.TextColor3 = COLORS.cyan
speedUnit.TextSize = 9
speedUnit.TextXAlignment = Enum.TextXAlignment.Left
speedUnit.ZIndex = 3
speedUnit.Parent = body

local upButton = makeButton(
    "AscendButton",
    "▲  ขึ้น",
    UDim2.fromOffset(24, 110),
    UDim2.fromOffset(142, 30),
    COLORS.button
)
upButton.TextSize = 11

local downButton = makeButton(
    "DescendButton",
    "▼  ลง",
    UDim2.fromOffset(174, 110),
    UDim2.fromOffset(142, 30),
    COLORS.button
)
downButton.TextSize = 11

do
    local separator = Instance.new("Frame")
    separator.Name = "Separator"
    separator.Position = UDim2.fromOffset(24, 160)
    separator.Size = UDim2.fromOffset(292, 1)
    separator.BackgroundColor3 = COLORS.purpleDark
    separator.BackgroundTransparency = 0.35
    separator.BorderSizePixel = 0
    separator.ZIndex = 2
    separator.Parent = body

    local vehicleTitle = Instance.new("TextLabel")
    vehicleTitle.Name = "VehicleTitle"
    vehicleTitle.BackgroundTransparency = 1
    vehicleTitle.Position = UDim2.fromOffset(24, 168)
    vehicleTitle.Size = UDim2.fromOffset(292, 15)
    vehicleTitle.Font = Enum.Font.GothamBold
    vehicleTitle.Text = "รถ"
    vehicleTitle.TextColor3 = COLORS.cyan
    vehicleTitle.TextSize = 9
    vehicleTitle.TextXAlignment = Enum.TextXAlignment.Left
    vehicleTitle.ZIndex = 3
    vehicleTitle.Parent = body
    vehicleTitle.Visible = true
end

local vehicleStatus = Instance.new("TextLabel")
vehicleStatus.Name = "VehicleStatus"
vehicleStatus.BackgroundColor3 = COLORS.button
vehicleStatus.BackgroundTransparency = 0.32
vehicleStatus.BorderSizePixel = 0
vehicleStatus.Position = UDim2.fromOffset(24, 188)
vehicleStatus.Size = UDim2.fromOffset(292, 25)
vehicleStatus.Font = Enum.Font.GothamMedium
vehicleStatus.Text = "ยังไม่ขึ้นรถ"
vehicleStatus.TextColor3 = COLORS.muted
vehicleStatus.TextSize = 9
vehicleStatus.TextWrapped = false
vehicleStatus.TextTruncate = Enum.TextTruncate.AtEnd
vehicleStatus.TextXAlignment = Enum.TextXAlignment.Left
vehicleStatus.ZIndex = 3
vehicleStatus.Parent = body
addCorner(vehicleStatus, 8)
do
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft = UDim.new(0, 10)
    padding.PaddingRight = UDim.new(0, 8)
    padding.Parent = vehicleStatus
end

local vehicleSpeedStatus = Instance.new("TextLabel")
vehicleSpeedStatus.Name = "VehicleSpeedStatus"
vehicleSpeedStatus.BackgroundColor3 = COLORS.button
vehicleSpeedStatus.BackgroundTransparency = 0.32
vehicleSpeedStatus.BorderSizePixel = 0
vehicleSpeedStatus.Position = UDim2.fromOffset(24, 217)
vehicleSpeedStatus.Size = UDim2.fromOffset(292, 40)
vehicleSpeedStatus.Font = Enum.Font.GothamMedium
vehicleSpeedStatus.Text = "ปัจจุบัน: -- สตัด/วิ  |  -- กม./ชม.\nสูงสุด: -- สตัด/วิ  |  -- กม./ชม.\nพิกัดรถ: X --  |  Y --  |  Z --"
vehicleSpeedStatus.TextColor3 = COLORS.text
vehicleSpeedStatus.TextSize = 8
vehicleSpeedStatus.TextXAlignment = Enum.TextXAlignment.Left
vehicleSpeedStatus.TextYAlignment = Enum.TextYAlignment.Center
vehicleSpeedStatus.TextWrapped = true
vehicleSpeedStatus.ZIndex = 3
vehicleSpeedStatus.Parent = body
addCorner(vehicleSpeedStatus, 8)
do
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft = UDim.new(0, 10)
    padding.Parent = vehicleSpeedStatus
end

local boostValueLabel = Instance.new("TextLabel")
boostValueLabel.Name = "BoostValue"
boostValueLabel.BackgroundTransparency = 1
boostValueLabel.Position = UDim2.fromOffset(24, 260)
boostValueLabel.Size = UDim2.fromOffset(292, 16)
boostValueLabel.Font = Enum.Font.GothamBold
boostValueLabel.Text = "บูสต์ +100%"
boostValueLabel.TextColor3 = COLORS.purple
boostValueLabel.TextSize = 10
boostValueLabel.TextXAlignment = Enum.TextXAlignment.Left
boostValueLabel.ZIndex = 3
boostValueLabel.Parent = body

local boostTrack = Instance.new("Frame")
boostTrack.Name = "BoostSlider"
boostTrack.Active = true
boostTrack.Position = UDim2.fromOffset(26, 281)
boostTrack.Size = UDim2.fromOffset(288, 8)
boostTrack.BackgroundColor3 = COLORS.track
boostTrack.BackgroundTransparency = 0.34
boostTrack.BorderSizePixel = 0
boostTrack.ZIndex = 3
boostTrack.Parent = body
addCorner(boostTrack, 6)

local boostFill = Instance.new("Frame")
boostFill.Name = "Fill"
boostFill.Size = UDim2.new(1 / 3, 0, 1, 0)
boostFill.BackgroundColor3 = COLORS.purple
boostFill.BorderSizePixel = 0
boostFill.ZIndex = 4
boostFill.Parent = boostTrack
addCorner(boostFill, 6)
do
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new(COLORS.purple, COLORS.cyan)
    gradient.Offset = Vector2.new(-0.35, 0)
    gradient.Parent = boostFill
    TweenService:Create(
        gradient,
        TweenInfo.new(2.6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false),
        {Offset = Vector2.new(0.35, 0)}
    ):Play()
end

local boostKnob = Instance.new("Frame")
boostKnob.Name = "Knob"
boostKnob.AnchorPoint = Vector2.new(0.5, 0.5)
boostKnob.Position = UDim2.new(1 / 3, 0, 0.5, 0)
boostKnob.Size = UDim2.fromOffset(17, 17)
boostKnob.BackgroundColor3 = COLORS.text
boostKnob.BorderSizePixel = 0
boostKnob.ZIndex = 5
boostKnob.Parent = boostTrack
addCorner(boostKnob, 9)
addStroke(boostKnob, COLORS.purple, 0.05)

local boostMinLabel = Instance.new("TextLabel")
boostMinLabel.BackgroundTransparency = 1
boostMinLabel.Position = UDim2.fromOffset(24, 294)
boostMinLabel.Size = UDim2.fromOffset(45, 12)
boostMinLabel.Font = Enum.Font.GothamMedium
boostMinLabel.Text = "0%"
boostMinLabel.TextColor3 = COLORS.muted
boostMinLabel.TextSize = 8
boostMinLabel.TextXAlignment = Enum.TextXAlignment.Left
boostMinLabel.ZIndex = 3
boostMinLabel.Parent = body

local boostMaxLabel = Instance.new("TextLabel")
boostMaxLabel.BackgroundTransparency = 1
boostMaxLabel.Position = UDim2.fromOffset(270, 294)
boostMaxLabel.Size = UDim2.fromOffset(46, 12)
boostMaxLabel.Font = Enum.Font.GothamMedium
boostMaxLabel.Text = "300%"
boostMaxLabel.TextColor3 = COLORS.muted
boostMaxLabel.TextSize = 8
boostMaxLabel.TextXAlignment = Enum.TextXAlignment.Right
boostMaxLabel.ZIndex = 3
boostMaxLabel.Parent = body

local vehicleButton = makeButton(
    "VehicleBoostToggle",
    "บูสต์  •  ปิด",
    UDim2.fromOffset(24, 314),
    UDim2.fromOffset(142, 34),
    COLORS.button
)

local noclipButton = makeButton(
    "NoclipToggle",
    "ทะลุ  •  ปิด",
    UDim2.fromOffset(174, 314),
    UDim2.fromOffset(142, 34),
    COLORS.button
)

local onWaterButton = makeButton(
    "OnWaterToggle",
    "ล็อกระดับ  •  ขึ้นรถ",
    UDim2.fromOffset(24, 354),
    UDim2.fromOffset(142, 34),
    COLORS.button
)
onWaterButton.TextSize = 9

local friendButton = makeButton(
    "FindFriend",
    "ค้นหาผู้เล่น",
    UDim2.fromOffset(174, 354),
    UDim2.fromOffset(142, 34),
    COLORS.button
)

local teleportFriendButton = makeButton(
    "TeleportFriend",
    "วาปไปหาเพื่อน",
    UDim2.fromOffset(24, 394),
    UDim2.fromOffset(292, 30),
    COLORS.activeBlue
)
teleportFriendButton.TextSize = 10

do
    local teleportGradient = Instance.new("UIGradient")
    teleportGradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, COLORS.purpleDark),
        ColorSequenceKeypoint.new(0.52, COLORS.purple),
        ColorSequenceKeypoint.new(1, COLORS.blue),
    })
    teleportGradient.Rotation = 0
    teleportGradient.Offset = Vector2.new(-0.45, 0)
    teleportGradient.Parent = teleportFriendButton

    TweenService:Create(
        teleportGradient,
        TweenInfo.new(2.8, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false),
        {Offset = Vector2.new(0.45, 0)}
    ):Play()

    local teleportStroke = teleportFriendButton:FindFirstChildOfClass("UIStroke")
    if teleportStroke then
        TweenService:Create(
            teleportStroke,
            TweenInfo.new(1.15, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
            {Transparency = 0.18, Thickness = 1.9}
        ):Play()
    end
end

STATE.teleportLocationButton = makeButton(
    "TeleportLocations",
    "วาปสถานที่",
    UDim2.fromOffset(24, 434),
    UDim2.fromOffset(292, 30),
    COLORS.activeBlue
)
STATE.teleportLocationButton.TextSize = 10

local voiceMonitorButton = makeButton(
    "VoiceMonitor",
    "ไมค์  /  ผู้พูด",
    UDim2.fromOffset(24, 474),
    UDim2.fromOffset(292, 32),
    COLORS.button
)
voiceMonitorButton.TextSize = 10

local parkButton = makeButton(
    "ParkVehicleToggle",
    "จอดค้าง  •  ปิด",
    UDim2.fromOffset(24, 514),
    UDim2.fromOffset(142, 34),
    COLORS.button
)
parkButton.TextSize = 9

local cubeButton = makeButton(
    "CubePlatformToggle",
    "สร้าง Cube",
    UDim2.fromOffset(174, 514),
    UDim2.fromOffset(142, 34),
    COLORS.activeBlue
)
cubeButton.TextSize = 10

STATE.voicePanel = nil
STATE.voiceStatusLabel = nil
STATE.voiceList = nil
STATE.voicePanelHint = nil
STATE.voiceTrackers = {}
STATE.voiceRows = {}
STATE.voiceMonitorEnabled = false
STATE.voiceMonitorConnection = nil
STATE.voiceRefreshAccumulator = 0
STATE.startVoiceMonitor = nil
STATE.stopVoiceMonitor = nil
STATE.selectPlayerForMarker = nil
local hint = Instance.new("TextLabel")
hint.Name = "Hint"
hint.BackgroundColor3 = COLORS.panelInner
hint.BackgroundTransparency = 0.36
hint.BorderSizePixel = 0
hint.Position = UDim2.fromOffset(24, 410)
hint.Size = UDim2.fromOffset(292, 14)
hint.Font = Enum.Font.GothamMedium
hint.Text = "W A S D  •  Space / Ctrl"
hint.TextColor3 = COLORS.muted
hint.TextSize = 8
hint.ZIndex = 3
hint.Parent = body
hint.Visible = false
addCorner(hint, 8)

-- Player finder popup.
local friendPanel = Instance.new("Frame")
friendPanel.Name = "FriendFinderPanel"
friendPanel.Position = UDim2.fromOffset(14, 62)
friendPanel.Size = UDim2.fromOffset(312, 440)
friendPanel.BackgroundColor3 = COLORS.panelTop
friendPanel.BackgroundTransparency = 0.24
friendPanel.BorderSizePixel = 0
friendPanel.Visible = false
friendPanel.ZIndex = 20
friendPanel.ClipsDescendants = true
friendPanel.Parent = frame
addCorner(friendPanel, 13)
addStroke(friendPanel, COLORS.purple, 0.18)
do
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new(COLORS.panelTop, COLORS.panelInner)
    gradient.Rotation = 35
    gradient.Parent = friendPanel
end

local friendHeader = Instance.new("TextLabel")
friendHeader.Name = "Header"
friendHeader.BackgroundTransparency = 1
friendHeader.Position = UDim2.fromOffset(12, 10)
friendHeader.Size = UDim2.fromOffset(240, 25)
friendHeader.Font = Enum.Font.GothamBold
friendHeader.Text = "ผู้เล่น"
friendHeader.TextColor3 = COLORS.text
friendHeader.TextSize = 14
friendHeader.TextXAlignment = Enum.TextXAlignment.Left
friendHeader.ZIndex = 21
friendHeader.Parent = friendPanel

local friendCloseButton = Instance.new("TextButton")
friendCloseButton.Name = "Close"
friendCloseButton.Position = UDim2.fromOffset(276, 9)
friendCloseButton.Size = UDim2.fromOffset(27, 27)
friendCloseButton.BackgroundColor3 = COLORS.button
friendCloseButton.BackgroundTransparency = 0.30
friendCloseButton.BorderSizePixel = 0
friendCloseButton.Font = Enum.Font.GothamBold
friendCloseButton.Text = "×"
friendCloseButton.TextColor3 = COLORS.text
friendCloseButton.TextSize = 20
friendCloseButton.ZIndex = 22
friendCloseButton.Parent = friendPanel
addCorner(friendCloseButton, 8)
addStroke(friendCloseButton, COLORS.blue, 0.55)

local friendSearchBox = Instance.new("TextBox")
friendSearchBox.Name = "Search"
friendSearchBox.Position = UDim2.fromOffset(10, 48)
friendSearchBox.Size = UDim2.fromOffset(292, 34)
friendSearchBox.BackgroundColor3 = COLORS.panelInner
friendSearchBox.BackgroundTransparency = 0.30
friendSearchBox.BorderSizePixel = 0
friendSearchBox.ClearTextOnFocus = false
friendSearchBox.Font = Enum.Font.Gotham
friendSearchBox.PlaceholderText = "ค้นหาชื่อ..."
friendSearchBox.PlaceholderColor3 = COLORS.muted
friendSearchBox.Text = ""
friendSearchBox.TextColor3 = COLORS.text
friendSearchBox.TextSize = 11
friendSearchBox.TextXAlignment = Enum.TextXAlignment.Left
friendSearchBox.ZIndex = 21
friendSearchBox.Parent = friendPanel
addCorner(friendSearchBox, 9)
do
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft = UDim.new(0, 10)
    padding.Parent = friendSearchBox
end
addStroke(friendSearchBox, COLORS.purpleDark, 0.68)

local friendCountLabel = Instance.new("TextLabel")
friendCountLabel.Name = "PlayerCount"
friendCountLabel.BackgroundTransparency = 1
friendCountLabel.Position = UDim2.fromOffset(12, 88)
friendCountLabel.Size = UDim2.fromOffset(288, 16)
friendCountLabel.Font = Enum.Font.GothamMedium
friendCountLabel.Text = "ผู้เล่น"
friendCountLabel.TextColor3 = COLORS.muted
friendCountLabel.TextSize = 9
friendCountLabel.TextXAlignment = Enum.TextXAlignment.Left
friendCountLabel.ZIndex = 21
friendCountLabel.Parent = friendPanel

local clearMarkerButton = Instance.new("TextButton")
clearMarkerButton.Name = "ClearMarker"
clearMarkerButton.Position = UDim2.fromOffset(10, 110)
clearMarkerButton.Size = UDim2.fromOffset(292, 32)
clearMarkerButton.BackgroundColor3 = COLORS.activeBlue
clearMarkerButton.BackgroundTransparency = 0.30
clearMarkerButton.BorderSizePixel = 0
clearMarkerButton.Font = Enum.Font.GothamBold
clearMarkerButton.Text = "ล้างหมุด"
clearMarkerButton.TextColor3 = COLORS.cyan
clearMarkerButton.TextSize = 10
clearMarkerButton.ZIndex = 21
clearMarkerButton.Parent = friendPanel
addCorner(clearMarkerButton, 8)
addStroke(clearMarkerButton, COLORS.blue, 0.55)

local friendList = Instance.new("ScrollingFrame")
friendList.Name = "PlayerList"
friendList.Position = UDim2.fromOffset(10, 150)
friendList.Size = UDim2.fromOffset(292, 250)
friendList.BackgroundColor3 = COLORS.panelInner
friendList.BackgroundTransparency = 0.34
friendList.BorderSizePixel = 0
friendList.ScrollBarThickness = 4
friendList.ScrollBarImageColor3 = COLORS.purple
friendList.CanvasSize = UDim2.new()
friendList.AutomaticCanvasSize = Enum.AutomaticSize.Y
friendList.ZIndex = 21
friendList.Parent = friendPanel
addCorner(friendList, 9)

local friendListLayout = Instance.new("UIListLayout")
friendListLayout.Padding = UDim.new(0, 5)
friendListLayout.SortOrder = Enum.SortOrder.LayoutOrder
friendListLayout.Parent = friendList
do
    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 5)
    padding.PaddingBottom = UDim.new(0, 5)
    padding.PaddingLeft = UDim.new(0, 5)
    padding.PaddingRight = UDim.new(0, 5)
    padding.Parent = friendList
end

local friendPanelHint = Instance.new("TextLabel")
friendPanelHint.BackgroundTransparency = 1
friendPanelHint.Position = UDim2.fromOffset(12, 408)
friendPanelHint.Size = UDim2.fromOffset(288, 18)
friendPanelHint.Font = Enum.Font.GothamMedium
friendPanelHint.Text = "แตะชื่อเพื่อปักหมุด"
friendPanelHint.TextColor3 = COLORS.muted
friendPanelHint.TextSize = 8
friendPanelHint.ZIndex = 21
friendPanelHint.Parent = friendPanel

-- Voice monitor popup.
STATE.voicePanel = Instance.new("Frame")
STATE.voicePanel.Name = "VoiceMonitorPanel"
STATE.voicePanel.Position = UDim2.fromOffset(14, 62)
STATE.voicePanel.Size = UDim2.fromOffset(312, 440)
STATE.voicePanel.BackgroundColor3 = COLORS.panelTop
STATE.voicePanel.BackgroundTransparency = 0.24
STATE.voicePanel.BorderSizePixel = 0
STATE.voicePanel.Visible = false
STATE.voicePanel.ZIndex = 30
STATE.voicePanel.ClipsDescendants = true
STATE.voicePanel.Parent = frame
addCorner(STATE.voicePanel, 13)
addStroke(STATE.voicePanel, COLORS.purple, 0.18)
do
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new(COLORS.panelTop, COLORS.panelInner)
    gradient.Rotation = 35
    gradient.Parent = STATE.voicePanel
end

local voiceHeader = Instance.new("TextLabel")
voiceHeader.Name = "Header"
voiceHeader.BackgroundTransparency = 1
voiceHeader.Position = UDim2.fromOffset(12, 10)
voiceHeader.Size = UDim2.fromOffset(240, 25)
voiceHeader.Font = Enum.Font.GothamBold
voiceHeader.Text = "ไมค์"
voiceHeader.TextColor3 = COLORS.text
voiceHeader.TextSize = 14
voiceHeader.TextXAlignment = Enum.TextXAlignment.Left
voiceHeader.ZIndex = 31
voiceHeader.Parent = STATE.voicePanel

local voiceCloseButton = Instance.new("TextButton")
voiceCloseButton.Name = "Close"
voiceCloseButton.Position = UDim2.fromOffset(276, 9)
voiceCloseButton.Size = UDim2.fromOffset(27, 27)
voiceCloseButton.BackgroundColor3 = COLORS.button
voiceCloseButton.BackgroundTransparency = 0.30
voiceCloseButton.BorderSizePixel = 0
voiceCloseButton.Font = Enum.Font.GothamBold
voiceCloseButton.Text = "×"
voiceCloseButton.TextColor3 = COLORS.text
voiceCloseButton.TextSize = 20
voiceCloseButton.ZIndex = 32
voiceCloseButton.Parent = STATE.voicePanel
addCorner(voiceCloseButton, 8)
addStroke(voiceCloseButton, COLORS.blue, 0.55)

STATE.voiceStatusLabel = Instance.new("TextLabel")
STATE.voiceStatusLabel.Name = "VoiceStatus"
STATE.voiceStatusLabel.BackgroundTransparency = 1
STATE.voiceStatusLabel.Position = UDim2.fromOffset(12, 43)
STATE.voiceStatusLabel.Size = UDim2.fromOffset(288, 17)
STATE.voiceStatusLabel.Font = Enum.Font.GothamMedium
STATE.voiceStatusLabel.Text = "กำลังตรวจสอบ..."
STATE.voiceStatusLabel.TextColor3 = COLORS.cyan
STATE.voiceStatusLabel.TextSize = 9
STATE.voiceStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
STATE.voiceStatusLabel.ZIndex = 31
STATE.voiceStatusLabel.Parent = STATE.voicePanel

STATE.voiceList = Instance.new("ScrollingFrame")
STATE.voiceList.Name = "VoicePlayerList"
STATE.voiceList.Position = UDim2.fromOffset(10, 68)
STATE.voiceList.Size = UDim2.fromOffset(292, 326)
STATE.voiceList.BackgroundColor3 = COLORS.panelInner
STATE.voiceList.BackgroundTransparency = 0.34
STATE.voiceList.BorderSizePixel = 0
STATE.voiceList.ScrollBarThickness = 4
STATE.voiceList.ScrollBarImageColor3 = COLORS.purple
STATE.voiceList.CanvasSize = UDim2.new()
STATE.voiceList.AutomaticCanvasSize = Enum.AutomaticSize.Y
STATE.voiceList.ZIndex = 31
STATE.voiceList.Parent = STATE.voicePanel
addCorner(STATE.voiceList, 9)

local voiceListLayout = Instance.new("UIListLayout")
voiceListLayout.Padding = UDim.new(0, 5)
voiceListLayout.SortOrder = Enum.SortOrder.LayoutOrder
voiceListLayout.Parent = STATE.voiceList
do
    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 5)
    padding.PaddingBottom = UDim.new(0, 5)
    padding.PaddingLeft = UDim.new(0, 5)
    padding.PaddingRight = UDim.new(0, 5)
    padding.Parent = STATE.voiceList
end

STATE.voicePanelHint = Instance.new("TextLabel")
STATE.voicePanelHint.BackgroundTransparency = 1
STATE.voicePanelHint.Position = UDim2.fromOffset(12, 402)
STATE.voicePanelHint.Size = UDim2.fromOffset(288, 22)
STATE.voicePanelHint.Font = Enum.Font.GothamMedium
STATE.voicePanelHint.Text = "พูด = พบเสียง  •  ไมค์ = เปิดอยู่"
STATE.voicePanelHint.TextColor3 = COLORS.muted
STATE.voicePanelHint.TextSize = 8
STATE.voicePanelHint.TextWrapped = true
STATE.voicePanelHint.ZIndex = 31
STATE.voicePanelHint.Parent = STATE.voicePanel

-- Direction marker shown over the game view.
local markerFrame = Instance.new("Frame")
markerFrame.Name = "PlayerDirectionMarker"
markerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
markerFrame.Size = UDim2.fromOffset(180, 46)
markerFrame.BackgroundColor3 = COLORS.panel
markerFrame.BackgroundTransparency = 0.24
markerFrame.BorderSizePixel = 0
markerFrame.Visible = false
markerFrame.ZIndex = 1000
markerFrame.Parent = gui
addCorner(markerFrame, 11)
addStroke(markerFrame, COLORS.purple, 0.10)

do
    local gradient = Instance.new("UIGradient")
    gradient.Color = ColorSequence.new(COLORS.panelTop, COLORS.panelInner)
    gradient.Rotation = 0
    gradient.Parent = markerFrame
end

local markerArrow = Instance.new("TextLabel")
markerArrow.Name = "Arrow"
markerArrow.BackgroundTransparency = 1
markerArrow.Position = UDim2.fromOffset(4, 4)
markerArrow.Size = UDim2.fromOffset(38, 38)
markerArrow.Font = Enum.Font.GothamBold
markerArrow.Text = "›"
markerArrow.TextColor3 = COLORS.cyan
markerArrow.TextSize = 30
markerArrow.ZIndex = 1001
markerArrow.Parent = markerFrame

local markerInfo = Instance.new("TextLabel")
markerInfo.Name = "TargetInfo"
markerInfo.BackgroundTransparency = 1
markerInfo.Position = UDim2.fromOffset(46, 4)
markerInfo.Size = UDim2.fromOffset(128, 38)
markerInfo.Font = Enum.Font.GothamBold
markerInfo.Text = "ผู้เล่น\n-- สตัด"
markerInfo.TextColor3 = COLORS.text
markerInfo.TextSize = 9
markerInfo.TextXAlignment = Enum.TextXAlignment.Left
markerInfo.TextYAlignment = Enum.TextYAlignment.Center
markerInfo.TextWrapped = true
markerInfo.ZIndex = 1001
markerInfo.Parent = markerFrame

--// GLASS POPUP MOTION -------------------------------------------------------
-- Animate popup visibility without changing any feature logic or panel content.
local function attachPopupMotion(panel)
    local basePosition = panel.Position
    local baseSize = panel.Size
    local panelStroke = panel:FindFirstChildOfClass("UIStroke")
    local activeTween
    local changeToken = 0
    local suppressVisibilityEvent = false

    panel:GetPropertyChangedSignal("Visible"):Connect(function()
        if suppressVisibilityEvent then
            suppressVisibilityEvent = false
            return
        end

        changeToken += 1
        local token = changeToken

        if activeTween then
            activeTween:Cancel()
            activeTween = nil
        end

        if panel.Visible then
            panel.Position = basePosition + UDim2.fromOffset(0, 12)
            panel.Size = UDim2.fromOffset(baseSize.X.Offset * 0.94, baseSize.Y.Offset * 0.94)
            panel.BackgroundTransparency = 0.60
            if panelStroke then
                panelStroke.Transparency = 0.92
            end

            activeTween = TweenService:Create(
                panel,
                TweenInfo.new(0.34, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
                {
                    Position = basePosition,
                    Size = baseSize,
                    BackgroundTransparency = 0.24,
                }
            )
            activeTween:Play()

            if panelStroke then
                TweenService:Create(
                    panelStroke,
                    TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                    {Transparency = 0.18, Thickness = 1.4}
                ):Play()
            end
        else
            -- Keep the panel visible only for the short exit animation.
            suppressVisibilityEvent = true
            panel.Visible = true

            activeTween = TweenService:Create(
                panel,
                TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                {
                    Position = basePosition + UDim2.fromOffset(0, 8),
                    Size = UDim2.fromOffset(baseSize.X.Offset * 0.97, baseSize.Y.Offset * 0.97),
                    BackgroundTransparency = 1,
                }
            )
            activeTween:Play()

            if panelStroke then
                TweenService:Create(
                    panelStroke,
                    TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                    {Transparency = 1}
                ):Play()
            end

            activeTween.Completed:Once(function()
                if token == changeToken and panel.Parent then
                    suppressVisibilityEvent = true
                    panel.Visible = false
                    panel.Position = basePosition
                    panel.Size = baseSize
                    panel.BackgroundTransparency = 0.24
                    if panelStroke then
                        panelStroke.Transparency = 0.18
                    end
                end
            end)
        end
    end)
end

attachPopupMotion(friendPanel)
attachPopupMotion(STATE.voicePanel)

--// COLLAPSE / EXPAND --------------------------------------------------------
STATE.expanded = true
STATE.expandedSize = UDim2.fromOffset(340, 612)
STATE.collapsedSize = UDim2.fromOffset(340, 54)
STATE.collapseTween = nil
collapseButton.Activated:Connect(function()
    STATE.expanded = not STATE.expanded

    if STATE.collapseTween then
        STATE.collapseTween:Cancel()
    end

    if STATE.expanded then
        body.Visible = true
        friendPanel.Visible = false
        STATE.voicePanel.Visible = false
        if STATE.stopVoiceMonitor then STATE.stopVoiceMonitor() end
        collapseButton.Text = "−"
        STATE.collapseTween = TweenService:Create(
            frame,
            TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
            {Size = STATE.expandedSize}
        )
        STATE.collapseTween:Play()
    else
        friendPanel.Visible = false
        STATE.voicePanel.Visible = false
        if STATE.stopVoiceMonitor then STATE.stopVoiceMonitor() end
        body.Visible = false
        collapseButton.Text = "+"
        STATE.collapseTween = TweenService:Create(
            frame,
            TweenInfo.new(0.22, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
            {Size = STATE.collapsedSize}
        )
        STATE.collapseTween:Play()
        STATE.collapseTween.Completed:Once(function()
            if not STATE.expanded and body.Parent then
                body.Visible = false
            end
        end)
    end
end)

--// DRAG WINDOW --------------------------------------------------------------
STATE.dragging = false
STATE.dragInput = nil
STATE.dragStart = nil
local startPosition = nil

topBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        STATE.dragging = true
        STATE.dragStart = input.Position
        startPosition = frame.Position

        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                STATE.dragging = false
            end
        end)
    end
end)

topBar.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        STATE.dragInput = input
    end
end)

STATE.dragConnection = UserInputService.InputChanged:Connect(function(input)
    if STATE.dragging and STATE.dragInput and input == STATE.dragInput and STATE.dragStart and startPosition then
        local delta = input.Position - STATE.dragStart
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
STATE.speedLevel = 1

STATE.currentCharacter = nil
STATE.currentHumanoid = nil
STATE.currentRoot = nil
STATE.onWaterEnabled = false
local vehicleState
STATE.diedConnection = nil
STATE.seatedConnection = nil
STATE.keyState = {}
STATE.guiAscendHeld = false
STATE.guiDescendHeld = false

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
    vehicleMode = false,
    vehicleSeatPart = nil,
}

local function isPressInput(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

upButton.InputBegan:Connect(function(input)
    if isPressInput(input) then
        STATE.guiAscendHeld = true
        upButton.BackgroundColor3 = COLORS.panelTop
    end
end)

upButton.InputEnded:Connect(function(input)
    if isPressInput(input) then
        STATE.guiAscendHeld = false
        upButton.BackgroundColor3 = COLORS.button
    end
end)

downButton.InputBegan:Connect(function(input)
    if isPressInput(input) then
        STATE.guiDescendHeld = true
        downButton.BackgroundColor3 = COLORS.panelTop
    end
end)

downButton.InputEnded:Connect(function(input)
    if isPressInput(input) then
        STATE.guiDescendHeld = false
        downButton.BackgroundColor3 = COLORS.button
    end
end)

local function getFlightSpeed()
    return 16 + ((STATE.speedLevel - 1) * 8)
end

local function updateSpeedLabel()
    speedLabel.Text = tostring(STATE.speedLevel)
end

local function updateFlyButton()
    if flight.active then
        flyButton.Text = flight.vehicleMode and "บินรถ  •  เปิด" or "บิน  •  เปิด"
        flyButton.BackgroundColor3 = COLORS.activeGreen
        flyButton.TextColor3 = COLORS.green
    else
        flyButton.Text = "บิน  •  ปิด"
        flyButton.BackgroundColor3 = COLORS.button
        flyButton.TextColor3 = COLORS.text
    end
end

local function clearKeyState()
    table.clear(STATE.keyState)
    STATE.guiAscendHeld = false
    STATE.guiDescendHeld = false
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
    flight.vehicleMode = false
    flight.vehicleSeatPart = nil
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
        local rootLook = STATE.currentRoot and STATE.currentRoot.CFrame.LookVector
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

    if STATE.keyState[Enum.KeyCode.W] then
        direction += flatLook
    end
    if STATE.keyState[Enum.KeyCode.S] then
        direction -= flatLook
    end
    if STATE.keyState[Enum.KeyCode.D] then
        direction += flatRight
    end
    if STATE.keyState[Enum.KeyCode.A] then
        direction -= flatRight
    end
    if STATE.keyState[Enum.KeyCode.Space] or STATE.guiAscendHeld then
        direction += Vector3.yAxis
    end
    if STATE.keyState[Enum.KeyCode.LeftControl] or STATE.guiDescendHeld then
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

    local character = STATE.currentCharacter
    local humanoid = STATE.currentHumanoid

    if not character or not character.Parent
        or not humanoid or not humanoid.Parent
        or humanoid.Health <= 0 then
        flyButton.Text = "ไม่พบตัวละคร"
        task.delay(1, updateFlyButton)
        return false
    end

    -- If seated in a detected vehicle, attach the flight movers to the
    -- vehicle's assembly root so the whole welded vehicle is controlled.
    local vehicleMode = vehicleState.isVehicle
        and vehicleState.seatPart ~= nil
        and humanoid.SeatPart == vehicleState.seatPart
        and vehicleState.root ~= nil
        and vehicleState.root.Parent ~= nil

    local root = vehicleMode and vehicleState.root or STATE.currentRoot

    if not root or not root.Parent or root.Anchored then
        flyButton.Text = vehicleMode and "ไม่พบจุดควบคุมรถ" or "ไม่พบตัวละคร"
        task.delay(1.5, updateFlyButton)
        return false
    end

    stopFlight()

    local attachment = Instance.new("Attachment")
    attachment.Name = vehicleMode and "SeaMuwwVehicleFlyAttachment" or "SeaMuwwFlyAttachment"
    attachment.Parent = root

    local linearVelocity = Instance.new("LinearVelocity")
    linearVelocity.Name = vehicleMode and "SeaMuwwVehicleFlyVelocity" or "SeaMuwwFlyVelocity"
    linearVelocity.Attachment0 = attachment
    linearVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
    linearVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
    linearVelocity.VectorVelocity = Vector3.zero
    linearVelocity.ForceLimitsEnabled = false
    linearVelocity.Parent = root

    local alignOrientation = Instance.new("AlignOrientation")
    alignOrientation.Name = vehicleMode and "SeaMuwwVehicleFlyOrientation" or "SeaMuwwFlyOrientation"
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
    flight.vehicleMode = vehicleMode
    flight.vehicleSeatPart = vehicleMode and vehicleState.seatPart or nil
    flight.attachment = attachment
    flight.linearVelocity = linearVelocity
    flight.alignOrientation = alignOrientation

    if not vehicleMode then
        flight.originalPlatformStand = humanoid.PlatformStand
        flight.originalAutoRotate = humanoid.AutoRotate
        flight.originalWalkSpeed = humanoid.WalkSpeed
        flight.originalJumpPower = humanoid.JumpPower
        flight.originalJumpHeight = humanoid.JumpHeight

        humanoid.PlatformStand = false
        humanoid.AutoRotate = false
        humanoid.WalkSpeed = 0
        humanoid.JumpPower = 0
        humanoid.JumpHeight = 0
        humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
    end

    flight.heartbeatConnection = RunService.Heartbeat:Connect(function()
        if not flight.active then
            return
        end

        if not humanoid.Parent or humanoid.Health <= 0 or not root.Parent then
            stopFlight()
            return
        end

        if vehicleMode and humanoid.SeatPart ~= flight.vehicleSeatPart then
            stopFlight()
            return
        end

        local camera = workspace.CurrentCamera
        if not camera then
            linearVelocity.VectorVelocity = Vector3.zero
            return
        end

        local direction = getMovementDirection(camera)

        if not vehicleMode and direction.Magnitude == 0
            and humanoid.MoveDirection.Magnitude > 0 then
            local move = humanoid.MoveDirection
            direction = Vector3.new(move.X, 0, move.Z)
        end

        if direction.Magnitude > 1 then
            direction = direction.Unit
        end

        if STATE.onWaterEnabled then
            direction = Vector3.new(direction.X, 0, direction.Z)
            if direction.Magnitude > 1 then
                direction = direction.Unit
            end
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

--// PLAYER FINDER -----------------------------------------------------------
STATE.selectedPlayer = nil
STATE.friendRows = {}
STATE.friendStatusCache = {}
STATE.friendPanelMode = "marker"
STATE.teleportLocations = {
    {name = "ขายปลา", position = Vector3.new(-12.1, 3.2, -30.2)},
    {name = "ตกปลาเกาะตะปู", position = Vector3.new(1497, 92.3, 1046)},
    {name = "ตกปลาเกาะหิน", position = Vector3.new(199.8, 6.2, -726.5)},
    {name = "ร้านขายของทั่วไป", position = Vector3.new(-751, 6.4, 1274.5)},
    {name = "แพ1", position = Vector3.new(3.1, 3.2, 284.5)},
    {name = "แพ2", position = Vector3.new(128, 3.2, 183)},
    {name = "ร้านอาหาร", position = Vector3.new(33.2, 7.2, 540.6)},
}

local function clearPlayerMarker()
    STATE.selectedPlayer = nil
    markerFrame.Visible = false
    markerInfo.Text = "ผู้เล่น\n-- สตัด"
end

local function closeFriendPanel()
    friendPanel.Visible = false
    body.Visible = true
end

STATE.selectPlayerForMarker = function(targetPlayer)
    if not targetPlayer or targetPlayer == player or targetPlayer.Parent ~= Players then
        return
    end

    if STATE.voicePanel then
        STATE.voicePanel.Visible = false
    end
    if STATE.stopVoiceMonitor then
        STATE.stopVoiceMonitor()
    end

    STATE.selectedPlayer = targetPlayer
    markerFrame.Visible = true
    markerInfo.Text = targetPlayer.DisplayName .. "\nกำลังค้นหาตำแหน่ง..."
    closeFriendPanel()
end

STATE.teleportInProgress = false

local function findTeleportGroundY(position, ignoreList, fallbackY)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignoreList or {}
    params.IgnoreWater = true
    pcall(function()
        params.RespectCanCollide = true
    end)

    -- Start well above the sampled point so the ray can still find terrain
    -- when the route crosses hills, rooftops or elevated platforms.
    local origin = Vector3.new(position.X, position.Y + 5000, position.Z)
    local result = workspace:Raycast(origin, Vector3.new(0, -10000, 0), params)
    if result then
        return result.Position.Y
    end
    return fallbackY
end

local function makeTeleportFacingCFrame(position, direction, fallbackCFrame)
    local flatDirection = Vector3.new(direction.X, 0, direction.Z)
    if flatDirection.Magnitude < 0.001 then
        if fallbackCFrame then
            flatDirection = Vector3.new(
                fallbackCFrame.LookVector.X,
                0,
                fallbackCFrame.LookVector.Z
            )
        end
        if flatDirection.Magnitude < 0.001 then
            flatDirection = Vector3.new(0, 0, -1)
        end
    end
    return CFrame.lookAt(position, position + flatDirection.Unit, Vector3.yAxis)
end

local function getTeleportVehicleContext(humanoid)
    local seatPart = humanoid and humanoid.SeatPart
    if not seatPart or not seatPart.Parent then
        return nil, "ต้องนั่งอยู่ในรถก่อน"
    end

    local detectedVehicle = vehicleState
        and vehicleState.seatPart == seatPart
        and vehicleState.isVehicle == true
    if not detectedVehicle and not seatPart:IsA("VehicleSeat") then
        return nil, "ไม่พบรถที่รองรับระบบนี้"
    end

    local vehicleRoot = seatPart.AssemblyRootPart
    if not vehicleRoot or not vehicleRoot.Parent then
        vehicleRoot = vehicleState and vehicleState.root or nil
    end
    if not vehicleRoot or not vehicleRoot.Parent then
        return nil, "ไม่พบแกนหลักของรถ"
    end
    if vehicleRoot.Anchored then
        return nil, "รถถูกยึดตำแหน่งอยู่"
    end

    -- Find the nearest model that contains both the occupied seat and the
    -- actual assembly root, so PivotTo moves the complete vehicle together.
    local vehicleModel = nil
    local ancestor = seatPart.Parent
    while ancestor do
        if ancestor:IsA("Model") and vehicleRoot:IsDescendantOf(ancestor) then
            vehicleModel = ancestor
            break
        end
        ancestor = ancestor.Parent
    end
    if not vehicleModel then
        local fallbackModel = vehicleState and vehicleState.model or nil
        if fallbackModel and fallbackModel.Parent
            and vehicleRoot:IsDescendantOf(fallbackModel)
            and seatPart:IsDescendantOf(fallbackModel) then
            vehicleModel = fallbackModel
        else
            return nil, "ไม่พบโมเดลรถที่ครอบคลุมที่นั่งและตัวรถ"
        end
    end

    return {
        seatPart = seatPart,
        root = vehicleRoot,
        model = vehicleModel,
    }
end

local function getVehicleVerticalBounds(vehicleModel, vehicleRoot)
    local parts = {}
    local seen = {}
    local function addPart(part)
        if part and part:IsA("BasePart") and not seen[part] then
            seen[part] = true
            table.insert(parts, part)
        end
    end

    if vehicleModel and vehicleModel.Parent then
        for _, descendant in ipairs(vehicleModel:GetDescendants()) do
            addPart(descendant)
        end
    end
    addPart(vehicleRoot)

    local ok, connected = pcall(function()
        return vehicleRoot:GetConnectedParts(true)
    end)
    if ok and connected then
        for _, part in ipairs(connected) do
            local localCharacter = player.Character
            if not localCharacter or not part:IsDescendantOf(localCharacter) then
                addPart(part)
            end
        end
    end

    local minY = math.huge
    local maxY = -math.huge
    for _, part in ipairs(parts) do
        local cf = part.CFrame
        local size = part.Size
        local halfHeight =
            math.abs(cf.RightVector.Y) * size.X * 0.5
            + math.abs(cf.UpVector.Y) * size.Y * 0.5
            + math.abs(cf.LookVector.Y) * size.Z * 0.5
        minY = math.min(minY, part.Position.Y - halfHeight)
        maxY = math.max(maxY, part.Position.Y + halfHeight)
    end

    if minY == math.huge then
        local halfHeight = vehicleRoot.Size.Y * 0.5
        minY = vehicleRoot.Position.Y - halfHeight
        maxY = vehicleRoot.Position.Y + halfHeight
    end

    return minY, maxY, parts
end

local function teleportToPlayer(targetPlayer, locationData)
    local isLocation = type(locationData) == "table"
        and type(locationData.name) == "string"
        and typeof(locationData.position) == "Vector3"
    local destinationName = isLocation and locationData.name
        or (targetPlayer and targetPlayer.DisplayName or "ปลายทาง")

    local function showTeleportError(message)
        friendPanelHint.Text = message
        friendPanelHint.TextColor3 = COLORS.red
        STATE.teleportInProgress = false
        return false
    end

    if STATE.teleportInProgress then
        return showTeleportError("กำลังเดินทางอยู่ รอสักครู่")
    end
    if not isLocation
        and (not targetPlayer or targetPlayer == player or targetPlayer.Parent ~= Players) then
        return showTeleportError("ไม่พบผู้เล่นหรือสถานที่ปลายทาง")
    end

    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local characterRoot = character and (
        character:FindFirstChild("HumanoidRootPart")
        or character.PrimaryPart
    )
    if not character or not humanoid or humanoid.Health <= 0
        or not characterRoot or not characterRoot:IsA("BasePart") then
        return showTeleportError("ตัวละครของคุณยังไม่พร้อม")
    end

    -- The vehicle remains the player's current vehicle for the entire route.
    local vehicle, vehicleError = getTeleportVehicleContext(humanoid)
    if not vehicle then
        return showTeleportError(vehicleError or "ต้องนั่งอยู่ในรถก่อน")
    end
    if STATE.onWaterEnabled then
        return showTeleportError("ปิด OnWater ก่อนเริ่มเดินทาง")
    end

    local vehicleRoot = vehicle.root
    local vehicleModel = vehicle.model
    local seatPart = vehicle.seatPart
    if vehicleRoot == characterRoot then
        return showTeleportError("ไม่สามารถใช้ตัวละครเป็นแกนหลักของรถได้")
    end

    local targetCharacter = nil
    if not isLocation then
        targetCharacter = targetPlayer.Character
    end
    local targetHumanoid = targetCharacter and targetCharacter:FindFirstChildOfClass("Humanoid")
    local targetRoot = targetCharacter and (
        targetCharacter:FindFirstChild("HumanoidRootPart")
        or targetCharacter.PrimaryPart
    )
    if not isLocation and (
        not targetHumanoid or targetHumanoid.Health <= 0
        or not targetRoot or not targetRoot:IsA("BasePart")
    ) then
        return showTeleportError("ผู้เล่นยังไม่มีตัวละคร")
    end

    local boundsOk, vehicleBottomY, vehicleTopY, vehicleParts = pcall(function()
        return getVehicleVerticalBounds(vehicleModel, vehicleRoot)
    end)
    if not boundsOk or type(vehicleBottomY) ~= "number"
        or type(vehicleTopY) ~= "number" or type(vehicleParts) ~= "table" then
        return showTeleportError("อ่านขนาดรถไม่สำเร็จ ลองลงจากรถแล้วขึ้นใหม่")
    end

    if flight.active then
        stopFlight()
    end

    -- LocalScript-only mode: Roblox controls vehicle network ownership.
    -- This script intentionally does not call server-only SetNetworkOwner APIs.
    STATE.teleportInProgress = true
    friendPanelHint.Text = "กำลังเริ่มระบบขับรถบิน..."
    friendPanelHint.TextColor3 = COLORS.cyan

    local travelSpeed = 200 / 1.008
    local SKY_CLEARANCE = 300
    local rootToBottomOffset = vehicleRoot.Position.Y - vehicleBottomY
    local landingOffset = 14
    local boundingBoxSize = vehicleRoot.Size
    local modelBoundsOk, modelBoundsSize = pcall(function()
        local _, size = vehicleModel:GetBoundingBox()
        return size
    end)
    if modelBoundsOk and typeof(modelBoundsSize) == "Vector3" then
        boundingBoxSize = modelBoundsSize
    end
    landingOffset = math.max(14, boundingBoxSize.Z * 0.5 + 8)

    local teleportIgnoreList = {character, vehicleModel}
    if targetCharacter then
        table.insert(teleportIgnoreList, targetCharacter)
    end

    local lastKnownGroundY = nil
    local startGroundY = nil
    local completedSuccessfully = false
    local controllerAttachment = nil
    local linearVelocity = nil
    local alignOrientation = nil

    local function transitIsValid()
        local destinationValid = isLocation or (
            targetPlayer ~= nil
            and targetPlayer.Parent == Players
            and targetPlayer.Character == targetCharacter
            and targetCharacter ~= nil
            and targetCharacter.Parent ~= nil
            and targetHumanoid ~= nil
            and targetHumanoid.Parent ~= nil
            and targetHumanoid.Health > 0
            and targetRoot ~= nil
            and targetRoot.Parent ~= nil
        )
        return player.Parent == Players
            and player.Character == character
            and character.Parent ~= nil
            and humanoid.Parent ~= nil
            and humanoid.Health > 0
            and humanoid.SeatPart == seatPart
            and seatPart.Parent ~= nil
            and vehicleRoot.Parent ~= nil
            and vehicleModel.Parent ~= nil
            and destinationValid
    end

    local function getSkyRootY(surfaceY)
        if type(surfaceY) ~= "number" or surfaceY ~= surfaceY then
            return nil
        end
        return surfaceY + SKY_CLEARANCE + rootToBottomOffset
    end

    local function setVehicleFacing(direction)
        if not alignOrientation or not alignOrientation.Parent then
            return
        end
        local flatDirection = Vector3.new(direction.X, 0, direction.Z)
        if flatDirection.Magnitude < 0.05 then
            local look = vehicleRoot.CFrame.LookVector
            flatDirection = Vector3.new(look.X, 0, look.Z)
        end
        if flatDirection.Magnitude < 0.05 then
            flatDirection = Vector3.new(0, 0, -1)
        end

        local pitch = math.clamp(direction.Y, -0.22, 0.22)
        local horizontalScale = math.sqrt(math.max(0, 1 - pitch * pitch))
        local facing = (flatDirection.Unit * horizontalScale + Vector3.yAxis * pitch).Unit
        alignOrientation.CFrame = CFrame.lookAt(Vector3.zero, facing, Vector3.yAxis)
    end

    local function approach(current, target, amount)
        if current < target then
            return math.min(target, current + amount)
        end
        return math.max(target, current - amount)
    end

    local function driveTo(destination, maxSpeed, acceleration, tolerance, requireSeat)
        local startedAt = os.clock()
        local initialDistance = (destination - vehicleRoot.Position).Magnitude
        local timeout = math.max(18, initialDistance / math.max(maxSpeed, 1) * 3 + 12)
        local commandedSpeed = 0

        while os.clock() - startedAt < timeout do
            if not vehicleRoot.Parent or not linearVelocity or not linearVelocity.Parent then
                return false
            end
            if requireSeat and not transitIsValid() then
                return false
            end

            local deltaTime = RunService.Heartbeat:Wait()
            local offset = destination - vehicleRoot.Position
            local distance = offset.Magnitude
            local actualSpeed = vehicleRoot.AssemblyLinearVelocity.Magnitude

            if distance <= tolerance and actualSpeed <= 7 then
                linearVelocity.VectorVelocity = Vector3.zero
                return true
            end

            if distance <= tolerance then
                commandedSpeed = approach(commandedSpeed, 0, acceleration * deltaTime)
                linearVelocity.VectorVelocity = Vector3.zero
            else
                local direction = offset.Unit
                local targetSpeed = math.min(
                    maxSpeed,
                    math.sqrt(2 * acceleration * math.max(distance - tolerance, 0))
                )
                commandedSpeed = approach(commandedSpeed, targetSpeed, acceleration * deltaTime)
                linearVelocity.VectorVelocity = direction * commandedSpeed
                setVehicleFacing(direction)
            end
        end

        return false
    end

    local function drivePath(path, maxSpeed, acceleration)
        if #path < 2 then
            return true
        end

        local totalDistance = 0
        for index = 2, #path do
            totalDistance += (path[index] - path[index - 1]).Magnitude
        end

        local startedAt = os.clock()
        local timeout = math.max(30, totalDistance / math.max(maxSpeed, 1) * 3 + 25)
        local pathIndex = 2
        local commandedSpeed = 0

        while os.clock() - startedAt < timeout do
            if not transitIsValid() then
                return false
            end

            local deltaTime = RunService.Heartbeat:Wait()
            local target = path[pathIndex]
            local offset = target - vehicleRoot.Position
            local distance = offset.Magnitude

            -- Look ahead to the next terrain sample so the car does not stop
            -- at every waypoint and can make smooth continuous turns.
            while pathIndex < #path and distance < 85 do
                pathIndex += 1
                target = path[pathIndex]
                offset = target - vehicleRoot.Position
                distance = offset.Magnitude
            end

            local isFinal = pathIndex == #path
            local actualSpeed = vehicleRoot.AssemblyLinearVelocity.Magnitude
            if isFinal and distance <= 7 and actualSpeed <= 8 then
                linearVelocity.VectorVelocity = Vector3.zero
                return true
            end

            if distance > 0.05 then
                local direction = offset.Unit
                local targetSpeed = maxSpeed
                if isFinal then
                    targetSpeed = math.min(
                        maxSpeed,
                        math.sqrt(2 * acceleration * math.max(distance - 7, 0))
                    )
                end
                commandedSpeed = approach(commandedSpeed, targetSpeed, acceleration * deltaTime)
                linearVelocity.VectorVelocity = direction * commandedSpeed
                setVehicleFacing(direction)
            else
                linearVelocity.VectorVelocity = Vector3.zero
            end
        end

        return false
    end

    local function getCurrentLanding()
        if not transitIsValid() then
            return nil
        end

        if isLocation then
            local locationPosition = locationData.position
            local groundY = findTeleportGroundY(
                locationPosition,
                teleportIgnoreList,
                locationPosition.Y - rootToBottomOffset
            )
            return nil, locationPosition, groundY
        end

        local liveTargetRoot = targetCharacter:FindFirstChild("HumanoidRootPart")
            or targetCharacter.PrimaryPart
        if not liveTargetRoot or not liveTargetRoot:IsA("BasePart") then
            return nil
        end

        local offsetPosition = (
            liveTargetRoot.CFrame * CFrame.new(0, 0, landingOffset)
        ).Position
        local targetFootY = liveTargetRoot.Position.Y
            - targetHumanoid.HipHeight
            - (liveTargetRoot.Size.Y * 0.5)
        local groundY = findTeleportGroundY(
            offsetPosition,
            teleportIgnoreList,
            targetFootY
        )
        return liveTargetRoot, offsetPosition, groundY
    end

    local succeeded, failureReason = pcall(function()
        if not transitIsValid() then
            error("ต้องอยู่บนรถตลอดการเดินทาง")
        end

        local mass = vehicleRoot.AssemblyMass
        if type(mass) ~= "number" or mass ~= mass or mass <= 0 or mass == math.huge then
            mass = 1
        end

        controllerAttachment = Instance.new("Attachment")
        controllerAttachment.Name = "SeaMuwwV32FlightAttachment"
        controllerAttachment.Parent = vehicleRoot

        linearVelocity = Instance.new("LinearVelocity")
        linearVelocity.Name = "SeaMuwwV32FlightVelocity"
        linearVelocity.Attachment0 = controllerAttachment
        linearVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
        linearVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
        linearVelocity.VectorVelocity = Vector3.zero
        linearVelocity.ForceLimitsEnabled = true
        linearVelocity.MaxAxesForce = Vector3.new(mass * 140, mass * 450, mass * 140)
        linearVelocity.Parent = vehicleRoot

        alignOrientation = Instance.new("AlignOrientation")
        alignOrientation.Name = "SeaMuwwV32FlightOrientation"
        alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
        alignOrientation.Attachment0 = controllerAttachment
        alignOrientation.CFrame = vehicleRoot.CFrame.Rotation
        alignOrientation.RigidityEnabled = false
        alignOrientation.Responsiveness = 7
        alignOrientation.MaxAngularVelocity = 2.5
        alignOrientation.MaxTorque = mass * 100000
        alignOrientation.Parent = vehicleRoot

        local initialVelocity = vehicleRoot.AssemblyLinearVelocity
        if initialVelocity.Magnitude > 2 then
            linearVelocity.VectorVelocity = initialVelocity
        end

        startGroundY = findTeleportGroundY(
            vehicleRoot.Position,
            {character, vehicleModel},
            vehicleRoot.Position.Y - rootToBottomOffset
        )
        lastKnownGroundY = startGroundY
        local startSkyY = getSkyRootY(startGroundY)
        if not startSkyY then
            error("ไม่สามารถคำนวณระดับความสูงเหนือพื้นได้")
        end

        friendPanelHint.Text = "กำลังบินขึ้น..."
        friendPanelHint.TextColor3 = COLORS.cyan

        local startSkyPosition = Vector3.new(
            vehicleRoot.Position.X,
            startSkyY,
            vehicleRoot.Position.Z
        )
        if not driveTo(startSkyPosition, 28, 24, 5, true) then
            error("บินขึ้นไม่สำเร็จ หรือรถถูกควบคุมโดยระบบอื่น")
        end

        local landingTargetRoot, landingOffsetPosition, landingGroundY = getCurrentLanding()
        if (not isLocation and not landingTargetRoot) or not landingOffsetPosition then
            error("ไม่พบตำแหน่งปลายทาง")
        end
        local targetSkyY = getSkyRootY(landingGroundY)
        if not targetSkyY then
            error("ไม่สามารถคำนวณระดับฟ้าเหนือจุดหมายได้")
        end

        local skyStart = vehicleRoot.Position
        local skyEnd = Vector3.new(
            landingOffsetPosition.X,
            targetSkyY,
            landingOffsetPosition.Z
        )
        local horizontalDistance = Vector3.new(
            skyEnd.X - skyStart.X,
            0,
            skyEnd.Z - skyStart.Z
        ).Magnitude
        local segmentCount = math.clamp(math.ceil(horizontalDistance / 150), 1, 250)
        local path = {skyStart}

        for index = 1, segmentCount do
            local alpha = index / segmentCount
            local x = skyStart.X + (skyEnd.X - skyStart.X) * alpha
            local z = skyStart.Z + (skyEnd.Z - skyStart.Z) * alpha
            local expectedGroundY = startGroundY + (landingGroundY - startGroundY) * alpha
            local sampleGroundY = findTeleportGroundY(
                Vector3.new(x, expectedGroundY, z),
                teleportIgnoreList,
                expectedGroundY
            )
            lastKnownGroundY = sampleGroundY
            local waypointY = getSkyRootY(sampleGroundY)
            if not waypointY then
                error("เส้นทางบนฟ้ามีจุดที่คำนวณระดับพื้นไม่ได้")
            end
            table.insert(path, Vector3.new(x, waypointY, z))
        end

        friendPanelHint.Text = "กำลังบิน 200 กม./ชม. ไป " .. destinationName .. "..."
        friendPanelHint.TextColor3 = COLORS.cyan

        if not drivePath(path, travelSpeed, 42) then
            error("การบินถูกขัดจังหวะ หรือระบบควบคุมรถไม่ตอบสนอง")
        end

        local latestTargetRoot, latestLandingOffset, latestGroundY = getCurrentLanding()
        if (not isLocation and not latestTargetRoot) or not latestLandingOffset then
            error("ไม่พบตำแหน่งปลายทาง")
        end
        lastKnownGroundY = latestGroundY

        local latestSkyY = getSkyRootY(latestGroundY)
        if not latestSkyY then
            error("ไม่สามารถคำนวณระดับฟ้าของจุดหมายได้")
        end

        local latestSkyPosition = Vector3.new(
            latestLandingOffset.X,
            latestSkyY,
            latestLandingOffset.Z
        )
        if (vehicleRoot.Position - latestSkyPosition).Magnitude > 6 then
            if not driveTo(latestSkyPosition, 85, 35, 5, true) then
                error("ปรับแนวรถเหนือจุดหมายไม่สำเร็จ")
            end
        end

        local landingRootPosition = Vector3.new(
            latestLandingOffset.X,
            latestGroundY + rootToBottomOffset,
            latestLandingOffset.Z
        )
        local descentDirection = latestTargetRoot
            and (latestTargetRoot.Position - landingRootPosition)
            or vehicleRoot.CFrame.LookVector
        setVehicleFacing(descentDirection)

        friendPanelHint.Text = "กำลังลดระดับลง..."
        friendPanelHint.TextColor3 = COLORS.cyan
        if not driveTo(landingRootPosition, 20, 24, 5, true) then
            error("การลงจอดถูกขัดจังหวะ")
        end

        linearVelocity.VectorVelocity = Vector3.zero
        local settleStart = os.clock()
        while os.clock() - settleStart < 0.35 do
            if not transitIsValid() then
                error("ออกจากรถระหว่างลงจอด")
            end
            RunService.Heartbeat:Wait()
        end

        completedSuccessfully = true
    end)

    -- On an interrupted trip, attempt a physics-controlled descent at the
    -- current horizontal position. Never snap the car back with PivotTo.
    if not succeeded or not completedSuccessfully then
        if linearVelocity and linearVelocity.Parent
            and vehicleRoot and vehicleRoot.Parent
            and humanoid and humanoid.Parent
            and humanoid.SeatPart == seatPart then
            pcall(function()
                local recoveryGroundY = findTeleportGroundY(
                    vehicleRoot.Position,
                    {character, vehicleModel},
                    lastKnownGroundY or startGroundY or vehicleRoot.Position.Y
                )
                local recoveryPosition = Vector3.new(
                    vehicleRoot.Position.X,
                    recoveryGroundY + rootToBottomOffset,
                    vehicleRoot.Position.Z
                )
                driveTo(recoveryPosition, 18, 22, 6, false)
                linearVelocity.VectorVelocity = Vector3.zero
            end)
        end
    end

    if linearVelocity and linearVelocity.Parent then
        pcall(function()
            linearVelocity.VectorVelocity = Vector3.zero
            linearVelocity:Destroy()
        end)
    end
    if alignOrientation and alignOrientation.Parent then
        pcall(function()
            alignOrientation:Destroy()
        end)
    end
    if controllerAttachment and controllerAttachment.Parent then
        pcall(function()
            controllerAttachment:Destroy()
        end)
    end

    STATE.teleportInProgress = false

    if not succeeded or not completedSuccessfully then
        local message = typeof(failureReason) == "string"
            and string.sub(failureReason, 1, 140)
            or "เดินทางไม่สำเร็จ รถหยุดระบบบินแล้ว"
        return showTeleportError(message)
    end

    friendPanelHint.Text = "ถึง " .. destinationName .. " แล้ว"
    friendPanelHint.TextColor3 = COLORS.green
    return true
end

--// VOICE MONITOR -------------------------------------------------------------
local VOICE_SPEAKING_THRESHOLD = 0.018
local VOICE_SPEAKING_HOLD = 0.45
local VOICE_SAMPLE_INTERVAL = 0.12
local VOICE_LIST_REFRESH_INTERVAL = 0.30
local VOICE_BILLBOARD_MAX_DISTANCE = 10000

local function destroyVoiceBillboard(tracker)
    if tracker and tracker.billboard then
        pcall(function()
            tracker.billboard:Destroy()
        end)
        tracker.billboard = nil
    end
end

local function destroyVoiceMeter(tracker)
    if not tracker then
        return
    end

    if tracker.wire then
        pcall(function()
            tracker.wire:Destroy()
        end)
        tracker.wire = nil
    end

    if tracker.analyzer then
        pcall(function()
            tracker.analyzer:Destroy()
        end)
        tracker.analyzer = nil
    end

    tracker.meterReady = false
end

local function removeVoiceTracker(targetPlayer)
    local tracker = STATE.voiceTrackers[targetPlayer]
    if not tracker then
        return
    end

    destroyVoiceBillboard(tracker)
    destroyVoiceMeter(tracker)
    STATE.voiceTrackers[targetPlayer] = nil
end

local function clearVoiceRows()
    for _, row in ipairs(STATE.voiceRows) do
        if row and row.Parent then
            row:Destroy()
        end
    end
    table.clear(STATE.voiceRows)
end

local function createVoiceBillboard(targetPlayer, tracker)
    if targetPlayer == player then
        return
    end

    local character = targetPlayer.Character
    local adornee = character and (
        character:FindFirstChild("Head")
        or character:FindFirstChild("HumanoidRootPart")
    )

    if not adornee or not adornee:IsA("BasePart") then
        destroyVoiceBillboard(tracker)
        return
    end

    if tracker.billboard and tracker.billboard.Adornee ~= adornee then
        destroyVoiceBillboard(tracker)
    end

    if not tracker.billboard then
        local billboard = Instance.new("BillboardGui")
        billboard.Name = "SeaMuwwVoiceIndicator"
        billboard.Size = UDim2.fromOffset(70, 25)
        billboard.StudsOffsetWorldSpace = Vector3.new(0, 3.6, 0)
        billboard.AlwaysOnTop = true
        billboard.LightInfluence = 0
        billboard.MaxDistance = VOICE_BILLBOARD_MAX_DISTANCE
        billboard.Adornee = adornee
        billboard.Parent = playerGui

        local badge = Instance.new("Frame")
        badge.Name = "Badge"
        badge.Size = UDim2.fromScale(1, 1)
        badge.BackgroundColor3 = COLORS.green
        badge.BorderSizePixel = 0
        badge.Parent = billboard
        addCorner(badge, 8)
        addStroke(badge, COLORS.button, 0.18)

        -- Small microphone symbol built from UI shapes (no image asset or emoji).
        local micCapsule = Instance.new("Frame")
        micCapsule.Name = "MicCapsule"
        micCapsule.Position = UDim2.fromOffset(8, 4)
        micCapsule.Size = UDim2.fromOffset(7, 10)
        micCapsule.BackgroundColor3 = COLORS.button
        micCapsule.BorderSizePixel = 0
        micCapsule.Parent = badge
        addCorner(micCapsule, 4)

        local micStem = Instance.new("Frame")
        micStem.Name = "MicStem"
        micStem.Position = UDim2.fromOffset(10.5, 14)
        micStem.Size = UDim2.fromOffset(2, 4)
        micStem.BackgroundColor3 = COLORS.button
        micStem.BorderSizePixel = 0
        micStem.Parent = badge

        local micBase = Instance.new("Frame")
        micBase.Name = "MicBase"
        micBase.Position = UDim2.fromOffset(7, 17)
        micBase.Size = UDim2.fromOffset(9, 2)
        micBase.BackgroundColor3 = COLORS.button
        micBase.BorderSizePixel = 0
        micBase.Parent = badge
        addCorner(micBase, 2)

        local status = Instance.new("TextLabel")
        status.Name = "Status"
        status.BackgroundTransparency = 1
        status.Position = UDim2.fromOffset(22, 2)
        status.Size = UDim2.fromOffset(44, 21)
        status.Font = Enum.Font.GothamBold
        status.Text = "กำลังพูด"
        status.TextColor3 = COLORS.button
        status.TextSize = 9
        status.Parent = badge

        tracker.billboard = billboard
        tracker.billboardBadge = badge
        tracker.billboardStatus = status
    end

    tracker.billboard.Adornee = adornee
    if tracker.speaking then
        tracker.billboardBadge.BackgroundColor3 = COLORS.green
        tracker.billboardStatus.Text = "กำลังพูด"
    else
        tracker.billboardBadge.BackgroundColor3 = COLORS.muted
        tracker.billboardStatus.Text = "เปิดไมค์"
    end
end

local function createVoiceMeter(targetPlayer, tracker, device)
    local now = os.clock()
    if tracker.nextMeterRetry and now < tracker.nextMeterRetry then
        return
    end

    tracker.nextMeterRetry = now + 2.5

    local analyzerOk, analyzer = pcall(function()
        return Instance.new("AudioAnalyzer")
    end)
    if not analyzerOk or not analyzer then
        tracker.meterReady = false
        return
    end

    analyzer.Name = "SeaMuwwVoiceAnalyzer_" .. tostring(targetPlayer.UserId)
    local analyzerParentOk = pcall(function()
        analyzer.Parent = SoundService
    end)
    if not analyzerParentOk then
        pcall(function() analyzer:Destroy() end)
        tracker.meterReady = false
        return
    end

    local wireOk, wire = pcall(function()
        local newWire = Instance.new("Wire")
        newWire.Name = "SeaMuwwVoiceMeterWire_" .. tostring(targetPlayer.UserId)
        newWire.SourceInstance = device
        newWire.SourceName = "Output"
        newWire.TargetInstance = analyzer
        newWire.TargetName = "Input"
        newWire.Parent = device
        return newWire
    end)

    if not wireOk or not wire then
        pcall(function() analyzer:Destroy() end)
        tracker.meterReady = false
        return
    end

    tracker.analyzer = analyzer
    tracker.wire = wire

    local connectedOk, connected = pcall(function()
        return wire.Connected
    end)
    tracker.meterReady = connectedOk and connected == true
end

local function readVoiceMicState(targetPlayer, tracker)
    local device = targetPlayer:FindFirstChildWhichIsA("AudioDeviceInput")
    if not device then
        tracker.micOn = false
        tracker.speaking = false
        tracker.speakingUntil = 0
        destroyVoiceBillboard(tracker)
        destroyVoiceMeter(tracker)
        tracker.device = nil
        return
    end

    if tracker.device ~= device then
        destroyVoiceBillboard(tracker)
        destroyVoiceMeter(tracker)
        tracker.device = device
        tracker.speakingUntil = 0
        tracker.aboveThresholdSamples = 0
        tracker.nextMeterRetry = 0
    end

    local activeOk, active = pcall(function()
        return device.Active
    end)
    local mutedOk, muted = pcall(function()
        return device.Muted
    end)

    tracker.micOn = activeOk and active == true and mutedOk and muted == false
    if not tracker.micOn then
        tracker.speaking = false
        tracker.speakingUntil = 0
        tracker.aboveThresholdSamples = 0
        destroyVoiceBillboard(tracker)
        return
    end

    if not tracker.analyzer then
        createVoiceMeter(targetPlayer, tracker, device)
    end

    if tracker.analyzer and tracker.wire then
        local connectedOk, connected = pcall(function()
            return tracker.wire.Connected
        end)
        tracker.meterReady = connectedOk and connected == true

        if not tracker.meterReady
            and os.clock() >= (tracker.nextMeterRetry or 0) then
            destroyVoiceMeter(tracker)
            createVoiceMeter(targetPlayer, tracker, device)
        end
    end

    if tracker.analyzer and tracker.wire then
        local connectedOk, connected = pcall(function()
            return tracker.wire.Connected
        end)
        tracker.meterReady = connectedOk and connected == true

        if tracker.meterReady then
            local levelOk, rmsLevel = pcall(function()
                return tracker.analyzer.RmsLevel
            end)

            if levelOk and typeof(rmsLevel) == "number"
                and rmsLevel >= VOICE_SPEAKING_THRESHOLD then
                tracker.aboveThresholdSamples =
                    (tracker.aboveThresholdSamples or 0) + 1

                if tracker.aboveThresholdSamples >= 2 then
                    tracker.speakingUntil = os.clock() + VOICE_SPEAKING_HOLD
                end
            else
                tracker.aboveThresholdSamples = 0
            end
        end
    end

    tracker.speaking = tracker.meterReady == true
        and os.clock() < (tracker.speakingUntil or 0)

    createVoiceBillboard(targetPlayer, tracker)
end

local function getPlayerDistance(targetPlayer)
    local character = targetPlayer.Character
    local root = character and (
        character:FindFirstChild("HumanoidRootPart")
        or character.PrimaryPart
    )
    if not root or not root:IsA("BasePart")
        or not STATE.currentRoot or not STATE.currentRoot.Parent then
        return math.huge
    end
    return (root.Position - STATE.currentRoot.Position).Magnitude
end

local function refreshVoiceList()
    if not STATE.voicePanel or not STATE.voicePanel.Visible then
        return
    end

    clearVoiceRows()

    local micUsers = {}
    local speakingCount = 0
    local hasAnyVoiceDevice = false

    for targetPlayer, tracker in pairs(STATE.voiceTrackers) do
        if targetPlayer.Parent == Players and tracker.device then
            hasAnyVoiceDevice = true
        end

        if targetPlayer.Parent == Players and tracker.micOn then
            local distance = getPlayerDistance(targetPlayer)
            table.insert(micUsers, {
                player = targetPlayer,
                tracker = tracker,
                distance = distance,
                speaking = tracker.speaking == true,
            })
            if tracker.speaking then
                speakingCount += 1
            end
        end
    end

    table.sort(micUsers, function(a, b)
        if a.speaking ~= b.speaking then
            return a.speaking
        end
        if a.distance ~= b.distance then
            return a.distance < b.distance
        end
        return string.lower(a.player.DisplayName) < string.lower(b.player.DisplayName)
    end)

    local micCount = #micUsers
    STATE.voiceStatusLabel.Text = string.format(
        "ไมค์: %d  |  พูด: %d",
        micCount,
        speakingCount
    )

    if micCount == 0 then
        local useAudioApiEnabled = false
        local propertyOk, mode = pcall(function()
            return VoiceChatService.UseAudioApi
        end)
        if propertyOk then
            pcall(function()
                useAudioApiEnabled = mode == Enum.AudioApiRollout.Enabled
            end)
        end

        local empty = Instance.new("TextLabel")
        empty.Name = "EmptyState"
        empty.BackgroundTransparency = 1
        empty.Size = UDim2.new(1, -12, 0, 58)
        empty.Font = Enum.Font.GothamMedium
        empty.TextWrapped = true
        empty.TextColor3 = COLORS.muted
        empty.TextSize = 9
        empty.ZIndex = 32
        empty.Parent = STATE.voiceList

        if not useAudioApiEnabled then
            empty.Text = "เปิด Audio API ในการตั้งค่าเกม"
            STATE.voicePanelHint.Text = "เปิด Audio API ในการตั้งค่าเกม"
        elseif not hasAnyVoiceDevice then
            empty.Text = "ยังไม่พบข้อมูลไมค์"
            STATE.voicePanelHint.Text = "ขึ้นอยู่กับการตั้งค่าเสียงของเกม"
        else
            empty.Text = "ไม่มีคนเปิดไมค์"
            STATE.voicePanelHint.Text = "พูด = พบเสียง  •  ไมค์ = เปิดอยู่"
        end
        return
    end

    STATE.voicePanelHint.Text = "พูด = พบเสียง  •  ไมค์ = เปิดอยู่"

    for index, item in ipairs(micUsers) do
        local targetPlayer = item.player

        local row = Instance.new("Frame")
        row.Name = "VoicePlayer_" .. tostring(targetPlayer.UserId)
        row.Size = UDim2.new(1, -8, 0, 46)
        row.BackgroundColor3 = COLORS.button
        row.BackgroundTransparency = 0.30
        row.BorderSizePixel = 0
        row.LayoutOrder = index
        row.ZIndex = 32
        row.Parent = STATE.voiceList
        addCorner(row, 7)

        local nameLabel = Instance.new("TextLabel")
        nameLabel.BackgroundTransparency = 1
        nameLabel.Position = UDim2.fromOffset(10, 4)
        nameLabel.Size = UDim2.fromOffset(150, 17)
        nameLabel.Font = Enum.Font.GothamBold
        nameLabel.Text = targetPlayer.DisplayName
            .. (targetPlayer == player and " (คุณ)" or "")
        nameLabel.TextColor3 = COLORS.text
        nameLabel.TextSize = 10
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
        nameLabel.ZIndex = 33
        nameLabel.Parent = row

        local detailLabel = Instance.new("TextLabel")
        detailLabel.BackgroundTransparency = 1
        detailLabel.Position = UDim2.fromOffset(10, 23)
        detailLabel.Size = UDim2.fromOffset(150, 13)
        detailLabel.Font = Enum.Font.GothamMedium
        detailLabel.Text = item.speaking and "กำลังพูด"
            or (item.tracker.meterReady and "ไมค์เปิด • เงียบ" or "อ่านเสียงไม่ได้")
        detailLabel.TextColor3 = item.speaking and COLORS.green or COLORS.muted
        detailLabel.TextSize = 7
        detailLabel.TextXAlignment = Enum.TextXAlignment.Left
        detailLabel.TextTruncate = Enum.TextTruncate.AtEnd
        detailLabel.ZIndex = 33
        detailLabel.Parent = row

        local distanceLabel = Instance.new("TextLabel")
        distanceLabel.BackgroundTransparency = 1
        distanceLabel.Position = UDim2.fromOffset(164, 4)
        distanceLabel.Size = UDim2.fromOffset(52, 16)
        distanceLabel.Font = Enum.Font.GothamMedium
        distanceLabel.Text = item.distance < math.huge
            and string.format("%.0f สตัด", item.distance) or "--"
        distanceLabel.TextColor3 = COLORS.muted
        distanceLabel.TextSize = 7
        distanceLabel.ZIndex = 33
        distanceLabel.Parent = row

        local locateButton = Instance.new("TextButton")
        locateButton.Name = "Locate"
        locateButton.Position = UDim2.fromOffset(220, 8)
        locateButton.Size = UDim2.fromOffset(46, 29)
        locateButton.BackgroundColor3 = COLORS.activeBlue
        locateButton.BackgroundTransparency = 0.30
        locateButton.BorderSizePixel = 0
        locateButton.AutoButtonColor = false
        locateButton.Font = Enum.Font.GothamBold
        locateButton.Text = "ชี้"
        locateButton.TextColor3 = COLORS.cyan
        locateButton.TextSize = 9
        locateButton.ZIndex = 33
        locateButton.Parent = row
        addCorner(locateButton, 7)

        locateButton.Activated:Connect(function()
            if STATE.selectPlayerForMarker then
                STATE.selectPlayerForMarker(targetPlayer)
            end
        end)

        table.insert(STATE.voiceRows, row)
    end
end

local function updateVoiceMonitor()
    for _, targetPlayer in ipairs(Players:GetPlayers()) do
        local tracker = STATE.voiceTrackers[targetPlayer]
        if not tracker then
            tracker = {
                player = targetPlayer,
                device = nil,
                micOn = false,
                speaking = false,
                speakingUntil = 0,
                aboveThresholdSamples = 0,
                nextMeterRetry = 0,
            }
            STATE.voiceTrackers[targetPlayer] = tracker
        end

        readVoiceMicState(targetPlayer, tracker)
    end

    for targetPlayer in pairs(STATE.voiceTrackers) do
        if targetPlayer.Parent ~= Players then
            removeVoiceTracker(targetPlayer)
        end
    end
end

local function closeVoiceMonitor()
    if STATE.voicePanel then
        STATE.voicePanel.Visible = false
    end
    if STATE.stopVoiceMonitor then
        STATE.stopVoiceMonitor()
    end
    body.Visible = true
end

STATE.stopVoiceMonitor = function()
    STATE.voiceMonitorEnabled = false

    if STATE.voiceMonitorConnection then
        STATE.voiceMonitorConnection:Disconnect()
        STATE.voiceMonitorConnection = nil
    end

    for targetPlayer in pairs(STATE.voiceTrackers) do
        removeVoiceTracker(targetPlayer)
    end

    clearVoiceRows()
end

STATE.startVoiceMonitor = function()
    STATE.voiceMonitorEnabled = true

    if STATE.voiceMonitorConnection then
        return
    end

    local sampleAccumulator = 0
    STATE.voiceRefreshAccumulator = 0

    STATE.voiceMonitorConnection = RunService.Heartbeat:Connect(function(deltaTime)
        if not STATE.voiceMonitorEnabled or not STATE.voicePanel.Visible then
            return
        end

        sampleAccumulator += deltaTime
        STATE.voiceRefreshAccumulator += deltaTime

        if sampleAccumulator >= VOICE_SAMPLE_INTERVAL then
            sampleAccumulator = 0
            updateVoiceMonitor()
        end

        if STATE.voiceRefreshAccumulator >= VOICE_LIST_REFRESH_INTERVAL then
            STATE.voiceRefreshAccumulator = 0
            refreshVoiceList()
        end
    end)

    updateVoiceMonitor()
    refreshVoiceList()
end

voiceMonitorButton.Activated:Connect(function()
    if STATE.voicePanel.Visible then
        closeVoiceMonitor()
    else
        friendPanel.Visible = false
        STATE.voicePanel.Visible = true
        body.Visible = false
        STATE.startVoiceMonitor()
    end
end)

voiceCloseButton.Activated:Connect(closeVoiceMonitor)

local function clearFriendRows()
    for _, row in ipairs(STATE.friendRows) do
        if row and row.Parent then
            row:Destroy()
        end
    end
    table.clear(STATE.friendRows)
end

local function refreshFriendList()
    clearFriendRows()

    if STATE.friendPanelMode == "locations" then
        friendCountLabel.Text = string.format(
            "สถานที่  •  %d จุด",
            #STATE.teleportLocations
        )
        for index, location in ipairs(STATE.teleportLocations) do
            local row = Instance.new("TextButton")
            row.Name = "Location_" .. tostring(index)
            row.LayoutOrder = index
            row.Size = UDim2.new(1, -10, 0, 40)
            row.BackgroundColor3 = COLORS.button
            row.BackgroundTransparency = 0.24
            row.BorderSizePixel = 0
            row.AutoButtonColor = true
            row.Font = Enum.Font.GothamBold
            row.Text = location.name
            row.TextColor3 = COLORS.text
            row.TextSize = 10
            row.TextXAlignment = Enum.TextXAlignment.Left
            row.TextYAlignment = Enum.TextYAlignment.Top
            row.ZIndex = 22
            row.Parent = friendList
            addCorner(row, 7)

            local rowPadding = Instance.new("UIPadding")
            rowPadding.PaddingLeft = UDim.new(0, 9)
            rowPadding.PaddingTop = UDim.new(0, 5)
            rowPadding.Parent = row

            local coordinateLabel = Instance.new("TextLabel")
            coordinateLabel.Name = "Coordinates"
            coordinateLabel.BackgroundTransparency = 1
            coordinateLabel.Position = UDim2.fromOffset(9, 21)
            coordinateLabel.Size = UDim2.new(1, -18, 0, 13)
            coordinateLabel.Font = Enum.Font.Gotham
            coordinateLabel.Text = string.format(
                "X %.1f   Y %.1f   Z %.1f",
                location.position.X,
                location.position.Y,
                location.position.Z
            )
            coordinateLabel.TextColor3 = COLORS.cyan
            coordinateLabel.TextSize = 8
            coordinateLabel.TextXAlignment = Enum.TextXAlignment.Left
            coordinateLabel.ZIndex = 23
            coordinateLabel.Parent = row

            row.Activated:Connect(function()
                if STATE.teleportInProgress then
                    friendPanelHint.Text = "กำลังเดินทางอยู่ รอสักครู่"
                    friendPanelHint.TextColor3 = COLORS.red
                    return
                end
                teleportToPlayer(nil, location)
            end)

            table.insert(STATE.friendRows, row)
        end
        return
    end

    local query = string.lower(friendSearchBox.Text or "")
    local candidates = {}

    for _, otherPlayer in ipairs(Players:GetPlayers()) do
        if otherPlayer ~= player then
            local name = string.lower(otherPlayer.Name)
            local displayName = string.lower(otherPlayer.DisplayName)
            if query == "" or string.find(name, query, 1, true)
                or string.find(displayName, query, 1, true) then
                table.insert(candidates, otherPlayer)
            end
        end
    end

    table.sort(candidates, function(a, b)
        return string.lower(a.DisplayName) < string.lower(b.DisplayName)
    end)

    friendCountLabel.Text = string.format(
        "ผู้เล่น  •  พบ %d คน",
        #candidates
    )

    if #candidates == 0 then
        local empty = Instance.new("TextLabel")
        empty.Name = "EmptyState"
        empty.Size = UDim2.new(1, -12, 0, 46)
        empty.BackgroundTransparency = 1
        empty.Font = Enum.Font.GothamMedium
        empty.Text = "ไม่พบผู้เล่น"
        empty.TextColor3 = COLORS.muted
        empty.TextSize = 9
        empty.ZIndex = 22
        empty.Parent = friendList
        table.insert(STATE.friendRows, empty)
        return
    end

    for index, otherPlayer in ipairs(candidates) do
        local row = Instance.new("TextButton")
        row.Name = "Player_" .. tostring(otherPlayer.UserId)
        row.LayoutOrder = index
        row.Size = UDim2.new(1, -10, 0, 40)
        row.BackgroundColor3 = COLORS.button
        row.BackgroundTransparency = 0.30
        row.BorderSizePixel = 0
        row.AutoButtonColor = true
        row.Font = Enum.Font.GothamMedium
        local friendStatus = STATE.friendStatusCache[otherPlayer.UserId]
        local prefix = friendStatus == true and "เพื่อน  |  "
            or (friendStatus == false and "ผู้เล่น  |  " or "")
        row.Text = prefix .. string.format("%s   @%s", otherPlayer.DisplayName, otherPlayer.Name)
        row.TextColor3 = friendStatus == true and COLORS.green or COLORS.text
        row.TextSize = 9
        row.TextXAlignment = Enum.TextXAlignment.Left
        row.TextTruncate = Enum.TextTruncate.AtEnd
        row.ZIndex = 22
        row.Parent = friendList
        addCorner(row, 7)

        local rowPadding = Instance.new("UIPadding")
        rowPadding.PaddingLeft = UDim.new(0, 9)
        rowPadding.PaddingRight = UDim.new(0, 7)
        rowPadding.Parent = row

        row.Activated:Connect(function()
            if STATE.friendPanelMode == "teleport" then
                teleportToPlayer(otherPlayer)
            else
                STATE.selectPlayerForMarker(otherPlayer)
            end
        end)

        if friendStatus == nil then
            task.spawn(function()
                local ok, isFriend = pcall(function()
                    return player:IsFriendsWith(otherPlayer.UserId)
                end)
                if ok then
                    STATE.friendStatusCache[otherPlayer.UserId] = isFriend
                    if row.Parent then
                        local tag = isFriend and "เพื่อน  |  " or "ผู้เล่น  |  "
                        row.Text = tag .. string.format(
                            "%s   @%s",
                            otherPlayer.DisplayName,
                            otherPlayer.Name
                        )
                        row.TextColor3 = isFriend and COLORS.green or COLORS.text
                    end
                end
            end)
        end

        table.insert(STATE.friendRows, row)
    end
end

local function openFriendPanel(mode)
    if friendPanel.Visible and STATE.friendPanelMode == mode then
        closeFriendPanel()
        return
    end

    STATE.friendPanelMode = mode
    if mode == "teleport" then
        friendHeader.Text = "วาปไปหาเพื่อน"
        friendPanelHint.Text = "เลือกเพื่อน • ต้องนั่งรถก่อน"
        clearMarkerButton.Visible = false
        friendSearchBox.Visible = true
        friendCountLabel.Position = UDim2.fromOffset(12, 88)
        friendList.Position = UDim2.fromOffset(10, 150)
        friendList.Size = UDim2.fromOffset(292, 250)
    elseif mode == "locations" then
        friendHeader.Text = "วาปสถานที่"
        friendPanelHint.Text = "เลือกจุดหมาย • รถเดินทางบนฟ้า 200 กม./ชม."
        clearMarkerButton.Visible = false
        friendSearchBox.Visible = false
        friendCountLabel.Position = UDim2.fromOffset(12, 48)
        friendList.Position = UDim2.fromOffset(10, 76)
        friendList.Size = UDim2.fromOffset(292, 324)
    else
        friendHeader.Text = "ค้นหาผู้เล่น"
        friendPanelHint.Text = "แตะชื่อเพื่อปักหมุด"
        clearMarkerButton.Visible = true
        friendSearchBox.Visible = true
        friendCountLabel.Position = UDim2.fromOffset(12, 88)
        friendList.Position = UDim2.fromOffset(10, 150)
        friendList.Size = UDim2.fromOffset(292, 250)
    end
    friendPanelHint.TextColor3 = COLORS.muted

    friendPanel.Visible = true
    STATE.voicePanel.Visible = false
    if STATE.stopVoiceMonitor then STATE.stopVoiceMonitor() end
    body.Visible = false
    friendSearchBox:ReleaseFocus()
    refreshFriendList()
end

friendButton.Activated:Connect(function()
    openFriendPanel("marker")
end)

teleportFriendButton.Activated:Connect(function()
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local seatPart = humanoid and humanoid.SeatPart
    local isVehicleSeat = seatPart and seatPart:IsA("VehicleSeat")
    local isDetectedVehicle = seatPart
        and vehicleState
        and vehicleState.seatPart == seatPart
        and vehicleState.isVehicle == true

    if not seatPart or (not isVehicleSeat and not isDetectedVehicle) then
        vehicleStatus.Text = "วาปไปหาเพื่อน: ต้องนั่งรถก่อน"
        vehicleStatus.TextColor3 = COLORS.red
        return
    end

    openFriendPanel("teleport")
end)

STATE.teleportLocationButton.Activated:Connect(function()
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local seatPart = humanoid and humanoid.SeatPart
    local isVehicleSeat = seatPart and seatPart:IsA("VehicleSeat")
    local isDetectedVehicle = seatPart
        and vehicleState
        and vehicleState.seatPart == seatPart
        and vehicleState.isVehicle == true

    if not seatPart or (not isVehicleSeat and not isDetectedVehicle) then
        vehicleStatus.Text = "วาปสถานที่: ต้องนั่งรถก่อน"
        vehicleStatus.TextColor3 = COLORS.red
        return
    end

    openFriendPanel("locations")
end)

friendCloseButton.Activated:Connect(closeFriendPanel)
clearMarkerButton.Activated:Connect(clearPlayerMarker)
friendSearchBox:GetPropertyChangedSignal("Text"):Connect(refreshFriendList)

STATE.playerAddedConnection = Players.PlayerAdded:Connect(function()
    if friendPanel.Visible then
        refreshFriendList()
    end
end)

STATE.playerRemovingConnection = Players.PlayerRemoving:Connect(function(leavingPlayer)
    STATE.friendStatusCache[leavingPlayer.UserId] = nil
    removeVoiceTracker(leavingPlayer)
    if STATE.voicePanel.Visible then
        task.defer(refreshVoiceList)
    end
    if leavingPlayer == STATE.selectedPlayer then
        clearPlayerMarker()
    end
    if friendPanel.Visible then
        task.defer(function()
            if friendPanel.Parent and friendPanel.Visible then
                refreshFriendList()
            end
        end)
    end
end)

STATE.arrowRenderConnection = RunService.RenderStepped:Connect(function()
    local targetPlayer = STATE.selectedPlayer
    if not targetPlayer or targetPlayer.Parent ~= Players then
        markerFrame.Visible = false
        return
    end

    local camera = workspace.CurrentCamera
    local targetCharacter = targetPlayer.Character
    local targetRoot = targetCharacter
        and (targetCharacter:FindFirstChild("HumanoidRootPart")
            or targetCharacter.PrimaryPart)

    if not camera or not targetRoot or not targetRoot:IsA("BasePart") then
        markerFrame.Visible = true
        markerFrame.Position = UDim2.fromScale(0.5, 0.16)
        markerArrow.Rotation = -90
        markerInfo.Text = targetPlayer.DisplayName .. "\nกำลังรอตัวละคร..."
        return
    end

    local viewport = camera.ViewportSize
    local center = Vector2.new(viewport.X * 0.5, viewport.Y * 0.5)
    local screenPoint, onScreen = camera:WorldToViewportPoint(targetRoot.Position)
    local direction = Vector2.new(screenPoint.X, screenPoint.Y) - center

    if screenPoint.Z < 0 then
        direction = -direction
    end
    if direction.Magnitude < 0.001 then
        direction = Vector2.new(0, -1)
    else
        direction = direction.Unit
    end

    local markerPosition
    if onScreen and screenPoint.Z > 0 then
        markerPosition = Vector2.new(
            math.clamp(screenPoint.X, 82, viewport.X - 82),
            math.clamp(screenPoint.Y, 56, viewport.Y - 56)
        )
    else
        local halfWidth = math.max(30, center.X - 82)
        local halfHeight = math.max(30, center.Y - 62)
        local tx = math.abs(direction.X) > 0.001
            and (halfWidth / math.abs(direction.X)) or math.huge
        local ty = math.abs(direction.Y) > 0.001
            and (halfHeight / math.abs(direction.Y)) or math.huge
        local travel = math.min(tx, ty)
        markerPosition = center + direction * travel
    end

    markerFrame.Position = UDim2.fromOffset(markerPosition.X, markerPosition.Y)
    markerArrow.Rotation = math.deg(math.atan2(direction.Y, direction.X))

    local distance = (targetRoot.Position - camera.CFrame.Position).Magnitude
    markerInfo.Text = string.format(
        "%s\n%.0f สตัด",
        targetPlayer.DisplayName,
        distance
    )
    markerFrame.Visible = true
end)

--// VEHICLE DETECTION + BOOST -----------------------------------------------
local MIN_BOOST_PERCENT = 0
local MAX_BOOST_PERCENT = 300
local BOOST_STEP = 10
STATE.boostPercent = 100
STATE.vehicleBoostEnabled = false

vehicleState = {
    seatPart = nil,
    controlSeat = nil,
    model = nil,
    root = nil,
    isVehicle = false,
    isCustom = false,
    isDriver = false,
    driverHumanoid = nil,
    original = nil,
    baseSpeed = 50,
    baseSpeedSource = "estimated",
    baseSpeedIsEstimated = true,
    lastSpeed = 0,
    lastForwardSpeed = nil,
    lastPassengerBoostAt = 0,
    passengerBoostAttempts = 0,
}

-- Local-only parking: the most recently driven vehicle can be frozen at its
-- current parked coordinates when the player exits. This cannot override a
-- server-owned vehicle or persist after leaving the server.
STATE.parkOnExitEnabled = true
STATE.lastDrivenVehicle = nil
STATE.parkedVehicle = nil
STATE.cubePlatform = nil

STATE.vehicleStatusAccumulator = 0
STATE.vehicleSettingsAccumulator = 0

--// FRONT-ONLY LOCAL NOCLIP -----------------------------------------------
STATE.noclipEnabled = false
STATE.noclipAccumulator = 0
STATE.onWaterAccumulator = 0

-- One shared collision manager prevents Noclip and OnWater from restoring
-- a part while the other feature still needs that part non-collidable.
STATE.collisionOriginals = {}
STATE.noclipParts = {}
STATE.onWaterParts = {}

local function partHasCollisionOwner(part)
    return STATE.noclipParts[part] == true or STATE.onWaterParts[part] == true
end

local function disableCollisionFor(part, ownerSet)
    if not part or not part:IsA("BasePart") then
        return false
    end

    local original = STATE.collisionOriginals[part]
    if original == nil then
        if not part.CanCollide then
            return false
        end
        original = part.CanCollide
        STATE.collisionOriginals[part] = original
    end

    ownerSet[part] = true

    if part.CanCollide then
        pcall(function()
            part.CanCollide = false
        end)
    end

    return true
end

local function restoreCollisionPart(part)
    if not part or partHasCollisionOwner(part) then
        return
    end

    local original = STATE.collisionOriginals[part]
    if original ~= nil then
        pcall(function()
            part.CanCollide = original
        end)
        STATE.collisionOriginals[part] = nil
    end
end

local function releaseInactiveCollisionParts(ownerSet, seenParts)
    local staleParts = {}

    for part in pairs(ownerSet) do
        if not seenParts[part] then
            ownerSet[part] = nil
            table.insert(staleParts, part)
        end
    end

    for _, part in ipairs(staleParts) do
        restoreCollisionPart(part)
    end

    for part in pairs(seenParts) do
        ownerSet[part] = true
    end
end

local function clearCollisionOwner(ownerSet)
    local restoreList = {}

    for part in pairs(ownerSet) do
        ownerSet[part] = nil
        local original = STATE.collisionOriginals[part]
        if original ~= nil then
            table.insert(restoreList, {
                part = part,
                original = original,
            })
        end
    end

    local function restorePass()
        for _, entry in ipairs(restoreList) do
            local part = entry.part
            if part and not partHasCollisionOwner(part) then
                pcall(function()
                    part.CanCollide = entry.original
                end)
                if STATE.collisionOriginals[part] == entry.original then
                    STATE.collisionOriginals[part] = nil
                end
            end
        end
    end

    -- Restore immediately, then verify again after the current physics update.
    restorePass()
    task.defer(restorePass)
    task.delay(0.12, restorePass)
    task.delay(0.30, restorePass)
end

local function restoreAllNoclip()
    clearCollisionOwner(STATE.noclipParts)
end

local function restoreAllOnWater()
    clearCollisionOwner(STATE.onWaterParts)
end

local function horizontalUnit(vector)
    local flat = Vector3.new(vector.X, 0, vector.Z)
    if flat.Magnitude < 0.05 then
        return nil
    end
    return flat.Unit
end

local function getNoclipProbeTarget()
    if vehicleState.isVehicle and vehicleState.seatPart
        and vehicleState.root and vehicleState.root.Parent then

        local root = vehicleState.root
        local model = vehicleState.model
        local direction = horizontalUnit(root.AssemblyLinearVelocity)

        if not direction then
            local throttle = 0
            local controlSeat = vehicleState.controlSeat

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

            if math.abs(throttle) < 0.01
                and (not controlSeat or controlSeat == vehicleState.seatPart) then
                if UserInputService:IsKeyDown(Enum.KeyCode.W)
                    or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
                    throttle = 1
                elseif UserInputService:IsKeyDown(Enum.KeyCode.S)
                    or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
                    throttle = -1
                end
            end

            if math.abs(throttle) < 0.01 then
                return nil
            end

            local facingPart = controlSeat or vehicleState.seatPart
            direction = horizontalUnit(facingPart.CFrame.LookVector)
            if direction and throttle < 0 then
                direction = -direction
            end
        end

        if not direction then
            return nil
        end

        local boxCFrame = root.CFrame
        local boxSize = root.Size
        if model then
            pcall(function()
                boxCFrame, boxSize = model:GetBoundingBox()
            end)
        end

        return root, model, direction, boxCFrame, boxSize, true
    end

    local root = STATE.currentRoot
    local character = STATE.currentCharacter
    local humanoid = STATE.currentHumanoid

    if not root or not root.Parent or not character or not humanoid then
        return nil
    end

    local direction = horizontalUnit(humanoid.MoveDirection)
    if not direction then
        return nil
    end

    local boxCFrame = root.CFrame
    local boxSize = root.Size
    pcall(function()
        boxCFrame, boxSize = character:GetBoundingBox()
    end)

    return root, character, direction, boxCFrame, boxSize, false
end

local function isGroundSupportPart(part, root)
    if not part or not part.Parent or not root or not root.Parent then
        return false
    end

    local localPosition
    local ok = pcall(function()
        localPosition = part.CFrame:PointToObjectSpace(root.Position)
    end)
    if not ok or not localPosition then
        return false
    end

    local halfSize = part.Size * 0.5
    return localPosition.Y >= (halfSize.Y - 0.2)
        and math.abs(localPosition.X) <= halfSize.X
        and math.abs(localPosition.Z) <= halfSize.Z
end

local function isOtherCharacterPart(part, ownContainer)
    if not part or not part.Parent then
        return false
    end

    local model = part:FindFirstAncestorOfClass("Model")
    if not model or model == ownContainer or model == STATE.currentCharacter then
        return false
    end

    return model:FindFirstChildOfClass("Humanoid") ~= nil
end

local function updateNoclip()
    if not STATE.noclipEnabled then
        return
    end

    local root, container, direction, boxCFrame, boxSize, isVehicle =
        getNoclipProbeTarget()

    if not root or not direction or not boxCFrame or not boxSize then
        restoreAllNoclip()
        return
    end

    local exclude = {}

    local function addExcluded(instance)
        if instance then
            table.insert(exclude, instance)
        end
    end

    addExcluded(STATE.currentCharacter)
    if container and container ~= STATE.currentCharacter then
        addExcluded(container)
    end
    addExcluded(vehicleState.seatPart)
    addExcluded(vehicleState.root)

    local right = Vector3.new(-direction.Z, 0, direction.X)
    local frontExtent =
        math.abs(direction:Dot(boxCFrame.RightVector)) * boxSize.X * 0.5
        + math.abs(direction:Dot(boxCFrame.LookVector)) * boxSize.Z * 0.5

    local sideExtent =
        math.abs(right:Dot(boxCFrame.RightVector)) * boxSize.X * 0.5
        + math.abs(right:Dot(boxCFrame.LookVector)) * boxSize.Z * 0.5

    local probeWidth = math.max(1.5, sideExtent * 2 + 0.5)
    local probeHeight = math.clamp(boxSize.Y * 0.92, 1.0, 12)
    local verticalLift = math.clamp(boxSize.Y * 0.04, 0.05, 0.6)
    local probeCenter = boxCFrame.Position + Vector3.new(0, verticalLift, 0)
    local probeCFrame = CFrame.lookAt(
        probeCenter,
        probeCenter + direction,
        Vector3.yAxis
    )

    local bodyProbeSize = Vector3.new(
        probeWidth,
        probeHeight,
        math.max(1.5, frontExtent * 2 + 0.6)
    )

    local frontDepth = math.clamp(frontExtent * 0.65, 1.5, 5)
    local frontProbeCenter = boxCFrame.Position
        + direction * frontExtent
        + Vector3.new(0, verticalLift, 0)

    local frontProbeCFrame = CFrame.lookAt(
        frontProbeCenter,
        frontProbeCenter + direction,
        Vector3.yAxis
    )

    local frontProbeSize = Vector3.new(probeWidth, probeHeight, frontDepth * 2)
    local seenParts = {}

    local function markObstacle(part)
        if not part or not part:IsA("BasePart") then
            return false
        end

        if isGroundSupportPart(part, root)
            or isOtherCharacterPart(part, container) then
            return false
        end

        local changed = disableCollisionFor(part, STATE.noclipParts)
        if changed then
            seenParts[part] = true
        end
        return changed
    end

    local overlapParams = OverlapParams.new()
    overlapParams.FilterType = Enum.RaycastFilterType.Exclude
    overlapParams.FilterDescendantsInstances = exclude
    overlapParams.MaxParts = 256
    pcall(function()
        overlapParams.RespectCanCollide = false
    end)

    local function processOverlapBox(cframe, size)
        local ok, parts = pcall(function()
            return workspace:GetPartBoundsInBox(cframe, size, overlapParams)
        end)

        if not ok or not parts then
            return
        end

        for _, part in ipairs(parts) do
            if part:IsA("BasePart") then
                local changed = markObstacle(part)
                if changed or isGroundSupportPart(part, root)
                    or isOtherCharacterPart(part, container) then
                    addExcluded(part)
                end
            end
        end

        overlapParams.FilterDescendantsInstances = exclude
    end

    processOverlapBox(probeCFrame, bodyProbeSize)
    processOverlapBox(frontProbeCFrame, frontProbeSize)

    local castParams = RaycastParams.new()
    castParams.FilterType = Enum.RaycastFilterType.Exclude
    castParams.FilterDescendantsInstances = exclude
    castParams.IgnoreWater = true
    pcall(function()
        castParams.RespectCanCollide = false
    end)

    local velocity = root.AssemblyLinearVelocity
    local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
    local probeLength = isVehicle
        and math.clamp(horizontalSpeed * 0.45 + 14, 20, 100)
        or math.clamp(horizontalSpeed * 0.25 + 7, 10, 24)

    local sweepSize = Vector3.new(
        probeWidth,
        probeHeight,
        math.max(1.5, frontExtent * 2 + 0.6)
    )

    for _ = 1, 48 do
        local ok, result = pcall(function()
            return workspace:Blockcast(
                probeCFrame,
                sweepSize,
                direction * probeLength,
                castParams
            )
        end)

        if not ok or not result or not result.Instance then
            break
        end

        local hitPart = result.Instance
        if not hitPart:IsA("BasePart") then
            break
        end

        markObstacle(hitPart)
        addExcluded(hitPart)
        castParams.FilterDescendantsInstances = exclude
    end

    releaseInactiveCollisionParts(STATE.noclipParts, seenParts)
end

local function updateNoclipButton()
    if STATE.noclipEnabled then
        noclipButton.Text = "ทะลุ  •  เปิด"
        noclipButton.TextColor3 = COLORS.green
        noclipButton.BackgroundColor3 = COLORS.activeBlue
    else
        noclipButton.Text = "ทะลุ  •  ปิด"
        noclipButton.TextColor3 = COLORS.text
        noclipButton.BackgroundColor3 = COLORS.button
    end
end

noclipButton.Activated:Connect(function()
    STATE.noclipEnabled = not STATE.noclipEnabled
    if STATE.noclipEnabled then
        updateNoclip()
    else
        restoreAllNoclip()
    end
    updateNoclipButton()
end)

STATE.onWaterY = nil
STATE.onWaterTarget = nil
local function isOnWaterVehicleReady()
    return vehicleState
        and vehicleState.isVehicle == true
        and vehicleState.seatPart ~= nil
        and vehicleState.seatPart.Parent ~= nil
        and vehicleState.root ~= nil
        and vehicleState.root.Parent ~= nil
end

local function getOnWaterTarget()
    if isOnWaterVehicleReady() then
        return vehicleState.root, vehicleState.model, true
    end

    return nil, nil, false
end

local function refreshOnWaterTarget(forceCapture)
    if not STATE.onWaterEnabled then
        return
    end

    local root = getOnWaterTarget()
    if forceCapture or root ~= STATE.onWaterTarget then
        clearCollisionOwner(STATE.onWaterParts)
        STATE.onWaterTarget = root
        STATE.onWaterY = root and root.Position.Y or nil
    end
end

local function updateOnWaterHeight(deltaTime)
    if not STATE.onWaterEnabled or STATE.onWaterY == nil or not isOnWaterVehicleReady() then
        return
    end

    local verticalInput = 0
    if STATE.keyState[Enum.KeyCode.Space] or STATE.guiAscendHeld then
        verticalInput += 1
    end
    if STATE.keyState[Enum.KeyCode.LeftControl] or STATE.guiDescendHeld then
        verticalInput -= 1
    end

    verticalInput = math.clamp(verticalInput, -1, 1)
    if verticalInput == 0 then
        return
    end

    -- Match the current Fly speed level and clamp frame time to avoid a
    -- sudden height jump after a lag spike or window focus pause.
    local safeDelta = math.clamp(tonumber(deltaTime) or 0, 0, 0.05)
    local verticalSpeed = getFlightSpeed()
    STATE.onWaterY += verticalInput * verticalSpeed * safeDelta
end

local function getOnWaterDirection(root)
    if not isOnWaterVehicleReady() or not root or not root.Parent then
        return nil
    end

    local velocity = root.AssemblyLinearVelocity
    local direction = horizontalUnit(velocity)
    if direction then
        return direction
    end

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

    if math.abs(throttle) > 0.01 then
        local facingPart = controlSeat or vehicleState.seatPart
        direction = horizontalUnit(facingPart.CFrame.LookVector)
        if direction and throttle < 0 then
            direction = -direction
        end
        return direction
    end

    return nil
end

local function updateOnWaterLock()
    if not STATE.onWaterEnabled then
        return
    end

    local root, container, isVehicle = getOnWaterTarget()
    if root ~= STATE.onWaterTarget then
        refreshOnWaterTarget(true)
        root, container, isVehicle = getOnWaterTarget()
    end

    if not root or not root.Parent or not isVehicle or STATE.onWaterY == nil then
        restoreAllOnWater()
        return
    end

    local position = root.Position
    if math.abs(position.Y - STATE.onWaterY) > 0.015 then
        pcall(function()
            root.CFrame = CFrame.new(position.X, STATE.onWaterY, position.Z)
                * root.CFrame.Rotation
        end)
    end

    local velocity = root.AssemblyLinearVelocity
    if math.abs(velocity.Y) > 0.015 then
        pcall(function()
            root.AssemblyLinearVelocity = Vector3.new(velocity.X, 0, velocity.Z)
        end)
    end
end

local function updateOnWaterCollision()
    if not STATE.onWaterEnabled then
        return
    end

    local root, container, isVehicle = getOnWaterTarget()
    if not root or not root.Parent or not isVehicle or STATE.onWaterY == nil then
        restoreAllOnWater()
        return
    end

    local boxCFrame = root.CFrame
    local boxSize = root.Size

    if container then
        pcall(function()
            boxCFrame, boxSize = container:GetBoundingBox()
        end)
    end

    local xExtent =
        math.abs(boxCFrame.RightVector.X) * boxSize.X * 0.5
        + math.abs(boxCFrame.LookVector.X) * boxSize.Z * 0.5
    local zExtent =
        math.abs(boxCFrame.RightVector.Z) * boxSize.X * 0.5
        + math.abs(boxCFrame.LookVector.Z) * boxSize.Z * 0.5

    local scanWidth = math.max(3.0, xExtent * 2 + 2.5)
    local scanDepth = math.max(3.0, zExtent * 2 + 2.5)
    local scanHeight = math.clamp(boxSize.Y * 0.55, 1.8, 4.5)

    local scanCenter = Vector3.new(root.Position.X, STATE.onWaterY, root.Position.Z)
    local scanCFrame = CFrame.new(scanCenter)
    local scanSize = Vector3.new(scanWidth, scanHeight, scanDepth)

    local exclude = {}
    if STATE.currentCharacter then
        table.insert(exclude, STATE.currentCharacter)
    end
    if container and container ~= STATE.currentCharacter then
        table.insert(exclude, container)
    end
    if vehicleState.seatPart then
        table.insert(exclude, vehicleState.seatPart)
    end
    if vehicleState.root then
        table.insert(exclude, vehicleState.root)
    end

    local seenParts = {}

    local function markWaterObstacle(part)
        if not part or not part:IsA("BasePart") then
            return false
        end
        if isGroundSupportPart(part, root)
            or isOtherCharacterPart(part, container) then
            return false
        end

        local changed = disableCollisionFor(part, STATE.onWaterParts)
        if changed then
            seenParts[part] = true
        end
        return changed
    end

    local overlapParams = OverlapParams.new()
    overlapParams.FilterType = Enum.RaycastFilterType.Exclude
    overlapParams.FilterDescendantsInstances = exclude
    overlapParams.MaxParts = 256
    pcall(function()
        overlapParams.RespectCanCollide = false
    end)

    local ok, nearbyParts = pcall(function()
        return workspace:GetPartBoundsInBox(scanCFrame, scanSize, overlapParams)
    end)

    if ok and nearbyParts then
        for _, part in ipairs(nearbyParts) do
            markWaterObstacle(part)
        end
    end

    -- Sweep in the actual X/Z travel direction. Since the direction is
    -- recalculated from movement, this works forward, backward and sideways.
    local direction = getOnWaterDirection(root)
    if direction then
        local velocity = root.AssemblyLinearVelocity
        local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
        local sweepLength = math.clamp(horizontalSpeed * 0.35 + 10, 12, 55)

        local castSize = Vector3.new(
            math.max(2.5, scanWidth * 0.85),
            scanHeight,
            math.max(2.5, scanDepth * 0.85)
        )

        local castParams = RaycastParams.new()
        castParams.FilterType = Enum.RaycastFilterType.Exclude
        castParams.FilterDescendantsInstances = exclude
        castParams.IgnoreWater = true
        pcall(function()
            castParams.RespectCanCollide = false
        end)

        for _ = 1, 32 do
            local castOk, result = pcall(function()
                return workspace:Blockcast(
                    scanCFrame,
                    castSize,
                    direction * sweepLength,
                    castParams
                )
            end)

            if not castOk or not result or not result.Instance then
                break
            end

            local hitPart = result.Instance
            if not hitPart:IsA("BasePart") then
                break
            end

            markWaterObstacle(hitPart)
            table.insert(exclude, hitPart)
            castParams.FilterDescendantsInstances = exclude
        end
    end

    releaseInactiveCollisionParts(STATE.onWaterParts, seenParts)
end

local function updateOnWaterButton()
    if STATE.onWaterEnabled then
        onWaterButton.Text = "ล็อกระดับ  •  เปิด"
        onWaterButton.TextColor3 = COLORS.cyan
        onWaterButton.BackgroundColor3 = COLORS.activeBlue
    elseif isOnWaterVehicleReady() then
        onWaterButton.Text = "ล็อกระดับ  •  ปิด"
        onWaterButton.TextColor3 = COLORS.text
        onWaterButton.BackgroundColor3 = COLORS.button
    else
        onWaterButton.Text = "ล็อกระดับ  •  ขึ้นรถ"
        onWaterButton.TextColor3 = COLORS.muted
        onWaterButton.BackgroundColor3 = COLORS.disabled
    end
end

local function setOnWaterEnabled(enabled)
    if enabled and not isOnWaterVehicleReady() then
        if STATE.onWaterEnabled then
            STATE.onWaterEnabled = false
            restoreAllOnWater()
            STATE.onWaterTarget = nil
            STATE.onWaterY = nil
        end
        updateOnWaterButton()
        return false
    end

    if STATE.onWaterEnabled == enabled then
        updateOnWaterButton()
        return STATE.onWaterEnabled
    end

    STATE.onWaterEnabled = enabled

    if STATE.onWaterEnabled then
        refreshOnWaterTarget(true)
        if not STATE.onWaterTarget or STATE.onWaterY == nil then
            STATE.onWaterEnabled = false
            restoreAllOnWater()
            STATE.onWaterTarget = nil
            STATE.onWaterY = nil
        else
            updateOnWaterLock()
            updateOnWaterCollision()
        end
    else
        restoreAllOnWater()
        STATE.onWaterTarget = nil
        STATE.onWaterY = nil
    end

    updateOnWaterButton()
    return STATE.onWaterEnabled
end

onWaterButton.Activated:Connect(function()
    if not STATE.onWaterEnabled and not isOnWaterVehicleReady() then
        updateOnWaterButton()
        return
    end

    setOnWaterEnabled(not STATE.onWaterEnabled)
end)

local function updateBoostSliderUI()
    local ratio = STATE.boostPercent / MAX_BOOST_PERCENT
    boostFill.Size = UDim2.new(ratio, 0, 1, 0)
    boostKnob.Position = UDim2.new(ratio, 0, 0.5, 0)
    boostValueLabel.Text = string.format("บูสต์ +%d%%", STATE.boostPercent)
end

local function restoreVehicleProperties()
    if not vehicleState.isDriver then
        return
    end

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
    vehicleState.isDriver = false
    vehicleState.driverHumanoid = nil
    vehicleState.lastForwardSpeed = nil
    vehicleState.lastPassengerBoostAt = 0
    vehicleState.passengerBoostAttempts = 0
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
    local firstVehicleSeat = nil
    local occupiedVehicleSeat = nil
    local localOccupiedVehicleSeat = nil

    if seatPart:IsA("VehicleSeat") then
        controlSeat = seatPart
    elseif model then
        for _, descendant in ipairs(model:GetDescendants()) do
            if descendant:IsA("VehicleSeat") then
                firstVehicleSeat = firstVehicleSeat or descendant

                local occupant = nil
                pcall(function()
                    occupant = descendant.Occupant
                end)

                if occupant then
                    occupiedVehicleSeat = occupiedVehicleSeat or descendant
                    if occupant == STATE.currentHumanoid then
                        localOccupiedVehicleSeat = descendant
                        break
                    end
                end
            end
        end

        controlSeat = localOccupiedVehicleSeat
            or occupiedVehicleSeat
            or firstVehicleSeat
    end

    local isVehicle = controlSeat ~= nil or modelLooksLikeVehicle(model, seatPart)
    vehicleState.isVehicle = isVehicle
    vehicleState.isCustom = isVehicle and controlSeat == nil

    if not isVehicle then
        return
    end

    vehicleState.controlSeat = controlSeat

    local driverHumanoid = nil
    if controlSeat then
        pcall(function()
            driverHumanoid = controlSeat.Occupant
        end)
    end
    vehicleState.driverHumanoid = driverHumanoid

    local localSeatOccupant = nil
    pcall(function()
        localSeatOccupant = seatPart.Occupant
    end)

    local seatNameLower = string.lower(seatPart.Name)
    local namedCustomDriverSeat =
        string.find(seatNameLower, "driver", 1, true) ~= nil
        or string.find(seatNameLower, "pilot", 1, true) ~= nil
        or string.find(seatNameLower, "operator", 1, true) ~= nil
        or string.find(seatNameLower, "steer", 1, true) ~= nil
        or string.find(seatNameLower, "control", 1, true) ~= nil

    local seatLooksPassenger =
        string.find(seatNameLower, "passenger", 1, true) ~= nil
        or string.find(seatNameLower, "backseat", 1, true) ~= nil
        or string.find(seatNameLower, "rear", 1, true) ~= nil

    local isLocalVehicleSeat =
        seatPart:IsA("VehicleSeat")
        and STATE.currentHumanoid ~= nil
        and STATE.currentHumanoid.SeatPart == seatPart
        and not seatLooksPassenger

    local isLocalCustomDriverSeat =
        seatPart:IsA("Seat")
        and STATE.currentHumanoid ~= nil
        and STATE.currentHumanoid.SeatPart == seatPart
        and localSeatOccupant == STATE.currentHumanoid
        and namedCustomDriverSeat

    vehicleState.isDriver =
        (driverHumanoid ~= nil and driverHumanoid == STATE.currentHumanoid)
        or isLocalVehicleSeat
        or isLocalCustomDriverSeat

    -- Prefer the actual control-seat assembly if present; otherwise use
    -- the assembly containing the seat occupied by the local player.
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

    local facingPart = controlSeat or seatPart
    local flatForward = Vector3.new(
        facingPart.CFrame.LookVector.X,
        0,
        facingPart.CFrame.LookVector.Z
    )
    if flatForward.Magnitude > 0.01 then
        vehicleState.lastForwardSpeed = root.AssemblyLinearVelocity:Dot(flatForward.Unit)
    else
        vehicleState.lastForwardSpeed = 0
    end
end

local function applyVehicleSeatSettings()
    if not vehicleState.isDriver then
        return
    end

    local seat = vehicleState.controlSeat
    local original = vehicleState.original

    if not STATE.vehicleBoostEnabled or STATE.boostPercent <= 0 or not seat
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

    local multiplier = 1 + (STATE.boostPercent / 100)

    pcall(function()
        if original.MaxSpeed > 0 then
            seat.MaxSpeed = original.MaxSpeed * multiplier
        end
        if original.Torque > 0 then
            seat.Torque = original.Torque * multiplier
        end
        if original.TurnSpeed > 0 then
            seat.TurnSpeed = original.TurnSpeed * (1 + STATE.boostPercent / 300)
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

    if not vehicleState.isDriver then
        -- VehicleSeat throttle input from another player may not replicate.
        -- Do not read this passenger's keyboard as if it were the driver's.
        return math.clamp(tonumber(throttle) or 0, -1, 1)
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
        local parked = STATE.parkedVehicle
        local parkedRoot = parked and parked.root
        if parkedRoot and parkedRoot.Parent then
            vehicleSpeedStatus.Text = string.format(
                "รถจอดค้าง\nพิกัดรถ: X %.1f | Y %.1f | Z %.1f",
                parkedRoot.Position.X,
                parkedRoot.Position.Y,
                parkedRoot.Position.Z
            )
            vehicleSpeedStatus.TextColor3 = COLORS.green
        else
            vehicleSpeedStatus.Text = "ปัจจุบัน: -- สตัด/วิ  |  -- กม./ชม.\nสูงสุด: -- สตัด/วิ  |  -- กม./ชม.\nพิกัดรถ: X --  |  Y --  |  Z --"
            vehicleSpeedStatus.TextColor3 = COLORS.muted
        end
        return
    end

    local actualSpeed = root.AssemblyLinearVelocity.Magnitude
    local multiplier = 1 + (STATE.boostPercent / 100)
    local calculatedMax = vehicleState.baseSpeed * multiplier
    local estimatedMark = vehicleState.baseSpeedIsEstimated and "~" or ""

    vehicleState.lastSpeed = actualSpeed

    vehicleSpeedStatus.Text = string.format(
        "ปัจจุบัน: %.1f สตัด/วิ | %.1f กม./ชม.\nสูงสุด: %s%.1f สตัด/วิ | %.1f กม./ชม.\nพิกัดรถ: X %.1f | Y %.1f | Z %.1f",
        actualSpeed,
        actualSpeed * STUDS_PER_SECOND_TO_KMH,
        estimatedMark,
        calculatedMax,
        calculatedMax * STUDS_PER_SECOND_TO_KMH,
        root.Position.X,
        root.Position.Y,
        root.Position.Z
    )
    vehicleSpeedStatus.TextColor3 =
        STATE.vehicleBoostEnabled and COLORS.green or COLORS.text
end

local function updateVehicleStatus()
    updateOnWaterButton()
    updateVehicleSpeedReadout()
    local seatPart = vehicleState.seatPart

    if not seatPart or not seatPart.Parent then
        local parked = STATE.parkedVehicle
        if parked and parked.model and parked.model.Parent then
            vehicleStatus.Text = "จอดค้าง • " .. parked.model.Name
            vehicleStatus.TextColor3 = COLORS.green
        elseif STATE.parkOnExitEnabled and STATE.lastDrivenVehicle
            and STATE.lastDrivenVehicle.model and STATE.lastDrivenVehicle.model.Parent then
            vehicleStatus.Text = "รถล่าสุด • รอจอดค้าง"
            vehicleStatus.TextColor3 = COLORS.cyan
        elseif STATE.vehicleBoostEnabled then
            vehicleStatus.Text = "บูสต์ • รอรถ"
            vehicleStatus.TextColor3 = COLORS.purple
        else
            vehicleStatus.Text = "ไม่ได้อยู่บนรถ"
            vehicleStatus.TextColor3 = COLORS.muted
        end
        return
    end

    local vehicleName = getModelName(seatPart, vehicleState.model)

    if not vehicleState.isVehicle then
        vehicleStatus.Text = "ที่นั่ง • " .. vehicleName
        vehicleStatus.TextColor3 = COLORS.red
        return
    end

    if STATE.vehicleBoostEnabled then
        if vehicleState.isDriver then
            vehicleStatus.Text = string.format(
                "%s • คนขับ • +%d%%",
                vehicleName,
                STATE.boostPercent
            )
            vehicleStatus.TextColor3 = COLORS.green
        else
            vehicleStatus.Text = string.format(
                "%s • ผู้โดยสาร • +%d%%",
                vehicleName,
                STATE.boostPercent
            )
            vehicleStatus.TextColor3 = COLORS.cyan
        end
    else
        vehicleStatus.Text = vehicleName .. " • บูสต์ปิด"
        vehicleStatus.TextColor3 = COLORS.muted
    end
end

local function updateVehicleButton()
    if STATE.vehicleBoostEnabled then
        vehicleButton.Text = "บูสต์  •  เปิด"
        vehicleButton.TextColor3 = COLORS.green
        vehicleButton.BackgroundColor3 = COLORS.activeGreen
    else
        vehicleButton.Text = "บูสต์  •  ปิด"
        vehicleButton.TextColor3 = COLORS.text
        vehicleButton.BackgroundColor3 = COLORS.button
    end
end

local function updateVehicleBoost(deltaTime)
    if STATE.teleportInProgress or not STATE.vehicleBoostEnabled or not vehicleState.isVehicle
        or not vehicleState.seatPart or not vehicleState.root then
        return
    end

    local root = vehicleState.root
    local seatPart = vehicleState.seatPart

    if not root.Parent or root.Anchored or not seatPart.Parent then
        return
    end

    if STATE.boostPercent <= 0 then
        return
    end

    -- Do not let the speed assist fight the vehicle-flight controller.
    if flight.active and flight.vehicleMode then
        return
    end

    local directionPart = vehicleState.controlSeat or seatPart
    local forward = Vector3.new(
        directionPart.CFrame.LookVector.X,
        0,
        directionPart.CFrame.LookVector.Z
    )

    if forward.Magnitude < 0.01 then
        return
    end
    forward = forward.Unit

    local velocity = root.AssemblyLinearVelocity
    local forwardSpeed = velocity:Dot(forward)
    local throttle = getVehicleThrottle()
    local targetSpeed = vehicleState.baseSpeed * (1 + STATE.boostPercent / 100)
    local now = os.clock()

    if not vehicleState.isDriver and math.abs(throttle) < 0.01 then
        -- Passenger path:
        -- infer that the driver is accelerating from the vehicle's measured
        -- forward-speed change. A small cooldown prevents the boost impulse
        -- itself from being mistaken for fresh driver throttle next frame.
        local previousSpeed = vehicleState.lastForwardSpeed
        vehicleState.lastForwardSpeed = forwardSpeed

        if not previousSpeed or deltaTime <= 0.001 then
            return
        end

        local observedAcceleration = (forwardSpeed - previousSpeed) / deltaTime
        local travelSign = 1

        if math.abs(forwardSpeed) > 1 then
            travelSign = forwardSpeed >= 0 and 1 or -1
        elseif math.abs(observedAcceleration) > 1 then
            travelSign = observedAcceleration >= 0 and 1 or -1
        else
            return
        end

        local accelerationAlongTravel = observedAcceleration * travelSign
        if accelerationAlongTravel < 2.0 then
            return
        end

        if now - (vehicleState.lastPassengerBoostAt or 0) < 0.28 then
            return
        end

        local currentTravelSpeed = math.abs(forwardSpeed)
        local remainingSpeed = targetSpeed - currentTravelSpeed
        if remainingSpeed <= 0.05 then
            return
        end

        -- Bounded impulse, not a continuous throttle. If the server or the
        -- other driver's network ownership overrides this write, the client
        -- cannot force the remote vehicle to accept it.
        local boostImpulse = math.clamp(
            accelerationAlongTravel * deltaTime
                * (STATE.boostPercent / 100) * 4,
            0.20,
            1.25
        )
        local appliedDelta = math.min(remainingSpeed, boostImpulse)
        if appliedDelta <= 0.01 then
            return
        end

        local velocityBefore = velocity
        local targetVelocity = velocityBefore + forward * (travelSign * appliedDelta)

        local writeSucceeded = pcall(function()
            root.AssemblyLinearVelocity = targetVelocity
        end)

        if writeSucceeded then
            vehicleState.lastPassengerBoostAt = now
            vehicleState.passengerBoostAttempts =
                (vehicleState.passengerBoostAttempts or 0) + 1

            -- Store the expected post-impulse speed. This avoids repeatedly
            -- boosting our own last impulse if the driver has released input.
            vehicleState.lastForwardSpeed = forwardSpeed
                + (travelSign * appliedDelta)
        end

        vehicleState.lastSpeed = root.AssemblyLinearVelocity.Magnitude
        return
    end

    -- Driver path: preserve the original direct throttle-based boost.
    if math.abs(throttle) < 0.01 then
        vehicleState.lastForwardSpeed = forwardSpeed
        return
    end

    local targetSignedSpeed = targetSpeed * throttle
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

    vehicleState.lastForwardSpeed = forwardSpeed + deltaSpeed
    vehicleState.lastSpeed = root.AssemblyLinearVelocity.Magnitude
end

local function refreshVehicleBoost()
    if STATE.vehicleBoostEnabled and vehicleState.isVehicle then
        applyVehicleSeatSettings()
    end
    updateVehicleStatus()
end

local function setBoostPercent(value)
    local snapped = math.floor((value / BOOST_STEP) + 0.5) * BOOST_STEP
    STATE.boostPercent = math.clamp(snapped, MIN_BOOST_PERCENT, MAX_BOOST_PERCENT)
    updateBoostSliderUI()

    if STATE.vehicleBoostEnabled then
        applyVehicleSeatSettings()
    end
    updateVehicleStatus()
end

STATE.sliderDragging = false

local function setBoostFromScreenX(screenX)
    local width = math.max(1, boostTrack.AbsoluteSize.X)
    local left = boostTrack.AbsolutePosition.X
    local ratio = math.clamp((screenX - left) / width, 0, 1)
    setBoostPercent(ratio * MAX_BOOST_PERCENT)
end

boostTrack.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        STATE.sliderDragging = true
        setBoostFromScreenX(input.Position.X)
    end
end)

STATE.sliderMoveConnection = UserInputService.InputChanged:Connect(function(input)
    if STATE.sliderDragging and (
        input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch
    ) then
        setBoostFromScreenX(input.Position.X)
    end
end)

STATE.sliderEndConnection = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        STATE.sliderDragging = false
    end
end)

vehicleButton.Activated:Connect(function()
    STATE.vehicleBoostEnabled = not STATE.vehicleBoostEnabled
    updateVehicleButton()

    if STATE.vehicleBoostEnabled then
        applyVehicleSeatSettings()
    else
        -- Restore tuning but keep the detected seat and its original values.
        -- This allows the next ON toggle to re-apply the selected percentage.
        restoreVehicleProperties()
    end

    updateVehicleStatus()
end)

local function updateParkButton()
    if STATE.parkOnExitEnabled then
        parkButton.Text = "จอดค้าง  •  เปิด"
        parkButton.TextColor3 = COLORS.green
        parkButton.BackgroundColor3 = COLORS.activeGreen
    else
        parkButton.Text = "จอดค้าง  •  ปิด"
        parkButton.TextColor3 = COLORS.text
        parkButton.BackgroundColor3 = COLORS.button
    end
end

local function updateCubeButton()
    if STATE.cubePlatform and STATE.cubePlatform.Parent then
        cubeButton.Text = "ลบ Cube"
        cubeButton.TextColor3 = COLORS.cyan
        cubeButton.BackgroundColor3 = COLORS.activeBlue
    else
        cubeButton.Text = "สร้าง Cube"
        cubeButton.TextColor3 = COLORS.text
        cubeButton.BackgroundColor3 = COLORS.button
    end
end

local function makeVehicleSnapshot()
    if not vehicleState.isVehicle or not vehicleState.model or not vehicleState.model.Parent
        or not vehicleState.root or not vehicleState.root.Parent then
        return nil
    end

    return {
        model = vehicleState.model,
        root = vehicleState.root,
        seatPart = vehicleState.seatPart,
        lastCFrame = vehicleState.root.CFrame,
    }
end

local function rememberCurrentDrivenVehicle()
    local snapshot = makeVehicleSnapshot()
    if not snapshot then
        return
    end

    local isLikelyDriver = vehicleState.isDriver
        or (vehicleState.seatPart and vehicleState.seatPart:IsA("VehicleSeat"))
    if isLikelyDriver then
        STATE.lastDrivenVehicle = snapshot
    end
end

local function collectVehicleParts(snapshot)
    local parts = {}
    local seen = {}
    local character = player.Character

    local function addPart(part)
        if not part or not part:IsA("BasePart") or seen[part] then
            return
        end
        if character and part:IsDescendantOf(character) then
            return
        end
        seen[part] = true
        table.insert(parts, part)
    end

    if snapshot.model and snapshot.model.Parent then
        for _, descendant in ipairs(snapshot.model:GetDescendants()) do
            addPart(descendant)
        end
    end
    addPart(snapshot.root)

    if snapshot.root and snapshot.root.Parent then
        local ok, connected = pcall(function()
            return snapshot.root:GetConnectedParts(true)
        end)
        if ok and connected then
            for _, part in ipairs(connected) do
                addPart(part)
            end
        end
    end

    return parts
end

local function releaseParkedVehicle()
    local parked = STATE.parkedVehicle
    if not parked then
        return
    end

    for part, wasAnchored in pairs(parked.originalAnchored or {}) do
        if part and part.Parent then
            pcall(function()
                part.Anchored = wasAnchored
            end)
        end
    end

    STATE.parkedVehicle = nil
    updateParkButton()
    updateVehicleStatus()
end

local function parkVehicleSnapshot(snapshot)
    if not snapshot or not snapshot.model or not snapshot.model.Parent
        or not snapshot.root or not snapshot.root.Parent then
        return false
    end

    -- Keep only the latest parked vehicle under this local parking controller.
    if STATE.parkedVehicle and STATE.parkedVehicle.model ~= snapshot.model then
        releaseParkedVehicle()
    end

    local parts = collectVehicleParts(snapshot)
    if #parts == 0 then
        return false
    end

    local originalAnchored = {}
    for _, part in ipairs(parts) do
        originalAnchored[part] = part.Anchored
    end

    -- Stop motion before anchoring so the vehicle remains at the exact spot
    -- where it was left rather than preserving a rolling velocity.
    pcall(function()
        snapshot.root.AssemblyLinearVelocity = Vector3.zero
        snapshot.root.AssemblyAngularVelocity = Vector3.zero
    end)

    for _, part in ipairs(parts) do
        if not originalAnchored[part] then
            pcall(function()
                part.Anchored = true
            end)
        end
    end

    STATE.parkedVehicle = {
        model = snapshot.model,
        root = snapshot.root,
        originalAnchored = originalAnchored,
        parkedCFrame = snapshot.root.CFrame,
    }
    STATE.lastDrivenVehicle = snapshot
    updateParkButton()
    updateVehicleStatus()
    return true
end

local function toggleCubePlatform()
    if STATE.cubePlatform and STATE.cubePlatform.Parent then
        STATE.cubePlatform:Destroy()
        STATE.cubePlatform = nil
        updateCubeButton()
        return
    end

    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root or not root:IsA("BasePart") then
        vehicleStatus.Text = "สร้าง Cube ไม่ได้ • ไม่พบตัวละคร"
        vehicleStatus.TextColor3 = COLORS.red
        return
    end

    local hipHeight = humanoid and humanoid.HipHeight or 2
    local feetY = root.Position.Y - hipHeight - (root.Size.Y * 0.5)
    local boundsOk, boundsCFrame, boundsSize = pcall(function()
        return character:GetBoundingBox()
    end)
    if boundsOk and boundsCFrame and boundsSize then
        local boundsFeetY = boundsCFrame.Position.Y - (boundsSize.Y * 0.5)
        if math.abs(boundsFeetY - feetY) < 8 then
            feetY = boundsFeetY
        end
    end

    local thickness = 2
    local topY = feetY + 0.12

    local platform = Instance.new("Part")
    platform.Name = "SeaMuww_CubePlatform_" .. tostring(player.UserId)
    platform.Size = Vector3.new(120, thickness, 120)
    platform.CFrame = CFrame.new(
        root.Position.X,
        topY - (thickness * 0.5),
        root.Position.Z
    )
    platform.Anchored = true
    platform.CanCollide = true
    platform.CanTouch = true
    platform.CanQuery = true
    platform.CastShadow = true
    platform.Material = Enum.Material.SmoothPlastic
    platform.Color = Color3.fromRGB(91, 111, 255)
    platform.Transparency = 0.16
    platform.TopSurface = Enum.SurfaceType.Smooth
    platform.BottomSurface = Enum.SurfaceType.Smooth
    platform.CustomPhysicalProperties = PhysicalProperties.new(0.75, 0.85, 0.25, 1, 1)
    platform.Parent = workspace

    STATE.cubePlatform = platform
    updateCubeButton()
end

parkButton.Activated:Connect(function()
    STATE.parkOnExitEnabled = not STATE.parkOnExitEnabled

    if STATE.parkOnExitEnabled then
        rememberCurrentDrivenVehicle()
        local currentSeat = STATE.currentHumanoid and STATE.currentHumanoid.SeatPart
        if currentSeat and vehicleState.isVehicle then
            vehicleStatus.Text = "จะจอดค้างเมื่อออกจากรถ"
            vehicleStatus.TextColor3 = COLORS.cyan
        elseif STATE.lastDrivenVehicle then
            if not parkVehicleSnapshot(STATE.lastDrivenVehicle) then
                vehicleStatus.Text = "จอดค้างไม่ได้ • รถไม่อยู่แล้ว"
                vehicleStatus.TextColor3 = COLORS.red
            end
        else
            vehicleStatus.Text = "ยังไม่มีรถคันล่าสุด"
            vehicleStatus.TextColor3 = COLORS.muted
        end
    else
        releaseParkedVehicle()
    end

    updateParkButton()
    updateVehicleStatus()
end)

cubeButton.Activated:Connect(toggleCubePlatform)

updateParkButton()
updateCubeButton()

local function refreshDetectedSeat(seatPart)
    if seatPart ~= vehicleState.seatPart then
        local oldVehicleModel = vehicleState.model
        local newVehicleModel = seatPart and seatPart:FindFirstAncestorOfClass("Model")
        local departingSnapshot = nil

        if not seatPart and vehicleState.seatPart and vehicleState.isVehicle then
            departingSnapshot = makeVehicleSnapshot()
            if departingSnapshot then
                local wasDriving = vehicleState.isDriver
                    or vehicleState.seatPart:IsA("VehicleSeat")
                if wasDriving then
                    STATE.lastDrivenVehicle = departingSnapshot
                end
            end
        end

        if seatPart and STATE.parkedVehicle and STATE.parkedVehicle.model
            and seatPart:IsDescendantOf(STATE.parkedVehicle.model) then
            -- Re-entering the parked car releases the local parking lock.
            releaseParkedVehicle()
        end

        if STATE.noclipEnabled and oldVehicleModel and oldVehicleModel ~= newVehicleModel then
            restoreAllNoclip()
        end
        if STATE.onWaterEnabled and oldVehicleModel ~= newVehicleModel then
            restoreAllOnWater()
        end

        if flight.active and flight.vehicleMode then
            stopFlight()
        end

        setDetectedSeat(seatPart)

        if seatPart and vehicleState.isVehicle then
            rememberCurrentDrivenVehicle()
        end

        if STATE.vehicleBoostEnabled and vehicleState.isVehicle then
            applyVehicleSeatSettings()
        end

        if STATE.noclipEnabled then
            updateNoclip()
        end
        if STATE.onWaterEnabled then
            if not isOnWaterVehicleReady() then
                setOnWaterEnabled(false)
            else
                refreshOnWaterTarget(true)
                updateOnWaterLock()
                updateOnWaterCollision()
            end
        end

        if departingSnapshot and STATE.parkOnExitEnabled then
            task.delay(0.12, function()
                if not STATE.parkOnExitEnabled then
                    return
                end
                local activeSeat = STATE.currentHumanoid and STATE.currentHumanoid.SeatPart
                if activeSeat and departingSnapshot.model
                    and activeSeat:IsDescendantOf(departingSnapshot.model) then
                    return
                end
                if parkVehicleSnapshot(departingSnapshot) then
                    updateVehicleStatus()
                end
            end)
        end
    end

    updateOnWaterButton()
    updateVehicleStatus()
end

--// SLIDER INITIAL STATE -----------------------------------------------------
updateBoostSliderUI()
updateVehicleButton()

--// BUTTON ACTIONS -----------------------------------------------------------
plusButton.Activated:Connect(function()
    STATE.speedLevel = math.min(STATE.speedLevel + 1, MAX_SPEED_LEVEL)
    updateSpeedLabel()
end)

minusButton.Activated:Connect(function()
    STATE.speedLevel = math.max(STATE.speedLevel - 1, MIN_SPEED_LEVEL)
    updateSpeedLabel()
end)

flyButton.Activated:Connect(toggleFlight)

--// INPUT --------------------------------------------------------------------
STATE.inputBeganConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if input.UserInputType ~= Enum.UserInputType.Keyboard then
        return
    end
    if gameProcessed or UserInputService:GetFocusedTextBox() then
        return
    end

    STATE.keyState[input.KeyCode] = true
end)

STATE.inputEndedConnection = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Keyboard then
        STATE.keyState[input.KeyCode] = nil
    elseif isPressInput(input) then
        STATE.guiAscendHeld = false
        STATE.guiDescendHeld = false
        upButton.BackgroundColor3 = COLORS.button
        downButton.BackgroundColor3 = COLORS.button
    end
end)

STATE.focusReleasedConnection = UserInputService.WindowFocusReleased:Connect(clearKeyState)

--// CHARACTER / VEHICLE DETECTION -------------------------------------------
local function setCharacter(character)
    stopFlight()
    if STATE.onWaterEnabled then
        setOnWaterEnabled(false)
    end
    if STATE.noclipEnabled then
        if STATE.currentCharacter then
            restoreAllNoclip()
        end
        if vehicleState and vehicleState.model then
            restoreAllNoclip()
        end
    end

    if STATE.seatedConnection then
        STATE.seatedConnection:Disconnect()
        STATE.seatedConnection = nil
    end
    if STATE.diedConnection then
        STATE.diedConnection:Disconnect()
        STATE.diedConnection = nil
    end

    restoreDetectedVehicle()

    STATE.currentCharacter = character
    STATE.currentHumanoid = character:WaitForChild("Humanoid", 10)
    STATE.currentRoot = character:WaitForChild("HumanoidRootPart", 10)

    if not STATE.currentHumanoid or not STATE.currentRoot then
        STATE.currentHumanoid = nil
        STATE.currentRoot = nil
        vehicleStatus.Text = "ตัวละครยังไม่พร้อม"
        vehicleStatus.TextColor3 = COLORS.red
        return
    end

    STATE.seatedConnection = STATE.currentHumanoid.Seated:Connect(function(active, seatPart)
        if active then
            refreshDetectedSeat(seatPart or STATE.currentHumanoid.SeatPart)
        else
            refreshDetectedSeat(nil)
        end
    end)

    STATE.diedConnection = STATE.currentHumanoid.Died:Connect(function()
        stopFlight()
        if STATE.onWaterEnabled then
            setOnWaterEnabled(false)
        end
        if STATE.noclipEnabled then
            if STATE.currentCharacter then
                restoreAllNoclip()
            end
            if vehicleState and vehicleState.model then
                restoreAllNoclip()
            end
        end
        restoreDetectedVehicle()
        updateVehicleStatus()
    end)

    refreshDetectedSeat(STATE.currentHumanoid.SeatPart)
    updateFlyButton()
end

STATE.characterAddedConnection = player.CharacterAdded:Connect(function(character)
    task.spawn(setCharacter, character)
end)

STATE.characterRemovingConnection = player.CharacterRemoving:Connect(function(character)
    if character == STATE.currentCharacter then
        stopFlight()
        if STATE.onWaterEnabled then
            setOnWaterEnabled(false)
        end
        if STATE.noclipEnabled then
            restoreAllNoclip()
            if vehicleState and vehicleState.model then
                restoreAllNoclip()
            end
        end
        restoreDetectedVehicle()

        if STATE.seatedConnection then
            STATE.seatedConnection:Disconnect()
            STATE.seatedConnection = nil
        end
        if STATE.diedConnection then
            STATE.diedConnection:Disconnect()
            STATE.diedConnection = nil
        end

        STATE.currentCharacter = nil
        STATE.currentHumanoid = nil
        STATE.currentRoot = nil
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
STATE.vehicleMonitorConnection = RunService.Heartbeat:Connect(function(deltaTime)
    if STATE.currentHumanoid then
        local actualSeat = STATE.currentHumanoid.SeatPart

        if not actualSeat and STATE.currentHumanoid.Sit and vehicleState.seatPart
            and vehicleState.seatPart.Parent then
            actualSeat = vehicleState.seatPart
        end

        if actualSeat ~= vehicleState.seatPart then
            refreshDetectedSeat(actualSeat)
        end

        if actualSeat and vehicleState.isVehicle and vehicleState.root
            and (vehicleState.isDriver or (vehicleState.seatPart and vehicleState.seatPart:IsA("VehicleSeat"))) then
            rememberCurrentDrivenVehicle()
        end
    end

    if STATE.noclipEnabled then
        STATE.noclipAccumulator += deltaTime
        local noclipInterval = vehicleState.isVehicle and 0.035 or 0.05
        if STATE.noclipAccumulator >= noclipInterval then
            STATE.noclipAccumulator = 0
            updateNoclip()
        end
    else
        STATE.noclipAccumulator = 0
    end

    if STATE.onWaterEnabled then
        if not isOnWaterVehicleReady() then
            setOnWaterEnabled(false)
        else
            updateOnWaterHeight(deltaTime)
            updateOnWaterLock()
            STATE.onWaterAccumulator += deltaTime
            if STATE.onWaterAccumulator >= 0.04 then
                STATE.onWaterAccumulator = 0
                updateOnWaterCollision()
            end
        end
    else
        STATE.onWaterAccumulator = 0
    end

    if STATE.vehicleBoostEnabled and vehicleState.isVehicle then
        STATE.vehicleSettingsAccumulator += deltaTime
        if STATE.vehicleSettingsAccumulator >= 0.35 then
            STATE.vehicleSettingsAccumulator = 0
            applyVehicleSeatSettings()
            updateVehicleStatus()
        end

        -- Refresh the occupied control-seat driver identity periodically.
        if vehicleState.controlSeat and vehicleState.controlSeat.Parent then
            local currentDriver = nil
            pcall(function()
                currentDriver = vehicleState.controlSeat.Occupant
            end)

            if currentDriver ~= vehicleState.driverHumanoid then
                vehicleState.driverHumanoid = currentDriver
                vehicleState.isDriver =
                    vehicleState.controlSeat == vehicleState.seatPart
                    or currentDriver == STATE.currentHumanoid
                vehicleState.lastForwardSpeed = nil
                vehicleState.lastPassengerBoostAt = 0
                vehicleState.passengerBoostAttempts = 0
                if vehicleState.isDriver then
                    applyVehicleSeatSettings()
                end
                updateVehicleStatus()
            end
        end

        updateVehicleBoost(deltaTime)
    end

    STATE.vehicleStatusAccumulator += deltaTime
    if STATE.vehicleStatusAccumulator >= 0.1 then
        STATE.vehicleStatusAccumulator = 0
        updateVehicleStatus()
    end
end)

--// CLEANUP ------------------------------------------------------------------
STATE.cleanedUp = false

local function cleanup(fromGui)
    if STATE.cleanedUp then
        return
    end
    STATE.cleanedUp = true

    stopFlight()
    if STATE.onWaterEnabled then
        setOnWaterEnabled(false)
    end
    releaseParkedVehicle()
    if STATE.cubePlatform and STATE.cubePlatform.Parent then
        STATE.cubePlatform:Destroy()
        STATE.cubePlatform = nil
    end
    restoreDetectedVehicle()
    restoreAllNoclip()
    restoreAllOnWater()
    clearPlayerMarker()
    friendPanel.Visible = false
    STATE.voicePanel.Visible = false
    if STATE.stopVoiceMonitor then
        STATE.stopVoiceMonitor()
    end

    if STATE.arrowRenderConnection then
        STATE.arrowRenderConnection:Disconnect()
        STATE.arrowRenderConnection = nil
    end
    if STATE.playerAddedConnection then
        STATE.playerAddedConnection:Disconnect()
        STATE.playerAddedConnection = nil
    end
    if STATE.playerRemovingConnection then
        STATE.playerRemovingConnection:Disconnect()
        STATE.playerRemovingConnection = nil
    end

    if STATE.vehicleMonitorConnection then
        STATE.vehicleMonitorConnection:Disconnect()
        STATE.vehicleMonitorConnection = nil
    end
    if STATE.sliderMoveConnection then
        STATE.sliderMoveConnection:Disconnect()
        STATE.sliderMoveConnection = nil
    end
    if STATE.sliderEndConnection then
        STATE.sliderEndConnection:Disconnect()
        STATE.sliderEndConnection = nil
    end
    if STATE.dragConnection then
        STATE.dragConnection:Disconnect()
    end
    if STATE.inputBeganConnection then
        STATE.inputBeganConnection:Disconnect()
    end
    if STATE.inputEndedConnection then
        STATE.inputEndedConnection:Disconnect()
    end
    if STATE.focusReleasedConnection then
        STATE.focusReleasedConnection:Disconnect()
    end
    if STATE.characterAddedConnection then
        STATE.characterAddedConnection:Disconnect()
    end
    if STATE.characterRemovingConnection then
        STATE.characterRemovingConnection:Disconnect()
    end
    if STATE.seatedConnection then
        STATE.seatedConnection:Disconnect()
        STATE.seatedConnection = nil
    end
    if STATE.diedConnection then
        STATE.diedConnection:Disconnect()
        STATE.diedConnection = nil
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
updateVehicleButton()
updateNoclipButton()
updateOnWaterButton()
updateParkButton()
updateCubeButton()
updateVehicleStatus()
refreshFriendList()
