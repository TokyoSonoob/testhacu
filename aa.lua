--[[
    ARCEUS FLY V3 - FLY + VEHICLE BOOST V18
    Single LocalScript with Fly, Vehicle Boost, Noclip, OnWater, Friend Finder and Voice Monitor.

    Install in StarterPlayer > StarterPlayerScripts.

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

    My Vehicles:
      - Records vehicles only when the local player is verified in a driver seat.
      - Keeps references to up to 30 original driven vehicles for this session.
      - FLOAT moves the original model smoothly toward the local player at standing ground level; it never clones it.
      - The vehicle bounding-box bottom is aligned to the destination ground.
      - Movement is cancelled if the vehicle disappears or becomes occupied.
      - A vehicle removed by the server cannot be restored by this LocalScript.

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

local previousGui = playerGui:FindFirstChild("ArceusFlyGui")
if previousGui then
    previousGui:Destroy()
end

--// THEME --------------------------------------------------------------------
local COLORS = {
    panel = Color3.fromRGB(250, 247, 250),
    panelTop = Color3.fromRGB(238, 230, 243),
    panelInner = Color3.fromRGB(244, 239, 247),
    purple = Color3.fromRGB(151, 124, 172),
    purpleDark = Color3.fromRGB(126, 101, 147),
    pink = Color3.fromRGB(221, 184, 204),
    cyan = Color3.fromRGB(111, 158, 177),
    text = Color3.fromRGB(67, 58, 73),
    muted = Color3.fromRGB(139, 129, 146),
    green = Color3.fromRGB(89, 142, 114),
    red = Color3.fromRGB(177, 108, 125),
    button = Color3.fromRGB(255, 253, 255),
    disabled = Color3.fromRGB(239, 235, 242),
    activeGreen = Color3.fromRGB(231, 243, 235),
    activeBlue = Color3.fromRGB(231, 241, 246),
    activePink = Color3.fromRGB(247, 235, 241),
    track = Color3.fromRGB(225, 217, 232),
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
frame.Size = UDim2.fromOffset(306, 398)
frame.ClipsDescendants = true
frame.Parent = gui

local frameScale = Instance.new("UIScale")
frameScale.Scale = 0.96
frameScale.Parent = frame

TweenService:Create(
    frameScale,
    TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
    {Scale = 1}
):Play()

local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 13)
frameCorner.Parent = frame

local frameStroke = Instance.new("UIStroke")
frameStroke.Color = COLORS.pink
frameStroke.Thickness = 1.2
frameStroke.Transparency = 0.24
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
subtitle.Text = "FLIGHT / VEHICLE / TOOLS"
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
collapseButton.Text = "-"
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
    button.AutoButtonColor = false
    button.Font = Enum.Font.GothamMedium
    button.Text = text
    button.TextColor3 = COLORS.text
    button.TextSize = 10
    button.TextWrapped = true
    button.Parent = body
    addCorner(button, 8)

    local buttonStroke = addStroke(button, COLORS.purple, 0.68)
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
        animateScale(1.015, 0.10)
        TweenService:Create(
            buttonStroke,
            TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Transparency = 0.30}
        ):Play()
    end)

    button.MouseLeave:Connect(function()
        animateScale(1, 0.10)
        TweenService:Create(
            buttonStroke,
            TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Transparency = 0.68}
        ):Play()
    end)

    button.Activated:Connect(function()
        animateScale(0.985, 0.06)
        task.delay(0.06, function()
            if button.Parent then
                animateScale(1, 0.10)
            end
        end)
    end)

    return button
end

local flyButton = makeButton(
    "FlyToggle",
    "FLY  |  OFF",
    UDim2.fromOffset(13, 10),
    UDim2.fromOffset(280, 36),
    COLORS.button
)

local speedCaption = Instance.new("TextLabel")
speedCaption.Name = "SpeedCaption"
speedCaption.BackgroundTransparency = 1
speedCaption.Position = UDim2.fromOffset(15, 51)
speedCaption.Size = UDim2.fromOffset(35, 30)
speedCaption.Font = Enum.Font.GothamBold
speedCaption.Text = "SPD"
speedCaption.TextColor3 = COLORS.muted
speedCaption.TextSize = 9
speedCaption.TextXAlignment = Enum.TextXAlignment.Left
speedCaption.Parent = body

local minusButton = makeButton(
    "Minus",
    "-",
    UDim2.fromOffset(54, 51),
    UDim2.fromOffset(35, 30),
    COLORS.button
)
minusButton.TextSize = 20

local speedLabel = Instance.new("TextLabel")
speedLabel.Name = "Speed"
speedLabel.Position = UDim2.fromOffset(96, 51)
speedLabel.Size = UDim2.fromOffset(52, 30)
speedLabel.BackgroundColor3 = COLORS.button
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
    UDim2.fromOffset(155, 51),
    UDim2.fromOffset(35, 30),
    COLORS.button
)
plusButton.TextSize = 20

local speedUnit = Instance.new("TextLabel")
speedUnit.BackgroundTransparency = 1
speedUnit.Position = UDim2.fromOffset(198, 51)
speedUnit.Size = UDim2.fromOffset(48, 30)
speedUnit.Font = Enum.Font.GothamMedium
speedUnit.Text = "LEVEL"
speedUnit.TextColor3 = COLORS.muted
speedUnit.TextSize = 9
speedUnit.Parent = body

local upButton = makeButton(
    "AscendButton",
    "UP",
    UDim2.fromOffset(13, 88),
    UDim2.fromOffset(136, 30),
    COLORS.button
)
upButton.TextSize = 10

local downButton = makeButton(
    "DescendButton",
    "DOWN",
    UDim2.fromOffset(157, 88),
    UDim2.fromOffset(136, 30),
    COLORS.button
)
downButton.TextSize = 10

local separator = Instance.new("Frame")
separator.Name = "Separator"
separator.Position = UDim2.fromOffset(13, 124)
separator.Size = UDim2.fromOffset(280, 1)
separator.BackgroundColor3 = COLORS.purpleDark
separator.BackgroundTransparency = 0.35
separator.BorderSizePixel = 0
separator.Parent = body

local vehicleTitle = Instance.new("TextLabel")
vehicleTitle.Name = "VehicleTitle"
vehicleTitle.BackgroundTransparency = 1
vehicleTitle.Position = UDim2.fromOffset(15, 130)
vehicleTitle.Size = UDim2.fromOffset(276, 17)
vehicleTitle.Font = Enum.Font.GothamBold
vehicleTitle.Text = "VEHICLE BOOST"
vehicleTitle.TextColor3 = COLORS.text
vehicleTitle.TextSize = 10
vehicleTitle.TextXAlignment = Enum.TextXAlignment.Left
vehicleTitle.Parent = body
vehicleTitle.Visible = false

