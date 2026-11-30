--[[
    Arceus X Fly - Smooth UI Edition
    Reworked from the supplied Arceus X FLY v2 source.

    Controls:
      R                 Toggle flight
      W / A / S / D     Move relative to camera
      Space / E         Ascend
      LeftCtrl / Q      Descend
      UI +/-            Adjust flight speed
      UI UP / DOWN      Hold to ascend / descend (touch friendly)

    Notes:
      - Uses one RenderStepped connection while flying.
      - Cleans up constraints and restores Humanoid properties on stop.
      - Flight automatically stops on death/respawn or when the UI is closed.
      - No remote loading or external code execution is used by this script.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
if not player then
    return
end

-- Clean up a previous copy if the script is executed again.
local sharedEnv = _G
pcall(function()
    if type(getgenv) == "function" then
        sharedEnv = getgenv()
    end
end)

if type(sharedEnv.ArceusFlyCleanup) == "function" then
    pcall(sharedEnv.ArceusFlyCleanup)
end

local oldGui = player:WaitForChild("PlayerGui"):FindFirstChild("ArceusFly_SmoothUI")
if oldGui then
    oldGui:Destroy()
end

local COLORS = {
    background = Color3.fromRGB(15, 18, 30),
    panel = Color3.fromRGB(24, 29, 47),
    panelLight = Color3.fromRGB(34, 41, 64),
    accent = Color3.fromRGB(115, 91, 255),
    accentBright = Color3.fromRGB(151, 130, 255),
    cyan = Color3.fromRGB(73, 220, 255),
    text = Color3.fromRGB(241, 244, 255),
    muted = Color3.fromRGB(150, 160, 185),
    green = Color3.fromRGB(71, 220, 155),
    red = Color3.fromRGB(255, 94, 119),
}

local function make(className, properties, parent)
    local object = Instance.new(className)
    for property, value in pairs(properties or {}) do
        object[property] = value
    end
    object.Parent = parent
    return object
end

local function round(parent, radius)
    return make("UICorner", { CornerRadius = UDim.new(0, radius or 10) }, parent)
end

local function stroke(parent, color, transparency, thickness)
    return make("UIStroke", {
        Color = color or COLORS.accent,
        Transparency = transparency or 0,
        Thickness = thickness or 1,
    }, parent)
end

local function tween(object, duration, properties)
    local animation = TweenService:Create(
        object,
        TweenInfo.new(duration or 0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
        properties
    )
    animation:Play()
    return animation
end

local gui = make("ScreenGui", {
    Name = "ArceusFly_SmoothUI",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui"))