local vehicleStatus = Instance.new("TextLabel")
vehicleStatus.Name = "VehicleStatus"
vehicleStatus.BackgroundColor3 = COLORS.panelInner
vehicleStatus.BorderSizePixel = 0
vehicleStatus.Position = UDim2.fromOffset(13, 208)
vehicleStatus.Size = UDim2.fromOffset(280, 24)
vehicleStatus.Font = Enum.Font.GothamMedium
vehicleStatus.Text = "NO VEHICLE"
vehicleStatus.TextColor3 = COLORS.muted
vehicleStatus.TextSize = 9
vehicleStatus.TextWrapped = false
vehicleStatus.TextTruncate = Enum.TextTruncate.AtEnd
vehicleStatus.Parent = body
addCorner(vehicleStatus, 8)

local vehicleSpeedStatus = Instance.new("TextLabel")
vehicleSpeedStatus.Name = "VehicleSpeedStatus"
vehicleSpeedStatus.BackgroundColor3 = COLORS.panelInner
vehicleSpeedStatus.BorderSizePixel = 0
vehicleSpeedStatus.Position = UDim2.fromOffset(13, 236)
vehicleSpeedStatus.Size = UDim2.fromOffset(280, 34)
vehicleSpeedStatus.Font = Enum.Font.GothamMedium
vehicleSpeedStatus.Text = "NOW: -- st/s  |  -- km/h\nMAX: -- st/s  |  -- km/h"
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
boostValueLabel.Position = UDim2.fromOffset(15, 276)
boostValueLabel.Size = UDim2.fromOffset(276, 18)
boostValueLabel.Font = Enum.Font.GothamBold
boostValueLabel.Text = "BOOST  +100%"
boostValueLabel.TextColor3 = COLORS.purple
boostValueLabel.TextSize = 10
boostValueLabel.TextXAlignment = Enum.TextXAlignment.Left
boostValueLabel.Parent = body

local boostTrack = Instance.new("Frame")
boostTrack.Name = "BoostSlider"
boostTrack.Active = true
boostTrack.Position = UDim2.fromOffset(17, 295)
boostTrack.Size = UDim2.fromOffset(272, 9)
boostTrack.BackgroundColor3 = COLORS.track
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
boostMinLabel.Position = UDim2.fromOffset(15, 307)
boostMinLabel.Size = UDim2.fromOffset(45, 13)
boostMinLabel.Font = Enum.Font.GothamMedium
boostMinLabel.Text = "0%"
boostMinLabel.TextColor3 = COLORS.muted
boostMinLabel.TextSize = 8
boostMinLabel.TextXAlignment = Enum.TextXAlignment.Left
boostMinLabel.Parent = body

local boostMaxLabel = Instance.new("TextLabel")
boostMaxLabel.BackgroundTransparency = 1
boostMaxLabel.Position = UDim2.fromOffset(245, 307)
boostMaxLabel.Size = UDim2.fromOffset(46, 13)
boostMaxLabel.Font = Enum.Font.GothamMedium
boostMaxLabel.Text = "300%"
boostMaxLabel.TextColor3 = COLORS.muted
boostMaxLabel.TextSize = 8
boostMaxLabel.TextXAlignment = Enum.TextXAlignment.Right
boostMaxLabel.Parent = body

local vehicleButton = makeButton(
    "VehicleBoostToggle",
    "BOOST  |  OFF",
    UDim2.fromOffset(13, 128),
    UDim2.fromOffset(136, 34),
    COLORS.button
)

local noclipButton = makeButton(
    "NoclipToggle",
    "NOCLIP  |  OFF",
    UDim2.fromOffset(157, 128),
    UDim2.fromOffset(136, 34),
    COLORS.button
)
noclipButton.TextSize = 9

local onWaterButton = makeButton(
    "OnWaterToggle",
    "ON WATER  |  CAR ONLY",
    UDim2.fromOffset(13, 168),
    UDim2.fromOffset(136, 34),
    COLORS.button
)
onWaterButton.TextSize = 9

local friendButton = makeButton(
    "FindFriend",
    "FIND PLAYER",
    UDim2.fromOffset(157, 168),
    UDim2.fromOffset(136, 34),
    COLORS.button
)
friendButton.TextSize = 10

local voiceMonitorButton = makeButton(
    "VoiceMonitor",
    "VOICE MONITOR",
    UDim2.fromOffset(13, 326),
    UDim2.fromOffset(280, 29),
    COLORS.button
)
voiceMonitorButton.TextSize = 9

local voicePanel
local voiceStatusLabel
local voiceList
local voicePanelHint
local voiceTrackers = {}
local voiceRows = {}
local voiceMonitorEnabled = false
local voiceMonitorConnection
local voiceRefreshAccumulator = 0
local startVoiceMonitor
local stopVoiceMonitor
local selectPlayerForMarker

local hint = Instance.new("TextLabel")
hint.Name = "Hint"
hint.BackgroundColor3 = COLORS.panelInner
hint.BorderSizePixel = 0
hint.Position = UDim2.fromOffset(13, 340)
hint.Size = UDim2.fromOffset(280, 14)
hint.Font = Enum.Font.GothamMedium
hint.Text = "UP / DOWN: FLY OR ON WATER HEIGHT"
hint.TextColor3 = COLORS.muted
hint.TextSize = 8
hint.Parent = body
hint.Visible = false
addCorner(hint, 8)

-- Player Finder popup. It is a child of the main frame so it follows dragging.
local friendPanel = Instance.new("Frame")
friendPanel.Name = "FriendFinderPanel"
friendPanel.Position = UDim2.fromOffset(13, 50)
friendPanel.Size = UDim2.fromOffset(280, 315)
friendPanel.BackgroundColor3 = COLORS.panelTop
friendPanel.BorderSizePixel = 0
friendPanel.Visible = false
friendPanel.ZIndex = 20
friendPanel.Parent = frame
addCorner(friendPanel, 11)
addStroke(friendPanel, COLORS.purple, 0.2)

local friendHeader = Instance.new("TextLabel")
friendHeader.Name = "Header"
friendHeader.BackgroundTransparency = 1
friendHeader.Position = UDim2.fromOffset(10, 8)
friendHeader.Size = UDim2.fromOffset(205, 25)
friendHeader.Font = Enum.Font.GothamBold
friendHeader.Text = "FIND PLAYER"
friendHeader.TextColor3 = COLORS.text
friendHeader.TextSize = 12
friendHeader.TextXAlignment = Enum.TextXAlignment.Left
friendHeader.ZIndex = 21
friendHeader.Parent = friendPanel

local friendCloseButton = Instance.new("TextButton")
friendCloseButton.Name = "Close"
friendCloseButton.Position = UDim2.fromOffset(244, 7)
friendCloseButton.Size = UDim2.fromOffset(27, 27)
friendCloseButton.BackgroundColor3 = COLORS.button
friendCloseButton.BorderSizePixel = 0
friendCloseButton.Font = Enum.Font.GothamBold
friendCloseButton.Text = "X"
friendCloseButton.TextColor3 = COLORS.text
friendCloseButton.TextSize = 17
friendCloseButton.ZIndex = 21
friendCloseButton.Parent = friendPanel
addCorner(friendCloseButton, 8)

local friendSearchBox = Instance.new("TextBox")
friendSearchBox.Name = "Search"
friendSearchBox.Position = UDim2.fromOffset(8, 43)
friendSearchBox.Size = UDim2.fromOffset(264, 31)
friendSearchBox.BackgroundColor3 = COLORS.panelInner
friendSearchBox.BorderSizePixel = 0
friendSearchBox.ClearTextOnFocus = false
friendSearchBox.Font = Enum.Font.Gotham
friendSearchBox.PlaceholderText = "Search player name..."
friendSearchBox.PlaceholderColor3 = COLORS.muted
friendSearchBox.Text = ""
friendSearchBox.TextColor3 = COLORS.text
friendSearchBox.TextSize = 10
friendSearchBox.TextXAlignment = Enum.TextXAlignment.Left
friendSearchBox.ZIndex = 21
friendSearchBox.Parent = friendPanel
addCorner(friendSearchBox, 8)

local friendCountLabel = Instance.new("TextLabel")
friendCountLabel.Name = "PlayerCount"
friendCountLabel.BackgroundTransparency = 1
friendCountLabel.Position = UDim2.fromOffset(10, 78)
friendCountLabel.Size = UDim2.fromOffset(260, 17)
friendCountLabel.Font = Enum.Font.GothamMedium
friendCountLabel.Text = "PLAYERS IN THIS SERVER"
friendCountLabel.TextColor3 = COLORS.muted
friendCountLabel.TextSize = 8
friendCountLabel.TextXAlignment = Enum.TextXAlignment.Left
friendCountLabel.ZIndex = 21
friendCountLabel.Parent = friendPanel

local clearMarkerButton = Instance.new("TextButton")
clearMarkerButton.Name = "ClearMarker"
clearMarkerButton.Position = UDim2.fromOffset(8, 100)
clearMarkerButton.Size = UDim2.fromOffset(264, 30)
clearMarkerButton.BackgroundColor3 = COLORS.activePink
clearMarkerButton.BorderSizePixel = 0
clearMarkerButton.Font = Enum.Font.GothamBold
clearMarkerButton.Text = "CLEAR MARKER"
clearMarkerButton.TextColor3 = COLORS.red
clearMarkerButton.TextSize = 9
clearMarkerButton.ZIndex = 21
clearMarkerButton.Parent = friendPanel
addCorner(clearMarkerButton, 8)

local friendList = Instance.new("ScrollingFrame")
friendList.Name = "PlayerList"
friendList.Position = UDim2.fromOffset(8, 139)
friendList.Size = UDim2.fromOffset(264, 160)
friendList.BackgroundColor3 = COLORS.panelInner
friendList.BorderSizePixel = 0
friendList.ScrollBarThickness = 4
friendList.ScrollBarImageColor3 = COLORS.purple
friendList.CanvasSize = UDim2.new()
friendList.AutomaticCanvasSize = Enum.AutomaticSize.Y
friendList.ZIndex = 21
friendList.Parent = friendPanel
addCorner(friendList, 8)

local friendListLayout = Instance.new("UIListLayout")
friendListLayout.Padding = UDim.new(0, 5)
friendListLayout.SortOrder = Enum.SortOrder.LayoutOrder
friendListLayout.Parent = friendList

local friendPanelHint = Instance.new("TextLabel")
friendPanelHint.BackgroundTransparency = 1
friendPanelHint.Position = UDim2.fromOffset(10, 302)
friendPanelHint.Size = UDim2.fromOffset(260, 13)
friendPanelHint.Font = Enum.Font.GothamMedium
friendPanelHint.Text = "SELECT A PLAYER TO SHOW THE DIRECTION ARROW"
friendPanelHint.TextColor3 = COLORS.muted
friendPanelHint.TextSize = 7
friendPanelHint.ZIndex = 21
friendPanelHint.Parent = friendPanel

-- Voice Monitor popup. It shows mic-active players and highlights measured speech.
voicePanel = Instance.new("Frame")
voicePanel.Name = "VoiceMonitorPanel"
voicePanel.Position = UDim2.fromOffset(13, 50)
voicePanel.Size = UDim2.fromOffset(280, 315)
voicePanel.BackgroundColor3 = COLORS.panelTop
voicePanel.BorderSizePixel = 0
voicePanel.Visible = false
voicePanel.ZIndex = 30
voicePanel.Parent = frame
addCorner(voicePanel, 11)
addStroke(voicePanel, COLORS.purple, 0.2)

local voiceHeader = Instance.new("TextLabel")
voiceHeader.Name = "Header"
voiceHeader.BackgroundTransparency = 1
voiceHeader.Position = UDim2.fromOffset(10, 8)
voiceHeader.Size = UDim2.fromOffset(205, 25)
voiceHeader.Font = Enum.Font.GothamBold
voiceHeader.Text = "VOICE MONITOR"
voiceHeader.TextColor3 = COLORS.text
voiceHeader.TextSize = 12
voiceHeader.TextXAlignment = Enum.TextXAlignment.Left
voiceHeader.ZIndex = 31
voiceHeader.Parent = voicePanel

local voiceCloseButton = Instance.new("TextButton")
voiceCloseButton.Name = "Close"
voiceCloseButton.Position = UDim2.fromOffset(244, 7)
voiceCloseButton.Size = UDim2.fromOffset(27, 27)
voiceCloseButton.BackgroundColor3 = COLORS.button
voiceCloseButton.BorderSizePixel = 0
voiceCloseButton.Font = Enum.Font.GothamBold
voiceCloseButton.Text = "X"
voiceCloseButton.TextColor3 = COLORS.text
voiceCloseButton.TextSize = 17
voiceCloseButton.ZIndex = 31
voiceCloseButton.Parent = voicePanel
addCorner(voiceCloseButton, 8)

voiceStatusLabel = Instance.new("TextLabel")
voiceStatusLabel.Name = "VoiceStatus"
voiceStatusLabel.BackgroundTransparency = 1
voiceStatusLabel.Position = UDim2.fromOffset(10, 37)
voiceStatusLabel.Size = UDim2.fromOffset(260, 16)
voiceStatusLabel.Font = Enum.Font.GothamMedium
voiceStatusLabel.Text = "CHECKING VOICE CHAT..."
voiceStatusLabel.TextColor3 = COLORS.muted
voiceStatusLabel.TextSize = 8
voiceStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
voiceStatusLabel.ZIndex = 31
voiceStatusLabel.Parent = voicePanel

voiceList = Instance.new("ScrollingFrame")
voiceList.Name = "VoicePlayerList"
voiceList.Position = UDim2.fromOffset(8, 59)
voiceList.Size = UDim2.fromOffset(264, 218)
voiceList.BackgroundColor3 = COLORS.panelInner
voiceList.BorderSizePixel = 0
voiceList.ScrollBarThickness = 4
voiceList.ScrollBarImageColor3 = COLORS.purple
voiceList.CanvasSize = UDim2.new()
voiceList.AutomaticCanvasSize = Enum.AutomaticSize.Y
voiceList.ZIndex = 31
voiceList.Parent = voicePanel
addCorner(voiceList, 8)

local voiceListLayout = Instance.new("UIListLayout")
voiceListLayout.Padding = UDim.new(0, 5)
voiceListLayout.SortOrder = Enum.SortOrder.LayoutOrder
voiceListLayout.Parent = voiceList

voicePanelHint = Instance.new("TextLabel")
voicePanelHint.BackgroundTransparency = 1
voicePanelHint.Position = UDim2.fromOffset(10, 283)
voicePanelHint.Size = UDim2.fromOffset(260, 22)
voicePanelHint.Font = Enum.Font.GothamMedium
voicePanelHint.Text = "LIVE = SPEECH DETECTED  |  MIC ON = QUIET"
voicePanelHint.TextColor3 = COLORS.muted
voicePanelHint.TextSize = 7
voicePanelHint.TextWrapped = true
voicePanelHint.ZIndex = 31
voicePanelHint.Parent = voicePanel

-- Direction marker shown over the game view.
local markerFrame = Instance.new("Frame")
markerFrame.Name = "PlayerDirectionMarker"
markerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
markerFrame.Size = UDim2.fromOffset(158, 42)
markerFrame.BackgroundColor3 = COLORS.panel
markerFrame.BackgroundTransparency = 0.08
markerFrame.BorderSizePixel = 0
markerFrame.Visible = false
markerFrame.ZIndex = 1000
markerFrame.Parent = gui
addCorner(markerFrame, 10)
addStroke(markerFrame, COLORS.purple, 0.12)

local markerArrow = Instance.new("TextLabel")
markerArrow.Name = "Arrow"
markerArrow.BackgroundTransparency = 1
markerArrow.Position = UDim2.fromOffset(3, 3)
markerArrow.Size = UDim2.fromOffset(36, 36)
markerArrow.Font = Enum.Font.GothamBold
markerArrow.Text = ">"
markerArrow.TextColor3 = COLORS.purple
markerArrow.TextSize = 24
markerArrow.ZIndex = 1001
markerArrow.Parent = markerFrame

local markerInfo = Instance.new("TextLabel")
markerInfo.Name = "TargetInfo"
markerInfo.BackgroundTransparency = 1
markerInfo.Position = UDim2.fromOffset(40, 3)
markerInfo.Size = UDim2.fromOffset(113, 36)
markerInfo.Font = Enum.Font.GothamBold
markerInfo.Text = "PLAYER\n-- studs"
markerInfo.TextColor3 = COLORS.text
markerInfo.TextSize = 8
markerInfo.TextXAlignment = Enum.TextXAlignment.Left
markerInfo.TextYAlignment = Enum.TextYAlignment.Center
markerInfo.TextWrapped = true
markerInfo.ZIndex = 1001
markerInfo.Parent = markerFrame

--// COLLAPSE / EXPAND --------------------------------------------------------
local expanded = true
local expandedSize = UDim2.fromOffset(306, 398)
local collapsedSize = UDim2.fromOffset(306, 43)
local collapseTween

collapseButton.Activated:Connect(function()
    expanded = not expanded

    if collapseTween then
        collapseTween:Cancel()
    end

    if expanded then
        body.Visible = true
        friendPanel.Visible = false
        voicePanel.Visible = false
        if stopVoiceMonitor then stopVoiceMonitor() end
        collapseButton.Text = "-"
        collapseTween = TweenService:Create(
            frame,
            TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Size = expandedSize}
        )
        collapseTween:Play()
    else
        friendPanel.Visible = false
        voicePanel.Visible = false
        if stopVoiceMonitor then stopVoiceMonitor() end
        body.Visible = false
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
local onWaterEnabled = false
local vehicleState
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
    vehicleMode = false,
    vehicleSeatPart = nil,
}

local function isPressInput(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

upButton.InputBegan:Connect(function(input)
    if isPressInput(input) then
        guiAscendHeld = true
        upButton.BackgroundColor3 = COLORS.panelTop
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
        downButton.BackgroundColor3 = COLORS.panelTop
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
        flyButton.Text = flight.vehicleMode and "VEHICLE FLY  |  ON" or "FLY  |  ON"
        flyButton.BackgroundColor3 = COLORS.activeGreen
        flyButton.TextColor3 = COLORS.green
    else
        flyButton.Text = "FLY  |  OFF"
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

    if not character or not character.Parent
        or not humanoid or not humanoid.Parent
        or humanoid.Health <= 0 then
        flyButton.Text = "NO CHARACTER"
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

    local root = vehicleMode and vehicleState.root or currentRoot

    if not root or not root.Parent or root.Anchored then
        flyButton.Text = vehicleMode and "VEHICLE ROOT UNAVAILABLE" or "NO CHARACTER"
        task.delay(1.5, updateFlyButton)
        return false
    end

    stopFlight()

    local attachment = Instance.new("Attachment")
    attachment.Name = vehicleMode and "ArceusVehicleFlyAttachment" or "ArceusFlyAttachment"
    attachment.Parent = root

    local linearVelocity = Instance.new("LinearVelocity")
    linearVelocity.Name = vehicleMode and "ArceusVehicleFlyVelocity" or "ArceusFlyVelocity"
    linearVelocity.Attachment0 = attachment
    linearVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
    linearVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
    linearVelocity.VectorVelocity = Vector3.zero
    linearVelocity.ForceLimitsEnabled = false
    linearVelocity.Parent = root

    local alignOrientation = Instance.new("AlignOrientation")
    alignOrientation.Name = vehicleMode and "ArceusVehicleFlyOrientation" or "ArceusFlyOrientation"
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

        if onWaterEnabled then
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
local selectedPlayer = nil
local friendRows = {}
local friendStatusCache = {}

local function clearPlayerMarker()
    selectedPlayer = nil
    markerFrame.Visible = false
    markerInfo.Text = "PLAYER\n-- studs"
end

local function closeFriendPanel()
    friendPanel.Visible = false
    body.Visible = true
end

selectPlayerForMarker = function(targetPlayer)
    if not targetPlayer or targetPlayer == player or targetPlayer.Parent ~= Players then
        return
    end

    if voicePanel then
        voicePanel.Visible = false
    end
    if stopVoiceMonitor then
        stopVoiceMonitor()
    end

    selectedPlayer = targetPlayer
    markerFrame.Visible = true
    markerInfo.Text = targetPlayer.DisplayName .. "\nFinding position..."
    closeFriendPanel()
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
    local tracker = voiceTrackers[targetPlayer]
    if not tracker then
        return
    end

    destroyVoiceBillboard(tracker)
    destroyVoiceMeter(tracker)
    voiceTrackers[targetPlayer] = nil
end

local function clearVoiceRows()
    for _, row in ipairs(voiceRows) do
        if row and row.Parent then
            row:Destroy()
        end
    end
    table.clear(voiceRows)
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
        billboard.Name = "ArceusVoiceIndicator"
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
        status.Text = "LIVE"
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
        tracker.billboardStatus.Text = "LIVE"
    else
        tracker.billboardBadge.BackgroundColor3 = COLORS.muted
        tracker.billboardStatus.Text = "MIC ON"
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

    analyzer.Name = "ArceusVoiceAnalyzer_" .. tostring(targetPlayer.UserId)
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
        newWire.Name = "ArceusVoiceMeterWire_" .. tostring(targetPlayer.UserId)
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
        or not currentRoot or not currentRoot.Parent then
        return math.huge
    end
    return (root.Position - currentRoot.Position).Magnitude
end

local function refreshVoiceList()
    if not voicePanel or not voicePanel.Visible then
        return
    end

    clearVoiceRows()

    local micUsers = {}
    local speakingCount = 0
    local hasAnyVoiceDevice = false

    for targetPlayer, tracker in pairs(voiceTrackers) do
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
    voiceStatusLabel.Text = string.format(
        "MIC ON: %d     SPEAKING: %d",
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
        empty.Parent = voiceList

        if not useAudioApiEnabled then
            empty.Text = "Voice monitor needs VoiceChatService.UseAudioApi = Enabled"
            voicePanelHint.Text = "ENABLE AUDIO API IN GAME SETTINGS"
        elseif not hasAnyVoiceDevice then
            empty.Text = "No voice-enabled players are exposing AudioDeviceInput"
            voicePanelHint.Text = "ONLY VOICE-ELIGIBLE PLAYERS APPEAR"
        else
            empty.Text = "No players currently have an active mic"
            voicePanelHint.Text = "LIVE = SPEECH DETECTED  |  MIC ON = QUIET"
        end
        return
    end

    voicePanelHint.Text = "LIVE = SPEECH DETECTED  |  MIC ON = QUIET"

    for index, item in ipairs(micUsers) do
        local targetPlayer = item.player

        local row = Instance.new("Frame")
        row.Name = "VoicePlayer_" .. tostring(targetPlayer.UserId)
        row.Size = UDim2.new(1, -8, 0, 43)
        row.BackgroundColor3 = COLORS.button
        row.BorderSizePixel = 0
        row.LayoutOrder = index
        row.ZIndex = 32
        row.Parent = voiceList
        addCorner(row, 7)

        local nameLabel = Instance.new("TextLabel")
        nameLabel.BackgroundTransparency = 1
        nameLabel.Position = UDim2.fromOffset(8, 4)
        nameLabel.Size = UDim2.fromOffset(145, 17)
        nameLabel.Font = Enum.Font.GothamBold
        nameLabel.Text = targetPlayer.DisplayName
            .. (targetPlayer == player and " (YOU)" or "")
        nameLabel.TextColor3 = COLORS.text
        nameLabel.TextSize = 9
        nameLabel.TextXAlignment = Enum.TextXAlignment.Left
        nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
        nameLabel.ZIndex = 33
        nameLabel.Parent = row

        local detailLabel = Instance.new("TextLabel")
        detailLabel.BackgroundTransparency = 1
        detailLabel.Position = UDim2.fromOffset(8, 22)
        detailLabel.Size = UDim2.fromOffset(145, 13)
        detailLabel.Font = Enum.Font.GothamMedium
        detailLabel.Text = item.speaking and "SPEAKING NOW"
            or (item.tracker.meterReady and "MIC ON / QUIET" or "MIC ON / SPEECH UNKNOWN")
        detailLabel.TextColor3 = item.speaking and COLORS.green or COLORS.muted
        detailLabel.TextSize = 7
        detailLabel.TextXAlignment = Enum.TextXAlignment.Left
        detailLabel.TextTruncate = Enum.TextTruncate.AtEnd
        detailLabel.ZIndex = 33
        detailLabel.Parent = row

        local distanceLabel = Instance.new("TextLabel")
        distanceLabel.BackgroundTransparency = 1
        distanceLabel.Position = UDim2.fromOffset(155, 3)
        distanceLabel.Size = UDim2.fromOffset(42, 16)
        distanceLabel.Font = Enum.Font.GothamMedium
        distanceLabel.Text = item.distance < math.huge
            and string.format("%.0f", item.distance) or "--"
        distanceLabel.TextColor3 = COLORS.muted
        distanceLabel.TextSize = 7
        distanceLabel.ZIndex = 33
        distanceLabel.Parent = row

        local locateButton = Instance.new("TextButton")
        locateButton.Name = "Locate"
        locateButton.Position = UDim2.fromOffset(200, 7)
        locateButton.Size = UDim2.fromOffset(55, 29)
        locateButton.BackgroundColor3 = COLORS.activeBlue
        locateButton.BorderSizePixel = 0
        locateButton.AutoButtonColor = false
        locateButton.Font = Enum.Font.GothamBold
        locateButton.Text = "LOCATE"
        locateButton.TextColor3 = COLORS.cyan
        locateButton.TextSize = 7
        locateButton.ZIndex = 33
        locateButton.Parent = row
        addCorner(locateButton, 7)

        locateButton.Activated:Connect(function()
            if selectPlayerForMarker then
                selectPlayerForMarker(targetPlayer)
            end
        end)

        table.insert(voiceRows, row)
    end
end

local function updateVoiceMonitor()
    for _, targetPlayer in ipairs(Players:GetPlayers()) do
        local tracker = voiceTrackers[targetPlayer]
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
            voiceTrackers[targetPlayer] = tracker
        end

        readVoiceMicState(targetPlayer, tracker)
    end

    for targetPlayer in pairs(voiceTrackers) do
        if targetPlayer.Parent ~= Players then
            removeVoiceTracker(targetPlayer)
        end
    end
end

local function closeVoiceMonitor()
    if voicePanel then
        voicePanel.Visible = false
    end
    if stopVoiceMonitor then
        stopVoiceMonitor()
    end
    body.Visible = true
end

stopVoiceMonitor = function()
    voiceMonitorEnabled = false

    if voiceMonitorConnection then
        voiceMonitorConnection:Disconnect()
        voiceMonitorConnection = nil
    end

    for targetPlayer in pairs(voiceTrackers) do
        removeVoiceTracker(targetPlayer)
    end

    clearVoiceRows()
end

startVoiceMonitor = function()
    voiceMonitorEnabled = true

    if voiceMonitorConnection then
        return
    end

    local sampleAccumulator = 0
    voiceRefreshAccumulator = 0

    voiceMonitorConnection = RunService.Heartbeat:Connect(function(deltaTime)
        if not voiceMonitorEnabled or not voicePanel.Visible then
            return
        end

        sampleAccumulator += deltaTime
        voiceRefreshAccumulator += deltaTime

        if sampleAccumulator >= VOICE_SAMPLE_INTERVAL then
            sampleAccumulator = 0
            updateVoiceMonitor()
        end

        if voiceRefreshAccumulator >= VOICE_LIST_REFRESH_INTERVAL then
            voiceRefreshAccumulator = 0
            refreshVoiceList()
        end
    end)

    updateVoiceMonitor()
    refreshVoiceList()
end

voiceMonitorButton.Activated:Connect(function()
    if voicePanel.Visible then
        closeVoiceMonitor()
    else
        friendPanel.Visible = false
        voicePanel.Visible = true
        body.Visible = false
        startVoiceMonitor()
    end
end)

voiceCloseButton.Activated:Connect(closeVoiceMonitor)

local function clearFriendRows()
    for _, row in ipairs(friendRows) do
        if row and row.Parent then
            row:Destroy()
        end
    end
    table.clear(friendRows)
end

local function refreshFriendList()
    clearFriendRows()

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
        "PLAYERS IN THIS SERVER  |  %d FOUND",
        #candidates
    )

    if #candidates == 0 then
        local empty = Instance.new("TextLabel")
        empty.Name = "EmptyState"
        empty.Size = UDim2.new(1, -12, 0, 46)
        empty.BackgroundTransparency = 1
        empty.Font = Enum.Font.GothamMedium
        empty.Text = "No matching players in this server"
        empty.TextColor3 = COLORS.muted
        empty.TextSize = 9
        empty.ZIndex = 22
        empty.Parent = friendList
        table.insert(friendRows, empty)
        return
    end

    for index, otherPlayer in ipairs(candidates) do
        local row = Instance.new("TextButton")
        row.Name = "Player_" .. tostring(otherPlayer.UserId)
        row.LayoutOrder = index
        row.Size = UDim2.new(1, -10, 0, 38)
        row.BackgroundColor3 = COLORS.button
        row.BorderSizePixel = 0
        row.AutoButtonColor = true
        row.Font = Enum.Font.GothamMedium
        local friendStatus = friendStatusCache[otherPlayer.UserId]
        local prefix = friendStatus == true and "FRIEND  |  "
            or (friendStatus == false and "PLAYER  |  " or "")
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
            selectPlayerForMarker(otherPlayer)
        end)

        if friendStatus == nil then
            task.spawn(function()
                local ok, isFriend = pcall(function()
                    return player:IsFriendsWith(otherPlayer.UserId)
                end)
                if ok then
                    friendStatusCache[otherPlayer.UserId] = isFriend
                    if row.Parent then
                        local tag = isFriend and "FRIEND  |  " or "PLAYER  |  "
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

        table.insert(friendRows, row)
    end
end

friendButton.Activated:Connect(function()
    if friendPanel.Visible then
        closeFriendPanel()
    else
        friendPanel.Visible = true
        voicePanel.Visible = false
        if stopVoiceMonitor then stopVoiceMonitor() end
        body.Visible = false
        friendSearchBox:ReleaseFocus()
        refreshFriendList()
    end
end)

friendCloseButton.Activated:Connect(closeFriendPanel)
clearMarkerButton.Activated:Connect(clearPlayerMarker)
friendSearchBox:GetPropertyChangedSignal("Text"):Connect(refreshFriendList)

local playerAddedConnection = Players.PlayerAdded:Connect(function()
    if friendPanel.Visible then
        refreshFriendList()
    end
end)

local playerRemovingConnection = Players.PlayerRemoving:Connect(function(leavingPlayer)
    friendStatusCache[leavingPlayer.UserId] = nil
    removeVoiceTracker(leavingPlayer)
    if voicePanel.Visible then
        task.defer(refreshVoiceList)
    end
    if leavingPlayer == selectedPlayer then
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

local arrowRenderConnection = RunService.RenderStepped:Connect(function()
    local targetPlayer = selectedPlayer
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
        markerInfo.Text = targetPlayer.DisplayName .. "\nWaiting for character..."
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
        "%s\n%.0f studs away",
        targetPlayer.DisplayName,
        distance
    )
    markerFrame.Visible = true
end)

--// VEHICLE DETECTION + BOOST -----------------------------------------------
local MIN_BOOST_PERCENT = 0
local MAX_BOOST_PERCENT = 300
local BOOST_STEP = 10
local boostPercent = 100
local vehicleBoostEnabled = false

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

local vehicleStatusAccumulator = 0
local vehicleSettingsAccumulator = 0

--// FRONT-ONLY LOCAL NOCLIP -----------------------------------------------
local noclipEnabled = false
local noclipAccumulator = 0
local onWaterAccumulator = 0

-- One shared collision manager prevents Noclip and OnWater from restoring
-- a part while the other feature still needs that part non-collidable.
local collisionOriginals = {}
local noclipParts = {}
local onWaterParts = {}

local function partHasCollisionOwner(part)
    return noclipParts[part] == true or onWaterParts[part] == true
end

local function disableCollisionFor(part, ownerSet)
    if not part or not part:IsA("BasePart") then
        return false
    end

    local original = collisionOriginals[part]
    if original == nil then
        if not part.CanCollide then
            return false
        end
        original = part.CanCollide
        collisionOriginals[part] = original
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

    local original = collisionOriginals[part]
    if original ~= nil then
        pcall(function()
            part.CanCollide = original
        end)
        collisionOriginals[part] = nil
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
        local original = collisionOriginals[part]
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
                if collisionOriginals[part] == entry.original then
                    collisionOriginals[part] = nil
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
    clearCollisionOwner(noclipParts)
end

local function restoreAllOnWater()
    clearCollisionOwner(onWaterParts)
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

    local root = currentRoot
    local character = currentCharacter
    local humanoid = currentHumanoid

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
    if not model or model == ownContainer or model == currentCharacter then
        return false
    end

    return model:FindFirstChildOfClass("Humanoid") ~= nil
end

local function updateNoclip()
    if not noclipEnabled then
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

    addExcluded(currentCharacter)
    if container and container ~= currentCharacter then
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

        local changed = disableCollisionFor(part, noclipParts)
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

    releaseInactiveCollisionParts(noclipParts, seenParts)
end

local function updateNoclipButton()
    if noclipEnabled then
        noclipButton.Text = "NOCLIP  |  ON"
        noclipButton.TextColor3 = COLORS.green
        noclipButton.BackgroundColor3 = COLORS.activePink
    else
        noclipButton.Text = "NOCLIP  |  OFF"
        noclipButton.TextColor3 = COLORS.text
        noclipButton.BackgroundColor3 = COLORS.button
    end
end

noclipButton.Activated:Connect(function()
    noclipEnabled = not noclipEnabled
    if noclipEnabled then
        updateNoclip()
    else
        restoreAllNoclip()
    end
    updateNoclipButton()
end)

local onWaterY = nil
local onWaterTarget = nil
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
    if not onWaterEnabled then
        return
    end

    local root = getOnWaterTarget()
    if forceCapture or root ~= onWaterTarget then
        clearCollisionOwner(onWaterParts)
        onWaterTarget = root
        onWaterY = root and root.Position.Y or nil
    end
end

local function updateOnWaterHeight(deltaTime)
    if not onWaterEnabled or onWaterY == nil or not isOnWaterVehicleReady() then
        return
    end

    local verticalInput = 0
    if keyState[Enum.KeyCode.Space] or guiAscendHeld then
        verticalInput += 1
    end
    if keyState[Enum.KeyCode.LeftControl] or guiDescendHeld then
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
    onWaterY += verticalInput * verticalSpeed * safeDelta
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
    if not onWaterEnabled then
        return
    end

    local root, container, isVehicle = getOnWaterTarget()
    if root ~= onWaterTarget then
        refreshOnWaterTarget(true)
        root, container, isVehicle = getOnWaterTarget()
    end

    if not root or not root.Parent or not isVehicle or onWaterY == nil then
        restoreAllOnWater()
        return
    end

    local position = root.Position
    if math.abs(position.Y - onWaterY) > 0.015 then
        pcall(function()
            root.CFrame = CFrame.new(position.X, onWaterY, position.Z)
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
    if not onWaterEnabled then
        return
    end

    local root, container, isVehicle = getOnWaterTarget()
    if not root or not root.Parent or not isVehicle or onWaterY == nil then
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

    local scanCenter = Vector3.new(root.Position.X, onWaterY, root.Position.Z)
    local scanCFrame = CFrame.new(scanCenter)
    local scanSize = Vector3.new(scanWidth, scanHeight, scanDepth)

    local exclude = {}
    if currentCharacter then
        table.insert(exclude, currentCharacter)
    end
    if container and container ~= currentCharacter then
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

        local changed = disableCollisionFor(part, onWaterParts)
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

    releaseInactiveCollisionParts(onWaterParts, seenParts)
end

local function updateOnWaterButton()
    if onWaterEnabled then
        onWaterButton.Text = "ON WATER  |  ON"
        onWaterButton.TextColor3 = COLORS.cyan
        onWaterButton.BackgroundColor3 = COLORS.activeBlue
    elseif isOnWaterVehicleReady() then
        onWaterButton.Text = "ON WATER  |  OFF"
        onWaterButton.TextColor3 = COLORS.text
        onWaterButton.BackgroundColor3 = COLORS.button
    else
        onWaterButton.Text = "ON WATER  |  CAR ONLY"
        onWaterButton.TextColor3 = COLORS.muted
        onWaterButton.BackgroundColor3 = COLORS.disabled
    end
end

local function setOnWaterEnabled(enabled)
    if enabled and not isOnWaterVehicleReady() then
        if onWaterEnabled then
            onWaterEnabled = false
            restoreAllOnWater()
            onWaterTarget = nil
            onWaterY = nil
        end
        updateOnWaterButton()
        return false
    end

    if onWaterEnabled == enabled then
        updateOnWaterButton()
        return onWaterEnabled
    end

    onWaterEnabled = enabled

    if onWaterEnabled then
        refreshOnWaterTarget(true)
        if not onWaterTarget or onWaterY == nil then
            onWaterEnabled = false
            restoreAllOnWater()
            onWaterTarget = nil
            onWaterY = nil
        else
            updateOnWaterLock()
            updateOnWaterCollision()
        end
    else
        restoreAllOnWater()
        onWaterTarget = nil
        onWaterY = nil
    end

    updateOnWaterButton()
    return onWaterEnabled
end

onWaterButton.Activated:Connect(function()
    if not onWaterEnabled and not isOnWaterVehicleReady() then
        updateOnWaterButton()
        return
    end

    setOnWaterEnabled(not onWaterEnabled)
end)

local function updateBoostSliderUI()
    local ratio = boostPercent / MAX_BOOST_PERCENT
    boostFill.Size = UDim2.new(ratio, 0, 1, 0)
    boostKnob.Position = UDim2.new(ratio, 0, 0.5, 0)
    boostValueLabel.Text = string.format("BOOST  +%d%%", boostPercent)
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
                    if occupant == currentHumanoid then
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
        and currentHumanoid ~= nil
        and currentHumanoid.SeatPart == seatPart
        and not seatLooksPassenger

    local isLocalCustomDriverSeat =
        seatPart:IsA("Seat")
        and currentHumanoid ~= nil
        and currentHumanoid.SeatPart == seatPart
        and localSeatOccupant == currentHumanoid
        and namedCustomDriverSeat

    vehicleState.isDriver =
        (driverHumanoid ~= nil and driverHumanoid == currentHumanoid)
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
        vehicleSpeedStatus.Text = "NOW  -- st/s  |  -- km/h\nMAX  -- st/s  |  -- km/h"
        vehicleSpeedStatus.TextColor3 = COLORS.muted
        return
    end

    local actualSpeed = root.AssemblyLinearVelocity.Magnitude
    local multiplier = 1 + (boostPercent / 100)
    local calculatedMax = vehicleState.baseSpeed * multiplier
    local estimatedMark = vehicleState.baseSpeedIsEstimated and "~" or ""

    vehicleState.lastSpeed = actualSpeed

    vehicleSpeedStatus.Text = string.format(
        "NOW  %.1f st/s  |  %.1f km/h\nMAX  %s%.1f st/s  |  %.1f km/h",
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
    updateOnWaterButton()
    updateVehicleSpeedReadout()
    local seatPart = vehicleState.seatPart

    if not seatPart or not seatPart.Parent then
        if vehicleBoostEnabled then
            vehicleStatus.Text = "BOOST  |  WAITING"
            vehicleStatus.TextColor3 = COLORS.purple
        else
            vehicleStatus.Text = "NO VEHICLE"
            vehicleStatus.TextColor3 = COLORS.muted
        end
        return
    end

    local vehicleName = getModelName(seatPart, vehicleState.model)

    if not vehicleState.isVehicle then
        vehicleStatus.Text = "SEAT  |  " .. vehicleName
        vehicleStatus.TextColor3 = COLORS.red
        return
    end

    if vehicleBoostEnabled then
        if vehicleState.isDriver then
            vehicleStatus.Text = string.format(
                "%s  |  DRIVER  |  +%d%%",
                vehicleName,
                boostPercent
            )
            vehicleStatus.TextColor3 = COLORS.green
        else
            vehicleStatus.Text = string.format(
                "%s  |  PASSENGER TRY  |  +%d%%",
                vehicleName,
                boostPercent
            )
            vehicleStatus.TextColor3 = COLORS.cyan
        end
    else
        vehicleStatus.Text = vehicleName .. "  |  BOOST OFF"
        vehicleStatus.TextColor3 = COLORS.muted
    end
end

local function updateVehicleButton()
    if vehicleBoostEnabled then
        vehicleButton.Text = "BOOST  |  ON"
        vehicleButton.TextColor3 = COLORS.green
        vehicleButton.BackgroundColor3 = COLORS.activeGreen
    else
        vehicleButton.Text = "BOOST  |  OFF"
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
    local targetSpeed = vehicleState.baseSpeed * (1 + boostPercent / 100)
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
                * (boostPercent / 100) * 4,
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
        local oldVehicleModel = vehicleState.model
        local newVehicleModel = seatPart and seatPart:FindFirstAncestorOfClass("Model")

        if noclipEnabled and oldVehicleModel and oldVehicleModel ~= newVehicleModel then
            restoreAllNoclip()
        end
        if onWaterEnabled and oldVehicleModel ~= newVehicleModel then
            restoreAllOnWater()
        end

        if flight.active and flight.vehicleMode then
            stopFlight()
        end

        setDetectedSeat(seatPart)

        if vehicleBoostEnabled and vehicleState.isVehicle then
            applyVehicleSeatSettings()
        end

        if noclipEnabled then
            updateNoclip()
        end
        if onWaterEnabled then
            if not isOnWaterVehicleReady() then
                setOnWaterEnabled(false)
            else
                refreshOnWaterTarget(true)
                updateOnWaterLock()
                updateOnWaterCollision()
            end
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
    if onWaterEnabled then
        setOnWaterEnabled(false)
    end
    if noclipEnabled then
        if currentCharacter then
            restoreAllNoclip()
        end
        if vehicleState and vehicleState.model then
            restoreAllNoclip()
        end
    end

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
        if onWaterEnabled then
            setOnWaterEnabled(false)
        end
        if noclipEnabled then
            if currentCharacter then
                restoreAllNoclip()
            end
            if vehicleState and vehicleState.model then
                restoreAllNoclip()
            end
        end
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
        if onWaterEnabled then
            setOnWaterEnabled(false)
        end
        if noclipEnabled then
            restoreAllNoclip()
            if vehicleState and vehicleState.model then
                restoreAllNoclip()
            end
        end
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

    if noclipEnabled then
        noclipAccumulator += deltaTime
        local noclipInterval = vehicleState.isVehicle and 0.035 or 0.05
        if noclipAccumulator >= noclipInterval then
            noclipAccumulator = 0
            updateNoclip()
        end
    else
        noclipAccumulator = 0
    end

    if onWaterEnabled then
        if not isOnWaterVehicleReady() then
            setOnWaterEnabled(false)
        else
            updateOnWaterHeight(deltaTime)
            updateOnWaterLock()
            onWaterAccumulator += deltaTime
            if onWaterAccumulator >= 0.04 then
                onWaterAccumulator = 0
                updateOnWaterCollision()
            end
        end
    else
        onWaterAccumulator = 0
    end

    if vehicleBoostEnabled and vehicleState.isVehicle then
        vehicleSettingsAccumulator += deltaTime
        if vehicleSettingsAccumulator >= 0.35 then
            vehicleSettingsAccumulator = 0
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
                    or currentDriver == currentHumanoid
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
    if onWaterEnabled then
        setOnWaterEnabled(false)
    end
    restoreDetectedVehicle()
    restoreAllNoclip()
    restoreAllOnWater()
    clearPlayerMarker()
    friendPanel.Visible = false
    voicePanel.Visible = false
    if stopVoiceMonitor then
        stopVoiceMonitor()
    end

    if arrowRenderConnection then
        arrowRenderConnection:Disconnect()
        arrowRenderConnection = nil
    end
    if playerAddedConnection then
        playerAddedConnection:Disconnect()
        playerAddedConnection = nil
    end
    if playerRemovingConnection then
        playerRemovingConnection:Disconnect()
        playerRemovingConnection = nil
    end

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
updateVehicleButton()
updateNoclipButton()
updateOnWaterButton()
updateVehicleStatus()
refreshFriendList()
