-- SoyHub Universal Script (Maclib base) - sharp IDE/terminal executor style, fixed comfy layout
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

local STATE = rawget(getfenv(), "STATE") or getgenv().__SoyHubState or {}
getgenv().__SoyHubState = STATE
STATE.lastStyleSig = nil
STATE.forceStyle = true

local function getMaclibScreenGui()
	local root = gethui and gethui() or game:GetService("CoreGui")
	if not root then return nil end
	for _, gui in ipairs(root:GetChildren()) do
		if gui:IsA("ScreenGui") and gui:FindFirstChild("Base") then
			return gui
		end
	end
	return nil
end

local function cleanupOld()
	if STATE._cleaning then return end
	STATE._cleaning = true
	if STATE.tabKit and STATE.tabKit.stop then pcall(STATE.tabKit.stop) end
	STATE.tabKit = nil
	if type(STATE.activeTabName) == "string" and STATE.activeTabName ~= "" then
		STATE.prevActiveTabName = STATE.activeTabName
	end
	if STATE.restoreWeaponMods then pcall(STATE.restoreWeaponMods) end
	if STATE.restoreAllFeatures then pcall(STATE.restoreAllFeatures) end
	local oldWindow = STATE.window
	STATE.window = nil
	if oldWindow and typeof(oldWindow) == "table" and oldWindow.Unload then
		pcall(function() oldWindow:Unload() end)
	end
	if STATE.intro and STATE.intro.Parent then pcall(function() STATE.intro:Destroy() end) end
	if STATE.styleConn then pcall(function() STATE.styleConn:Disconnect() end) end
	if STATE.fontGuards then
		for _, c in pairs(STATE.fontGuards) do pcall(function() c:Disconnect() end) end
	end
	STATE.fontGuards = nil
	STATE.espBodyCache = nil
	STATE.zespLastUsed = nil
	if STATE.styleLoop then pcall(function() STATE.styleLoop:Disconnect() end) end
	if STATE.bgLoop then pcall(function() STATE.bgLoop:Disconnect() end) end
	if STATE.ambientLoop then pcall(function() STATE.ambientLoop:Disconnect() end) end
	if STATE.logoLoop then pcall(function() STATE.logoLoop:Disconnect() end); STATE.logoLoop = nil end
	if STATE.antiAfkLoop then pcall(function() STATE.antiAfkLoop:Disconnect() end); STATE.antiAfkLoop = nil end
	if STATE.tabConns then for _, c in ipairs(STATE.tabConns) do pcall(function() c:Disconnect() end) end end
	if STATE.dragConns then for _, c in ipairs(STATE.dragConns) do pcall(function() c:Disconnect() end) end end
	if STATE.switchConns then for _, c in ipairs(STATE.switchConns) do pcall(function() c:Disconnect() end) end end
	if STATE.customControls then for _, c in ipairs(STATE.customControls) do pcall(function() c:Destroy() end) end end
	local gui = getMaclibScreenGui() or getgenv().__SoyHubGui
	if gui then
		for _, name in ipairs({"SoyHubAmbient", "SoyHubGlow", "SoyHubModeMenu", "SoyHubModeLink"}) do
			local obj = gui:FindFirstChild(name)
			if obj then pcall(function() obj:Destroy() end) end
		end
	end
	local root = gethui and gethui() or game:GetService("CoreGui")
	if root then
		for _, name in ipairs({"SoyHubWatermark", "SoyHubEditor"}) do
			for _, obj in ipairs(root:GetChildren()) do
				if obj.Name == name then pcall(function() obj:Destroy() end) end
			end
		end
	end
	STATE.window = nil
	STATE.intro = nil
	STATE.splashDone = nil
	STATE.styleConn = nil
	STATE.styleLoop = nil
	STATE.styleBusy = false
	STATE.lastStyleSig = nil
	STATE.forceStyle = true
	STATE.lastStyle = 0
	STATE.bgLoop = nil
	STATE.ambientLoop = nil
	STATE.tabConns = nil
	STATE.dragConns = nil
	STATE.switchConns = {}
	STATE.customControls = nil
	for _, k in ipairs({ "styleEditor", "openEditor", "editor", "editorUndo", "editorRedo", "takeSnapshot", "modeGui" }) do
		STATE[k] = nil
	end
STATE._cleaning = nil
end

if STATE.cleanup then pcall(STATE.cleanup) end
-- Safety: never carry over a stale client-side ReloadTime patch from older builds.
if STATE.origStatReloadTimes then
	for stat, rt in pairs(STATE.origStatReloadTimes) do
		pcall(function() stat.ReloadTime = rt end)
	end
	table.clear(STATE.origStatReloadTimes)
end
STATE.cleanup = cleanupOld
if STATE.onCleanup then
	pcall(function()
		STATE.onCleanup(function()
			if STATE.cleanup then pcall(STATE.cleanup) end
		end)
	end)
end

-- MacLib ships a broken Slider drag handler: on InputChanged it passes the
-- MouseMovement InputObject (whose .Position is a per-frame DELTA) into
-- SetValue as if it were an absolute screen position, so sliders jump to random
-- values / slide backwards. Patch the fetched source to use GetMouseLocation()
-- for drags, accept Vector2 positions, and fix the invalid-typed-value display.
local function loadPatchedMacLib()
	local url = "https://github.com/biggaboy212/Maclib/releases/latest/download/maclib.txt"
	local src = game:HttpGet(url)
	local okPatch, patched = pcall(function()
		local s = src
		local function replacePlain(text, old, new)
			local a, b = string.find(text, old, 1, true)
			if not a then return text, false end
			return string.sub(text, 1, a - 1) .. new .. string.sub(text, b + 1), true
		end
		s = replacePlain(s,
			'if typeof(val) == "Instance" then\n\t\t\t\t\t\t\tlocal input = val\n\t\t\t\t\t\t\tposXScale = math.clamp((input.Position.X - sliderBar.AbsolutePosition.X) / sliderBar.AbsoluteSize.X, 0, 1)',
			'if typeof(val) == "Instance" or typeof(val) == "Vector2" then\n\t\t\t\t\t\t\tlocal px = (typeof(val) == "Vector2") and val.X or val.Position.X\n\t\t\t\t\t\t\tposXScale = math.clamp((px - sliderBar.AbsolutePosition.X) / math.max(1, sliderBar.AbsoluteSize.X), 0, 1)')
		s = replacePlain(s,
			'if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then\n\t\t\t\t\t\t\tSetValue(input)',
			'if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then\n\t\t\t\t\t\t\tSetValue(UserInputService:GetMouseLocation())')
		s = replacePlain(s,
			'sliderValue.Text = ValueDisplayMethod(sliderValue)',
			'sliderValue.Text = ValueDisplayMethod(finalValue, SliderFunctions.Settings.Precision)')
		assert(s ~= src, "MacLib slider patch did not match")
		return s
	end)
	if okPatch and patched then
		local fn = loadstring(patched)
		if fn then
			local okRun, lib = pcall(fn)
			if okRun and type(lib) == "table" then
				STATE.macLibSliderPatched = true
				return lib
			end
		end
	end
	STATE.macLibSliderPatched = false
	return loadstring(src)()
end
local MacLib = loadPatchedMacLib()

local function detectExecutor()
	local name
	local function clean(v)
		if type(v) ~= "string" then return nil end
		v = v:gsub("^%s+", ""):gsub("%s+$", "")
		if v == "" or v:lower() == "unknown" then return nil end
		return v
	end
	pcall(function()
		if type(identifyexecutor) == "function" then
			local a, b = identifyexecutor()
			name = clean(a) or clean(b)
			if clean(a) and clean(b) and clean(a):lower() ~= clean(b):lower() then
				name = clean(a) .. " " .. clean(b)
			end
		end
	end)
	if not name then
		pcall(function()
			if type(getexecutorname) == "function" then
				name = clean(getexecutorname())
			end
		end)
	end
	return name or "executor"
end

local EXECUTOR_NAME = detectExecutor()

-- Spacious, clean default so two columns and feature names never feel cramped.
-- Menu tab still has width / height / scale sliders if you want it different.
local DEFAULT_W, DEFAULT_H = 860, 680

-- =========================
-- GAME DETECT + LAUNCHER (pick before hub opens)
-- =========================
local GAME_MODES = {
	{ id = "RobRunners", name = "ROB RUNNERS", sub = "Full Rob Runners mode (current script)", placeIds = {[139717965046492] = true}, keywords = {"rob runner", "robrunner", "rob-runner"} },
	{ id = "Universal",  name = "Universal",    sub = "Same features for any game (copy mode)", placeIds = {}, keywords = {} },
}

local function detectGameMode()
	local pid = game.PlaceId
	local gname = ""
	pcall(function() gname = game:GetService("MarketplaceService"):GetProductInfo(pid).Name or "" end)
	local lower = string.lower(tostring(gname))
	for _, m in ipairs(GAME_MODES) do
		if m.placeIds[pid] then return m.id, gname end
		for _, kw in ipairs(m.keywords) do
			if string.find(lower, kw, 1, true) then return m.id, gname end
		end
	end
	return "Universal", gname
end

local detectedModeId, detectedGameName = detectGameMode()
STATE.detectedGameName = detectedGameName
STATE.detectedModeId = detectedModeId

local function showGamePicker()
	local parent = gethui and gethui() or game:GetService("CoreGui")
	local old = parent:FindFirstChild("SoyHubGamePicker")
	if old then pcall(function() old:Destroy() end) end

	local gui = Instance.new("ScreenGui")
	gui.Name = "SoyHubGamePicker"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = parent

	local frame = Instance.new("Frame")
	frame.Name = "Main"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(430, 340)
	frame.BackgroundColor3 = Color3.fromRGB(10, 16, 13)
	frame.BorderSizePixel = 0
	frame.Parent = gui
	local corner = Instance.new("UICorner") corner.CornerRadius = UDim.new(0, 8) corner.Parent = frame
	local stroke = Instance.new("UIStroke") stroke.Color = Color3.fromRGB(92,255,138) stroke.Thickness = 1.2 stroke.Parent = frame

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(14, 24, 18)), ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 14, 11)) })
	grad.Rotation = 25
	grad.Parent = frame

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(20, 18)
	title.Size = UDim2.new(1, -40, 0, 28)
	title.Font = Enum.Font.Code
	title.TextSize = 22
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.fromRGB(220,255,228)
	title.Text = "SOYHUB"
	title.Parent = frame

	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(20, 48)
	sub.Size = UDim2.new(1, -40, 0, 18)
	sub.Font = Enum.Font.Code
	sub.TextSize = 11
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextColor3 = Color3.fromRGB(120, 190, 145)
	sub.Text = "select a game mode  |  " .. string.lower(EXECUTOR_NAME)
	sub.Parent = frame

	local detected = Instance.new("TextLabel")
	detected.BackgroundTransparency = 1
	detected.Position = UDim2.fromOffset(20, 72)
	detected.Size = UDim2.new(1, -40, 0, 18)
	detected.Font = Enum.Font.Code
	detected.TextSize = 10
	detected.TextXAlignment = Enum.TextXAlignment.Left
	detected.TextColor3 = Color3.fromRGB(92,255,138)
	local gLabel = (detectedGameName ~= "" and detectedGameName) or ("Place " .. tostring(game.PlaceId))
	detected.Text = "detected: " .. gLabel .. "  ->  " .. ((detectedModeId == "RobRunners") and "ROB RUNNERS" or "Universal")
	detected.Parent = frame

	local list = Instance.new("Frame")
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(20, 102)
	list.Size = UDim2.new(1, -40, 0, 150)
	list.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local selected = nil
	local bindable = Instance.new("BindableEvent")

	for i, mode in ipairs(GAME_MODES) do
		local btn = Instance.new("TextButton")
		btn.Name = "Mode_" .. mode.id
		btn.AutoButtonColor = false
		btn.BackgroundColor3 = (mode.id == detectedModeId) and Color3.fromRGB(18, 38, 27) or Color3.fromRGB(14, 24, 19)
		btn.Size = UDim2.new(1, 0, 0, 52)
		btn.Text = ""
		btn.LayoutOrder = i
		btn.Parent = list
		local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, 6) c.Parent = btn
		local st = Instance.new("UIStroke")
		st.Color = (mode.id == detectedModeId) and Color3.fromRGB(92,255,138) or Color3.fromRGB(45, 80, 58)
		st.Thickness = 1
		st.Parent = btn

		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromOffset(14, 8)
		t.Size = UDim2.new(1, -20, 0, 18)
		t.Font = Enum.Font.Code
		t.TextSize = 14
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.TextColor3 = Color3.fromRGB(220,255,228)
		t.Text = mode.name .. ((mode.id == detectedModeId) and "  (detected)" or "")
		t.Parent = btn

		local d = Instance.new("TextLabel")
		d.BackgroundTransparency = 1
		d.Position = UDim2.fromOffset(14, 28)
		d.Size = UDim2.new(1, -20, 0, 14)
		d.Font = Enum.Font.Code
		d.TextSize = 10
		d.TextXAlignment = Enum.TextXAlignment.Left
		d.TextColor3 = Color3.fromRGB(120, 180, 140)
		d.Text = mode.sub
		d.Parent = btn

		btn.MouseButton1Click:Connect(function()
			selected = mode.id
			bindable:Fire(mode.id)
		end)
	end

	local coming = Instance.new("TextLabel")
	coming.BackgroundTransparency = 1
	coming.Position = UDim2.fromOffset(20, 266)
	coming.Size = UDim2.new(1, -40, 0, 18)
	coming.Font = Enum.Font.Code
	coming.TextSize = 11
	coming.TextXAlignment = Enum.TextXAlignment.Center
	coming.TextColor3 = Color3.fromRGB(92,255,138)
	coming.Text = "More games coming soon..."
	coming.Parent = frame

	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.Position = UDim2.fromOffset(20, 292)
	hint.Size = UDim2.new(1, -40, 0, 34)
	hint.Font = Enum.Font.Code
	hint.TextSize = 9
	hint.TextWrapped = true
	hint.TextXAlignment = Enum.TextXAlignment.Center
	hint.TextColor3 = Color3.fromRGB(100, 150, 118)
	hint.Text = "Pick ROB RUNNERS for the full rob runners config. Universal is the same feature set for other games."
	hint.Parent = frame

	local picked = bindable.Event:Wait()
	pcall(function() gui:Destroy() end)
	return picked
end

local selectedModeId = showGamePicker()
STATE.gameMode = selectedModeId
local selectedModeName = (selectedModeId == "RobRunners") and "ROB RUNNERS" or "Universal"

local Window = MacLib:Window({
	Title = (selectedModeId == "RobRunners") and "SOYHUB - ROB RUNNERS" or "SOYHUB - UNIVERSAL",
	Subtitle = string.lower(EXECUTOR_NAME) .. "  |  " .. string.lower(selectedModeName) .. "  |  ready",
	Size = UDim2.fromOffset(DEFAULT_W, DEFAULT_H),
	DragStyle = 1,
	DisabledWindowControls = {},
	ShowUserInfo = false,
	Keybind = Enum.KeyCode.RightControl,
	AcrylicBlur = false, -- NEVER enable (camera spaz in this game)
})
pcall(function() Window:SetUserInfoState(false) end)
STATE.window = Window

-- (global settings moved to Menu tab)

local tabGroup = Window:TabGroup()
local tabs = {
	CombatAim = tabGroup:Tab({ Name = "Combat/Aim", Image = "rbxassetid://7733765307" }), -- crosshair
	Movement = tabGroup:Tab({ Name = "Movement", Image = "rbxassetid://7743870731" }),   -- move
	Visual = tabGroup:Tab({ Name = "Visual", Image = "rbxassetid://7733774602" }),       -- eye
	Troll = tabGroup:Tab({ Name = "Troll", Image = "rbxassetid://7734059095" }),         -- smile
	HVH = tabGroup:Tab({ Name = "HVH", Image = "rbxassetid://7734056608" }),             -- shield
	Misc = tabGroup:Tab({ Name = "Misc", Image = "rbxassetid://7733799795" }),           -- gamepad
	Menu = tabGroup:Tab({ Name = "Menu", Image = "rbxassetid://7733919105" }),           -- calculator
	Settings = tabGroup:Tab({ Name = "Settings", Image = "rbxassetid://7734053495" }),   -- cogwheel
	Colors = tabGroup:Tab({ Name = "Colors", Image = "rbxassetid://7733984995" }),       -- paintbrush
}
STATE.tabs = tabs

local function setupStarterTab(tab, title, desc)
	local left = tab:Section({ Side = "Left" })
	local right = tab:Section({ Side = "Right" })
	left:Header({ Text = title })
	left:Paragraph({ Header = "status", Body = desc })
	left:Label({ Text = "> waiting for modules..." })
	right:Header({ Text = "notes" })
	right:SubLabel({ Text = "SOYHUB universal script" })
	right:SubLabel({ Text = "layout: 2-column / IDE style" })
	return left, right
end


local function getBase()
	local gui = getMaclibScreenGui()
	return gui and gui:FindFirstChild("Base") or nil
end

-- =========================
-- Themes (GUI-only "glass" tint; no camera blur/DOF)
-- =========================
-- Full UI presets: SoyHub Default (approved look) + Neverlose / Gamesense recreations
local UI_PRESETS = {
	["SoyHub Default"] = {
		corner = "sharp", cornerRadius = 0, uiFont = "Code", headerFont = "Code",
		titleSize = 16, tabSize = 13, headerTextSize = 20,
		strokeTint = nil, -- use accent blend (approved look)
	},
	["Neverlose"] = {
		corner = "round", cornerRadius = 6, uiFont = "Gotham", headerFont = "Gotham",
		titleSize = 15, tabSize = 12, headerTextSize = 19,
		strokeTint = Color3.fromRGB(52, 58, 68),
		glass = false, bgT = 0, panelT = 0, sectionT = 0, inputT = 0,
		base = Color3.fromRGB(20, 22, 25), sidebar = Color3.fromRGB(26, 28, 32), content = Color3.fromRGB(20, 22, 25),
		section = Color3.fromRGB(31, 34, 39), input = Color3.fromRGB(40, 44, 51),
		accent = Color3.fromRGB(107, 182, 255), text = Color3.fromRGB(242, 245, 250), dim = Color3.fromRGB(154, 163, 176),
		gradient = false, gradB = Color3.fromRGB(20, 22, 25),
		background = "None", guiGlow = false,
	},
	["Gamesense"] = {
		corner = "sharp", cornerRadius = 0, uiFont = "Code", headerFont = "Code",
		titleSize = 14, tabSize = 11, headerTextSize = 18,
		strokeTint = Color3.fromRGB(38, 50, 66),
		glass = false, bgT = 0, panelT = 0, sectionT = 0, inputT = 0,
		base = Color3.fromRGB(11, 13, 17), sidebar = Color3.fromRGB(16, 19, 25), content = Color3.fromRGB(11, 13, 17),
		section = Color3.fromRGB(20, 25, 34), input = Color3.fromRGB(28, 36, 48),
		accent = Color3.fromRGB(0, 200, 255), text = Color3.fromRGB(230, 238, 248), dim = Color3.fromRGB(120, 138, 160),
		gradient = false, gradB = Color3.fromRGB(11, 13, 17),
		background = "None", guiGlow = false,
	},
}
local uiPresetOrder = { "SoyHub Default", "Neverlose", "Gamesense" }
local guiFontOrder = { "Code", "Gotham", "GothamMedium", "GothamBold", "Arial", "Roboto", "SourceSans", "SciFi", "Arcade", "Antique", "Fantasy", "Legacy" }
local visualFontOrder = { "UI", "System", "Plex", "Monospace" }
local visualStyleOrder = { "Cool", "Cartoony", "Niche", "Pixelated", "Smooth", "Hacker" }
local function getUIFont(name)
	local ok, f = pcall(function() return Enum.Font[name or "Code"] end)
	return ok and f or Enum.Font.Code
end
function getVisualFont(name)
	local f = Drawing and Drawing.Fonts
	if not f then return 2 end
	return f[name or "Plex"] or f.Plex or 2
end

local themes = {
	["Hacker Green"] = {
		glass = true, bgT = 0.08, panelT = 0.12, sectionT = 0.16, inputT = 0.08,
		base = Color3.fromRGB(6, 10, 8), sidebar = Color3.fromRGB(8, 14, 11), content = Color3.fromRGB(5, 9, 7),
		section = Color3.fromRGB(12, 22, 16), input = Color3.fromRGB(16, 30, 22),
		accent = Color3.fromRGB(92, 255, 138), text = Color3.fromRGB(220, 255, 228), dim = Color3.fromRGB(110, 170, 130),
		gradient = true, gradB = Color3.fromRGB(10, 28, 18), anim = "matrix"
	},
	["ImGui Dark"] = {
		glass = true, bgT = 0.10, panelT = 0.14, sectionT = 0.18, inputT = 0.10,
		base = Color3.fromRGB(14, 16, 22), sidebar = Color3.fromRGB(18, 20, 28), content = Color3.fromRGB(12, 14, 20),
		section = Color3.fromRGB(24, 28, 38), input = Color3.fromRGB(32, 38, 52),
		accent = Color3.fromRGB(110, 170, 255), text = Color3.fromRGB(235, 240, 250), dim = Color3.fromRGB(145, 155, 175),
		gradient = true, gradB = Color3.fromRGB(20, 28, 44), anim = "scan"
	},
	["VS Code"] = {
		glass = true, bgT = 0.05, panelT = 0.07, sectionT = 0.10, inputT = 0.06,
		base = Color3.fromRGB(18, 18, 20), sidebar = Color3.fromRGB(24, 24, 28), content = Color3.fromRGB(16, 16, 18),
		section = Color3.fromRGB(30, 30, 36), input = Color3.fromRGB(40, 40, 48),
		accent = Color3.fromRGB(86, 156, 214), text = Color3.fromRGB(236, 236, 236), dim = Color3.fromRGB(150, 150, 158),
		gradient = false, gradB = Color3.fromRGB(18, 18, 20), anim = "grid"
	},
	["Nord"] = {
		glass = true, bgT = 0.10, panelT = 0.14, sectionT = 0.18, inputT = 0.10,
		base = Color3.fromRGB(30, 34, 44), sidebar = Color3.fromRGB(36, 40, 52), content = Color3.fromRGB(28, 32, 42),
		section = Color3.fromRGB(46, 52, 68), input = Color3.fromRGB(59, 66, 82),
		accent = Color3.fromRGB(136, 192, 208), text = Color3.fromRGB(236, 239, 244), dim = Color3.fromRGB(170, 178, 192),
		gradient = true, gradB = Color3.fromRGB(44, 52, 72), anim = "aurora"
	},
	["Dracula"] = {
		glass = false, bgT = 0, panelT = 0, sectionT = 0, inputT = 0,
		base = Color3.fromRGB(28, 29, 38), sidebar = Color3.fromRGB(34, 35, 46), content = Color3.fromRGB(26, 27, 36),
		section = Color3.fromRGB(44, 46, 60), input = Color3.fromRGB(54, 56, 72),
		accent = Color3.fromRGB(189, 147, 249), text = Color3.fromRGB(248, 248, 242), dim = Color3.fromRGB(160, 164, 180),
		gradient = true, gradB = Color3.fromRGB(46, 34, 62), anim = "pulse"
	},
	["Cyber Mint"] = {
		glass = true, bgT = 0.10, panelT = 0.14, sectionT = 0.18, inputT = 0.10,
		base = Color3.fromRGB(8, 18, 18), sidebar = Color3.fromRGB(10, 24, 24), content = Color3.fromRGB(7, 16, 16),
		section = Color3.fromRGB(16, 36, 36), input = Color3.fromRGB(22, 46, 46),
		accent = Color3.fromRGB(94, 234, 212), text = Color3.fromRGB(236, 253, 250), dim = Color3.fromRGB(140, 180, 175),
		gradient = true, gradB = Color3.fromRGB(14, 44, 40), anim = "scan"
	},
	["Rose Noir"] = {
		glass = true, bgT = 0.10, panelT = 0.14, sectionT = 0.18, inputT = 0.10,
		base = Color3.fromRGB(22, 10, 16), sidebar = Color3.fromRGB(28, 13, 20), content = Color3.fromRGB(18, 9, 13),
		section = Color3.fromRGB(42, 20, 30), input = Color3.fromRGB(54, 26, 38),
		accent = Color3.fromRGB(251, 113, 133), text = Color3.fromRGB(255, 241, 245), dim = Color3.fromRGB(190, 155, 165),
		gradient = true, gradB = Color3.fromRGB(50, 18, 32), anim = "pulse"
	},
	["Solar Amber"] = {
		glass = false, bgT = 0, panelT = 0, sectionT = 0, inputT = 0,
		base = Color3.fromRGB(20, 16, 10), sidebar = Color3.fromRGB(26, 20, 12), content = Color3.fromRGB(18, 14, 9),
		section = Color3.fromRGB(40, 30, 16), input = Color3.fromRGB(52, 40, 20),
		accent = Color3.fromRGB(251, 191, 36), text = Color3.fromRGB(255, 251, 235), dim = Color3.fromRGB(190, 175, 145),
		gradient = true, gradB = Color3.fromRGB(50, 36, 14), anim = "grid"
	},
	["Ice Glass"] = {
		glass = true, bgT = 0.14, panelT = 0.18, sectionT = 0.22, inputT = 0.14,
		base = Color3.fromRGB(14, 20, 30), sidebar = Color3.fromRGB(18, 26, 38), content = Color3.fromRGB(12, 18, 28),
		section = Color3.fromRGB(24, 36, 54), input = Color3.fromRGB(30, 46, 68),
		accent = Color3.fromRGB(180, 225, 255), text = Color3.fromRGB(240, 248, 255), dim = Color3.fromRGB(150, 175, 200),
		gradient = true, gradB = Color3.fromRGB(26, 44, 70), anim = "aurora"
	},
	["Mono White"] = {
		glass = false, bgT = 0, panelT = 0, sectionT = 0, inputT = 0,
		base = Color3.fromRGB(8, 8, 10), sidebar = Color3.fromRGB(14, 14, 16), content = Color3.fromRGB(8, 8, 10),
		section = Color3.fromRGB(20, 20, 24), input = Color3.fromRGB(28, 28, 34),
		accent = Color3.fromRGB(240, 240, 245), text = Color3.fromRGB(245, 245, 248), dim = Color3.fromRGB(150, 150, 158),
		gradient = false, gradB = Color3.fromRGB(8, 8, 10), anim = "scan"
	},
	["Crimson Terminal"] = {
		glass = true, bgT = 0.08, panelT = 0.12, sectionT = 0.16, inputT = 0.08,
		base = Color3.fromRGB(14, 8, 10), sidebar = Color3.fromRGB(20, 10, 14), content = Color3.fromRGB(12, 7, 9),
		section = Color3.fromRGB(30, 14, 18), input = Color3.fromRGB(40, 18, 24),
		accent = Color3.fromRGB(255, 92, 120), text = Color3.fromRGB(255, 236, 240), dim = Color3.fromRGB(185, 140, 150),
		gradient = true, gradB = Color3.fromRGB(44, 14, 20), anim = "scan"
	},
	["Ocean Blue"] = {
		glass = true, bgT = 0.10, panelT = 0.14, sectionT = 0.18, inputT = 0.10,
		base = Color3.fromRGB(6, 10, 16), sidebar = Color3.fromRGB(10, 16, 26), content = Color3.fromRGB(5, 9, 14),
		section = Color3.fromRGB(14, 24, 38), input = Color3.fromRGB(18, 32, 50),
		accent = Color3.fromRGB(90, 190, 255), text = Color3.fromRGB(232, 244, 255), dim = Color3.fromRGB(135, 165, 195),
		gradient = true, gradB = Color3.fromRGB(12, 32, 58), anim = "aurora"
	},
	["Toxic Lime"] = {
		glass = true, bgT = 0.08, panelT = 0.12, sectionT = 0.16, inputT = 0.08,
		base = Color3.fromRGB(8, 10, 6), sidebar = Color3.fromRGB(12, 16, 8), content = Color3.fromRGB(7, 9, 5),
		section = Color3.fromRGB(20, 28, 12), input = Color3.fromRGB(28, 38, 16),
		accent = Color3.fromRGB(190, 255, 90), text = Color3.fromRGB(244, 255, 228), dim = Color3.fromRGB(160, 185, 120),
		gradient = true, gradB = Color3.fromRGB(28, 42, 14), anim = "matrix"
	},
	["Violet Haze"] = {
		glass = true, bgT = 0.10, panelT = 0.14, sectionT = 0.18, inputT = 0.10,
		base = Color3.fromRGB(10, 8, 16), sidebar = Color3.fromRGB(16, 12, 24), content = Color3.fromRGB(8, 7, 14),
		section = Color3.fromRGB(26, 20, 40), input = Color3.fromRGB(34, 26, 52),
		accent = Color3.fromRGB(170, 140, 255), text = Color3.fromRGB(244, 240, 255), dim = Color3.fromRGB(165, 155, 195),
		gradient = true, gradB = Color3.fromRGB(34, 24, 58), anim = "pulse"
	},
	["Sunset Orange"] = {
		glass = true, bgT = 0.08, panelT = 0.12, sectionT = 0.16, inputT = 0.08,
		base = Color3.fromRGB(16, 10, 8), sidebar = Color3.fromRGB(24, 14, 10), content = Color3.fromRGB(14, 9, 7),
		section = Color3.fromRGB(36, 20, 14), input = Color3.fromRGB(48, 26, 18),
		accent = Color3.fromRGB(255, 140, 90), text = Color3.fromRGB(255, 242, 236), dim = Color3.fromRGB(190, 150, 135),
		gradient = true, gradB = Color3.fromRGB(56, 24, 16), anim = "pulse"
	},
	["Slate Pro"] = {
		glass = false, bgT = 0, panelT = 0, sectionT = 0, inputT = 0,
		base = Color3.fromRGB(14, 16, 18), sidebar = Color3.fromRGB(20, 24, 28), content = Color3.fromRGB(12, 14, 16),
		section = Color3.fromRGB(30, 36, 42), input = Color3.fromRGB(38, 44, 52),
		accent = Color3.fromRGB(170, 190, 210), text = Color3.fromRGB(236, 240, 244), dim = Color3.fromRGB(155, 165, 175),
		gradient = true, gradB = Color3.fromRGB(34, 40, 48), anim = "grid"
	},
	["Neverlose"] = UI_PRESETS["Neverlose"],
	["Gamesense"] = UI_PRESETS["Gamesense"],
}

local themeOrder = { "Hacker Green", "ImGui Dark", "VS Code", "Nord", "Dracula", "Cyber Mint", "Rose Noir", "Solar Amber", "Ice Glass", "Mono White", "Crimson Terminal", "Ocean Blue", "Toxic Lime", "Violet Haze", "Sunset Orange", "Slate Pro", "Neverlose", "Gamesense" }
local bgNames = { "None", "Grid", "Scanlines", "Starfield", "Crosshair Glow", "Aurora Dots", "Vignette", "Matrix Rain" }

-- Removed cosmetic-effect settings: never load from old configs or save again.
local REMOVED_APPEARANCE_KEYS = {
	menuAnim = true, sparkles = true, sparkleAmount = true, bgAnimSpeed = true, anim = true,
	ambientSnow = true, ambientStars = true, ambientClouds = true,
	ambientSnowAmount = true, ambientStarAmount = true, ambientCloudAmount = true,
	ambientSnowSpeed = true, ambientStarSpeed = true, ambientCloudSpeed = true,
}
local SOYHUB_DEFAULTS = {
	background = "Grid", guiGlow = true,
	uiFont = "Code", headerFont = "Code",
}
local appearance = {
	theme = "Hacker Green",
	background = "Grid",
	guiGlow = true,
	width = 860,
	height = 680,
	scale = 100,
	uiPreset = "SoyHub Default",
	logoStyle = "Ribbon S",
	uiFont = "Code",
	headerFont = "Code",
	espFont = "System",
	visualStyle = "Cool",
	corner = "sharp",
	cornerRadius = 0,
}

appearance.accent = appearance.accent or Color3.fromRGB(92,255,138)
appearance.base = appearance.base or Color3.fromRGB(6,10,8)
appearance.sidebar = appearance.sidebar or Color3.fromRGB(8,14,11)
appearance.section = appearance.section or Color3.fromRGB(12,22,16)
appearance.content = appearance.content or appearance.base
appearance.text = appearance.text or Color3.fromRGB(220,255,228)
appearance.dim = appearance.dim or Color3.fromRGB(110,170,130)
appearance.input = appearance.input or Color3.fromRGB(16,30,22)
appearance.uiFont = appearance.uiFont or "Code"
appearance.headerFont = appearance.headerFont or appearance.uiFont
appearance.espFont = appearance.espFont or "System"
appearance.visualStyle = appearance.visualStyle or "Cool"
appearance.bgT = appearance.bgT or 0
appearance.panelT = appearance.panelT or 0
appearance.sectionT = appearance.sectionT or 0
appearance.inputT = appearance.inputT or 0

do
	appearance.theme = appearance.theme or "Hacker Green"
	appearance.background = appearance.background or "Grid"
	appearance.accent = appearance.accent or Color3.fromRGB(92,255,138)
	appearance.base = appearance.base or Color3.fromRGB(6,10,8)
	appearance.sidebar = appearance.sidebar or Color3.fromRGB(8,14,11)
	appearance.section = appearance.section or Color3.fromRGB(12,22,16)
	appearance.content = appearance.content or appearance.base
	appearance.text = appearance.text or Color3.fromRGB(220,255,228)
	appearance.dim = appearance.dim or Color3.fromRGB(110,170,130)
	appearance.input = appearance.input or Color3.fromRGB(16,30,22)
	appearance.uiFont = appearance.uiFont or "Code"
	appearance.headerFont = appearance.headerFont or appearance.uiFont
	appearance.espFont = appearance.espFont or "System"
	appearance.corner = appearance.corner or "sharp"
	appearance.cornerRadius = appearance.cornerRadius or 0
	appearance.bgT = appearance.bgT or 0
	appearance.panelT = appearance.panelT or 0
	appearance.sectionT = appearance.sectionT or 0
	appearance.inputT = appearance.inputT or 0
	appearance.visualStyle = appearance.visualStyle or "Cool"
end
for k, v in pairs(themes["Hacker Green"]) do
	if not REMOVED_APPEARANCE_KEYS[k] then appearance[k] = v end
end



local activeTabName = "Menu"
local OPTS = {}
local themeDropdown, settingsLeft, settingsRight, pushUndo, undoLast, snapshotAppearance, applyUIPreset, shouldSilentFire, noBindSections -- shared forward decls
noBindSections = {}

-- Maclib's Dropdown:UpdateSelection() re-fires the dropdown Callback. Guard against
-- recursion when we sync the Theme dropdown's selection from our own code.
local themeCallbackBusy = false
local function syncThemeDropdown(selection)
	if not themeDropdown then return end
	themeCallbackBusy = true
	pcall(function() themeDropdown:UpdateSelection(selection) end)
	themeCallbackBusy = false
end

STATE.featureOpts = OPTS
local themeDropdown

-- tab icons (images). Clean icons, no box/background behind them.
local tabIcons = {
	["Combat/Aim"] = "rbxassetid://7733765307", -- crosshair
	Combat = "rbxassetid://7733765307",
	Movement = "rbxassetid://7743870731",      -- move
	Visual = "rbxassetid://7733774602",        -- eye
	Troll = "rbxassetid://7734059095",         -- smile
	HVH = "rbxassetid://7734056608",           -- shield
	Misc = "rbxassetid://7733799795",          -- gamepad
	Menu = "rbxassetid://7733919105",          -- calculator
	Settings = "rbxassetid://7734053495",      -- settings/cogwheell
	Colors = "rbxassetid://7733984995",         -- paintbrush
}

-- icon library used for feature rows (same Lucide pack)
local ICON = {
	aim = "rbxassetid://7733765307",
	silent = "rbxassetid://7734056540",      -- shield-off
	trigger = "rbxassetid://7733765307",     -- crosshair
	shoot = "rbxassetid://7733798747",       -- flame
	kill = "rbxassetid://7734058599",        -- skull
	hbe = "rbxassetid://7743872758",         -- target
	fov = "rbxassetid://8997386861",         -- scan
	bone = "rbxassetid://7733956134",        -- heart
	smooth = "rbxassetid://7734058803",      -- sliders
	team = "rbxassetid://7743876054",        -- users
	vis = "rbxassetid://7733774602",         -- eye
	novis = "rbxassetid://7733774495",       -- eye-off
	eyeOff = "rbxassetid://7733774495",
	lock = "rbxassetid://7733992528",        -- lock
	norecoil = "rbxassetid://7734056608",    -- shield
	wall = "rbxassetid://7743868936",        -- layers
	speed = "rbxassetid://7743867090",       -- fast-forward
	reload = "rbxassetid://7743867090",
	wind = "rbxassetid://7743878264",        -- wind
	ghost = "rbxassetid://7743868000",       -- ghost
	jump = "rbxassetid://7733992789",        -- map-pin
	fly = "rbxassetid://7743870731",         -- move
	vehicle = "rbxassetid://7733708835",     -- car
	stamina = "rbxassetid://7733965118",     -- key (energy)
	jump = "rbxassetid://7733992469",        -- locate
	tp = "rbxassetid://7733992789",          -- map-pin
	random = "rbxassetid://7733992469",
	esp = "rbxassetid://7733774602",
	loot = "rbxassetid://7734021469",        -- package
	chams = "rbxassetid://7734021595",       -- palette
	light = "rbxassetid://7733798851",       -- flashlight
	interact = "rbxassetid://7733965118",    -- key
	auto = "rbxassetid://7743872929",        -- terminal
	money = "rbxassetid://7733674319",       -- bar-chart
	afk = "rbxassetid://7733734848",         -- clock
	server = "rbxassetid://7734053495",      -- settings
	admin = "rbxassetid://7733765398",       -- crown
	troll = "rbxassetid://7734059095",       -- smile
	anti = "rbxassetid://7734056326",        -- shield-alert
	magic = "rbxassetid://7734021595",       -- palette
	config = "rbxassetid://7734052335",      -- save
	font = "rbxassetid://7743874740",        -- type
	gui = "rbxassetid://7734058803",         -- sliders
	warn = "rbxassetid://7734056326",
}
local function isText(obj)
	return obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")
end
local function isInside(obj, name)
	local cur = obj
	while cur do
		if cur.Name == name then return true end
		cur = cur.Parent
	end
	return false
end
local function setIfChanged(obj, prop, value)
	if value == nil then return end
	local ok, cur = pcall(function() return obj[prop] end)
	if not ok then return end
	if cur ~= value then pcall(function() obj[prop] = value end) end
end
local function accentMix(amount)
	local a = appearance.accent or Color3.fromRGB(92, 255, 138)
	local b = appearance.section or Color3.fromRGB(12, 22, 16)
	return (a or Color3.fromRGB(92,255,138)):Lerp(b or Color3.fromRGB(12,22,16), amount or 0)
end
local function sharp(obj)
	if not obj:IsA("GuiObject") then return end
	-- keep custom rounded tab icon badge
	if obj.Name == "SoyHubTabIconWrap" or obj.Name == "SoyHubTabIcon" then return end
	-- Neverlose preset uses clean subtle rounded panels
	if appearance.corner == "round" then
		if obj == getBase() or obj.Name == "SoyHubBgLayer" or obj:FindFirstAncestor("SoyHubBgLayer") then
			local c = obj:FindFirstChildOfClass("UICorner")
			if c then c:Destroy() end
			return
		end
		local c = obj:FindFirstChildOfClass("UICorner")
		if not c then
			c = Instance.new("UICorner")
			c.Parent = obj
		end
		c.CornerRadius = UDim.new(0, appearance.cornerRadius or 6)
		return
	end
	local c = obj:FindFirstChildOfClass("UICorner")
	if c then c:Destroy() end
end

local function setupTabIcon(tab, labelText)
	local nameObj = tab:FindFirstChild("TabSwitcherName")
	local oldImg = tab:FindFirstChild("TabImage")
	if oldImg then oldImg:Destroy() end

	local wrap = tab:FindFirstChild("SoyHubTabIconWrap")
	if wrap and not wrap:IsA("Frame") then wrap:Destroy(); wrap = nil end
	if not wrap then
		wrap = Instance.new("Frame")
		wrap.Name = "SoyHubTabIconWrap"
		wrap.BorderSizePixel = 0
		wrap.ZIndex = 6
		wrap.LayoutOrder = 1
		wrap.Size = UDim2.fromOffset(22, 22)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.32, 0)
		corner.Parent = wrap
		wrap.Parent = tab
	end

	local icon = wrap:FindFirstChild("SoyHubTabIcon")
	if icon and not icon:IsA("ImageLabel") then icon:Destroy(); icon = nil end
	if not icon then
		icon = Instance.new("ImageLabel")
		icon.Name = "SoyHubTabIcon"
		icon.BackgroundTransparency = 1
		icon.BorderSizePixel = 0
		icon.ZIndex = 7
		icon.Parent = wrap
	end
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromOffset(14, 14)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Image = tabIcons[labelText] or tabIcons[string.lower(tostring(labelText or ""))] or "rbxassetid://10709769810"
	icon.ImageTransparency = 0

	local layout = tab:FindFirstChildOfClass("UIListLayout")
	if layout then
		pcall(function()
			layout.FillDirection = Enum.FillDirection.Horizontal
			layout.Padding = UDim.new(0, 10) -- clear space between icon and text
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
			layout.VerticalAlignment = Enum.VerticalAlignment.Center
			layout.SortOrder = Enum.SortOrder.LayoutOrder
		end)
	end
	local pad = tab:FindFirstChildOfClass("UIPadding")
	if pad then
		pad.PaddingLeft = UDim.new(0, 10)
		pad.PaddingRight = UDim.new(0, 8)
		pad.PaddingTop = UDim.new(0, 0)
		pad.PaddingBottom = UDim.new(0, 0)
	end
	if nameObj and nameObj:IsA("TextLabel") then
		nameObj.TextWrapped = false
		pcall(function() nameObj.TextTruncate = Enum.TextTruncate.None end)
		nameObj.TextXAlignment = Enum.TextXAlignment.Left
		nameObj.TextYAlignment = Enum.TextYAlignment.Center
		nameObj.AutomaticSize = Enum.AutomaticSize.None
		nameObj.Size = UDim2.new(1, -50, 1, 0)
		nameObj.BackgroundTransparency = 1
		nameObj.LayoutOrder = 2
		nameObj.ZIndex = 6
	end
	return wrap, icon
end

local function fitTextSize(obj, maxSize, minSize, availW, pad)
	if not obj then return end
	local txt = tostring(obj.Text or "")
	if txt == "" then return end
	local w = availW or (obj.AbsoluteSize.X > 20 and obj.AbsoluteSize.X or (obj.Size.X.Offset > 20 and obj.Size.X.Offset or 240))
	local rightPad = pad or 4
	local size = maxSize
	while size > minSize do
		local ok, sz = pcall(function()
			return TextService:GetTextSize(txt, size, obj.Font, Vector2.new(2000, 80))
		end)
		if ok and sz and sz.X <= w - rightPad then break end
		size -= 1
	end
	setIfChanged(obj, "TextSize", size)
end

local function lightGreen() local a=appearance.accent or Color3.fromRGB(92,255,138) local b=appearance.text or Color3.fromRGB(220,255,228) return a:Lerp(b, 0.42) end

-- ============================================================
-- Widget polish: detailed toggles + layered dropdown cards.
-- MacLib keeps ownership of toggle head tweening, dropdown open/close size tween,
-- icon rotation and option checkmark size/name fades. We only layer visuals
-- around those animations and never write their animated properties.
-- ============================================================
local WidgetKit = (function()
local SWITCH_W, SWITCH_H = 34, 18
local SWITCH_HEAD = 12
local SWITCH_RIGHT = -8
local SWITCH_BADGE_RIGHT = -48
local SWITCH_LABEL_RESERVE = 46
local SWITCH_BADGE_RESERVE = 91
local WHITE = Color3.new(1, 1, 1)

local function ensureDecoCorner(obj, radius, name)
	if not obj then return nil end
	local c = obj:FindFirstChild(name)
	if c and not c:IsA("UICorner") then c:Destroy(); c = nil end
	if not c then
		c = Instance.new("UICorner")
		c.Name = name
		c:SetAttribute("SoyHubDeco", true)
		c.Parent = obj
	end
	setIfChanged(c, "CornerRadius", radius)
	return c
end

local function ensureDecoStroke(obj, name, mode)
	if not obj then return nil end
	local st = obj:FindFirstChild(name)
	if st and not st:IsA("UIStroke") then st:Destroy(); st = nil end
	if not st then
		st = Instance.new("UIStroke")
		st.Name = name
		st:SetAttribute("SoyHubDeco", true)
		st.Parent = obj
	end
	if mode then setIfChanged(st, "ApplyStrokeMode", mode) end
	return st
end

local function newDecoFrame(parent, name, zindex)
	if not parent then return nil end
	local f = parent:FindFirstChild(name)
	if f and not f:IsA("Frame") then f:Destroy(); f = nil end
	if not f then
		f = Instance.new("Frame")
		f.Name = name
		f:SetAttribute("SoyHubDeco", true)
		f.BorderSizePixel = 0
		f.BackgroundTransparency = 1
		f.ZIndex = zindex or 0
		f.Parent = parent
	end
	if zindex then setIfChanged(f, "ZIndex", zindex) end
	return f
end

local function ensureSwitchFill(sw)
	local row = sw and sw.Parent
	if not row then return nil end
	local fill = row:FindFirstChild("SoyHubSwitchFill")
	if fill and not fill:IsA("Frame") then fill:Destroy(); fill = nil end
	if not fill then
		fill = Instance.new("Frame")
		fill.Name = "SoyHubSwitchFill"
		fill:SetAttribute("SoyHubDeco", true)
		fill.BorderSizePixel = 0
		fill.BackgroundTransparency = 0
		fill.AnchorPoint = Vector2.new(1, 0.5)
		fill.Position = UDim2.new(1, SWITCH_RIGHT, 0.5, 0)
		fill.Size = UDim2.fromOffset(SWITCH_W, SWITCH_H)
		fill.ClipsDescendants = true
		fill.ZIndex = 0
		fill.Parent = row
	end
	setIfChanged(fill, "AnchorPoint", Vector2.new(1, 0.5))
	setIfChanged(fill, "Position", UDim2.new(1, SWITCH_RIGHT, 0.5, 0))
	setIfChanged(fill, "Size", UDim2.fromOffset(SWITCH_W, SWITCH_H))
	setIfChanged(fill, "BackgroundTransparency", 0)
	setIfChanged(fill, "ClipsDescendants", true)
	setIfChanged(fill, "ZIndex", 0)
	ensureDecoCorner(fill, UDim.new(1, 0), "SoyHubSwitchCorner")

	local grad = fill:FindFirstChild("SoyHubSwitchGrad")
	if grad and not grad:IsA("UIGradient") then grad:Destroy(); grad = nil end
	if not grad then
		grad = Instance.new("UIGradient")
		grad.Name = "SoyHubSwitchGrad"
		grad:SetAttribute("SoyHubDeco", true)
		grad.Rotation = 90
		grad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(186, 186, 186)),
		})
		grad.Parent = fill
	end

	local shine = newDecoFrame(fill, "SoyHubSwitchShine", 1)
	setIfChanged(shine, "AnchorPoint", Vector2.new(0, 0))
	setIfChanged(shine, "Position", UDim2.new(0, 7, 0, 3))
	setIfChanged(shine, "Size", UDim2.new(1, -14, 0, 1))
	setIfChanged(shine, "BackgroundColor3", WHITE)
	setIfChanged(shine, "BackgroundTransparency", 0.72)
	ensureDecoCorner(shine, UDim.new(1, 0), "SoyHubSwitchShineCorner")

	local bars = newDecoFrame(fill, "SoyHubSwitchBars", 1)
	setIfChanged(bars, "AnchorPoint", Vector2.new(0, 0.5))
	setIfChanged(bars, "Position", UDim2.new(0, 6, 0.5, 0))
	setIfChanged(bars, "Size", UDim2.fromOffset(8, 9))
	setIfChanged(bars, "BackgroundTransparency", 1)
	local heights = { 4, 8, 6 }
	for i = 1, 3 do
		local bar = bars:FindFirstChild("Bar" .. i)
		if bar and not bar:IsA("Frame") then bar:Destroy(); bar = nil end
		if not bar then
			bar = Instance.new("Frame")
			bar.Name = "Bar" .. i
			bar:SetAttribute("SoyHubDeco", true)
			bar.BorderSizePixel = 0
			bar.AnchorPoint = Vector2.new(0, 1)
			bar.Position = UDim2.new(0, (i - 1) * 3, 1, 0)
			bar.Size = UDim2.fromOffset(2, heights[i])
			bar.Parent = bars
		end
		ensureDecoCorner(bar, UDim.new(1, 0), "SoyHubBarCorner")
	end
	return fill, bars, shine
end

local function dressSwitchThumb(head, on, hover, accent, input, dim, text)
	if not head or not head:IsA("ImageLabel") then return end
	setIfChanged(head, "Image", "")
	setIfChanged(head, "Size", UDim2.fromOffset(SWITCH_HEAD, SWITCH_HEAD))
	setIfChanged(head, "BackgroundTransparency", 0)
	if on then
		setIfChanged(head, "BackgroundColor3", hover and accent:Lerp(WHITE, 0.28) or accent:Lerp(WHITE, 0.12))
	else
		setIfChanged(head, "BackgroundColor3", hover and dim:Lerp(input, 0.12) or dim:Lerp(input, 0.28))
	end
	ensureDecoCorner(head, UDim.new(1, 0), "SoyHubKnobCorner")
	local st = ensureDecoStroke(head, "SoyHubKnobStroke", Enum.ApplyStrokeMode.Border)
	if st then
		setIfChanged(st, "Color", on and WHITE or dim:Lerp(input, 0.15))
		setIfChanged(st, "Transparency", on and 0.28 or 0.55)
		setIfChanged(st, "Thickness", hover and 1.3 or 1)
	end
	local glint = newDecoFrame(head, "SoyHubKnobGlint", 1)
	if glint then
		setIfChanged(glint, "AnchorPoint", Vector2.new(0, 0))
		setIfChanged(glint, "Position", UDim2.new(0, 3, 0, 2))
		setIfChanged(glint, "Size", UDim2.fromOffset(3, 2))
		setIfChanged(glint, "BackgroundColor3", on and WHITE or text:Lerp(dim, 0.3))
		setIfChanged(glint, "BackgroundTransparency", on and 0.22 or 0.55)
		ensureDecoCorner(glint, UDim.new(1, 0), "SoyHubKnobGlintCorner")
	end
end

-- Dropdown polish helpers (defined before styleObject so new widgets get dressed synchronously)
local function ensureDropdownParts(dd)
	local rail = newDecoFrame(dd, "SoyHubDropdownRail", 0)
	setIfChanged(rail, "AnchorPoint", Vector2.new(0, 0))
	setIfChanged(rail, "Position", UDim2.new(0, -5, 0, 9))
	setIfChanged(rail, "Size", UDim2.fromOffset(2, 20))
	ensureDecoCorner(rail, UDim.new(1, 0), "SoyHubDropdownRailCorner")

	local key = newDecoFrame(dd, "SoyHubDropdownKey", 0)
	setIfChanged(key, "AnchorPoint", Vector2.new(1, 0))
	setIfChanged(key, "Position", UDim2.new(1, -1, 0, 7))
	setIfChanged(key, "Size", UDim2.fromOffset(24, 24))
	ensureDecoCorner(key, UDim.new(0, 5), "SoyHubDropdownKeyCorner")
	local kst = ensureDecoStroke(key, "SoyHubDropdownKeyStroke", Enum.ApplyStrokeMode.Border)
	if kst then setIfChanged(kst, "Thickness", 1) end
	local kgrad = key:FindFirstChild("SoyHubDropdownKeyGrad")
	if kgrad and not kgrad:IsA("UIGradient") then kgrad:Destroy(); kgrad = nil end
	if not kgrad then
		kgrad = Instance.new("UIGradient")
		kgrad.Name = "SoyHubDropdownKeyGrad"
		kgrad:SetAttribute("SoyHubDeco", true)
		kgrad.Rotation = 90
		kgrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(202, 202, 202)),
		})
		kgrad.Parent = key
	end

	local scan = newDecoFrame(dd, "SoyHubDropdownScan", 0)
	setIfChanged(scan, "AnchorPoint", Vector2.new(0, 0))
	setIfChanged(scan, "Position", UDim2.new(0, 0, 0, 0))
	setIfChanged(scan, "Size", UDim2.fromOffset(56, 1))
	ensureDecoCorner(scan, UDim.new(1, 0), "SoyHubDropdownScanCorner")

	local div = dd:FindFirstChild("SoyHubDivider")
	if div and not div:IsA("Frame") then div:Destroy(); div = nil end
	if not div then
		div = Instance.new("Frame")
		div.Name = "SoyHubDivider"
		div:SetAttribute("SoyHubDeco", true)
		div.BorderSizePixel = 0
		div.ZIndex = 2
		div.Parent = dd
	end
	div:SetAttribute("SoyHubDeco", true)
	setIfChanged(div, "AnchorPoint", Vector2.new(0, 0))
	setIfChanged(div, "Position", UDim2.new(0, 8, 0, 37))
	setIfChanged(div, "Size", UDim2.new(1, -16, 0, 1))
	setIfChanged(div, "ZIndex", 2)
	return rail, key, scan, div, kst
end

local dressDropdownWidget
local function dressDropdownOption(opt)
	if not opt or not opt:IsA("TextButton") or opt.Name ~= "Option" then return end
	-- The native checkmark width tween is kept intact. Removing the auto list
	-- layout means that tween no longer shifts the option label sideways.
	for _, c in ipairs(opt:GetChildren()) do
		if c:IsA("UIListLayout") then c:Destroy() end
	end
	if opt:GetAttribute("SoyHubDeco") == true then return end
	local check = opt:FindFirstChild("Checkmark")
	local nameLbl = opt:FindFirstChild("OptionName")
	local selected = check and ((tonumber(check.TextTransparency) or 1) < 0.5) or false
	local hover = opt:GetAttribute("SoyHubOptHover") == true
	local accent = appearance.accent or Color3.fromRGB(92, 255, 138)
	local input = appearance.input or Color3.fromRGB(16, 30, 22)
	local section = appearance.section or Color3.fromRGB(12, 22, 16)
	local text = appearance.text or Color3.fromRGB(220, 255, 228)
	local dim = appearance.dim or Color3.fromRGB(110, 160, 125)

	ensureDecoCorner(opt, UDim.new(0, 5), "SoyHubOptionCorner")
	if selected then
		setIfChanged(opt, "BackgroundColor3", accent:Lerp(input, hover and 0.66 or 0.80))
		setIfChanged(opt, "BackgroundTransparency", hover and 0.01 or 0.12)
	elseif hover then
		setIfChanged(opt, "BackgroundColor3", input:Lerp(accent, 0.10))
		setIfChanged(opt, "BackgroundTransparency", 0.20)
	else
		setIfChanged(opt, "BackgroundColor3", section)
		setIfChanged(opt, "BackgroundTransparency", 1)
	end

	local rail = newDecoFrame(opt, "SoyHubOptionRail", 0)
	setIfChanged(rail, "AnchorPoint", Vector2.new(0, 0.5))
	setIfChanged(rail, "Position", UDim2.new(0, -10, 0.5, 0))
	setIfChanged(rail, "Size", UDim2.fromOffset(2, 18))
	setIfChanged(rail, "BackgroundColor3", accent)
	setIfChanged(rail, "BackgroundTransparency", selected and (hover and 0.0 or 0.08) or (hover and 0.65 or 1))
	ensureDecoCorner(rail, UDim.new(1, 0), "SoyHubOptionRailCorner")

	local line = newDecoFrame(opt, "SoyHubOptionLine", 0)
	setIfChanged(line, "AnchorPoint", Vector2.new(0, 1))
	setIfChanged(line, "Position", UDim2.new(0, 0, 1, 0))
	setIfChanged(line, "Size", UDim2.new(1, -12, 0, 1))
	setIfChanged(line, "BackgroundColor3", dim)
	setIfChanged(line, "BackgroundTransparency", selected and 0.62 or (hover and 0.72 or 0.86))
	ensureDecoCorner(line, UDim.new(1, 0), "SoyHubOptionLineCorner")

	if check and check:IsA("TextLabel") then
		setIfChanged(check, "AnchorPoint", Vector2.new(0, 0.5))
		setIfChanged(check, "Position", UDim2.new(0, 0, 0.5, 0))
		setIfChanged(check, "TextXAlignment", Enum.TextXAlignment.Left)
		setIfChanged(check, "TextYAlignment", Enum.TextYAlignment.Top)
		setIfChanged(check, "TextColor3", accent:Lerp(WHITE, selected and 0.22 or 0.0))
	end
	if nameLbl and nameLbl:IsA("TextLabel") then
		setIfChanged(nameLbl, "AnchorPoint", Vector2.new(0, 0.5))
		setIfChanged(nameLbl, "Position", UDim2.new(0, 22, 0.5, 0))
		setIfChanged(nameLbl, "TextXAlignment", Enum.TextXAlignment.Left)
		setIfChanged(nameLbl, "TextColor3", selected and text:Lerp(accent, 0.30) or text:Lerp(dim, 0.28))
	end

	if check and not check:GetAttribute("SoyHubOptCheckHooked") then
		check:SetAttribute("SoyHubOptCheckHooked", true)
		local c = check:GetPropertyChangedSignal("TextTransparency"):Connect(function()
			dressDropdownOption(opt)
		end)
		table.insert(STATE.switchConns, c)
	end
	if not opt:GetAttribute("SoyHubOptHoverHooked") then
		opt:SetAttribute("SoyHubOptHoverHooked", true)
		local c1 = opt.MouseEnter:Connect(function()
			opt:SetAttribute("SoyHubOptHover", true)
			dressDropdownOption(opt)
		end)
		local c2 = opt.MouseLeave:Connect(function()
			opt:SetAttribute("SoyHubOptHover", false)
			dressDropdownOption(opt)
		end)
		table.insert(STATE.switchConns, c1)
		table.insert(STATE.switchConns, c2)
	end
end

dressDropdownWidget = function(dd)
	if not dd or not dd:IsA("Frame") or dd.Name ~= "Dropdown" then return end
	-- Keep the native padding contract (8px) before positioning custom layers.
	local pad = dd:FindFirstChild("DropdownUIPadding")
	if pad and pad:IsA("UIPadding") then
		setIfChanged(pad, "PaddingLeft", UDim.new(0, 8))
		setIfChanged(pad, "PaddingRight", UDim.new(0, 8))
	end
	local open = ((dd.Size.Y.Offset or 0) > 40)
	local hover = dd:GetAttribute("SoyHubHover") == true
	dd:SetAttribute("SoyHubOpen", open)

	local accent = appearance.accent or Color3.fromRGB(92, 255, 138)
	local base = appearance.base or Color3.fromRGB(6, 10, 8)
	local input = appearance.input or Color3.fromRGB(16, 30, 22)
	local section = appearance.section or Color3.fromRGB(12, 22, 16)
	local text = appearance.text or Color3.fromRGB(220, 255, 228)
	local dim = appearance.dim or Color3.fromRGB(110, 160, 125)
	local preset = UI_PRESETS[appearance.uiPreset]
	local glassT = (appearance.glass and appearance.sectionT) or 0

	local bg, bgT
	if open then
		bg = section:Lerp(input, 0.40)
		bgT = math.max(0, glassT - 0.06)
	elseif hover then
		bg = section:Lerp(input, 0.58)
		bgT = math.max(0, glassT - 0.04)
	else
		bg = section:Lerp(input, 0.32)
		bgT = glassT
	end
	setIfChanged(dd, "BackgroundColor3", bg)
	setIfChanged(dd, "BackgroundTransparency", bgT)
	ensureDecoCorner(dd, UDim.new(0, 6), "SoyHubDropdownCorner")

	local stroke = dd:FindFirstChild("DropdownUIStroke")
	if stroke and not stroke:IsA("UIStroke") then stroke:Destroy(); stroke = nil end
	if not stroke then
		stroke = Instance.new("UIStroke")
		stroke.Name = "DropdownUIStroke"
		stroke.Parent = dd
	end
	stroke:SetAttribute("SoyHubDeco", true)
	setIfChanged(stroke, "ApplyStrokeMode", Enum.ApplyStrokeMode.Border)
	local strokeCol
	if open then
		strokeCol = accent:Lerp(WHITE, 0.10)
	elseif hover then
		strokeCol = accent:Lerp(text, 0.12)
	else
		strokeCol = (preset and preset.strokeTint) or accent:Lerp(section, 0.72)
	end
	setIfChanged(stroke, "Color", strokeCol)
	setIfChanged(stroke, "Transparency", open and 0.0 or (hover and 0.06 or 0.24))
	setIfChanged(stroke, "Thickness", open and 1.4 or (hover and 1.25 or 1))

	local rail, key, scan, div, kst = ensureDropdownParts(dd)
	setIfChanged(rail, "BackgroundColor3", accent)
	setIfChanged(rail, "BackgroundTransparency", open and 0.0 or (hover and 0.16 or 0.46))
	setIfChanged(key, "BackgroundColor3", open and accent:Lerp(input, 0.72) or input:Lerp(section, 0.30))
	setIfChanged(key, "BackgroundTransparency", open and 0.02 or (hover and 0.06 or 0.14))
	if kst then
		setIfChanged(kst, "Color", accent)
		setIfChanged(kst, "Transparency", open and 0.04 or (hover and 0.24 or 0.56))
	end
	setIfChanged(scan, "BackgroundColor3", accent)
	setIfChanged(scan, "BackgroundTransparency", open and 0.02 or (hover and 0.32 or 0.62))
	setIfChanged(div, "BackgroundColor3", accent)
	setIfChanged(div, "BackgroundTransparency", open and 0.16 or (hover and 0.36 or 0.56))

	local lbl = dd:FindFirstChild("DropdownName")
	if lbl and lbl:IsA("TextLabel") then
		setIfChanged(lbl, "TextColor3", text:Lerp(accent, open and 0.36 or (hover and 0.22 or 0.12)))
	end
	local img = dd:FindFirstChild("DropdownImage")
	if img and img:IsA("ImageLabel") then
		setIfChanged(img, "ImageColor3", open and accent:Lerp(WHITE, 0.22) or (hover and lightGreen() or accent:Lerp(dim, 0.26)))
	end

	local frame = dd:FindFirstChild("DropdownFrame")
	if frame then
		for _, opt in ipairs(frame:GetChildren()) do
			if opt:IsA("TextButton") and opt.Name == "Option" then
				dressDropdownOption(opt)
			end
		end
	end

	if not dd:GetAttribute("SoyHubDDHooked") then
		dd:SetAttribute("SoyHubDDHooked", true)
		local conn = dd:GetPropertyChangedSignal("Size"):Connect(function()
			local isOpen = ((dd.Size.Y.Offset or 0) > 40)
			if (dd:GetAttribute("SoyHubOpen") == true) ~= isOpen then
				dd:SetAttribute("SoyHubOpen", isOpen)
				dressDropdownWidget(dd)
			end
		end)
		table.insert(STATE.switchConns, conn)
		local interact = dd:FindFirstChild("Interact")
		if interact then
			local c1 = interact.MouseEnter:Connect(function()
				dd:SetAttribute("SoyHubHover", true)
				dressDropdownWidget(dd)
			end)
			local c2 = interact.MouseLeave:Connect(function()
				dd:SetAttribute("SoyHubHover", false)
				dressDropdownWidget(dd)
			end)
			table.insert(STATE.switchConns, c1)
			table.insert(STATE.switchConns, c2)
		end
	end
end

return {
	SWITCH_W = SWITCH_W,
	SWITCH_H = SWITCH_H,
	SWITCH_HEAD = SWITCH_HEAD,
	SWITCH_RIGHT = SWITCH_RIGHT,
	SWITCH_BADGE_RIGHT = SWITCH_BADGE_RIGHT,
	SWITCH_LABEL_RESERVE = SWITCH_LABEL_RESERVE,
	SWITCH_BADGE_RESERVE = SWITCH_BADGE_RESERVE,
	ensureDecoStroke = ensureDecoStroke,
	ensureSwitchFill = ensureSwitchFill,
	dressSwitchThumb = dressSwitchThumb,
	dressDropdownWidget = dressDropdownWidget,
	dressDropdownOption = dressDropdownOption,
}
end)()

local WHITE = Color3.new(1, 1, 1)
local currentTabLineWidth = 0
local function updateCurrentTabLine(obj, line)
	if not obj or not line then return end
	local ok, sz = pcall(function()
		return TextService:GetTextSize(tostring(obj.Text or ""), obj.TextSize, obj.Font, Vector2.new(1000, 60))
	end)
	local measured = ok and sz and sz.X or (#(tostring(obj.Text or "")) * 9)
	local textW = math.clamp(measured + 20, 48, 260)
	currentTabLineWidth = textW
	setIfChanged(line, "AnchorPoint", Vector2.new(0.5, 0))
	setIfChanged(line, "Position", UDim2.new(0.5, -28, 0.5, 16))
	setIfChanged(line, "Size", UDim2.new(0, textW, 0, 2))
	setIfChanged(line, "BackgroundColor3", appearance.accent)
	setIfChanged(line, "BackgroundTransparency", 0.05)
	setIfChanged(line, "Visible", obj.Visible)
end

-- =========================
-- Sidebar tabs: premium glass rows + sliding blurred glow-outline indicator
-- Keeps MacLib's row size/spacing (205x34 rows, 15px gap, 22px icon tiles).
-- =========================
STATE.tabKit = (function()
	local INDICATOR_X = 4
	local INDICATOR_INSET_Y = 2
	local ROW_H = 34
	local ROW_STEP_FALLBACK = 49
	local WHITE = Color3.new(1, 1, 1)
	-- Target transparencies at full presence (like WidgetKit, layered alphas fake blur).
	local ALPHA = {
		farBg = 0.95, farStroke = 0.92,
		midBg = 0.92, midStroke = 0.84,
		nearBg = 0.88, nearStroke = 0.72,
		fillBg = 0.52, fillStroke = 0.16,
		shineBg = 0.80, railGlowBg = 0.86, railBg = 0.02,
	}
	local indicator = nil
	local anim = { conn = nil, token = 0, curY = 0, presence = 0, targetY = 0 }
	local T = { ready = false }

	local function getPaths()
		local base = getBase()
		if not base then return nil end
		local sidebar = base:FindFirstChild("Sidebar")
		local sidebarGroup = sidebar and sidebar:FindFirstChild("SidebarGroup")
		local tabSwitchers = sidebarGroup and sidebarGroup:FindFirstChild("TabSwitchers")
		local scrolling = tabSwitchers and tabSwitchers:FindFirstChild("TabSwitchersScrollingFrame")
		local section = scrolling and scrolling:FindFirstChild("Section")
		local switchers = section and section:FindFirstChild("SectionTabSwitchers")
		if not (section and switchers) then return nil end
		return base, section, switchers
	end

	local function ensureCorner(obj, name, radius)
		local c = obj:FindFirstChild(name)
		if c and not c:IsA("UICorner") then c:Destroy(); c = nil end
		if not c then
			c = Instance.new("UICorner")
			c.Name = name
			c:SetAttribute("SoyHubDeco", true)
			c.Parent = obj
		end
		setIfChanged(c, "CornerRadius", radius)
		return c
	end

	local function ensureStroke(obj, name)
		local st = obj:FindFirstChild(name)
		if st and not st:IsA("UIStroke") then st:Destroy(); st = nil end
		if not st then
			st = Instance.new("UIStroke")
			st.Name = name
			st:SetAttribute("SoyHubDeco", true)
			st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			st.Parent = obj
		end
		return st
	end

	local function ensureGlowLayer(parent, name, z, grow, radius)
		local f = parent:FindFirstChild(name)
		if f and not f:IsA("Frame") then f:Destroy(); f = nil end
		if not f then
			f = Instance.new("Frame")
			f.Name = name
			f:SetAttribute("SoyHubDeco", true)
			f.BorderSizePixel = 0
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Position = UDim2.fromScale(0.5, 0.5)
			f.BackgroundTransparency = 1
			f.ZIndex = z
			f.Parent = parent
		end
		setIfChanged(f, "Size", UDim2.new(1, grow, 1, grow))
		setIfChanged(f, "ZIndex", z)
		ensureCorner(f, name .. "Corner", UDim.new(0, radius))
		local st = ensureStroke(f, name .. "Stroke")
		return f, st
	end

	local function ensureIndicator(section)
		local root = section:FindFirstChild("SoyHubTabIndicator")
		if root and not root:IsA("Frame") then root:Destroy(); root = nil end
		if not root then
			root = Instance.new("Frame")
			root.Name = "SoyHubTabIndicator"
			root:SetAttribute("SoyHubDeco", true)
			root.AnchorPoint = Vector2.new(0, 0)
			root.Position = UDim2.new(0, INDICATOR_X, 0, anim.curY or 0)
			root.Size = UDim2.new(1, -INDICATOR_X * 2, 0, 30)
			root.BackgroundTransparency = 1
			root.BorderSizePixel = 0
			root.ZIndex = 0
			root.Active = false
			root.ClipsDescendants = false
			root.Visible = false
			root.Parent = section
		end
		if indicator and indicator.root == root and root.Parent == section then
			return indicator
		end
		setIfChanged(root, "Position", UDim2.new(0, INDICATOR_X, 0, anim.curY or 0))
		setIfChanged(root, "Size", UDim2.new(1, -INDICATOR_X * 2, 0, 30))
		setIfChanged(root, "AnchorPoint", Vector2.new(0, 0))
		setIfChanged(root, "ZIndex", 0)
		setIfChanged(root, "Active", false)
		setIfChanged(root, "ClipsDescendants", false)

		local far, farStroke = ensureGlowLayer(root, "SoyHubTabGlowFar", 0, 8, 15)
		local mid, midStroke = ensureGlowLayer(root, "SoyHubTabGlowMid", 1, 4, 12)
		local near, nearStroke = ensureGlowLayer(root, "SoyHubTabGlowNear", 2, 2, 10)

		local fill = root:FindFirstChild("SoyHubTabFill")
		if fill and not fill:IsA("Frame") then fill:Destroy(); fill = nil end
		if not fill then
			fill = Instance.new("Frame")
			fill.Name = "SoyHubTabFill"
			fill:SetAttribute("SoyHubDeco", true)
			fill.AnchorPoint = Vector2.new(0.5, 0.5)
			fill.Position = UDim2.fromScale(0.5, 0.5)
			fill.Size = UDim2.fromScale(1, 1)
			fill.BorderSizePixel = 0
			fill.ZIndex = 3
			fill.ClipsDescendants = true
			fill.BackgroundTransparency = 1
			fill.Parent = root
		end
		setIfChanged(fill, "AnchorPoint", Vector2.new(0.5, 0.5))
		setIfChanged(fill, "Position", UDim2.fromScale(0.5, 0.5))
		setIfChanged(fill, "Size", UDim2.fromScale(1, 1))
		setIfChanged(fill, "ZIndex", 3)
		setIfChanged(fill, "ClipsDescendants", true)
		ensureCorner(fill, "SoyHubTabFillCorner", UDim.new(0, 9))
		local fillStroke = ensureStroke(fill, "SoyHubTabFillStroke")

		local grad = fill:FindFirstChild("SoyHubTabFillGrad")
		if grad and not grad:IsA("UIGradient") then grad:Destroy(); grad = nil end
		if not grad then
			grad = Instance.new("UIGradient")
			grad.Name = "SoyHubTabFillGrad"
			grad:SetAttribute("SoyHubDeco", true)
			grad.Rotation = 90
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(166, 171, 168)),
			})
			grad.Parent = fill
		end

		local shine = fill:FindFirstChild("SoyHubTabShine")
		if shine and not shine:IsA("Frame") then shine:Destroy(); shine = nil end
		if not shine then
			shine = Instance.new("Frame")
			shine.Name = "SoyHubTabShine"
			shine:SetAttribute("SoyHubDeco", true)
			shine.BorderSizePixel = 0
			shine.AnchorPoint = Vector2.new(0, 0)
			shine.Position = UDim2.new(0, 14, 0, 3)
			shine.Size = UDim2.new(1, -28, 0, 1)
			shine.BackgroundColor3 = WHITE
			shine.ZIndex = 4
			shine.Parent = fill
			ensureCorner(shine, "SoyHubTabShineCorner", UDim.new(1, 0))
		end
		setIfChanged(shine, "AnchorPoint", Vector2.new(0, 0))
		setIfChanged(shine, "Position", UDim2.new(0, 14, 0, 3))
		setIfChanged(shine, "Size", UDim2.new(1, -28, 0, 1))

		local railGlow = fill:FindFirstChild("SoyHubTabRailGlow")
		if railGlow and not railGlow:IsA("Frame") then railGlow:Destroy(); railGlow = nil end
		if not railGlow then
			railGlow = Instance.new("Frame")
			railGlow.Name = "SoyHubTabRailGlow"
			railGlow:SetAttribute("SoyHubDeco", true)
			railGlow.BorderSizePixel = 0
			railGlow.AnchorPoint = Vector2.new(0, 0.5)
			railGlow.Position = UDim2.new(0, 1, 0.5, 0)
			railGlow.Size = UDim2.fromOffset(4, 16)
			railGlow.ZIndex = 4
			railGlow.Parent = fill
			ensureCorner(railGlow, "SoyHubTabRailGlowCorner", UDim.new(1, 0))
		end
		setIfChanged(railGlow, "AnchorPoint", Vector2.new(0, 0.5))
		setIfChanged(railGlow, "Position", UDim2.new(0, 1, 0.5, 0))
		setIfChanged(railGlow, "Size", UDim2.fromOffset(4, 16))

		local rail = fill:FindFirstChild("SoyHubTabRail")
		if rail and not rail:IsA("Frame") then rail:Destroy(); rail = nil end
		if not rail then
			rail = Instance.new("Frame")
			rail.Name = "SoyHubTabRail"
			rail:SetAttribute("SoyHubDeco", true)
			rail.BorderSizePixel = 0
			rail.AnchorPoint = Vector2.new(0, 0.5)
			rail.Position = UDim2.new(0, 2, 0.5, 0)
			rail.Size = UDim2.fromOffset(2, 12)
			rail.ZIndex = 5
			rail.Parent = fill
			ensureCorner(rail, "SoyHubTabRailCorner", UDim.new(1, 0))
		end
		setIfChanged(rail, "AnchorPoint", Vector2.new(0, 0.5))
		setIfChanged(rail, "Position", UDim2.new(0, 2, 0.5, 0))
		setIfChanged(rail, "Size", UDim2.fromOffset(2, 12))

		indicator = {
			root = root,
			far = far, farStroke = farStroke,
			mid = mid, midStroke = midStroke,
			near = near, nearStroke = nearStroke,
			fill = fill, fillStroke = fillStroke, grad = grad,
			shine = shine, railGlow = railGlow, rail = rail,
		}
		return indicator
	end

	local function recolorIndicator()
		local p = indicator
		if not p then return end
		local accent = appearance.accent or Color3.fromRGB(92, 255, 138)
		local input = appearance.input or Color3.fromRGB(16, 30, 22)
		setIfChanged(p.far, "BackgroundColor3", accent)
		setIfChanged(p.farStroke, "Color", accent)
		setIfChanged(p.farStroke, "Thickness", 3)
		setIfChanged(p.mid, "BackgroundColor3", accent:Lerp(WHITE, 0.05))
		setIfChanged(p.midStroke, "Color", accent:Lerp(WHITE, 0.08))
		setIfChanged(p.midStroke, "Thickness", 2.4)
		setIfChanged(p.near, "BackgroundColor3", accent:Lerp(WHITE, 0.08))
		setIfChanged(p.nearStroke, "Color", accent:Lerp(WHITE, 0.12))
		setIfChanged(p.nearStroke, "Thickness", 1.8)
		setIfChanged(p.fill, "BackgroundColor3", accent:Lerp(input, 0.83))
		setIfChanged(p.fillStroke, "Color", accent:Lerp(WHITE, 0.20))
		setIfChanged(p.fillStroke, "Thickness", 1.25)
		setIfChanged(p.shine, "BackgroundColor3", WHITE)
		setIfChanged(p.railGlow, "BackgroundColor3", accent)
		setIfChanged(p.rail, "BackgroundColor3", accent:Lerp(WHITE, 0.20))
	end

	local function applyIndicatorVisual(y, presence, boost)
		local p = indicator
		if not p then return end
		presence = math.clamp(presence or 1, 0, 1)
		boost = boost or 0
		p.root.Position = UDim2.new(0, INDICATOR_X, 0, y or 0)
		p.root.Visible = presence > 0.001
		local function tOf(target, flare)
			local op = (1 - target) * presence * (flare or 1)
			return 1 - math.clamp(op, 0, 1)
		end
		local flare = 1 + 0.38 * boost
		p.far.BackgroundTransparency = tOf(ALPHA.farBg, 1 + 0.10 * boost)
		p.farStroke.Transparency = tOf(ALPHA.farStroke, flare)
		p.mid.BackgroundTransparency = tOf(ALPHA.midBg, 1 + 0.10 * boost)
		p.midStroke.Transparency = tOf(ALPHA.midStroke, flare)
		p.near.BackgroundTransparency = tOf(ALPHA.nearBg, 1 + 0.12 * boost)
		p.nearStroke.Transparency = tOf(ALPHA.nearStroke, flare)
		p.fill.BackgroundTransparency = tOf(ALPHA.fillBg, 1)
		p.fillStroke.Transparency = tOf(ALPHA.fillStroke, 1 + 0.25 * boost)
		p.shine.BackgroundTransparency = tOf(ALPHA.shineBg, 1)
		p.railGlow.BackgroundTransparency = tOf(ALPHA.railGlowBg, 1 + 0.20 * boost)
		p.rail.BackgroundTransparency = tOf(ALPHA.railBg, 1)
	end

	local function stopAnim()
		anim.token = anim.token + 1
		if anim.conn then
			pcall(function() anim.conn:Disconnect() end)
			anim.conn = nil
		end
	end

	local function startAnim(fromY, toY, fromP, toP, dur, boostMax)
		stopAnim()
		local token = anim.token
		local t0 = nil
		anim.curY = fromY
		anim.presence = fromP
		anim.targetY = toY
		applyIndicatorVisual(fromY, fromP, 0)
		local conn
		local function step()
			if token ~= anim.token then return end
			local now = os.clock()
			if not t0 then
				-- Start the clock on the first live frame after the click; this keeps the
				-- glide smooth even if the first frame spends time swapping tab content.
				t0 = now
				applyIndicatorVisual(fromY, fromP, 0)
				return
			end
			local t = (now - t0) / math.max(dur, 0.01)
			if t >= 1 then
				anim.curY = toY
				anim.presence = toP
				applyIndicatorVisual(toY, toP, 0)
				if anim.conn then
					pcall(function() anim.conn:Disconnect() end)
					anim.conn = nil
				end
				return
			end
			local u = 1 - t
			local slideE = 1 - u * u * u
			local fadeE = 0.5 - 0.5 * math.cos(math.pi * t)
			local y = fromY + (toY - fromY) * slideE
			local pr = fromP + (toP - fromP) * fadeE
			local boost = (boostMax or 0) * math.sin(math.pi * t)
			anim.curY = y
			anim.presence = pr
			applyIndicatorVisual(y, pr, boost)
		end
		conn = RunService.Heartbeat:Connect(step)
		anim.conn = conn
	end

	local function orderedRows(switchers)
		local list = {}
		for i, tab in ipairs(switchers:GetChildren()) do
			if tab:IsA("TextButton") and tab.Name == "TabSwitcher" then
				list[#list + 1] = { tab = tab, order = tonumber(tab.LayoutOrder) or i, seq = i }
			end
		end
		table.sort(list, function(a, b)
			if a.order == b.order then return a.seq < b.seq end
			return a.order < b.order
		end)
		local rows = {}
		for i, e in ipairs(list) do rows[i] = e.tab end
		return rows
	end

	local function rowLocalY(switchers, rows, tab)
		local idx = 1
		for i, t in ipairs(rows) do
			if t == tab then idx = i break end
		end
		local spacing = 15
		local list = switchers:FindFirstChildOfClass("UIListLayout")
		if list and list:IsA("UIListLayout") then
			spacing = (list.Padding and list.Padding.Offset) or 15
		end
		local padTop = 0
		local pad = switchers:FindFirstChildOfClass("UIPadding")
		if pad and pad:IsA("UIPadding") then
			padTop = (pad.PaddingTop and pad.PaddingTop.Offset) or 0
		end
		local step = ROW_H + spacing
		if step < 1 then step = ROW_STEP_FALLBACK end
		return padTop + (idx - 1) * step
	end

	local function styleInfo()
		local accent = appearance.accent or Color3.fromRGB(92, 255, 138)
		local input = appearance.input or Color3.fromRGB(16, 30, 22)
		local section = appearance.section or Color3.fromRGB(12, 22, 16)
		local text = appearance.text or Color3.fromRGB(220, 255, 228)
		local dim = appearance.dim or Color3.fromRGB(110, 160, 125)
		local preset = UI_PRESETS[appearance.uiPreset]
		return {
			accent = accent, input = input, section = section, text = text, dim = dim,
			tabSize = (preset and preset.tabSize) or 13,
			font = getUIFont(appearance.uiFont),
			activeLabel = lightGreen(),
			hoverLabel = dim:Lerp(text, 0.46),
		}
	end

	local function ensureWrapParts(wrap)
		local corner = wrap:FindFirstChildOfClass("UICorner")
		if not corner then
			corner = Instance.new("UICorner")
			corner.Parent = wrap
		end
		setIfChanged(corner, "CornerRadius", UDim.new(0.32, 0))
		local stroke = ensureStroke(wrap, "SoyHubTabIconStroke")
		local grad = wrap:FindFirstChild("SoyHubTabIconGrad")
		if grad and not grad:IsA("UIGradient") then grad:Destroy(); grad = nil end
		if not grad then
			grad = Instance.new("UIGradient")
			grad.Name = "SoyHubTabIconGrad"
			grad:SetAttribute("SoyHubDeco", true)
			grad.Rotation = 90
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(176, 181, 178)),
			})
			grad.Parent = wrap
		end
		local shine = wrap:FindFirstChild("SoyHubTabIconShine")
		if shine and not shine:IsA("Frame") then shine:Destroy(); shine = nil end
		if not shine then
			shine = Instance.new("Frame")
			shine.Name = "SoyHubTabIconShine"
			shine:SetAttribute("SoyHubDeco", true)
			shine.BorderSizePixel = 0
			shine.AnchorPoint = Vector2.new(0, 0)
			shine.Position = UDim2.new(0, 4, 0, 2)
			shine.Size = UDim2.new(1, -8, 0, 1)
			shine.BackgroundColor3 = WHITE
			shine.ZIndex = 1
			shine.Parent = wrap
			ensureCorner(shine, "SoyHubTabIconShineCorner", UDim.new(1, 0))
		end
		return stroke, shine
	end

	local function paintRow(tab, nameObj, active, hover, st)
		st = st or styleInfo()
		-- Strip MacLib's sharp rectangular row tint/box: the floating glow pill is the highlight now.
		setIfChanged(tab, "BackgroundTransparency", 1)
		setIfChanged(tab, "AutoButtonColor", false)
		setIfChanged(tab, "Size", UDim2.new(1, 0, 0, ROW_H))
		setIfChanged(tab, "AutomaticSize", Enum.AutomaticSize.None)
		setIfChanged(tab, "ClipsDescendants", false)
		local rowStroke = tab:FindFirstChild("TabSwitcherUIStroke")
		if rowStroke and rowStroke:IsA("UIStroke") then
			setIfChanged(rowStroke, "ApplyStrokeMode", Enum.ApplyStrokeMode.Border)
			setIfChanged(rowStroke, "Transparency", 1)
			setIfChanged(rowStroke, "Thickness", 1)
			setIfChanged(rowStroke, "Color", st.accent)
		end

		local wrap = tab:FindFirstChild("SoyHubTabIconWrap")
		if (not wrap) and nameObj then
			pcall(setupTabIcon, tab, tostring(nameObj.Text or ""))
			wrap = tab:FindFirstChild("SoyHubTabIconWrap")
		end
		if wrap and wrap:IsA("Frame") then
			local stroke, shine = ensureWrapParts(wrap)
			local bg, bgT, sCol, sT, sTh, iconCol, shineT
			if active then
				bg = st.accent:Lerp(st.input, 0.64)
				bgT = 0.05
				sCol = st.accent:Lerp(WHITE, 0.18)
				sT = 0.06
				sTh = 1.25
				iconCol = (st.text:Lerp(WHITE, 0.34)):Lerp(st.accent, 0.16)
				shineT = 0.50
			elseif hover then
				bg = st.input:Lerp(st.accent, 0.18)
				bgT = 0.10
				sCol = st.accent:Lerp(st.text, 0.10)
				sT = 0.28
				sTh = 1.1
				iconCol = st.text:Lerp(st.accent, 0.20)
				shineT = 0.74
			else
				bg = st.input:Lerp(st.section, 0.34)
				bgT = 0.24
				sCol = st.accent:Lerp(st.input, 0.64)
				sT = 0.60
				sTh = 1
				iconCol = st.dim:Lerp(st.accent, 0.12)
				shineT = 0.88
			end
			setIfChanged(wrap, "BackgroundColor3", bg)
			setIfChanged(wrap, "BackgroundTransparency", bgT)
			if stroke then
				setIfChanged(stroke, "Color", sCol)
				setIfChanged(stroke, "Transparency", sT)
				setIfChanged(stroke, "Thickness", sTh)
			end
			if shine then setIfChanged(shine, "BackgroundTransparency", shineT) end
			local icon = wrap:FindFirstChild("SoyHubTabIcon")
			if icon and icon:IsA("ImageLabel") then
				setIfChanged(icon, "ImageTransparency", 0)
				setIfChanged(icon, "ImageColor3", iconCol)
			end
		end

		if nameObj and nameObj:IsA("TextLabel") then
			setIfChanged(nameObj, "TextTransparency", 0)
			setIfChanged(nameObj, "TextWrapped", false)
			pcall(function() setIfChanged(nameObj, "TextTruncate", Enum.TextTruncate.None) end)
			setIfChanged(nameObj, "TextXAlignment", Enum.TextXAlignment.Left)
			setIfChanged(nameObj, "TextYAlignment", Enum.TextYAlignment.Center)
			setIfChanged(nameObj, "AutomaticSize", Enum.AutomaticSize.None)
			pcall(function() setIfChanged(nameObj, "Font", st.font) end)
			setIfChanged(nameObj, "TextSize", st.tabSize)
			local labelCol = active and st.activeLabel or (hover and st.hoverLabel or st.dim)
			setIfChanged(nameObj, "TextColor3", labelCol)
		end
	end

	function T.sync(activeName, animate)
		local base, section, switchers = getPaths()
		if not (base and section and switchers) then return end
		activeName = tostring(activeName or activeTabName or "Menu")
		local p = ensureIndicator(section)
		recolorIndicator()
		local st = styleInfo()
		local rows = orderedRows(switchers)
		local activeTab = nil
		local activeLower = string.lower(activeName)
		for _, tab in ipairs(rows) do
			local n = tab:FindFirstChild("TabSwitcherName")
			if n then
				local active = string.lower(tostring(n.Text or "")) == activeLower
				if active then activeTab = tab end
				paintRow(tab, n, active, tab:GetAttribute("SoyHubTabHover") == true, st)
			end
		end
		if not activeTab then return end
		local targetY = rowLocalY(switchers, rows, activeTab) + INDICATOR_INSET_Y
		anim.targetY = targetY
		if not T.ready then
			stopAnim()
			anim.curY = targetY
			anim.presence = 0
			p.root.Visible = false
			applyIndicatorVisual(targetY, 0, 0)
			return
		end
		if animate then
			local fromY = anim.curY or targetY
			local dist = math.abs(targetY - fromY)
			if dist < 0.25 then
				if anim.conn then
					stopAnim()
					anim.curY = targetY
					anim.presence = 1
					applyIndicatorVisual(targetY, 1, 0)
				end
				return
			end
			local rowDist = dist / ROW_STEP_FALLBACK
			local dur = 0.22 + math.min(0.15, rowDist * 0.025)
			startAnim(fromY, targetY, 1, 1, dur, 1)
		elseif anim.conn then
			-- Keep the glide going; colors were just refreshed.
			return
		else
			anim.curY = targetY
			anim.presence = 1
			applyIndicatorVisual(targetY, 1, 0)
		end
	end

	function T.hover(tab)
		if not tab or not tab.Parent then return end
		local n = tab:FindFirstChild("TabSwitcherName")
		if not n then return end
		local active = string.lower(tostring(n.Text or "")) == string.lower(tostring(activeTabName or "Menu"))
		paintRow(tab, n, active, tab:GetAttribute("SoyHubTabHover") == true, styleInfo())
	end

	function T.playIntro()
		local base, section, switchers = getPaths()
		if not (section and switchers) then return end
		local activeName = tostring(activeTabName or "Menu")
		if T.ready then
			T.sync(activeName, false)
			return
		end
		T.sync(activeName, false)
		local p = ensureIndicator(section)
		local rows = orderedRows(switchers)
		local activeTab = nil
		local activeLower = string.lower(activeName)
		for _, tab in ipairs(rows) do
			local n = tab:FindFirstChild("TabSwitcherName")
			if n and string.lower(tostring(n.Text or "")) == activeLower then activeTab = tab break end
		end
		if not activeTab then return end
		local targetY = rowLocalY(switchers, rows, activeTab) + INDICATOR_INSET_Y
		local prevName = STATE.prevActiveTabName
		STATE.prevActiveTabName = nil
		local prevY = nil
		if type(prevName) == "string" and prevName ~= "" and string.lower(prevName) ~= activeLower then
			local prevLower = string.lower(prevName)
			for _, tab in ipairs(rows) do
				local n = tab:FindFirstChild("TabSwitcherName")
				if n and string.lower(tostring(n.Text or "")) == prevLower then
					prevY = rowLocalY(switchers, rows, tab) + INDICATOR_INSET_Y
					break
				end
			end
		end
		T.ready = true
		anim.targetY = targetY
		p.root.Visible = true
		if prevY and math.abs(prevY - targetY) > 0.5 then
			local rowDist = math.abs(prevY - targetY) / ROW_STEP_FALLBACK
			local dur = 0.44 + math.min(0.12, rowDist * 0.018)
			startAnim(prevY, targetY, 0, 1, dur, 0.70)
		else
			startAnim(targetY - 5, targetY, 0, 1, 0.42, 0.35)
		end
	end

	function T.stop()
		stopAnim()
		indicator = nil
	end

	return T
end)()

local function refreshTabHighlight(animate)
	local base = getBase()
	if not base then return end
	local ct = base:FindFirstChild("Content")
		and base.Content:FindFirstChild("Topbar")
		and base.Content.Topbar:FindFirstChild("Elements")
		and base.Content.Topbar.Elements:FindFirstChild("CurrentTab")
	if ct then
		setIfChanged(ct, "Text", tostring(activeTabName or "Menu"))
		setIfChanged(ct, "TextColor3", appearance.text:Lerp(appearance.accent, 0.08))
		local parent = ct.Parent
		local line = parent and parent:FindFirstChild("SoyHubCurrentTabLine")
		updateCurrentTabLine(ct, line)
	end
	if STATE.tabKit and STATE.tabKit.sync then
		STATE.tabKit.sync(activeTabName, animate == true)
	end
end

-- Maclib owns toggle head Position (tweened between UDim2.fromScale(0.5,0.5) and (1,0.5)).
-- Never write Position on TogglerHead here; use Maclib's ImageTransparency as the
-- authoritative on/off signal so switch colors and head always agree.
STATE.switchConns = STATE.switchConns or {}
STATE.switchTweens = STATE.switchTweens or setmetatable({}, { __mode = "k" })
local function paintSwitch(sw)
	if not sw or not sw:IsA("ImageButton") then return end
	local SWITCH_W, SWITCH_H = WidgetKit.SWITCH_W, WidgetKit.SWITCH_H
	local SWITCH_RIGHT = WidgetKit.SWITCH_RIGHT
	local ensureDecoStroke = WidgetKit.ensureDecoStroke
	local ensureSwitchFill = WidgetKit.ensureSwitchFill
	local dressSwitchThumb = WidgetKit.dressSwitchThumb
	local on = (tonumber(sw.ImageTransparency) or 0.5) < 0.25
	local prevOn = sw:GetAttribute("SoyHubOn")
	local hover = sw:GetAttribute("SoyHubHover") == true
	local accent = appearance.accent or Color3.fromRGB(92, 255, 138)
	local base = appearance.base or Color3.fromRGB(6, 10, 8)
	local input = appearance.input or Color3.fromRGB(16, 30, 22)
	local text = appearance.text or Color3.fromRGB(220, 255, 228)
	local dim = appearance.dim or Color3.fromRGB(110, 160, 125)

	sw:SetAttribute("SoyHubOn", on)
	setIfChanged(sw, "AnchorPoint", Vector2.new(1, 0.5))
	setIfChanged(sw, "Position", UDim2.new(1, SWITCH_RIGHT, 0.5, 0))
	setIfChanged(sw, "Size", UDim2.fromOffset(SWITCH_W, SWITCH_H))
	setIfChanged(sw, "Image", "")
	setIfChanged(sw, "BackgroundTransparency", 1)
	setIfChanged(sw, "AutoButtonColor", false)
	setIfChanged(sw, "ZIndex", 1)

	local st = ensureDecoStroke(sw, "SoyHubSwitchStroke", Enum.ApplyStrokeMode.Border)
	if st then
		local col, tr, th
		if on then
			col = accent:Lerp(WHITE, hover and 0.24 or 0.08)
			tr = hover and 0.0 or 0.05
			th = hover and 1.6 or 1.3
		else
			col = dim:Lerp(input, hover and 0.22 or 0.42)
			tr = hover and 0.22 or 0.55
			th = 1
		end
		setIfChanged(st, "Color", col)
		setIfChanged(st, "Transparency", tr)
		setIfChanged(st, "Thickness", th)
	end

	local fill, bars, shine = ensureSwitchFill(sw)
	if fill then
		if on then
			setIfChanged(fill, "BackgroundColor3", accent:Lerp(input, hover and 0.48 or 0.58))
		else
			setIfChanged(fill, "BackgroundColor3", input:Lerp(base, hover and 0.20 or 0.38))
		end
		setIfChanged(fill, "BackgroundTransparency", 0)
	end
	if shine then
		setIfChanged(shine, "BackgroundColor3", on and accent:Lerp(WHITE, 0.58) or dim:Lerp(WHITE, 0.22))
		setIfChanged(shine, "BackgroundTransparency", on and (hover and 0.52 or 0.66) or (hover and 0.78 or 0.88))
	end
	if bars then
		local targetPos = on and UDim2.new(0, 6, 0.5, 0) or UDim2.new(0, 20, 0.5, 0)
		if prevOn == nil then
			bars.Position = targetPos
		elseif prevOn ~= on then
			local old = STATE.switchTweens[sw]
			if old and old.Cancel then pcall(function() old:Cancel() end) end
			local tw = TweenService:Create(bars, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = targetPos })
			STATE.switchTweens[sw] = tw
			tw:Play()
		end
		for i = 1, 3 do
			local bar = bars:FindFirstChild("Bar" .. i)
			if bar then
				setIfChanged(bar, "BackgroundColor3", on and accent:Lerp(WHITE, i == 2 and 0.35 or 0.12) or dim)
				setIfChanged(bar, "BackgroundTransparency", on and (0.12 + (i - 1) * 0.09) or (0.62 + (i - 1) * 0.07))
			end
		end
	end

	local head = sw:FindFirstChild("TogglerHead")
	if head then
		dressSwitchThumb(head, on, hover, accent, input, dim, text)
	end

	if not sw:GetAttribute("SoyHubSwitchHooked") then
		sw:SetAttribute("SoyHubSwitchHooked", true)
		local c1 = sw:GetPropertyChangedSignal("ImageTransparency"):Connect(function()
			if STATE.styleBusy then return end
			paintSwitch(sw)
		end)
		local c2 = sw.MouseEnter:Connect(function()
			sw:SetAttribute("SoyHubHover", true)
			paintSwitch(sw)
		end)
		local c3 = sw.MouseLeave:Connect(function()
			sw:SetAttribute("SoyHubHover", false)
			paintSwitch(sw)
		end)
		table.insert(STATE.switchConns, c1)
		table.insert(STATE.switchConns, c2)
		table.insert(STATE.switchConns, c3)
	end
end

-- Crisp, consistent typography across every tab (MacLib defaults are tiny).
-- Sizes scale with the window; these are comfortable at the default 860x680.
STATE.textSizeTargets = {
	HeaderText = 13, ParagraphHeader = 13, ParagraphBody = 12,
	SubLabel = 12, LabelText = 12, Subtitle = 12,
	ToggleName = 13, ButtonInteract = 13,
	DropdownName = 13, SliderName = 13, SliderValue = 11,
	OptionName = 13, KeybindName = 13, InputField = 12, SearchBox = 12,
}

local function styleObject(obj, base)
	appearance.accent = appearance.accent or Color3.fromRGB(92,255,138)
	appearance.sidebar = appearance.sidebar or Color3.fromRGB(8,14,11)
	appearance.section = appearance.section or Color3.fromRGB(12,22,16)
	appearance.text = appearance.text or Color3.fromRGB(220,255,228)
	appearance.dim = appearance.dim or Color3.fromRGB(110,160,125)
	appearance.input = appearance.input or Color3.fromRGB(16,30,22)
	if not obj then return end
	if obj.Name == "SoyHubModeMenu" or obj.Name == "SoyHubModeLink" or obj:FindFirstAncestor("SoyHubModeMenu") then return end
	if obj:GetAttribute("SoyHubDeco") == true then return end
	if obj.Name == "SectionTabSwitchers" or isInside(obj, "SectionTabSwitchers")
		or obj.Name == "SoyHubTabIndicator" or obj:FindFirstAncestor("SoyHubTabIndicator") then
		-- Sidebar tabs + sliding glow indicator are styled by STATE.tabKit.
		return
	end
	if obj.Name == "SoyHubBrandS" or obj.Name:sub(1, 18) == "SoyHubBrandSStroke"
		or obj.Name == "SoyHubMiniS" or obj.Name:sub(1, 17) == "SoyHubMiniSStroke" then
		if obj.Name == "SoyHubBrandSBlock" then
			setIfChanged(obj, "BackgroundColor3", appearance.accent)
		end
		return
	end
	if obj.Name == "SoyHubDivider" then
		setIfChanged(obj, "BackgroundColor3", appearance.dim)
		setIfChanged(obj, "BackgroundTransparency", 0.55)
		sharp(obj)
		return
	end
	-- Paragraph blocks use the same 8px left/right inset as their underline,
	-- so wrapped text never juts past the divider/section edge.
	if obj:IsA("Frame") and obj.Name == "Paragraph" then
		local pad = obj:FindFirstChild("SoyHubParagraphPadding")
		if not pad then
			pad = Instance.new("UIPadding")
			pad.Name = "SoyHubParagraphPadding"
			pad.Parent = obj
		end
		setIfChanged(pad, "PaddingLeft", UDim.new(0, 8))
		setIfChanged(pad, "PaddingRight", UDim.new(0, 8))
	end
	-- Header rows: keep breathing room below text so descenders never touch
	-- the underline, and align text with the left edge of that line.
	if obj:IsA("Frame") and obj.Name == "Header" then
		local pad = obj:FindFirstChildOfClass("UIPadding")
		if pad then setIfChanged(pad, "PaddingBottom", UDim.new(0, 10)) end
		local hdiv = obj:FindFirstChild("SoyHubHeaderDivider")
		if not hdiv then
			hdiv = Instance.new("Frame")
			hdiv.Name = "SoyHubHeaderDivider"
			hdiv.BorderSizePixel = 0
			hdiv.ZIndex = 2
			hdiv.Parent = obj
		end
		setIfChanged(hdiv, "Position", UDim2.new(0, 8, 1, 5))
		setIfChanged(hdiv, "Size", UDim2.new(1, -16, 0, 1))
		setIfChanged(hdiv, "BackgroundColor3", lightGreen())
		setIfChanged(hdiv, "BackgroundTransparency", 0.42)
	end
	if obj.Name == "ButtonImage" and obj:IsA("ImageLabel") then
		setIfChanged(obj, "AnchorPoint", Vector2.new(1, 0.5))
		setIfChanged(obj, "Position", UDim2.new(1, -8, 0.5, 0))
	end
	if obj:IsA("ImageButton") and obj.Name == "Toggle" and obj.Parent and obj.Parent.Name == "Toggle" then
		paintSwitch(obj)
		return
	end
	if obj:IsA("ImageLabel") and obj.Name == "TogglerHead" then
		paintSwitch(obj.Parent)
		return
	end

	if obj:IsA("UIGradient") and obj.Name == "SoyHubGradient" then
		local c0 = appearance.base
		local c1 = appearance.gradient and appearance.gradB or appearance.base
		if obj.Color.Keypoints[1].Value ~= c0 or obj.Color.Keypoints[#obj.Color.Keypoints].Value ~= c1 then
			obj.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, c0), ColorSequenceKeypoint.new(1, c1) })
		end
		setIfChanged(obj, "Transparency", NumberSequence.new(0, 0))
		setIfChanged(obj, "Rotation", 25)
		return
	end

	if obj:IsA("UIStroke") then
		local preset = UI_PRESETS[appearance.uiPreset]
		local strokeColor = (preset and preset.strokeTint) or accentMix(0.75)
		local thickness = 1
		if obj.Name == "BaseUIStroke" and obj.Parent == base then
			strokeColor = (preset and preset.strokeTint) or accentMix(0.25)
		elseif obj.Name == "TabSwitcherUIStroke" and obj.Parent then
			local n = obj.Parent:FindFirstChild("TabSwitcherName")
			local active = n and string.lower(n.Text) == string.lower(activeTabName)
			if preset and preset.strokeTint then
				strokeColor = active and appearance.accent or preset.strokeTint
				thickness = active and 1.5 or 1
			else
				strokeColor = active and appearance.accent or appearance.accent:Lerp(appearance.section, 0.38)
				thickness = active and 1.5 or 1
			end
		elseif obj.Name == "SectionUIStroke" then
			strokeColor = (preset and preset.strokeTint) or accentMix(0.84)
		end
		setIfChanged(obj, "Color", strokeColor)
		setIfChanged(obj, "Transparency", (obj.Name == "TabSwitcherUIStroke" and not active) and 1 or 0)
		setIfChanged(obj, "Thickness", thickness)
		if obj.Name == "TabSwitcherUIStroke" then
			pcall(function() obj.ApplyStrokeMode = Enum.ApplyStrokeMode.Border end)
		end
		return
	end

	if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
		if obj.Name == "SliderBar" or obj.Name == "SliderHead" or obj.Name == "TogglerHead" then
			setIfChanged(obj, "ImageColor3", accentMix(0.15))
		end
		-- hide Maclib's default cogwheel tab icons; we use custom symbols
		if obj.Name == "TabImage" then
			setIfChanged(obj, "ImageTransparency", 1)
		end
	end

	if obj:IsA("Frame") and obj.Name == "Dropdown" then
		WidgetKit.dressDropdownWidget(obj)
		return
	end
	if obj:IsA("TextButton") and obj.Name == "Option" then
		WidgetKit.dressDropdownOption(obj)
		return
	end

	if not obj:IsA("GuiObject") then return end
	if obj.Name == "SoyHubFeatureIcon" or obj.Name == "SoyHubBindBadge" then return end
	sharp(obj)

	if isText(obj) then
		if obj.Name == "Checkmark" or obj.Name == "OptionName" then
			-- Maclib manages dropdown checkmark/option transparency; do not force it visible
		else
			setIfChanged(obj, "TextTransparency", 0)
		end
		if obj.Name == "HeaderText" or obj.Name == "ParagraphHeader" then
			setIfChanged(obj, "TextColor3", lightGreen())
		elseif obj.Name == "ToggleName" or obj.Name == "DropdownName" or obj.Name == "SliderName"
			or obj.Name == "ButtonInteract" or obj.Name == "OptionName" or obj.Name == "KeybindName" then
			setIfChanged(obj, "TextColor3", (appearance.text or Color3.fromRGB(220,255,228)):Lerp(appearance.accent or Color3.fromRGB(92,255,138), 0.14))
		end
		pcall(function()
			if obj.Name == "CurrentTab" or obj.Name == "Title" or obj.Name == "HeaderText" then
				setIfChanged(obj, "Font", getUIFont(appearance.headerFont))
			else
				setIfChanged(obj, "Font", getUIFont(appearance.uiFont))
			end
		end)
		-- No ugly ellipsis/cutoff anywhere: keep labels clear and readable.
		if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
			pcall(function() obj.TextTruncate = Enum.TextTruncate.None end)
			if obj.Name == "TabSwitcherName" then
				obj.TextWrapped = false
				obj.AutomaticSize = Enum.AutomaticSize.None
			elseif obj.Name == "ToggleName" or obj.Name == "ButtonInteract" or obj.Name == "DropdownName"
				or obj.Name == "SliderName" or obj.Name == "OptionName" or obj.Name == "KeybindName" then
				setIfChanged(obj, "TextWrapped", false)
				pcall(function() setIfChanged(obj, "TextTruncate", Enum.TextTruncate.None) end)
			elseif obj.Name == "LabelText" or obj.Name == "SubLabel" or obj.Name == "ParagraphBody"
				or obj.Name == "ParagraphHeader" then
				obj.TextWrapped = true
			end
		end

		local headerTint = appearance.text:Lerp(appearance.accent, 0.35)
		if obj.Name == "HeaderText" or obj.Name == "Title" or obj.Name == "ParagraphHeader" then
			setIfChanged(obj, "TextColor3", headerTint or (appearance.text or Color3.fromRGB(220,255,228)))
		elseif obj.Name == "CurrentTab" then
			-- current tab label: centered, larger, readable, clearly indicates active tab
			obj.Text = tostring(obj.Text or activeTabName or "Menu")
			setIfChanged(obj, "TextColor3", (appearance.text or Color3.fromRGB(220,255,228)):Lerp(appearance.accent or Color3.fromRGB(92,255,138), 0.08))
			obj.TextXAlignment = Enum.TextXAlignment.Center
			obj.TextYAlignment = Enum.TextYAlignment.Center
			obj.TextWrapped = false
			pcall(function() obj.TextTruncate = Enum.TextTruncate.None end)
			pcall(function() setIfChanged(obj, "Font", getUIFont(appearance.headerFont)) end)
			setIfChanged(obj, "TextSize", (UI_PRESETS[appearance.uiPreset] and UI_PRESETS[appearance.uiPreset].headerTextSize) or 20)
			obj.TextStrokeTransparency = 0.18
			obj.TextStrokeColor3 = Color3.new(0, 0, 0)
			obj.AnchorPoint = Vector2.new(0.5, 0.5)
			obj.Position = UDim2.new(0.5, -28, 0.5, -2) -- centered, slight left bias to clear min/X buttons
			obj.Size = UDim2.new(1, -140, 0, 28)
			obj.BackgroundTransparency = 1
			obj.ZIndex = 20
			obj.ClipsDescendants = false

			-- underline indicator (not touching text) to show active tab clearly
			local parent = obj.Parent
			if parent and parent:IsA("GuiObject") then
				local line = parent:FindFirstChild("SoyHubCurrentTabLine")
				if not line then
					line = Instance.new("Frame")
					line.Name = "SoyHubCurrentTabLine"
					line.BorderSizePixel = 0
					line.AnchorPoint = Vector2.new(0.5, 0)
					line.ZIndex = 20
					line.Parent = parent
					local corner = Instance.new("UICorner")
					corner.CornerRadius = UDim.new(1, 0)
					corner.Parent = line
				end
				updateCurrentTabLine(obj, line)
			end
		elseif obj.Name == "TabSwitcherName" then
			local active = obj.Parent and obj.Parent:FindFirstChild("TabSwitcherName") == obj and string.lower(obj.Text) == string.lower(activeTabName)
			setIfChanged(obj, "TextColor3", active and headerTint or appearance.dim)
		elseif obj.Name == "Subtitle" or obj.Name == "SubLabel" or obj.Name == "LabelText"
			or obj.Name == "ParagraphBody" or obj.Name == "Username" or obj.Name == "OptionName"
			or obj.Name == "KeybindName" then
			setIfChanged(obj, "TextColor3", appearance.dim)
		else
			setIfChanged(obj, "TextColor3", appearance.text)
		end
		local presetNow = UI_PRESETS[appearance.uiPreset]
		local targetSize = (STATE.textSizeTargets or {})[obj.Name]
		if obj.Name == "Title" then
			targetSize = (presetNow and presetNow.titleSize) or 16
		elseif obj.Name == "TabSwitcherName" then
			targetSize = (presetNow and presetNow.tabSize) or 13
			obj.TextWrapped = false
			pcall(function() obj.TextTruncate = Enum.TextTruncate.None end)
		elseif obj.Name == "CurrentTab" then
			targetSize = (presetNow and presetNow.headerTextSize) or 20
		end
		if obj.Name == "HeaderText" then
			local raw = tostring(obj.Text or "")
			local up = string.upper(raw)
			if raw ~= up then setIfChanged(obj, "Text", up) end
			setIfChanged(obj, "TextXAlignment", Enum.TextXAlignment.Left)
			setIfChanged(obj, "Position", UDim2.new(0, 8, 0, 0))
			setIfChanged(obj, "Size", UDim2.new(1, -16, 0, 0))
		end
		if targetSize then
			setIfChanged(obj, "TextSize", targetSize)
		else
			local baseSize = obj:GetAttribute("SoyHubBaseText")
			if baseSize == nil then
				baseSize = obj.TextSize
				obj:SetAttribute("SoyHubBaseText", baseSize)
			end
			local cap = 13
			if obj.Name == "Title" then cap = (presetNow and presetNow.titleSize) or 16
			elseif obj.Name == "HeaderText" or obj.Name == "ParagraphHeader" then cap = 13
			elseif obj.Name == "Subtitle" or obj.Name == "ParagraphBody" or obj.Name == "SubLabel" or obj.Name == "LabelText" then cap = 12
			elseif obj.Name == "TabSwitcherName" then
				cap = (presetNow and presetNow.tabSize) or 13
				obj.TextWrapped = false
				pcall(function() obj.TextTruncate = Enum.TextTruncate.None end)
			end
			setIfChanged(obj, "TextSize", math.clamp(baseSize, 10, cap))
		end
	end

	local t = obj.BackgroundTransparency
	local structural = false
	local target, targetT

	if obj == base then
		structural, target, targetT = true, appearance.base, (appearance.glass and appearance.bgT or 0)
	elseif obj.Name == "Sidebar" and obj.Parent == base then
		structural, target, targetT = true, appearance.sidebar, (appearance.glass and appearance.panelT or 0)
	elseif obj.Name == "GlobalSettings" and obj.Parent == base then
		structural, target, targetT = true, appearance.sidebar, (appearance.glass and appearance.panelT or 0)
	elseif obj.Name == "Content" and obj.Parent == base then
		structural, target, targetT = true, appearance.content, (appearance.glass and appearance.panelT or 0)
	elseif (obj.Name == "Topbar" or obj.Name == "Information" or obj.Name == "TitleFrame" or obj.Name == "WindowControls") and isInside(obj, "Base") then
		structural, target, targetT = true, appearance.sidebar, (appearance.glass and appearance.panelT or 0)
		if obj.Name == "Topbar" or obj.Name == "Information" then
			targetT = (appearance.glass and appearance.panelT or 0)
		end
	elseif obj.Name == "Section" and isInside(obj, "ElementsScrolling") then
		structural, target, targetT = true, appearance.section, (appearance.glass and appearance.sectionT or 0)
	elseif obj.Name == "Divider" then
		structural, target, targetT = true, accentMix(0.85), 0
	elseif obj.Name == "TabSwitcher" and isInside(obj, "TabSwitchers") then
		local nameObj = obj:FindFirstChild("TabSwitcherName")
		local active = nameObj and string.lower(nameObj.Text) == string.lower(activeTabName)
		structural, target, targetT = true, (active and accentMix(0.82) or appearance.sidebar), (appearance.glass and (active and 0.10 or 0.30) or 0)
		-- keep tabs clean/readable
		if obj:IsA("GuiObject") then
			obj.Size = UDim2.new(1, 0, 0, 34)
			obj.AutomaticSize = Enum.AutomaticSize.None
			obj.ClipsDescendants = false
		end

		local wrap, icon = setupTabIcon(obj, nameObj and nameObj.Text or "")
		if wrap then
			pcall(function() wrap.BackgroundColor3 = active and (appearance.accent or Color3.fromRGB(92,255,138)):Lerp(appearance.input or Color3.fromRGB(16,30,22), 0.78) or (appearance.input or Color3.fromRGB(16,30,22)) end)
			wrap.BackgroundTransparency = active and 0.10 or (appearance.glass and 0.30 or 0.12)
		end
		if icon then
			icon.ImageColor3 = active and appearance.text:Lerp(appearance.accent, 0.10) or appearance.dim
		end
		if nameObj and nameObj:IsA("TextLabel") then
			setIfChanged(nameObj, "TextColor3", active and appearance.text:Lerp(appearance.accent, 0.35) or appearance.dim)
		end

		local stroke = obj:FindFirstChild("TabSwitcherUIStroke")
		if stroke and stroke:IsA("UIStroke") then
			pcall(function() stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border end)
		end
	elseif obj.Name == "SoyHubTabIconWrap" or obj.Name == "SoyHubTabIcon" then
		-- styled by TabSwitcher block
		return
	elseif obj.Name == "SoyHubMinBtn" or obj.Name == "SoyHubCloseBtn" then
		structural, target, targetT = true, appearance.input, 0
	elseif t > 0 and t < 1 and not isInside(obj, "SoyHubBgLayer") and not isInside(obj, "SoyHubAmbient") and not isInside(obj, "SoyHubGlow") and obj.Name ~= "SoyHubIntro" then
		if obj.Name == "Line" then
			target, targetT = lightGreen(), 0.45
		elseif obj.Name == "SoyHubDivider" then
			target, targetT = lightGreen(), 0.62
		elseif obj.Name == "SoyHubHeaderDivider" then
			target, targetT = lightGreen(), 0.35
		elseif obj.Name == "ColorPicker" or obj.Name == "Prompt" or obj.Name == "NotificationsFrame" then
			target, targetT = appearance.sidebar, (appearance.glass and 0.10 or 0)
		elseif isText(obj) then
			target, targetT = appearance.input, (appearance.glass and appearance.inputT or 0)
		elseif obj:IsA("ScrollingFrame") then
			target, targetT = appearance.content, 1
		else
			target, targetT = appearance.section, (appearance.glass and appearance.sectionT or 0)
		end
	end

	if structural or target then
		setIfChanged(obj, "BackgroundTransparency", targetT or 0)
		setIfChanged(obj, "BackgroundColor3", target or appearance.section)
	end

	if obj == base then
		local existing = base:FindFirstChild("SoyHubGradient")
		if appearance.gradient then
			if not existing or not existing:IsA("UIGradient") then
				if existing then existing:Destroy() end
				existing = Instance.new("UIGradient")
				existing.Name = "SoyHubGradient"
				existing.Parent = base
			end
			styleObject(existing, base)
		elseif existing then
			existing:Destroy()
		end
	end
end

local refreshCustomControls

local function applyMenuSize()
	appearance.width = math.clamp(math.floor((tonumber(appearance.width) or DEFAULT_W) + 0.5), 640, 1200)
	appearance.height = math.clamp(math.floor((tonumber(appearance.height) or DEFAULT_H) + 0.5), 480, 950)
	if STATE.lastMenuScale ~= appearance.scale then
		STATE.lastMenuScale = appearance.scale
		pcall(function() Window:SetScale(appearance.scale / 100) end)
	end
	if STATE.lastMenuW ~= appearance.width or STATE.lastMenuH ~= appearance.height then
		STATE.lastMenuW, STATE.lastMenuH = appearance.width, appearance.height
		pcall(function() Window:SetSize(UDim2.fromOffset(appearance.width, appearance.height)) end)
	end
end

local function ensureGlow()
	local gui = getMaclibScreenGui()
	local base = getBase()
	if not gui or not base then return nil end
	-- put glow INSIDE Base so it follows menu movement exactly (no lag/offset behind)
	local glow = base:FindFirstChild("SoyHubGlow")
	if not glow then
		glow = Instance.new("Frame")
		glow.Name = "SoyHubGlow"
		glow.BackgroundTransparency = 1
		glow.BorderSizePixel = 0
		glow.ZIndex = 0
		glow.Parent = base

		-- soft border glow (layered, blurred feel) around the edge
		local layers = {
			{expand = 10, transparency = 0.90},
			{expand = 7,  transparency = 0.86},
			{expand = 4,  transparency = 0.82},
			{expand = 2,  transparency = 0.76},
		}
		for i, l in ipairs(layers) do
			local f = Instance.new("Frame")
			f.Name = "GlowLayer" .. i
			pcall(function() f.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
			f.BackgroundTransparency = l.transparency
			f.BorderSizePixel = 0
			f.ZIndex = 0
			f.Parent = glow
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = 2
			stroke.Transparency = l.transparency
			stroke.Color = appearance.accent or Color3.fromRGB(92,255,138)
			stroke.Parent = f
			f:SetAttribute("Expand", l.expand)
		end
	end
	return glow
end

local function enforceDropdownChecks(base)
	for _, dd in ipairs(base:GetDescendants()) do
		if dd:IsA("Frame") and dd.Name == "Dropdown" then
			local nameLbl = dd:FindFirstChild("DropdownName")
			if nameLbl and nameLbl:IsA("TextLabel") then
				local txt = tostring(nameLbl.Text or "")
				local selectedStr = string.match(txt, "\226\128\162%s*(.+)$")
				local selected = {}
				if selectedStr then
					for part in string.gmatch(selectedStr, "[^,]+") do
						selected[string.match(part, "^%s*(.-)%s*$")] = true
					end
				end
				local list = dd:FindFirstChild("DropdownFrame")
				if list then
					for _, opt in ipairs(list:GetChildren()) do
						if opt:IsA("TextButton") and opt.Name == "Option" then
							local optName = opt:FindFirstChild("OptionName")
							local check = opt:FindFirstChild("Checkmark")
							local isSel = optName and selected[string.match(tostring(optName.Text or ""), "^%s*(.-)%s*$")] == true
							if check and check:IsA("TextLabel") then
								local wantT = isSel and 0 or 1
								if check.TextTransparency ~= wantT then check.TextTransparency = wantT end
								-- Deliberately do NOT write Checkmark.Size: MacLib tweens its
								-- width to animate the tick. Option labels are decoupled from
								-- that tween below (the option UIListLayout is removed).
							end
							if optName and optName:IsA("TextLabel") then
								local wantT = isSel and 0.2 or 0.5
								if optName.TextTransparency ~= wantT then optName.TextTransparency = wantT end
								-- Fixed label column, independent of the animated checkmark.
								setIfChanged(optName, "AnchorPoint", Vector2.new(0, 0.5))
								setIfChanged(optName, "Position", UDim2.new(0, 22, 0.5, 0))
								setIfChanged(optName, "TextXAlignment", Enum.TextXAlignment.Left)
								local rw = opt.AbsoluteSize.X
								if rw < 80 then rw = 255 end
								fitTextSize(optName, 13, 11, math.max(80, rw - 50), 2)
							end
							WidgetKit.dressDropdownOption(opt)
						end
					end
				end
				WidgetKit.dressDropdownWidget(dd)
			end
		end
	end
end

local optionKinds = { Toggle = true, Dropdown = true, Slider = true, Button = true, Colorpicker = true, Keybind = true }
local normalizeSpacing

-- Maclib hard-codes the slider value box to 41px, so 3+ digit values with a suffix get clipped
-- ("280 studs" only showed "0 studs", "40 studs/s" only "studs/s", "20000 studs" -> "0 studs").
-- Size the box to the text with room for up to 4-digit numbers (what the probe measures), and
-- re-fit whenever the text changes. The slider bar sits in the same right-aligned UIListLayout,
-- so it slides left by the same amount on its own.
local function sizeSliderValueBox(d)
	if not d or not d.Parent then return end
	local txt = tostring(d.Text or "")
	local probe, longest = txt, 0
	for run in string.gmatch(txt, "%d+") do
		if #run > longest then longest = #run end
	end
	if longest > 0 then
		probe = string.gsub(txt, "%d+", string.rep("8", math.max(3, longest)))
	end
	-- When this runs from the DescendantAdded pass the TextBox still has Maclib's default
	-- FontFace (d.Font not usable yet), so measure with the hub UI font that will be applied.
	local font = d.Font
	local okF, hubFont = pcall(getUIFont, appearance.uiFont)
	if okF and hubFont then font = hubFont end
	local w = 41
	local ok, sz = pcall(function()
		return TextService:GetTextSize(probe, 11, font, Vector2.new(2000, 80))
	end)
	if ok and sz and sz.X then
		w = math.clamp(math.ceil(sz.X) + 10, 41, 86)
	end
	setIfChanged(d, "Size", UDim2.fromOffset(w, 21))
end

local function ensureSliderValueFits(d)
	if not d or d:GetAttribute("SoyHubFitHook") then return end
	d:SetAttribute("SoyHubFitHook", true)
	pcall(function()
		d:GetPropertyChangedSignal("Text"):Connect(function()
			if STATE.styleBusy then return end
			pcall(sizeSliderValueBox, d)
		end)
	end)
end

local function normalizeElementLayout(base)
	-- single pass: padding, centered text, row alignment, sharp dividers
	for _, d in ipairs(base:GetDescendants()) do
		if d:IsA("UIPadding") and (d.Name == "SectionUIPadding" or d.Name == "DropdownUIPadding") then
			setIfChanged(d, "PaddingLeft", UDim.new(0, 8))
			setIfChanged(d, "PaddingRight", UDim.new(0, 8))
		elseif d:IsA("Frame") and d.Name == "Section" then
			for _, row in ipairs(d:GetChildren()) do
				if row:IsA("Frame") and optionKinds[row.Name] and row.Name ~= "Dropdown" then
					local div = row:FindFirstChild("SoyHubDivider")
					if not div then
						div = Instance.new("Frame")
						div.Name = "SoyHubDivider"
						div.BorderSizePixel = 0
						div.ZIndex = 2
						div.Parent = row
					end
					setIfChanged(div, "Position", UDim2.new(0, 8, 1, -1))
					setIfChanged(div, "Size", UDim2.new(1, -16, 0, 1))
					setIfChanged(div, "BackgroundColor3", lightGreen())
					setIfChanged(div, "BackgroundTransparency", 0.68)
				end
			end
		elseif d:IsA("Frame") and d.Name == "Header" then
			local hdiv = d:FindFirstChild("SoyHubHeaderDivider")
			if not hdiv then
				hdiv = Instance.new("Frame")
				hdiv.Name = "SoyHubHeaderDivider"
				hdiv.BorderSizePixel = 0
				hdiv.ZIndex = 2
				hdiv.Parent = d
			end
			setIfChanged(hdiv, "Position", UDim2.new(0, 8, 1, 5))
			setIfChanged(hdiv, "Size", UDim2.new(1, -16, 0, 1))
			setIfChanged(hdiv, "BackgroundColor3", lightGreen())
			setIfChanged(hdiv, "BackgroundTransparency", 0.42)
		elseif d:IsA("Frame") and d.Name == "Toggle" and d:FindFirstChild("ToggleName") then
			local nameObj = d:FindFirstChild("ToggleName")
			local icon = d:FindFirstChild("SoyHubFeatureIcon")
			local badge = d:FindFirstChild("SoyHubBindBadge")
			local sw = d:FindFirstChild("Toggle")
			if icon then
				setIfChanged(icon, "AnchorPoint", Vector2.new(0, 0.5))
				setIfChanged(icon, "Position", UDim2.new(0, 8, 0.5, 0))
				setIfChanged(icon, "Size", UDim2.fromOffset(15, 15))
			end
			if badge then
				setIfChanged(badge, "AnchorPoint", Vector2.new(1, 0.5))
				setIfChanged(badge, "Position", UDim2.new(1, WidgetKit.SWITCH_BADGE_RIGHT, 0.5, 0))
				setIfChanged(badge, "Size", UDim2.fromOffset(40, 18))
				setIfChanged(badge, "TextSize", 9.5)
			end
			if sw and sw:IsA("GuiObject") then
				setIfChanged(sw, "AnchorPoint", Vector2.new(1, 0.5))
				setIfChanged(sw, "Position", UDim2.new(1, WidgetKit.SWITCH_RIGHT, 0.5, 0))
				setIfChanged(sw, "Size", UDim2.fromOffset(WidgetKit.SWITCH_W, WidgetKit.SWITCH_H))
			end
			if nameObj then
				local startX = icon and 27 or 8
				local reserve = badge and (WidgetKit.SWITCH_BADGE_RESERVE + startX) or (WidgetKit.SWITCH_LABEL_RESERVE + startX)
				setIfChanged(nameObj, "AnchorPoint", Vector2.new(0, 0.5))
				setIfChanged(nameObj, "Position", UDim2.new(0, startX, 0.5, 0))
				setIfChanged(nameObj, "Size", UDim2.new(1, -reserve, 1, 0))
				setIfChanged(nameObj, "TextWrapped", false)
				setIfChanged(nameObj, "TextXAlignment", Enum.TextXAlignment.Left)
				setIfChanged(nameObj, "TextYAlignment", Enum.TextYAlignment.Center)
				pcall(function() setIfChanged(nameObj, "TextTruncate", Enum.TextTruncate.None) end)
				local rowW = d.AbsoluteSize.X
				if rowW < 80 then rowW = 271 end
				fitTextSize(nameObj, 13, 11, math.max(80, rowW - reserve), 2)
			end
		elseif d:IsA("ImageLabel") and d.Name == "DropdownImage" then
			setIfChanged(d, "AnchorPoint", Vector2.new(1, 0))
			setIfChanged(d, "Position", UDim2.new(1, -6, 0, 12))
			setIfChanged(d, "Size", UDim2.fromOffset(14, 14))
			setIfChanged(d, "ImageColor3", lightGreen())
		elseif d:IsA("TextButton") and d.Name == "Interact" and d.Parent and d.Parent.Name == "Dropdown" then
			setIfChanged(d, "AnchorPoint", Vector2.new(0, 0))
			setIfChanged(d, "Position", UDim2.new(0, 0, 0, 0))
			setIfChanged(d, "Size", UDim2.new(1, 0, 0, 38))
		elseif isText(d) then
			if d.Name == "DropdownName" then
				setIfChanged(d, "AnchorPoint", Vector2.new(0, 0))
				-- Dropdown content is already inset 8px by its UIPadding; keep the
				-- value text on the same baseline as toggles, sliders and buttons.
				setIfChanged(d, "Position", UDim2.new(0, 0, 0, 0))
				-- leave a clear gap before the 3x3 grid dropdown icon (no overlap/squish)
				setIfChanged(d, "Size", UDim2.new(1, -36, 0, 38))
				setIfChanged(d, "TextWrapped", false)
				pcall(function() setIfChanged(d, "TextTruncate", Enum.TextTruncate.None) end)
				fitTextSize(d, 13, 11, nil, 6)
			elseif d.Name == "SliderName" then
				setIfChanged(d, "AnchorPoint", Vector2.new(0, 0.5))
				setIfChanged(d, "Position", UDim2.new(0, 8, 0.5, 0))
				setIfChanged(d, "TextWrapped", false)
				setIfChanged(d, "TextXAlignment", Enum.TextXAlignment.Left)
				pcall(function() setIfChanged(d, "TextTruncate", Enum.TextTruncate.None) end)
				fitTextSize(d, 13, 11, 140, 0)
			elseif d.Name == "KeybindName" then
				setIfChanged(d, "AnchorPoint", Vector2.new(0, 0.5))
				setIfChanged(d, "Position", UDim2.new(0, 8, 0.5, 0))
				setIfChanged(d, "TextWrapped", false)
				setIfChanged(d, "TextXAlignment", Enum.TextXAlignment.Left)
				pcall(function() setIfChanged(d, "TextTruncate", Enum.TextTruncate.None) end)
				fitTextSize(d, 13, 11, 145, 0)
			elseif d.Name == "ButtonInteract" then
				setIfChanged(d, "AnchorPoint", Vector2.new(0, 0))
				setIfChanged(d, "Position", UDim2.new(0, 8, 0, 0))
				setIfChanged(d, "Size", UDim2.new(1, -8, 1, 0))
				setIfChanged(d, "TextWrapped", false)
				setIfChanged(d, "TextXAlignment", Enum.TextXAlignment.Left)
				pcall(function() setIfChanged(d, "TextTruncate", Enum.TextTruncate.None) end)
				local rw = d.Parent and d.Parent.AbsoluteSize.X or 0
				if rw < 80 then rw = 271 end
				fitTextSize(d, 13, 11, math.max(80, rw - 36), 0)
			elseif d.Name == "OptionName" then
				setIfChanged(d, "AnchorPoint", Vector2.new(0, 0.5))
				setIfChanged(d, "Position", UDim2.new(0, 22, 0.5, 0))
				setIfChanged(d, "TextWrapped", false)
				pcall(function() setIfChanged(d, "TextTruncate", Enum.TextTruncate.None) end)
				local rw = d.Parent and d.Parent.AbsoluteSize.X or 0
				if rw < 80 then rw = 255 end
				fitTextSize(d, 13, 11, math.max(80, rw - 50), 2)
			elseif d.Name == "InputField" or d.Name == "SearchBox" then
				setIfChanged(d, "TextWrapped", false)
				pcall(function() setIfChanged(d, "TextTruncate", Enum.TextTruncate.None) end)
				fitTextSize(d, 12, 10, nil, 6)
			elseif d.Name == "SliderValue" then
				setIfChanged(d, "TextWrapped", false)
				pcall(function() setIfChanged(d, "TextTruncate", Enum.TextTruncate.None) end)
				sizeSliderValueBox(d)
				ensureSliderValueFits(d)
				fitTextSize(d, 11, 10, d.Size.X.Offset, 6)
			elseif d.Name == "Checkmark" then
				setIfChanged(d, "AnchorPoint", Vector2.new(0, 0.5))
				setIfChanged(d, "Position", UDim2.new(0, 0, 0.5, 0))
				setIfChanged(d, "TextSize", 13)
				setIfChanged(d, "TextColor3", lightGreen())
			elseif d.Name == "ParagraphBody" or d.Name == "SubLabel" or d.Name == "LabelText" then
				setIfChanged(d, "TextSize", 12)
				setIfChanged(d, "TextWrapped", true)
			elseif d.Name == "HeaderText" then
				fitTextSize(d, 13, 11, 260, 0)
			end
			if d.Name ~= "Title" then setIfChanged(d, "RichText", false) end
			if d.Name == "DropdownName" or d.Name == "SliderName" or d.Name == "ButtonInteract"
				or d.Name == "OptionName" or d.Name == "KeybindName" then
				setIfChanged(d, "TextXAlignment", Enum.TextXAlignment.Left)
			elseif d.Name == "HeaderText" then
				setIfChanged(d, "TextXAlignment", Enum.TextXAlignment.Left)
			elseif d.Name == "SliderValue" then
				setIfChanged(d, "TextXAlignment", Enum.TextXAlignment.Right)
			end
		end
	end
	for _, d in ipairs(base:GetDescendants()) do
		if d:IsA("Frame") and d.Name == "Dropdown" then
			pcall(WidgetKit.dressDropdownWidget, d)
		elseif d:IsA("TextButton") and d.Name == "Option" then
			pcall(WidgetKit.dressDropdownOption, d)
		elseif d:IsA("ImageButton") and d.Name == "Toggle" and d.Parent and d.Parent.Name == "Toggle" then
			pcall(paintSwitch, d)
		end
	end
	normalizeSpacing(base)
end

function normalizeSpacing(root)
	local base = getBase()
	local scrolling = base and base:FindFirstChild("Content")
		and base.Content:FindFirstChild("Elements")
		and base.Content.Elements:FindFirstChild("ElementsScrolling")
	if not scrolling then return end
	local function applyTo(o)
		if (o.Name == "ElementsScrollingUIPadding" or (o.Name == "UIPadding" and o.Parent and o.Parent.Name == "ElementsScrolling")) and o:IsA("UIPadding") then
			setIfChanged(o, "PaddingLeft", UDim.new(0, 14))
			setIfChanged(o, "PaddingRight", UDim.new(0, 14))
			setIfChanged(o, "PaddingTop", UDim.new(0, 14))
			setIfChanged(o, "PaddingBottom", UDim.new(0, 18))
		elseif (o.Name == "ElementsScrollingUIListLayout" or (o.Name == "UIListLayout" and o.Parent and o.Parent.Name == "ElementsScrolling")) and o:IsA("UIListLayout") then
			setIfChanged(o, "Padding", UDim.new(0, 20))
		elseif ((o.Name == "LeftUIListLayout" or o.Name == "RightUIListLayout") or (o:IsA("UIListLayout") and o.Parent and (o.Parent.Name == "Left" or o.Parent.Name == "Right"))) and o:IsA("UIListLayout") then
			setIfChanged(o, "Padding", UDim.new(0, 18))
		elseif o.Name == "SectionUIPadding" and o:IsA("UIPadding") then
			setIfChanged(o, "PaddingLeft", UDim.new(0, 10))
			setIfChanged(o, "PaddingRight", UDim.new(0, 10))
			setIfChanged(o, "PaddingTop", UDim.new(0, 16))
			setIfChanged(o, "PaddingBottom", UDim.new(0, 16))
		elseif o.Name == "SectionUIListLayout" and o:IsA("UIListLayout") then
			setIfChanged(o, "Padding", UDim.new(0, 9))
		elseif o:IsA("UIPadding") and o.Parent and o.Parent.Name == "Header" then
			setIfChanged(o, "PaddingBottom", UDim.new(0, 10))
		end
	end
	if root == base or root == scrolling then
		-- apply to scrolling's own direct padding/layout too
		local sp = scrolling:FindFirstChildOfClass("UIPadding")
		if sp then applyTo(sp) end
		local sl = scrolling:FindFirstChildOfClass("UIListLayout")
		if sl then applyTo(sl) end
		for _, d in ipairs(scrolling:GetDescendants()) do applyTo(d) end
	else
		applyTo(root)
		for _, d in ipairs(root:GetDescendants()) do applyTo(d) end
	end
end

-- Smooth bold emblem "Super S" ribbon: sharp tapered tips, dark outline and a
-- soft bevel highlight â€” same green shade, no crude sticks, no animation.
local superSRibbon = {
	{ 0.94, 0.14, 0.58 }, { 0.78, 0.07, 0.88 }, { 0.55, 0.07, 1.00 },
	{ 0.34, 0.12, 1.00 }, { 0.20, 0.24, 0.96 }, { 0.22, 0.37, 0.90 },
	{ 0.40, 0.45, 0.94 }, { 0.62, 0.52, 1.00 }, { 0.80, 0.61, 0.98 },
	{ 0.84, 0.75, 0.92 }, { 0.70, 0.88, 0.90 }, { 0.48, 0.93, 0.92 },
	{ 0.26, 0.90, 0.80 }, { 0.09, 0.80, 0.52 },
}
local function superSSegment(host, name, z)
	local f = host:FindFirstChild(name)
	if not f then
		f = Instance.new("Frame")
		f.Name = name
		f.BorderSizePixel = 0
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.ZIndex = z
		f.Parent = host
	end
	return f
end
local function superSCorner(frame, radius)
	local c = frame:FindFirstChildOfClass("UICorner")
	if not c then c = Instance.new("UICorner"); c.Parent = frame end
	c.CornerRadius = UDim.new(0, radius)
end
local function layoutSuperS(host, w, h, thick, strokeName)
	local accent = appearance.accent or Color3.fromRGB(92, 255, 138)
	local outlineCol = accent:Lerp(Color3.fromRGB(8, 18, 12), 0.72)
	local bevelCol = accent:Lerp(Color3.new(1, 1, 1), 0.35)
	for i = 1, #superSRibbon - 1 do
		local a, b = superSRibbon[i], superSRibbon[i + 1]
		local x1, y1, t1 = a[1] * w, a[2] * h, a[3]
		local x2, y2, t2 = b[1] * w, b[2] * h, b[3]
		local dx, dy = x2 - x1, y2 - y1
		local len = math.sqrt(dx * dx + dy * dy)
		local ang = math.deg(math.atan2(dy, dx))
		local mx, my = (x1 + x2) * 0.5, (y1 + y2) * 0.5
		local t = (t1 + t2) * 0.5 * thick

		-- crisp dark emblem border
		local ov = superSSegment(host, strokeName .. "O" .. i, host.ZIndex + 1)
		setIfChanged(ov, "Size", UDim2.fromOffset(len + t + 5, t + 5))
		setIfChanged(ov, "Position", UDim2.fromOffset(mx, my))
		setIfChanged(ov, "Rotation", ang)
		setIfChanged(ov, "BackgroundColor3", outlineCol)
		setIfChanged(ov, "BackgroundTransparency", 0)
		superSCorner(ov, (t + 5) * 0.5)

		-- smooth bold green ribbon
		local f = superSSegment(host, strokeName .. i, host.ZIndex + 2)
		setIfChanged(f, "Size", UDim2.fromOffset(len + t, t))
		setIfChanged(f, "Position", UDim2.fromOffset(mx, my))
		setIfChanged(f, "Rotation", ang)
		setIfChanged(f, "BackgroundColor3", accent)
		setIfChanged(f, "BackgroundTransparency", 0)
		superSCorner(f, t * 0.5)

		-- subtle top bevel highlight
		local hi = superSSegment(host, strokeName .. "H" .. i, host.ZIndex + 3)
		setIfChanged(hi, "Size", UDim2.fromOffset(len * 0.86, math.max(1.5, t * 0.24)))
		setIfChanged(hi, "Position", UDim2.fromOffset(mx - 1, my - t * 0.24))
		setIfChanged(hi, "Rotation", ang)
		setIfChanged(hi, "BackgroundColor3", bevelCol)
		setIfChanged(hi, "BackgroundTransparency", 0.42)
		superSCorner(hi, t * 0.12)
	end
end
-- Preset "S" emblems. The classic ribbon stays default; other presets are
-- drawn as crisp glyph logos with outlines / gradients / layered depth.
-- Stored on STATE so the main chunk stays under Luau's 200-local limit.
STATE.sLogoStyles = { "Ribbon S", "Neon Bold", "Hollow Neon", "Gradient S", "Glitch S" }
function STATE.isKnownLogoStyle(style)
	for _, s in ipairs(STATE.sLogoStyles or {}) do
		if s == style then return true end
	end
	return false
end
function STATE.getLogoFont()
	local ok, f = pcall(function() return Enum.Font.GothamBlack end)
	if ok and f then return f end
	ok, f = pcall(function() return Enum.Font.GothamBold end)
	return (ok and f) or Enum.Font.Code
end
function STATE.logoAccentKey(accent)
	accent = accent or Color3.fromRGB(92, 255, 138)
	return string.format("%.3f_%.3f_%.3f", accent.R, accent.G, accent.B)
end
function STATE.addLogoText(host, name, color, strokeCol, strokeThick, ox, oy, z, gradient)
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = UDim2.new(0.5, ox, 0.5, oy)
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	lbl.Text = "S"
	lbl.Font = STATE.getLogoFont()
	lbl.TextColor3 = color
	lbl.TextScaled = true
	lbl.TextWrapped = false
	lbl.TextXAlignment = Enum.TextXAlignment.Center
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.RichText = false
	lbl.ZIndex = host.ZIndex + z
	lbl.Parent = host
	if strokeThick and strokeThick > 0 then
		local st = Instance.new("UIStroke")
		st.Color = strokeCol or Color3.new(0, 0, 0)
		st.Thickness = strokeThick
		st.Transparency = 0
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		st.Parent = lbl
	end
	if gradient then
		local g = Instance.new("UIGradient")
		g.Color = gradient
		g.Rotation = 35
		g.Parent = lbl
	end
	return lbl
end
function STATE.layoutLogoStyle(host, w, h, thick, style, strokeName, isMini)
	if not style or style == "Ribbon S" or not STATE.isKnownLogoStyle(style) then
		layoutSuperS(host, w, h, thick, strokeName)
		return
	end
	-- Every preset is drawn from the exact same ribbon geometry as the default
	-- Ribbon S and kept inside the same w x h emblem box, so big + mini logos
	-- share identical sizing, alignment and crooked placement.
	for _, c in ipairs(host:GetChildren()) do pcall(function() c:Destroy() end) end
	local accent = appearance.accent or Color3.fromRGB(92, 255, 138)
	local dark = appearance.base or Color3.fromRGB(6, 10, 8)
	local white = Color3.new(1, 1, 1)
	local hue, sat = Color3.toHSV(accent)
	local s = isMini and 0.36 or 1
	local outlineCol = accent:Lerp(dark, 0.80)
	local total = #superSRibbon - 1

	local function addSeg(name, len, t, mx, my, ang, z, col, trans, radius)
		local f = Instance.new("Frame")
		f.Name = strokeName .. name
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Size = UDim2.fromOffset(math.max(1, len), math.max(1, t))
		f.Position = UDim2.fromOffset(mx, my)
		f.Rotation = ang
		f.BorderSizePixel = 0
		f.BackgroundColor3 = col
		f.BackgroundTransparency = trans or 0
		f.ZIndex = host.ZIndex + z
		f.Parent = host
		superSCorner(f, math.max(1, radius))
		return f
	end

	local function build(prefix, scale, ox, oy, thickMul, colorFn, opts)
		opts = opts or {}
		local pad = (opts.pad or 0) * s
		local alpha = opts.alpha or 0
		local z0 = opts.z or 1
		local fitScale = scale * (isMini and 0.90 or 1)
		for i = 1, total do
			local a, b = superSRibbon[i], superSRibbon[i + 1]
			local x1 = (0.5 + (a[1] - 0.5) * fitScale) * w + ox * s
			local y1 = (0.5 + (a[2] - 0.5) * fitScale) * h + oy * s
			local x2 = (0.5 + (b[1] - 0.5) * fitScale) * w + ox * s
			local y2 = (0.5 + (b[2] - 0.5) * fitScale) * h + oy * s
			local dx, dy = x2 - x1, y2 - y1
			local len = math.sqrt(dx * dx + dy * dy)
			local ang = math.deg(math.atan2(dy, dx))
			local mx, my = (x1 + x2) * 0.5, (y1 + y2) * 0.5
			local t = (a[3] + b[3]) * 0.5 * thick * thickMul
			local frac = (i - 1) / math.max(1, total - 1)
			local col = colorFn and colorFn(i, frac) or accent
			if opts.outline then
				addSeg(prefix .. "O" .. i, len + t + pad, t + pad, mx, my, ang, z0, opts.outlineCol or outlineCol, opts.outlineTrans or 0.06, (t + pad) * 0.5)
			end
			addSeg(prefix .. "M" .. i, len + t, t, mx, my, ang, z0 + 1, col, alpha, t * (opts.radiusMul or 0.5))
			if opts.bevel then
				addSeg(prefix .. "H" .. i, len * 0.86, math.max(1.2, t * 0.22), mx, my - t * 0.24, ang, z0 + 2, opts.bevelCol or white, opts.bevelTrans or 0.42, t * 0.12)
			end
		end
	end

	if style == "Neon Bold" then
		build("Glow", 0.96, 0, 0, 1.55, function() return accent:Lerp(white, 0.12) end, { alpha = 0.74, z = 0 })
		build("Rib", 0.95, 0, 0, 1.12, function() return accent end, { outline = true, pad = 6, z = 5, bevel = true, bevelCol = white, bevelTrans = 0.18 })
	elseif style == "Hollow Neon" then
		build("Glow", 0.96, 0, 0, 1.42, function() return accent end, { alpha = 0.78, z = 0 })
		build("Out", 0.95, 0, 0, 1.12, function() return accent end, { outline = true, pad = 6, z = 4 })
		build("In", 0.95, 0, 0, 0.46, function() return dark end, { z = 7 })
	elseif style == "Gradient S" then
		build("Sh", 0.95, 3, 4, 1.0, function() return dark:Lerp(accent, 0.22) end, { alpha = 0.25, z = 0 })
		local function gradColor(_, frac)
			local hh = (hue + 0.20 * frac) % 1
			return Color3.fromHSV(hh, math.clamp(sat * 0.82 + 0.10, 0.25, 0.92), 1)
		end
		build("Rib", 0.94, 0, 0, 1.10, gradColor, { outline = true, pad = 6, z = 5, bevel = true, bevelCol = white, bevelTrans = 0.30 })
	else -- Glitch S
		local ghostA = Color3.fromHSV((hue + 0.58) % 1, math.clamp(sat * 0.9, 0.5, 0.95), 1)
		local ghostB = Color3.fromHSV((hue + 0.83) % 1, math.clamp(sat * 0.9, 0.5, 0.95), 1)
		build("GA", 0.93, -4.5, -2.5, 0.95, function() return ghostA end, { alpha = 0.45, z = 0 })
		build("GB", 0.93, 4.5, 2.5, 0.95, function() return ghostB end, { alpha = 0.45, z = 1 })
		build("Rib", 0.94, 0, 0, 1.04, function() return accent end, { outline = true, pad = 6, z = 5, bevel = true, bevelCol = white, bevelTrans = 0.22 })
	end
end

local function ensureSuperSLogo(sidebar)
	if not sidebar then return end
	local sg = sidebar:FindFirstChild("SidebarGroup")
	local ui = sg and sg:FindFirstChild("UserInfo")
	if ui then ui.Visible = false end
	local tabs = sg and sg:FindFirstChild("TabSwitchers")
	local sw = sidebar.AbsoluteSize.X
	local baseW = math.clamp(math.floor(sw * 0.66), 120, 172)
	-- hold the logo at the biggest size the old pulse reached, standing still and slightly crooked
	local stillScale = 1.032
	local logoW = math.floor(baseW * stillScale + 0.5)
	local logoH = math.floor(baseW * 0.78 * stillScale + 0.5)
	local thick = math.max(6, math.floor(baseW * 0.075 * stillScale + 0.5))
	local host = sg or sidebar
	local style = appearance.logoStyle or "Ribbon S"
	if not STATE.isKnownLogoStyle(style) then style = "Ribbon S" end
	local key = style .. "|" .. STATE.logoAccentKey(appearance.accent)
	local logo = host:FindFirstChild("SoyHubBrandS")
	if logo and logo:GetAttribute("Pattern") ~= key then pcall(function() logo:Destroy() end); logo = nil end
	if not logo then
		logo = Instance.new("Frame")
		logo.Name = "SoyHubBrandS"
		logo:SetAttribute("Pattern", key)
		logo.BackgroundTransparency = 1
		logo.BorderSizePixel = 0
		logo.AnchorPoint = Vector2.new(0.5, 0.5)
		logo.ZIndex = 3
		logo.Parent = host
		STATE.layoutLogoStyle(logo, logoW, logoH, thick, style, "SoyHubBrandSStroke", false)
	end
	STATE.superSLogoInfo = { w = logoW, h = logoH, thick = thick, style = style }
	-- static crooked tilt, no animation loop
	setIfChanged(logo, "Rotation", -9)
	setIfChanged(logo, "Size", UDim2.fromOffset(logoW, logoH))
	setIfChanged(logo, "Position", UDim2.new(0.5, 0, 1, -(logoH * 0.5 + 24)))
	if tabs then setIfChanged(tabs, "Size", UDim2.new(1, 0, 1, -(logoH + 48))) end
end

local function appearanceSignature()
	local a = appearance
	return table.concat({
		tostring(a.theme), tostring(a.uiPreset), tostring(a.accent), tostring(a.base), tostring(a.sidebar),
		tostring(a.section), tostring(a.text), tostring(a.dim), tostring(a.uiFont), tostring(a.headerFont),
		tostring(a.corner), tostring(a.cornerRadius), tostring(a.glass), tostring(a.bgT), tostring(a.panelT),
		tostring(a.width), tostring(a.height), tostring(a.scale), tostring(a.guiGlow), tostring(a.logoStyle),
	}, "|")
end

local function applyAppearance()
	appearance.accent = appearance.accent or Color3.fromRGB(92,255,138)
	appearance.base = appearance.base or Color3.fromRGB(6,10,8)
	appearance.sidebar = appearance.sidebar or Color3.fromRGB(8,14,11)
	appearance.section = appearance.section or Color3.fromRGB(12,22,16)
	appearance.text = appearance.text or Color3.fromRGB(220,255,228)
	appearance.dim = appearance.dim or Color3.fromRGB(110,160,125)
	appearance.input = appearance.input or Color3.fromRGB(16,30,22)
	local gui = getMaclibScreenGui()
	if not gui then return end
	local base = gui:FindFirstChild("Base")
	if not base then return end

	STATE.styleBusy = true
	applyMenuSize()
	local sig = appearanceSignature()
	local full = STATE.forceStyle == true or STATE.lastStyleSig ~= sig
	STATE.forceStyle = nil
	STATE.lastStyleSig = sig

	-- Slim sidebar, but keep title readable (no collapsing/cutoff)
	local sidebar = base:FindFirstChild("Sidebar")
	local content = base:FindFirstChild("Content")
	local targetSidebar = 200
	if sidebar and content then
		local baseW = base.AbsoluteSize.X
		targetSidebar = math.floor(math.clamp(baseW * 0.30, 190, 225) + 0.5)
		if math.abs(sidebar.AbsoluteSize.X - targetSidebar) > 2 then
			sidebar.Size = UDim2.new(0, targetSidebar, 1, 0)
			content.Size = UDim2.new(1, -targetSidebar, 1, 0)
		end
		ensureSuperSLogo(sidebar)
	end

	-- hide Maclib window controls / move icon (we use our own)
	if full then
	for _, d in ipairs(base:GetDescendants()) do
		if (d.Name == "WindowControls" or d.Name == "MoveIcon") and d:IsA("GuiObject") then
			d.Visible = false
			if d.Name == "WindowControls" then d.Size = UDim2.new(1, 0, 0, 0) end
		end
		-- remove Maclib global-settings gear (moved to Menu tab) and its shadowy overlay bits
		if d.Name == "GlobalSettingsButton" and d:IsA("GuiObject") then
			d.Visible = false
		end
		if d.Name == "UserInfo" and d:IsA("GuiObject") then
			d.Visible = false
		end
		if d:IsA("GuiObject") and (d.Name == "AcrylicOverlay" or d.Name == "AcrylicShadow" or d.Name == "Shadow" or d.Name == "DropShadow") then
			d.Visible = false
		end
		if d:IsA("ImageLabel") then
			local img = string.lower(d.Image or "")
			if img:find("shadow") or img:find("blur") then
				if d.AbsolutePosition.Y < (base.AbsolutePosition.Y + 90) and d.AbsolutePosition.X < (base.AbsolutePosition.X + (base.AbsoluteSize.X * 0.75)) then
					d.ImageTransparency = 1
					d.Visible = false
				end
			end
		end
	end
	end

	-- align top header so "SOYHUB UNIVERSAL" sits at the very top-left corner
	-- and matches the topbar/tab-name segment on the right
	local info = sidebar and sidebar:FindFirstChild("Information")
	local holder = info and info:FindFirstChild("InformationHolder")
	local titleFrame = holder and holder:FindFirstChild("TitleFrame")
	local topbar = (base:FindFirstChild("Content") and base.Content:FindFirstChild("Topbar")) or base:FindFirstChild("Topbar")
	local headerH = 52
	if info and info:IsA("GuiObject") then
		info.Position = UDim2.new(0, 0, 0, 0)
		info.Size = UDim2.new(1, 0, 0, headerH)
		info.BackgroundTransparency = (appearance.glass and appearance.panelT or 0)
		pcall(function() info.BackgroundColor3 = appearance.sidebar or Color3.fromRGB(8,14,11) end)
		info.BorderSizePixel = 0
		info.ClipsDescendants = false
	end
	-- kill Maclib top-left shadow/overlay bar that dims the title/notification/account area
	local winControls = base:FindFirstChild("WindowControls", true)
	if winControls and winControls:IsA("GuiObject") then
		winControls.Visible = false
		winControls.BackgroundTransparency = 1
		winControls.Size = UDim2.new(1, 0, 0, 0)
	end
	for _, name in ipairs({"Shadow","DropShadow","AcrylicShadow","AcrylicOverlay","TitlebarShadow","TopbarShadow","Blur","Image"}) do
		local obj = base:FindFirstChild(name, true)
		if obj and obj:IsA("GuiObject") then
			local p = obj.AbsolutePosition
			local szz = obj.AbsoluteSize
			local nearTopLeft = p.Y <= base.AbsolutePosition.Y + 90 and p.X <= base.AbsolutePosition.X + (base.AbsoluteSize.X * 0.75)
			local wideBar = szz.X >= (base.AbsoluteSize.X * 0.45) and szz.Y <= 140
			if nearTopLeft and wideBar then
				obj.Visible = false
				obj.BackgroundTransparency = 1
				if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then obj.ImageTransparency = 1 end
			end
		end
	end
	if full then
	for _, d in ipairs(base:GetDescendants()) do
		if d:IsA("GuiObject") and d.Visible and d.BackgroundTransparency < 1 then
			local p = d.AbsolutePosition
			local szz = d.AbsoluteSize
			local nearTopLeft = p.Y <= base.AbsolutePosition.Y + 90 and p.X <= base.AbsolutePosition.X + 30
			local wideBar = szz.X >= (base.AbsoluteSize.X * 0.45) and szz.Y >= 18 and szz.Y <= 140
			local darkish = d.BackgroundColor3.R < 0.2 and d.BackgroundColor3.G < 0.2 and d.BackgroundColor3.B < 0.2
			local looksLikeOverlay = darkish and d.BackgroundTransparency > 0.05
			if nearTopLeft and wideBar and looksLikeOverlay and d.Name ~= "Sidebar" and d.Name ~= "Topbar" and d.Name ~= "Information" and d.Name ~= "Content" and d.Name ~= "SoyHubGlow" and d.Name ~= "SoyHubBgLayer" then
				d.BackgroundTransparency = 1
				d.Visible = false
			end
		end
	end
	end
	if holder and holder:IsA("GuiObject") then
		holder.Position = UDim2.new(0, 0, 0, 0)
		holder.Size = UDim2.new(1, 0, 1, 0)
	end
	if titleFrame and titleFrame:IsA("GuiObject") then
		local lay = titleFrame:FindFirstChildOfClass("UIListLayout")
		if lay then pcall(function() lay:Destroy() end) end
		titleFrame.AnchorPoint = Vector2.new(0, 0)
		titleFrame.Position = UDim2.new(0, 6, 0, 2)
		titleFrame.Size = UDim2.new(1, -12, 1, -4)
		titleFrame.AutomaticSize = Enum.AutomaticSize.None
		titleFrame.BackgroundTransparency = 1
		titleFrame.ClipsDescendants = false
		-- mini S matching the selected Logo Shop preset, left of the title text
		local miniStyle = appearance.logoStyle or "Ribbon S"
		if not STATE.isKnownLogoStyle(miniStyle) then miniStyle = "Ribbon S" end
		local miniKey = "mini|" .. miniStyle .. "|" .. STATE.logoAccentKey(appearance.accent)
		local mini = titleFrame:FindFirstChild("SoyHubMiniS")
		if mini and mini:GetAttribute("Pattern") ~= miniKey then pcall(function() mini:Destroy() end); mini = nil end
		if not mini then
			mini = Instance.new("Frame")
			mini.Name = "SoyHubMiniS"
			mini:SetAttribute("Pattern", miniKey)
			mini.BackgroundTransparency = 1
			mini.BorderSizePixel = 0
			mini.Position = UDim2.fromOffset(2, 13)
			mini.Size = UDim2.fromOffset(24, 18)
			mini.ZIndex = 1
			mini.Parent = titleFrame
			STATE.layoutLogoStyle(mini, 24, 18, 2.5, miniStyle, "SoyHubMiniSStroke", true)
		end
	end
	local titleLbl = titleFrame and titleFrame:FindFirstChild("Title")
	local subLbl = titleFrame and titleFrame:FindFirstChild("Subtitle")
	if titleLbl and titleLbl:IsA("TextLabel") then
		titleLbl.Text = "SOYHUB UNIVERSAL"
		titleLbl.Position = UDim2.fromOffset(30, 4)
		titleLbl.Size = UDim2.new(1, -34, 0, 20)
		titleLbl.TextSize = 16
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.TextYAlignment = Enum.TextYAlignment.Center
		titleLbl.TextWrapped = false
		titleLbl.TextColor3 = appearance.text or Color3.fromRGB(220,255,228)
		pcall(function() titleLbl.TextTruncate = Enum.TextTruncate.None end)
		titleLbl.AutomaticSize = Enum.AutomaticSize.None
	end
	if subLbl and subLbl:IsA("TextLabel") then
		subLbl.Text = string.lower(EXECUTOR_NAME or "executor") .. "  |  ready"
		subLbl.Position = UDim2.fromOffset(30, 23)
		subLbl.Size = UDim2.new(1, -34, 0, 14)
		subLbl.TextSize = 11
		subLbl.TextXAlignment = Enum.TextXAlignment.Left
		subLbl.TextYAlignment = Enum.TextYAlignment.Center
		subLbl.TextWrapped = false
		subLbl.TextColor3 = appearance.dim or Color3.fromRGB(110,170,130)
		pcall(function() subLbl.TextTruncate = Enum.TextTruncate.None end)
		subLbl.AutomaticSize = Enum.AutomaticSize.None
	end
	if topbar and topbar:IsA("GuiObject") then
		topbar.Position = UDim2.new(0, 0, 0, 0)
		topbar.Size = UDim2.new(1, 0, 0, headerH)
		pcall(function() topbar.BackgroundColor3 = appearance.sidebar or Color3.fromRGB(8,14,11) end)
		topbar.BackgroundTransparency = (appearance.glass and appearance.panelT or 0)
		topbar.ClipsDescendants = false
		local topElements = topbar:FindFirstChild("Elements")
		if topElements and topElements:IsA("GuiObject") then
			topElements.ClipsDescendants = false
			topElements.Size = UDim2.new(1, 0, 1, 0)
			topElements.Position = UDim2.new(0, 0, 0, 0)
		end
	end
	-- push sidebar tab group below the aligned header
	local sidebarGroup = sidebar and sidebar:FindFirstChild("SidebarGroup")
	if sidebarGroup and sidebarGroup:IsA("GuiObject") then
		sidebarGroup.Position = UDim2.new(0, 0, 0, headerH)
		sidebarGroup.Size = UDim2.new(1, 0, 1, -headerH)
	end
	-- align content elements under topbar (same header height so segments connect)
	local contentFrame = base:FindFirstChild("Content")
	local elements = contentFrame and contentFrame:FindFirstChild("Elements")
	if elements and elements:IsA("GuiObject") then
		elements.Position = UDim2.new(0, 0, 0, headerH)
		elements.Size = UDim2.new(1, 0, 1, -headerH)
	end

	if full then
		styleObject(base, base)
		for _, d in ipairs(gui:GetDescendants()) do
			styleObject(d, base)
		end
		normalizeElementLayout(base)
		normalizeSpacing(base)
		if STATE.tabKit and STATE.tabKit.sync then pcall(STATE.tabKit.sync, activeTabName, false) end
	end

	local glow = ensureGlow()
	if glow then
		glow.Visible = appearance.guiGlow and base.Visible
		glow.Position = UDim2.fromOffset(0, 0)
		glow.Size = UDim2.fromScale(1, 1)
		for _, c in ipairs(glow:GetChildren()) do
			if c:IsA("Frame") then
				local expand = c:GetAttribute("Expand") or 6
				c.Position = UDim2.fromOffset(-expand, -expand)
				c.Size = UDim2.new(1, expand * 2, 1, expand * 2)
				c.BackgroundTransparency = 1
				local stroke = c:FindFirstChildOfClass("UIStroke")
				if stroke then
					stroke.Color = appearance.accent or Color3.fromRGB(92,255,138)
					stroke.Transparency = c:GetAttribute("StrokeT") or stroke.Transparency
				end
				local baseT = 0.98
				if c.Name == "GlowLayer1" then baseT = 0.95 end
				if c.Name == "GlowLayer2" then baseT = 0.92 end
				if c.Name == "GlowLayer3" then baseT = 0.88 end
				if c.Name == "GlowLayer4" then baseT = 0.84 end
				-- soft fill + stroke gives blurred edge feel without being a rigid line
				pcall(function() c.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
				c.BackgroundTransparency = baseT
				if stroke then stroke.Transparency = math.max(0.65, baseT - 0.05) end
				c.ZIndex = 0
			end
		end
	end
	refreshCustomControls()
	if STATE.styleGlobalPalette then pcall(STATE.styleGlobalPalette) end
	enforceDropdownChecks(base)
	if STATE.refreshAllBadges and (STATE.lastBadgeRefresh or 0) + 1.2 < os.clock() then
		STATE.lastBadgeRefresh = os.clock()
		pcall(STATE.refreshAllBadges)
	end
	if STATE.styleModeMenu then pcall(STATE.styleModeMenu) end
	STATE.styleBusy = false
end


-- =========================
-- Background (inside menu) + ambient (behind menu) + menu animations
-- =========================
local function ensureBgLayer()
	local base = getBase()
	if not base then return nil end
	local layer = base:FindFirstChild("SoyHubBgLayer")
	if not layer then
		layer = Instance.new("Frame")
		layer.Name = "SoyHubBgLayer"
		layer.BackgroundTransparency = 1
		layer.BorderSizePixel = 0
		layer.Size = UDim2.fromScale(1, 1)
		layer.ZIndex = 0
		layer.ClipsDescendants = true
		layer.Parent = base
	end
	return layer
end

local function clearBg()
	local layer = ensureBgLayer()
	if not layer then return end
	for _, c in ipairs(layer:GetChildren()) do c:Destroy() end
end

local function makeDot(parent, pos, size, color, transparency, name)
	local f = Instance.new("Frame")
	f.Name = name or "Dot"
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = pos
	f.Size = UDim2.fromOffset(size, size)
	pcall(function() f.BackgroundColor3 = color end)
	f.BackgroundTransparency = transparency
	f.BorderSizePixel = 0
	f.ZIndex = 0
	f.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = f
	-- soft blur-like glow
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1
	stroke.Transparency = math.clamp(transparency + 0.15, 0, 1)
	stroke.Color = color
	stroke.Parent = f
	return f
end

local function buildBackground(kind)
	clearBg()
	local layer = ensureBgLayer()
	if not layer then return end
	layer:SetAttribute("Kind", kind)

	local function addGrid(alpha)
		for x = 0, 1, 0.085 do
			local line = Instance.new("Frame")
			line.Name = "GridV"; pcall(function() line.BackgroundColor3 = Color3.fromRGB(255,255,255) end)
			line.BackgroundTransparency = alpha; line.BorderSizePixel = 0
			line.Position = UDim2.fromScale(x, 0); line.Size = UDim2.new(0, 1, 1, 0); line.ZIndex = 0; line.Parent = layer
		end
		for y = 0, 1, 0.12 do
			local line = Instance.new("Frame")
			line.Name = "GridH"; pcall(function() line.BackgroundColor3 = Color3.fromRGB(255,255,255) end)
			line.BackgroundTransparency = alpha; line.BorderSizePixel = 0
			line.Position = UDim2.fromScale(0, y); line.Size = UDim2.new(1, 0, 0, 1); line.ZIndex = 0; line.Parent = layer
		end
	end

	if kind == "Grid" then
		addGrid(0.94)
	elseif kind == "Scanlines" then
		for y = 0, 1, 0.04 do
			local line = Instance.new("Frame")
			line.Name = "Scan"; pcall(function() line.BackgroundColor3 = Color3.fromRGB(0,0,0) end)
			line.BackgroundTransparency = 0.90; line.BorderSizePixel = 0
			line.Position = UDim2.fromScale(0, y); line.Size = UDim2.new(1, 0, 0, 1); line.ZIndex = 0; line.Parent = layer
		end
	elseif kind == "Starfield" then
		for _ = 1, 55 do
			local star = makeDot(layer, UDim2.fromScale(math.random(), math.random()), math.random(1, 3), Color3.fromRGB(255,255,255), 0.35 + math.random() * 0.45, "Star")
			star:SetAttribute("Phase", math.random() * math.pi * 2)
			star:SetAttribute("Speed", 0.6 + math.random() * 1.4)
		end
	elseif kind == "Crosshair Glow" then
		local glow = Instance.new("Frame")
		glow.Name = "CrosshairGlow"; glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.fromScale(0.5, 0.5); glow.Size = UDim2.fromOffset(160, 160)
		pcall(function() glow.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138); glow.BackgroundTransparency = 0.90 end)
		glow.BorderSizePixel = 0; glow.ZIndex = 0; glow.Parent = layer
		local c = Instance.new("UICorner") c.CornerRadius = UDim.new(1,0) c.Parent = glow
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		g.Parent = glow
		local h = Instance.new("Frame")
		h.Name = "CrossH"; h.AnchorPoint = Vector2.new(0.5,0.5); pcall(function() h.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
		h.BackgroundTransparency = 0.82; h.BorderSizePixel = 0; h.Size = UDim2.fromOffset(34, 1); h.ZIndex = 0; h.Parent = layer
		local v = Instance.new("Frame")
		v.Name = "CrossV"; v.AnchorPoint = Vector2.new(0.5,0.5); pcall(function() v.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
		v.BackgroundTransparency = 0.82; v.BorderSizePixel = 0; v.Size = UDim2.fromOffset(1, 34); v.ZIndex = 0; v.Parent = layer
	elseif kind == "Aurora Dots" then
		for _ = 1, 28 do
			local d = makeDot(layer, UDim2.fromScale(math.random(), math.random()), math.random(2, 4), appearance.accent, 0.78, "AuroraDot")
			d:SetAttribute("Phase", math.random() * math.pi * 2)
			d:SetAttribute("Speed", 0.2 + math.random() * 0.5)
			d:SetAttribute("BaseX", math.random())
			d:SetAttribute("BaseY", math.random())
		end
	elseif kind == "Vignette" then
		local vig = Instance.new("Frame")
		vig.Name = "Vignette"
		pcall(function() vig.BackgroundColor3 = Color3.new(0,0,0) end)
		vig.BackgroundTransparency = 0.35
		vig.BorderSizePixel = 0
		vig.Size = UDim2.fromScale(1,1)
		vig.ZIndex = 0
		vig.Parent = layer
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.5, 0.75),
			NumberSequenceKeypoint.new(1, 0.1)
		})
		g.Parent = vig
		local edge = Instance.new("Frame")
		edge.Name = "VignetteEdge"
		pcall(function() edge.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
		edge.BackgroundTransparency = 0.90
		edge.BorderSizePixel = 0
		edge.Size = UDim2.fromScale(1,1)
		edge.ZIndex = 0
		edge.Parent = layer
		local g2 = Instance.new("UIGradient")
		g2.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(1, 0.35)
		})
		g2.Parent = edge
	elseif kind == "Matrix Rain" then
		local chars = {"0","1","{","}","/","<",">","_","|","#","*","+","="}
		for i = 1, 40 do
			local lbl = Instance.new("TextLabel")
			lbl.Name = "MatrixDrop"
			lbl.BackgroundTransparency = 1
			lbl.BorderSizePixel = 0
			lbl.Text = chars[math.random(1,#chars)]
			lbl.Font = Enum.Font.Code
			lbl.TextSize = math.random(10, 14)
			lbl.TextColor3 = appearance.accent or Color3.fromRGB(92,255,138)
			lbl.TextTransparency = 0.65 + math.random() * 0.2
			lbl.Size = UDim2.fromOffset(14, 14)
			lbl.Position = UDim2.fromScale(math.random(), math.random())
			lbl.ZIndex = 0
			lbl.Parent = layer
			lbl:SetAttribute("Speed", 0.08 + math.random() * 0.18)
			lbl:SetAttribute("X", (i-1)/40)
			lbl:SetAttribute("Y", math.random())
		end
	end

	-- Theme-constant subtle animation layer (toggleable)
	-- Each theme gets its own sleek motion: matrix rain / scan sweep / grid drift / aurora / pulse
	local animKind = appearance.anim or "scan"
	layer:SetAttribute("AnimKind", (appearance.menuAnim and animKind) or "none")
	if appearance.menuAnim and animKind == "matrix" then
		local chars = {"0","1","{","}","/","<",">","_","|","#","*","+","="}
		for i = 1, 26 do
			local lbl = Instance.new("TextLabel")
			lbl.Name = "MatrixChar"
			lbl.BackgroundTransparency = 1
			lbl.BorderSizePixel = 0
			lbl.Text = chars[math.random(1, #chars)]
			lbl.Font = Enum.Font.Code
			lbl.TextSize = math.random(10, 14)
			lbl.TextColor3 = appearance.accent or Color3.fromRGB(92,255,138)
			lbl.TextTransparency = 0.78
			lbl.Size = UDim2.fromOffset(14, 14)
			lbl.Position = UDim2.fromScale((i-1)/26, math.random())
			lbl.ZIndex = 0
			lbl.Parent = layer
			lbl:SetAttribute("Speed", 0.05 + math.random() * 0.12)
			lbl:SetAttribute("X", (i-1)/26)
		end
	elseif animKind == "scan" then
		local sweep = Instance.new("Frame")
		sweep.Name = "ScanSweep"
		pcall(function() sweep.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
		sweep.BackgroundTransparency = 0.90
		sweep.BorderSizePixel = 0
		sweep.Size = UDim2.new(1, 0, 0, 80)
		sweep.Position = UDim2.fromScale(0, -0.2)
		sweep.ZIndex = 0
		sweep.Parent = layer
		local grad = Instance.new("UIGradient")
		grad.Rotation = 90
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.65),
			NumberSequenceKeypoint.new(1, 1)
		})
		grad.Parent = sweep
	elseif animKind == "grid" then
		addGrid(0.955)
		local scan = Instance.new("Frame")
		scan.Name = "GridScan"
		pcall(function() scan.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
		scan.BackgroundTransparency = 0.93
		scan.BorderSizePixel = 0
		scan.Size = UDim2.new(1, 0, 0, 2)
		scan.Position = UDim2.fromScale(0, 0)
		scan.ZIndex = 0
		scan.Parent = layer
	elseif animKind == "aurora" then
		for i = 1, 4 do
			local bar = Instance.new("Frame")
			bar.Name = "AuroraBar"
			pcall(function() bar.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
			bar.BackgroundTransparency = 0.92
			bar.BorderSizePixel = 0
			bar.Size = UDim2.new(0.35, 0, 1.4, 0)
			bar.Position = UDim2.fromScale((i-1) * 0.25, -0.2)
			bar.ZIndex = 0
			bar.Parent = layer
			local g = Instance.new("UIGradient")
			g.Rotation = 20 + i * 8
			g.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0.55),
				NumberSequenceKeypoint.new(1, 1)
			})
			g.Parent = bar
			bar:SetAttribute("Phase", i * 0.8)
		end
	elseif animKind == "pulse" then
		local pulse = Instance.new("Frame")
		pulse.Name = "Pulse"
		pulse.AnchorPoint = Vector2.new(0.5, 0.5)
		pulse.Position = UDim2.fromScale(0.75, 0.25)
		pulse.Size = UDim2.fromOffset(220, 220)
		pcall(function() pulse.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
		pulse.BackgroundTransparency = 0.94
		pulse.BorderSizePixel = 0
		pulse.ZIndex = 0
		pulse.Parent = layer
		local c = Instance.new("UICorner") c.CornerRadius = UDim.new(1,0) c.Parent = pulse
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		g.Parent = pulse
	end
end

local sparkles = {}
local lastSparkle = 0

local function spawnSparkle(layer, x, y)
	local s = Instance.new("Frame")
	s.Name = "Sparkle"
	s.AnchorPoint = Vector2.new(0.5, 0.5)
	s.Position = UDim2.fromOffset(x, y)
	s.Size = UDim2.fromOffset(2, 2)
	pcall(function() s.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
	s.BackgroundTransparency = 0.1
	s.BorderSizePixel = 0
	s.ZIndex = 1
	s.Parent = layer
	local angle = math.rad(math.random(35, 145))
	local speed = math.random(30, 85)
	table.insert(sparkles, {
		obj = s,
		x = x, y = y,
		vx = math.cos(angle) * speed * (math.random() < 0.5 and -0.6 or 0.6),
		vy = math.abs(math.sin(angle)) * speed,
		life = 0.5,
		age = 0,
	})
end

local function updateBackground(dt)
	local layer = ensureBgLayer()
	if not layer then return end
	local kind = layer:GetAttribute("Kind") or "None"
	local t = os.clock()

	if kind == "Starfield" then
		for _, c in ipairs(layer:GetChildren()) do
			if c.Name == "Star" then
				local phase = c:GetAttribute("Phase") or 0
				local speed = (c:GetAttribute("Speed") or 1) * (appearance.bgAnimSpeed or 1)
				local pulse = (math.sin(t * speed + phase) + 1) / 2
				c.BackgroundTransparency = 0.25 + (1 - pulse) * 0.6
				pcall(function() c.BackgroundColor3 = Color3.fromRGB(220, 235, 255):Lerp(appearance.accent or Color3.fromRGB(92,255,138), pulse * 0.35) end)
			end
		end
	elseif kind == "Crosshair Glow" then
		local base = getBase()
		if not base then return end
		local mouse = UserInputService:GetMouseLocation()
		local inset = GuiService:GetGuiInset()
		local relX = math.clamp((mouse.X - inset.X - base.AbsolutePosition.X) / math.max(base.AbsoluteSize.X, 1), 0, 1)
		local relY = math.clamp((mouse.Y - inset.Y - base.AbsolutePosition.Y) / math.max(base.AbsoluteSize.Y, 1), 0, 1)
		local px = relX * base.AbsoluteSize.X
		local py = relY * base.AbsoluteSize.Y
		local glow = layer:FindFirstChild("CrosshairGlow")
		local h = layer:FindFirstChild("CrossH")
		local v = layer:FindFirstChild("CrossV")
		if glow then glow.Position = UDim2.fromScale(relX, relY); pcall(function() glow.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end) end
		if h then h.Position = UDim2.fromScale(relX, relY); pcall(function() h.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end) end
		if v then v.Position = UDim2.fromScale(relX, relY); pcall(function() v.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end) end

		local moving = (mouse - (STATE.lastMouse or mouse)).Magnitude > 1.5
		STATE.lastMouse = mouse
		if appearance.sparkles and moving and (os.clock() - lastSparkle) > 0.03 then
			lastSparkle = os.clock()
			for _ = 1, math.clamp(math.floor(appearance.sparkleAmount or 2), 1, 8) do
				local ox = (math.random() - 0.5) * 10
				spawnSparkle(layer, px + ox, py + 8)
			end
		end
	elseif kind == "Aurora Dots" then
		for _, c in ipairs(layer:GetChildren()) do
			if c.Name == "AuroraDot" then
				local phase = c:GetAttribute("Phase") or 0
				local speed = (c:GetAttribute("Speed") or 0.3) * (appearance.bgAnimSpeed or 1)
				local bx = c:GetAttribute("BaseX") or 0.5
				local by = c:GetAttribute("BaseY") or 0.5
				local x = (bx + math.sin(t * speed + phase) * 0.06) % 1
				local y = (by + math.cos(t * speed * 0.8 + phase) * 0.06) % 1
				c.Position = UDim2.fromScale(x, y)
				pcall(function() c.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
			end
		end
	elseif kind == "Vignette" then
		local edge = layer:FindFirstChild("VignetteEdge")
		if edge then
			local pulse = 0.88 + (math.sin(t * 0.6 * (appearance.bgAnimSpeed or 1)) + 1) * 0.03
			edge.BackgroundTransparency = pulse
			pcall(function() edge.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
		end
	elseif kind == "Matrix Rain" then
		for _, c in ipairs(layer:GetChildren()) do
			if c.Name == "MatrixDrop" and c:IsA("TextLabel") then
				local speed = (c:GetAttribute("Speed") or 0.1) * (appearance.bgAnimSpeed or 1)
				local x = c:GetAttribute("X") or 0
				local y = ((c:GetAttribute("Y") or 0) + t * speed) % 1.1
				c.Position = UDim2.fromScale(x, y - 0.05)
				c.TextColor3 = appearance.accent or Color3.fromRGB(92,255,138)
				c.TextTransparency = 0.62 + (math.sin(t * 1.5 + x * 30) + 1) * 0.08
			end
		end
	end

	-- update sparkles regardless of kind (if any exist)
	for i = #sparkles, 1, -1 do
		local sp = sparkles[i]
		sp.age += dt
		if not sp.obj or not sp.obj.Parent or sp.age >= sp.life then
			if sp.obj and sp.obj.Parent then sp.obj:Destroy() end
			table.remove(sparkles, i)
		else
			local alpha = sp.age / sp.life
			sp.x = sp.x + sp.vx * dt
			sp.y = sp.y + sp.vy * dt
			sp.obj.Position = UDim2.fromOffset(sp.x, sp.y)
			sp.obj.BackgroundTransparency = 0.1 + alpha * 0.9
			pcall(function() sp.obj.BackgroundColor3 = (appearance.accent or Color3.fromRGB(92,255,138)):Lerp(Color3.new(1,1,1), 0.25) end)
			local sz = math.max(1, math.floor(2 * (1 - alpha) + 0.5))
			sp.obj.Size = UDim2.fromOffset(sz, sz)
		end
	end

	-- theme-constant background animation
	if appearance.menuAnim then
		local animKind = appearance.anim or "scan"
		if animKind == "matrix" then
			for _, c in ipairs(layer:GetChildren()) do
				if c.Name == "MatrixChar" and c:IsA("TextLabel") then
					local speed = (c:GetAttribute("Speed") or 0.08) * (appearance.bgAnimSpeed or 1)
					local x = c:GetAttribute("X") or 0
					local y = (t * speed + x) % 1.1 - 0.05
					c.Position = UDim2.fromScale(x, y)
					c.TextColor3 = appearance.accent or Color3.fromRGB(92,255,138)
					c.TextTransparency = 0.72 + (math.sin(t * 2 + x * 20) + 1) * 0.08
				end
			end
		elseif animKind == "scan" then
			local sweep = layer:FindFirstChild("ScanSweep")
			if sweep then
				local y = ((t * 0.12 * (appearance.bgAnimSpeed or 1)) % 1.4) - 0.2
				sweep.Position = UDim2.fromScale(0, y)
				pcall(function() sweep.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
			end
		elseif animKind == "grid" then
			local scan = layer:FindFirstChild("GridScan")
			if scan then
				scan.Position = UDim2.fromScale(0, (t * 0.08 * (appearance.bgAnimSpeed or 1)) % 1)
				pcall(function() scan.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
			end
		elseif animKind == "aurora" then
			for _, c in ipairs(layer:GetChildren()) do
				if c.Name == "AuroraBar" then
					local phase = c:GetAttribute("Phase") or 0
					local sp = (appearance.bgAnimSpeed or 1)
					c.Position = UDim2.fromScale(0.1 + math.sin(t * 0.18 * sp + phase) * 0.25 + (phase * 0.08), -0.2 + math.cos(t * 0.12 * sp + phase) * 0.05)
					pcall(function() c.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
				end
			end
		elseif animKind == "pulse" then
			local pulse = layer:FindFirstChild("Pulse")
			if pulse then
				local sp = (appearance.bgAnimSpeed or 1)
				local s2 = 180 + (math.sin(t * 0.8 * sp) + 1) * 35
				pulse.Size = UDim2.fromOffset(s2, s2)
				pulse.BackgroundTransparency = 0.92 + (math.sin(t * 0.8 * sp) + 1) * 0.02
				pcall(function() pulse.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
			end
		end
	end
end


-- Ambient overlay BEHIND the menu (screen area). Menu sits above it.
local function ensureAmbientLayer()
	local gui = getMaclibScreenGui()
	if not gui then return nil end
	getgenv().__SoyHubGui = gui
	local layer = gui:FindFirstChild("SoyHubAmbient")
	if not layer then
		layer = Instance.new("Frame")
		layer.Name = "SoyHubAmbient"
		layer.BackgroundTransparency = 1
		layer.BorderSizePixel = 0
		layer.Size = UDim2.fromScale(1, 1)
		layer.ZIndex = 0
		layer.Parent = gui
	end
	return layer
end

local ambientItems = {}
local function clearAmbient()
	local layer = ensureAmbientLayer()
	if not layer then return end
	for _, c in ipairs(layer:GetChildren()) do c:Destroy() end
	ambientItems = {}
end

local function buildAmbient()
	clearAmbient()
	local layer = ensureAmbientLayer()
	if not layer then return end
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)

	local function addSnow(count)
		for _ = 1, math.clamp(math.floor(count), 0, 250) do
			local f = Instance.new("Frame")
			f.Name = "Snow"; f.AnchorPoint = Vector2.new(0.5,0.5)
			local x = math.random(0, math.floor(vp.X))
			local y = math.random(0, math.floor(vp.Y))
			f.Position = UDim2.fromOffset(x, y)
			local size = math.random(2, 4)
			f.Size = UDim2.fromOffset(size, size)
			pcall(function() f.BackgroundColor3 = Color3.fromRGB(240, 248, 255) end)
			f.BackgroundTransparency = 0.25 + math.random() * 0.35
			f.BorderSizePixel = 0; f.ZIndex = 1; f.Parent = layer
			local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(1,0); corner.Parent = f
			-- soft blur/glow halo
			local glow = Instance.new("ImageLabel")
			glow.Name = "Glow"
			glow.AnchorPoint = Vector2.new(0.5,0.5)
			glow.Position = UDim2.fromScale(0.5,0.5)
			glow.Size = UDim2.fromOffset(size*5, size*5)
			glow.BackgroundTransparency = 1
			glow.Image = "rbxassetid://5028857084" -- soft radial blur
			glow.ImageColor3 = Color3.fromRGB(220,235,255)
			glow.ImageTransparency = 0.72
			glow.ScaleType = Enum.ScaleType.Fit
			glow.ZIndex = 0
			glow.Parent = f
			-- motion blur trail
			local trail = Instance.new("Frame")
			trail.Name = "Trail"
			trail.AnchorPoint = Vector2.new(0.5, 0)
			trail.Position = UDim2.fromScale(0.5, 0.5)
			trail.Size = UDim2.fromOffset(math.max(1, size-1), size*4)
			pcall(function() trail.BackgroundColor3 = Color3.fromRGB(220,235,255) end)
			trail.BackgroundTransparency = 0.82
			trail.BorderSizePixel = 0
			trail.ZIndex = 0
			trail.Parent = f
			local tc = Instance.new("UICorner"); tc.CornerRadius = UDim.new(1,0); tc.Parent = trail
			local tg = Instance.new("UIGradient"); tg.Rotation = 90; tg.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1)
			}); tg.Parent = trail
			table.insert(ambientItems, {obj=f, glow=glow, trail=trail, kind="snow", x=x, y=y, size=size, vy=math.random(18, 50), vx=math.random(-10,10), sway=math.random()*math.pi*2, speed=0.4+math.random()*0.8})
		end
	end
	local function addStars(count)
		for _ = 1, math.clamp(math.floor(count), 0, 300) do
			local f = Instance.new("Frame")
			f.Name = "AmbStar"; f.AnchorPoint = Vector2.new(0.5,0.5)
			local x = math.random(0, math.floor(vp.X))
			local y = math.random(0, math.floor(vp.Y))
			f.Position = UDim2.fromOffset(x, y)
			local size = math.random(2, 3)
			f.Size = UDim2.fromOffset(size, size)
			pcall(function() f.BackgroundColor3 = Color3.fromRGB(255,255,255) end)
			f.BackgroundTransparency = 0.25 + math.random() * 0.35
			f.BorderSizePixel = 0; f.ZIndex = 1; f.Parent = layer
			local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(1,0); corner.Parent = f
			local glow = Instance.new("ImageLabel")
			glow.Name = "Glow"
			glow.AnchorPoint = Vector2.new(0.5,0.5)
			glow.Position = UDim2.fromScale(0.5,0.5)
			glow.Size = UDim2.fromOffset(size*6, size*6)
			glow.BackgroundTransparency = 1
			glow.Image = "rbxassetid://5028857084"
			glow.ImageColor3 = Color3.fromRGB(210,230,255)
			glow.ImageTransparency = 0.68
			glow.ScaleType = Enum.ScaleType.Fit
			glow.ZIndex = 0
			glow.Parent = f
			table.insert(ambientItems, {obj=f, glow=glow, kind="star", x=x, y=y, phase=math.random()*math.pi*2, speed=0.5+math.random()*1.2, baseSize=size})
		end
	end
	local function addClouds(count)
		for _ = 1, math.clamp(math.floor(count), 0, 30) do
			local f = Instance.new("Frame")
			f.Name = "Cloud"; f.AnchorPoint = Vector2.new(0.5,0.5)
			local x = math.random(0, math.floor(vp.X))
			local y = math.random(20, math.floor(math.max(120, vp.Y * 0.35)))
			f.Position = UDim2.fromOffset(x, y)
			local w = math.random(120, 240)
			local h = math.random(24, 46)
			f.Size = UDim2.fromOffset(w, h)
			pcall(function() f.BackgroundColor3 = Color3.fromRGB(210, 225, 245) end)
			f.BackgroundTransparency = 0.90
			f.BorderSizePixel = 0; f.ZIndex = 0; f.Parent = layer
			local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(1,0); corner.Parent = f
			local blur = Instance.new("ImageLabel")
			blur.Name = "Blur"
			blur.AnchorPoint = Vector2.new(0.5,0.5)
			blur.Position = UDim2.fromScale(0.5,0.5)
			blur.Size = UDim2.new(1, 30, 1, 30)
			blur.BackgroundTransparency = 1
			blur.Image = "rbxassetid://5028857084"
			blur.ImageColor3 = Color3.fromRGB(210,225,245)
			blur.ImageTransparency = 0.86
			blur.ZIndex = 0
			blur.Parent = f
			table.insert(ambientItems, {obj=f, blur=blur, kind="cloud", x=x, y=y, vx=math.random(5, 12), w=w})
		end
	end

	-- subtle breathing screen fade behind the menu (no corners / no cross)
	local fade = Instance.new("Frame")
	fade.Name = "SoyHubAmbientFade"
	pcall(function() fade.BackgroundColor3 = Color3.new(0, 0, 0) end)
	fade.BackgroundTransparency = 0.84
	fade.BorderSizePixel = 0
	fade.ZIndex = 0
	fade.Parent = layer

	if appearance.ambientSnow then addSnow(appearance.ambientSnowAmount or 70) end
	if appearance.ambientStars then addStars(appearance.ambientStarAmount or 90) end
	if appearance.ambientClouds then addClouds(appearance.ambientCloudAmount or 8) end
end

local function updateAmbient(dt)
	local layer = ensureAmbientLayer()
	if not layer then return end
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
	local t = os.clock()

	for _, it in ipairs(ambientItems) do
		local obj = it.obj
		if obj and obj.Parent then
			if it.kind == "snow" then
				local speedMul = appearance.ambientSnowSpeed or 1
				local sway = math.sin(t * (it.speed or 1) + (it.sway or 0)) * 12
				it.x = (it.x or obj.AbsolutePosition.X) + ((it.vx + sway) * dt * speedMul)
				it.y = (it.y or obj.AbsolutePosition.Y) + ((it.vy or 30) * dt * speedMul)
				if it.y > vp.Y + 10 then it.y = -10; it.x = math.random(0, math.floor(vp.X)) end
				if it.x < -10 then it.x = vp.X + 10 elseif it.x > vp.X + 10 then it.x = -10 end
				obj.Position = UDim2.fromOffset(math.floor(it.x), math.floor(it.y))
				-- soft motion blur / smooth trail
				if it.trail and it.trail.Parent then
					local trailLen = math.clamp((it.vy or 30) * 0.08 * speedMul + 2, 3, 10)
					it.trail.Size = UDim2.fromOffset(math.max(1, (it.size or 2) - 1), trailLen)
					it.trail.BackgroundTransparency = 0.78
					it.trail.Rotation = math.clamp(sway * -1.2, -18, 18)
				end
				if it.glow and it.glow.Parent then
					it.glow.ImageTransparency = 0.68 + (math.sin(t * 1.2 + (it.sway or 0)) + 1) * 0.05
				end
			elseif it.kind == "star" then
				local speedMul = appearance.ambientStarSpeed or 1
				local pulse = (math.sin(t * ((it.speed or 1) * speedMul) + (it.phase or 0)) + 1) / 2
				obj.BackgroundTransparency = 0.18 + (1 - pulse) * 0.55
				obj.Position = UDim2.fromOffset(it.x or obj.AbsolutePosition.X, it.y or obj.AbsolutePosition.Y)
				if it.glow and it.glow.Parent then
					local gSize = ((it.baseSize or 2) * 6) + pulse * 3
					it.glow.Size = UDim2.fromOffset(gSize, gSize)
					it.glow.ImageTransparency = 0.58 + (1 - pulse) * 0.22
					it.glow.ImageColor3 = Color3.fromRGB(220,235,255):Lerp(appearance.accent, 0.15)
				end
			elseif it.kind == "cloud" then
				local speedMul = appearance.ambientCloudSpeed or 1
				it.x = (it.x or obj.AbsolutePosition.X) + ((it.vx or 8) * dt * speedMul)
				if it.x > vp.X + (it.w or 120) then it.x = -((it.w or 120)) end
				obj.Position = UDim2.fromOffset(math.floor(it.x), math.floor(it.y or obj.AbsolutePosition.Y))
				if it.blur and it.blur.Parent then
					it.blur.ImageTransparency = 0.84 + (math.sin(t * 0.15 + (it.x or 0) * 0.01) + 1) * 0.02
				end
			end
		end
	end
end

STATE.bgLoop = RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if (STATE.lastBg or 0) + 0.05 > now then return end
	local dt = now - (STATE.lastBg or now)
	STATE.lastBg = now
	updateBackground(dt)
end)

STATE.ambientLoop = RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if (STATE.lastAmb or 0) + 0.05 > now then return end
	local dt = now - (STATE.lastAmb or now)
	STATE.lastAmb = now
	local menuOpen = (STATE.window and STATE.window.GetState and STATE.window:GetState()) or false
	local layer = ensureAmbientLayer()
	if layer and layer.Visible ~= menuOpen then layer.Visible = menuOpen end
	if menuOpen then
		local fade = layer:FindFirstChild("SoyHubAmbientFade")
		if fade then fade.BackgroundTransparency = 0.86 end
		if appearance.ambientSnow or appearance.ambientStars or appearance.ambientClouds then
			updateAmbient(dt)
		end
	end
end)

do
-- =========================
-- UI presets (SoyHub / Neverlose / Gamesense) + undo history
-- =========================
local UNDO_STACK = {}
snapshotAppearance = function()
	local t = {}
	for k, v in pairs(appearance) do
		if type(v) ~= "table" and not REMOVED_APPEARANCE_KEYS[k] then t[k] = v end
	end
	return t
end
pushUndo = function(label)
	table.insert(UNDO_STACK, { label = label, snap = snapshotAppearance(), themeOrder = themeOrder })
	if #UNDO_STACK > 40 then table.remove(UNDO_STACK, 1) end
end
undoLast = function()
	local e = table.remove(UNDO_STACK)
	if not e then
		Window:Notify({ Title = "SOYHUB", Description = "undo: nothing to undo", Lifetime = 2 })
		return false
	end
	for k in pairs(appearance) do appearance[k] = nil end
	for k, v in pairs(e.snap) do appearance[k] = v end
	themeOrder = e.themeOrder or themeOrder
	syncThemeDropdown(appearance.theme)
	if STATE.applyUIPreset then STATE.applyUIPreset(appearance.uiPreset or "SoyHub Default", true) end
	buildBackground(appearance.background or "None")
	buildAmbient()
	Window:Notify({ Title = "SOYHUB", Description = "undo: " .. tostring(e.label), Lifetime = 2 })
	return true
end
STATE.pushUndo = pushUndo
STATE.undoLast = undoLast

applyUIPreset = function(name, keepColors)
	local preset = UI_PRESETS[name] or UI_PRESETS["SoyHub Default"]
	appearance.uiPreset = name
	appearance.corner = preset.corner
	appearance.cornerRadius = preset.cornerRadius
	appearance.uiFont = preset.uiFont
	appearance.headerFont = preset.headerFont
	if not keepColors then
		for k, v in pairs(preset) do
			if type(v) ~= "table" and k ~= "corner" and k ~= "cornerRadius" and k ~= "uiFont"
				and k ~= "headerFont" and k ~= "titleSize" and k ~= "tabSize"
				and k ~= "headerTextSize" and k ~= "strokeTint" and not REMOVED_APPEARANCE_KEYS[k] then
				appearance[k] = v
			end
		end
		appearance.theme = (name == "SoyHub Default") and "Hacker Green" or name
		if name == "SoyHub Default" and themes["Hacker Green"] then
			for k, v in pairs(themes["Hacker Green"]) do
				if not REMOVED_APPEARANCE_KEYS[k] then appearance[k] = v end
			end
			for k, v in pairs(SOYHUB_DEFAULTS) do appearance[k] = v end
			appearance.corner, appearance.cornerRadius = "sharp", 0
		end
		buildBackground(appearance.background or "None")
		buildAmbient()
	end
	applyAppearance()
	if STATE.styleConfigUI then pcall(STATE.styleConfigUI) end
end
STATE.applyUIPreset = applyUIPreset

-- =========================
-- Menu tab (customize menu)
-- =========================
local menuLeft = tabs.Menu:Section({ Side = "Left" })
local menuRight = tabs.Menu:Section({ Side = "Right" })

-- =========================
-- Global menu color palette (Menu tab) + temporary Logo Shop
-- =========================
-- Default load is still pure Hacker Green: nothing here changes appearance
-- unless a swatch / logo preset is clicked, and both persist in saved configs.
local GLOBAL_COLOR_PALETTE = {
	{ name = "Green", accent = Color3.fromRGB(92, 255, 138) },
	{ name = "Lime", accent = Color3.fromRGB(178, 255, 92) },
	{ name = "Mint", accent = Color3.fromRGB(92, 255, 198) },
	{ name = "Aqua", accent = Color3.fromRGB(92, 242, 255) },
	{ name = "Cyan", accent = Color3.fromRGB(92, 196, 255) },
	{ name = "Sky", accent = Color3.fromRGB(92, 150, 255) },
	{ name = "Blue", accent = Color3.fromRGB(107, 140, 255) },
	{ name = "Indigo", accent = Color3.fromRGB(138, 107, 255) },
	{ name = "Violet", accent = Color3.fromRGB(176, 107, 255) },
	{ name = "Purple", accent = Color3.fromRGB(214, 107, 255) },
	{ name = "Magenta", accent = Color3.fromRGB(255, 92, 242) },
	{ name = "Pink", accent = Color3.fromRGB(255, 92, 190) },
	{ name = "Rose", accent = Color3.fromRGB(255, 92, 138) },
	{ name = "Coral", accent = Color3.fromRGB(255, 120, 107) },
	{ name = "Orange", accent = Color3.fromRGB(255, 158, 92) },
	{ name = "Amber", accent = Color3.fromRGB(255, 205, 92) },
}
local function paletteSurfaces(entry)
	local a = entry.accent
	if entry.name == "Green" then
		return {
			accent = a, base = Color3.fromRGB(6, 10, 8), sidebar = Color3.fromRGB(8, 14, 11),
			content = Color3.fromRGB(5, 9, 7), section = Color3.fromRGB(12, 22, 16), input = Color3.fromRGB(16, 30, 22),
			text = Color3.fromRGB(220, 255, 228), dim = Color3.fromRGB(110, 170, 130),
			gradient = true, gradB = Color3.fromRGB(10, 28, 18),
		}
	end
	local h, s = Color3.toHSV(a)
	local sat = math.clamp(s * 0.68, 0.22, 0.72)
	return {
		accent = a,
		base = Color3.fromHSV(h, sat, 0.042),
		sidebar = Color3.fromHSV(h, sat, 0.058),
		content = Color3.fromHSV(h, sat, 0.036),
		section = Color3.fromHSV(h, sat, 0.090),
		input = Color3.fromHSV(h, sat, 0.125),
		text = a:Lerp(Color3.new(1, 1, 1), 0.76),
		dim = Color3.fromHSV(h, 0.34, 0.66),
		gradient = true,
		gradB = Color3.fromHSV(h, math.min(0.72, sat + 0.2), 0.11),
	}
end
local paletteUI = { swatches = {} }

local function applyGlobalPalette(entry)
	if not entry then return end
	pushUndo("global color: " .. entry.name)
	local c = paletteSurfaces(entry)
	appearance.accent = c.accent
	appearance.base = c.base
	appearance.sidebar = c.sidebar
	appearance.content = c.content
	appearance.section = c.section
	appearance.input = c.input
	appearance.text = c.text
	appearance.dim = c.dim
	appearance.gradient = c.gradient
	appearance.gradB = c.gradB
	applyAppearance()
	buildBackground(appearance.background or "Grid")
	buildAmbient()
	if STATE.styleConfigUI then pcall(STATE.styleConfigUI) end
	if STATE.persistAppearanceLive then pcall(STATE.persistAppearanceLive) end
	Window:Notify({ Title = "SOYHUB", Description = "menu color: " .. entry.name, Lifetime = 2 })
end
STATE.globalPalette = GLOBAL_COLOR_PALETTE
STATE.applyGlobalPalette = applyGlobalPalette

menuRight:Header({ Text = "global color" })
menuRight:Paragraph({ Header = "menu palette", Body = "Click any rainbow swatch to recolor the whole menu. Hacker Green loads by default." })
do
	local host = Instance.new("Frame")
	host.Name = "SoyHubGlobalPalette"
	host.BackgroundTransparency = 1
	host.BorderSizePixel = 0
	host.ClipsDescendants = false
	host.Size = UDim2.new(1, 0, 0, 126)
	host.ZIndex = 5
	local sectionFrame
	pcall(function()
		local v = debug.getupvalue(menuRight.Toggle, 1)
		if typeof(v) == "Instance" and v:IsA("GuiObject") then sectionFrame = v end
	end)
	host.Parent = sectionFrame or getBase()
	local grid = Instance.new("UIGridLayout")
	grid.Name = "SoyHubPaletteGrid"
	grid.CellSize = UDim2.new(0.25, -4, 0, 27)
	grid.CellPadding = UDim2.new(0, 5, 0, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	grid.VerticalAlignment = Enum.VerticalAlignment.Top
	grid.Parent = host
	paletteUI.host = host
	paletteUI.grid = grid
	for i, entry in ipairs(GLOBAL_COLOR_PALETTE) do
		local btn = Instance.new("TextButton")
		btn.Name = "Palette_" .. entry.name
		btn.LayoutOrder = i
		btn.Size = UDim2.new(1, 0, 1, 0)
		btn.BackgroundColor3 = entry.accent
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = entry.name
		btn.TextSize = 10
		btn.Font = getUIFont(appearance.uiFont)
		btn.TextWrapped = false
		btn.TextTruncate = Enum.TextTruncate.None
		btn.ZIndex = 6
		btn.Parent = host
		local stroke = Instance.new("UIStroke")
		stroke.Name = "PaletteStroke"
		stroke.Thickness = 1
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = btn
		paletteUI.swatches[#paletteUI.swatches + 1] = { btn = btn, stroke = stroke, entry = entry }
		btn.MouseButton1Click:Connect(function() applyGlobalPalette(entry) end)
	end
end
STATE.styleGlobalPalette = function()
	if not paletteUI.host or not paletteUI.host.Parent then return end
	local accent = appearance.accent or Color3.fromRGB(92, 255, 138)
	local sec = appearance.section or Color3.fromRGB(12, 22, 16)
	local font = getUIFont(appearance.uiFont)
	local white = Color3.new(1, 1, 1)
	for _, item in ipairs(paletteUI.swatches) do
		local a = item.entry.accent
		local selected = (math.abs(accent.R - a.R) + math.abs(accent.G - a.G) + math.abs(accent.B - a.B)) < 0.06
		item.btn.BackgroundColor3 = a:Lerp(sec, selected and 0.26 or 0.62)
		item.btn.TextColor3 = selected and white or a:Lerp(white, 0.25)
		item.btn.Font = font
		item.btn.TextSize = 10
		item.btn.TextTruncate = Enum.TextTruncate.None
		item.stroke.Color = selected and white or a
		item.stroke.Thickness = selected and 1.5 or 1
		item.stroke.Transparency = selected and 0.05 or 0.35
	end
end

menuRight:Header({ Text = "logo shop" })
menuRight:Paragraph({ Header = "s logo", Body = "Temporary picker: try the preset S emblems until you find one you like, then tell me when you're done." })
local logoDefaultIndex = 1
for i, s in ipairs(STATE.sLogoStyles) do
	if s == (appearance.logoStyle or "Ribbon S") then logoDefaultIndex = i break end
end
local logoDropdown
local logoCallbackBusy = false
logoDropdown = menuRight:Dropdown({
	Name = "S Logo",
	Search = false,
	Multi = false,
	Required = true,
	Options = STATE.sLogoStyles,
	Default = logoDefaultIndex,
	Callback = function(value)
		if logoCallbackBusy then return end
		pushUndo("logo style: " .. tostring(value))
		appearance.logoStyle = value
		applyAppearance()
		if STATE.persistAppearanceLive then pcall(STATE.persistAppearanceLive) end
	end,
}, "SoyHubLogoStyle")

menuLeft:Header({ Text = "ui presets" })
menuLeft:Paragraph({ Header = "presets", Body = "Keep the SoyHub look, or switch to a Neverlose / Gamesense style UI preset." })

menuLeft:Dropdown({
	Name = "GUI Font",
	Search = false,
	Multi = false,
	Required = true,
	Options = guiFontOrder,
	Default = 1,
	Callback = function(value)
		pushUndo("GUI font: " .. value)
		appearance.uiFont = value
		appearance.headerFont = value
		applyAppearance()
	end,
}, "GUIFont")

menuLeft:Dropdown({
	Name = "ESP Font",
	Search = false,
	Multi = false,
	Required = true,
	Options = visualFontOrder,
	Default = 3,
	Callback = function(value)
		pushUndo("ESP font: " .. value)
		appearance.espFont = value
	end,
}, "VisualFont")

menuLeft:Dropdown({
	Name = "Visual Style",
	Search = false,
	Multi = false,
	Required = true,
	Options = visualStyleOrder,
	Default = 1,
	Callback = function(value)
		pushUndo("visual style: " .. value)
		appearance.visualStyle = value
	end,
}, "VisualStyle")

-- ensure color defaults exist before UI colorpickers
OPTS.espBoxColor = OPTS.espBoxColor or Color3.fromRGB(92,255,138)
OPTS.espNameColor = OPTS.espNameColor or Color3.fromRGB(255,255,255)
OPTS.espSkeletonColor = OPTS.espSkeletonColor or Color3.fromRGB(92,255,138)
OPTS.espTracerColor = OPTS.espTracerColor or Color3.fromRGB(92,255,138)
OPTS.espDistanceColor = OPTS.espDistanceColor or Color3.fromRGB(190,255,210)
OPTS.espHeadDotColor = OPTS.espHeadDotColor or Color3.fromRGB(92,255,138)
OPTS.espBoxColorVisible = OPTS.espBoxColorVisible or Color3.fromRGB(120,255,160)
OPTS.espBoxColorHidden = OPTS.espBoxColorHidden or Color3.fromRGB(255,110,110)
OPTS.espNameColorVisible = OPTS.espNameColorVisible or Color3.fromRGB(255,255,255)
OPTS.espNameColorHidden = OPTS.espNameColorHidden or Color3.fromRGB(255,190,190)
OPTS.espSkeletonColorVisible = OPTS.espSkeletonColorVisible or Color3.fromRGB(120,255,160)
OPTS.espSkeletonColorHidden = OPTS.espSkeletonColorHidden or Color3.fromRGB(255,110,110)
OPTS.espTracerColorVisible = OPTS.espTracerColorVisible or Color3.fromRGB(120,255,160)
OPTS.espTracerColorHidden = OPTS.espTracerColorHidden or Color3.fromRGB(255,110,110)
OPTS.espDistanceColorVisible = OPTS.espDistanceColorVisible or Color3.fromRGB(190,255,210)
OPTS.espDistanceColorHidden = OPTS.espDistanceColorHidden or Color3.fromRGB(255,180,180)
OPTS.espHeadDotColorVisible = OPTS.espHeadDotColorVisible or Color3.fromRGB(120,255,160)
OPTS.espHeadDotColorHidden = OPTS.espHeadDotColorHidden or Color3.fromRGB(255,110,110)
OPTS.chamsFillVisible = OPTS.chamsFillVisible or Color3.fromRGB(80,180,255)
OPTS.chamsFillHidden = OPTS.chamsFillHidden or Color3.fromRGB(255,90,90)
OPTS.chamsOutlineVisible = OPTS.chamsOutlineVisible or Color3.fromRGB(255,255,255)
OPTS.chamsOutlineHidden = OPTS.chamsOutlineHidden or Color3.fromRGB(255,200,120)
OPTS.lootTextColor = OPTS.lootTextColor or Color3.fromRGB(255, 210, 90)
OPTS.lootChamColorVisible = OPTS.lootChamColorVisible or Color3.fromRGB(255, 210, 90)
OPTS.lootChamColorHidden = OPTS.lootChamColorHidden or Color3.fromRGB(255, 120, 120)
OPTS.lootChamTransparency = (OPTS.lootChamTransparency ~= nil) and OPTS.lootChamTransparency or 0.45
OPTS.lootChams = OPTS.lootChams == true
OPTS.lootShowAll = OPTS.lootShowAll == true
OPTS.worldAccentColor = OPTS.worldAccentColor or Color3.fromRGB(92,255,138)

-- Visual / ESP visible & hidden color presets (usable directly from Visual tab)
local VISUAL_SWATCHES = {
	Red = Color3.fromRGB(255, 70, 70),
	Blue = Color3.fromRGB(70, 140, 255),
	Green = Color3.fromRGB(120, 255, 160),
	Cyan = Color3.fromRGB(80, 230, 255),
	Magenta = Color3.fromRGB(240, 100, 255),
	Yellow = Color3.fromRGB(255, 220, 90),
	White = Color3.fromRGB(255, 255, 255),
	Orange = Color3.fromRGB(255, 150, 70),
	Purple = Color3.fromRGB(170, 120, 255),
	Black = Color3.fromRGB(40, 45, 55),
}
local VISUAL_SWATCH_NAMES = { "Preset", "Red", "Blue", "Green", "Cyan", "Magenta", "Yellow", "White", "Orange", "Purple", "Black" }
local VISUAL_PRESET_LIST = {
	"Hacker Green", "Red / Blue", "Blue / Red", "Cyan / Magenta",
	"White / Red", "Yellow / Purple", "Ghost / Mono",
}
local VISUAL_PRESETS = {
	["Hacker Green"] = { visible = VISUAL_SWATCHES.Green, hidden = VISUAL_SWATCHES.Red, nameVis = VISUAL_SWATCHES.White, nameHid = Color3.fromRGB(255,190,190), loot = VISUAL_SWATCHES.Yellow },
	["Red / Blue"] = { visible = VISUAL_SWATCHES.Red, hidden = VISUAL_SWATCHES.Blue, nameVis = VISUAL_SWATCHES.Red, nameHid = VISUAL_SWATCHES.Blue, loot = VISUAL_SWATCHES.Red },
	["Blue / Red"] = { visible = VISUAL_SWATCHES.Blue, hidden = VISUAL_SWATCHES.Red, nameVis = VISUAL_SWATCHES.Blue, nameHid = VISUAL_SWATCHES.Red, loot = VISUAL_SWATCHES.Cyan },
	["Cyan / Magenta"] = { visible = VISUAL_SWATCHES.Cyan, hidden = VISUAL_SWATCHES.Magenta, nameVis = VISUAL_SWATCHES.Cyan, nameHid = VISUAL_SWATCHES.Magenta, loot = VISUAL_SWATCHES.Cyan },
	["White / Red"] = { visible = VISUAL_SWATCHES.White, hidden = VISUAL_SWATCHES.Red, nameVis = VISUAL_SWATCHES.White, nameHid = VISUAL_SWATCHES.Red, loot = VISUAL_SWATCHES.White },
	["Yellow / Purple"] = { visible = VISUAL_SWATCHES.Yellow, hidden = VISUAL_SWATCHES.Purple, nameVis = VISUAL_SWATCHES.Yellow, nameHid = VISUAL_SWATCHES.Purple, loot = VISUAL_SWATCHES.Yellow },
	["Ghost / Mono"] = { visible = VISUAL_SWATCHES.White, hidden = Color3.fromRGB(110,125,140), nameVis = VISUAL_SWATCHES.White, nameHid = Color3.fromRGB(110,125,140), loot = VISUAL_SWATCHES.White },
}
-- Each Visual-tab dropdown maps to one OPTS color key (visible/hidden pairs)
local VISUAL_COLOR_OPTIONS = {
	{ "Box Visible", "espBoxColorVisible" }, { "Box Hidden", "espBoxColorHidden" },
	{ "Name Visible", "espNameColorVisible" }, { "Name Hidden", "espNameColorHidden" },
	{ "Skeleton Visible", "espSkeletonColorVisible" }, { "Skeleton Hidden", "espSkeletonColorHidden" },
	{ "Tracer Visible", "espTracerColorVisible" }, { "Tracer Hidden", "espTracerColorHidden" },
	{ "Distance Visible", "espDistanceColorVisible" }, { "Distance Hidden", "espDistanceColorHidden" },
	{ "Head Dot Visible", "espHeadDotColorVisible" }, { "Head Dot Hidden", "espHeadDotColorHidden" },
	{ "Chams Fill Visible", "chamsFillVisible" }, { "Chams Fill Hidden", "chamsFillHidden" },
	{ "Chams Outline Visible", "chamsOutlineVisible" }, { "Chams Outline Hidden", "chamsOutlineHidden" },
	{ "Loot Text", "lootTextColor" }, { "World Accent", "worldAccentColor" },
}
local function applyVisualPreset(name)
	local p = VISUAL_PRESETS[name]
	if not p then return end
	OPTS.visualColorPreset = name
	OPTS.espBoxColorVisible, OPTS.espSkeletonColorVisible = p.visible, p.visible
	OPTS.espTracerColorVisible, OPTS.espHeadDotColorVisible = p.visible, p.visible
	OPTS.espBoxColorHidden, OPTS.espSkeletonColorHidden = p.hidden, p.hidden
	OPTS.espTracerColorHidden, OPTS.espHeadDotColorHidden = p.hidden, p.hidden
	OPTS.espNameColorVisible = p.nameVis
	OPTS.espNameColorHidden = p.nameHid
	OPTS.espDistanceColorVisible = p.visible
	OPTS.espDistanceColorHidden = p.hidden
	OPTS.chamsFillVisible, OPTS.chamsOutlineVisible = p.visible, p.visible
	OPTS.chamsFillHidden, OPTS.chamsOutlineHidden = p.hidden, p.hidden
	OPTS.lootTextColor = p.loot
	OPTS.worldAccentColor = p.visible
	OPTS.chamsVisibilityColors = true
	pcall(function() if clearEsp then clearEsp() end end)
	pcall(function() if STATE.refreshVisualDropdowns then STATE.refreshVisualDropdowns() end end)
end
local function setVisualOptionColor(key, colorName)
	if colorName == "Preset" or colorName == nil then return end
	local col = VISUAL_SWATCHES[colorName]
	if not col then return end
	OPTS[key] = col
	if key:find("chams", 1, true) then OPTS.chamsVisibilityColors = true end
	pcall(function() if clearEsp then clearEsp() end end)
end
STATE.applyVisualPreset = applyVisualPreset
STATE.visualSwatches = VISUAL_SWATCHES
STATE.visualColorOptions = VISUAL_COLOR_OPTIONS
STATE.visualSwatchNames = VISUAL_SWATCH_NAMES
STATE.visualPresetList = VISUAL_PRESET_LIST

menuLeft:Colorpicker({
	Name = "Accent",
	Default = appearance.accent or Color3.fromRGB(92,255,138),
	Callback = function(color)
		pushUndo("accent color")
		appearance.accent = color
		applyUIPreset("SoyHub Default", true)
	end,
}, "AccentColor")

menuLeft:Header({ Text = "menu" })
menuLeft:Paragraph({ Header = "game mode", Body = "Mode: " .. tostring(STATE.gameMode or "Universal") .. "  |  Detected: " .. tostring(STATE.detectedGameName or "Unknown") .. "\nMore games coming soon." })
menuLeft:Paragraph({ Header = "layout", Body = "Slim, sharp, fixed by default. Use size controls if you need it bigger/smaller." })

menuLeft:Slider({
	Name = "Menu Width",
	Default = appearance.width,
	Minimum = 640,
	Maximum = 1100,
	DisplayMethod = "Round",
	Precision = 0,
	Suffix = " px",
	Callback = function(v) appearance.width = v; applyAppearance() end,
}, "MenuWidth")

menuLeft:Slider({
	Name = "Menu Height",
	Default = appearance.height,
	Minimum = 480,
	Maximum = 900,
	DisplayMethod = "Round",
	Precision = 0,
	Suffix = " px",
	Callback = function(v) appearance.height = v; applyAppearance() end,
}, "MenuHeight")

menuLeft:Slider({
	Name = "GUI Scale",
	Default = appearance.scale,
	Minimum = 85,
	Maximum = 130,
	DisplayMethod = "Round",
	Precision = 0,
	Suffix = "%",
	Callback = function(v) appearance.scale = v; applyAppearance() end,
}, "MenuScale")

menuLeft:Button({
	Name = "Reset Menu Size",
	Callback = function()
		appearance.width, appearance.height, appearance.scale = DEFAULT_W, DEFAULT_H, 100
		applyAppearance()
	end,
})

menuLeft:Header({ Text = "color themes" })
menuLeft:Paragraph({ Header = "themes", Body = "Pick a theme. When you pick one, it moves to the top of the list." })

local function moveThemeToTop(name)
	local out = { name }
	for _, t in ipairs(themeOrder) do
		if t ~= name then table.insert(out, t) end
	end
	themeOrder = out
	return out
end

themeDropdown = menuLeft:Dropdown({
	Name = "Theme",
	Search = false,
	Multi = false,
	Required = true,
	Options = themeOrder,
	Default = 1,
	Callback = function(value)
		if themeCallbackBusy then return end
		themeCallbackBusy = true
		pcall(function()
			pushUndo("theme: " .. value)
			if value == "Neverlose" or value == "Gamesense" then
				applyUIPreset(value, false)
				moveThemeToTop(value)
				themeDropdown:ClearOptions()
				themeDropdown:InsertOptions(themeOrder)
				syncThemeDropdown(value)
				return
			end
			appearance.theme = value
			appearance.uiPreset = "SoyHub Default"
			local preset = themes[value]
			if preset then
				for k, v in pairs(preset) do
					if not REMOVED_APPEARANCE_KEYS[k] then appearance[k] = v end
				end
			end
			appearance.corner = "sharp"
			appearance.cornerRadius = 0
			appearance.uiFont = "Code"
			appearance.headerFont = "Code"
			moveThemeToTop(value)
			themeDropdown:ClearOptions()
			themeDropdown:InsertOptions(themeOrder)
			syncThemeDropdown(value)
			applyAppearance()
			buildBackground(appearance.background)
			buildAmbient()
		end)
		themeCallbackBusy = false
	end,
}, "ColorTheme")

menuLeft:Header({ Text = "background" })
menuLeft:Dropdown({
	Name = "Background",
	Search = false,
	Multi = false,
	Required = true,
	Options = bgNames,
	Default = 2,
	Callback = function(value)
		appearance.background = value
		buildBackground(value)
	end,
}, "MenuBackground")

menuRight:Header({ Text = "ui" })
menuRight:Toggle({
	Name = "GUI Glow",
	Default = appearance.guiGlow,
	Callback = function(v) appearance.guiGlow = v; applyAppearance() end,
}, "GuiGlow")
menuRight:Toggle({
	Name = "Notifications",
	Default = Window:GetNotificationsState(),
	Callback = function(v)
		Window:SetNotificationsState(v)
	end,
}, "MenuNotifications")

-- =========================
-- Settings tab
-- =========================
settingsLeft = tabs.Settings:Section({ Side = "Left" })
settingsRight = tabs.Settings:Section({ Side = "Right" })

settingsLeft:Header({ Text = "settings" })
settingsLeft:Paragraph({ Header = "SoyHub", Body = "Global team check, config slots, panic/unload key. Right-click features for TOGGLE / HOLD / ALWAYS." })

settingsLeft:Toggle({
	Name = "Team Check",
	Default = OPTS.teamCheck,
	Callback = function(v)
		OPTS.teamCheck = v
		pcall(clearEsp)
		for _, mirror in ipairs(STATE.teamCheckMirrors or {}) do
			pcall(function() mirror:UpdateState(v) end)
		end
	end,
}, "GlobalTeamCheck")

local currentKey = Enum.KeyCode.RightControl
settingsLeft:Keybind({
	Name = "Menu Key",
	Default = currentKey,
	Callback = function() end,
	onBinded = function(bind)
		if bind and bind.EnumType == Enum.KeyCode then
			currentKey = bind
			Window:SetKeybind(bind)
			Window:Notify({ Title = "SOYHUB", Description = "menu key = " .. tostring(bind.Name), Lifetime = 3 })
		end
	end,
}, "MenuToggleKeybind")

settingsLeft:Button({
	Name = "Show Menu Key",
	Callback = function()
		Window:Notify({ Title = "SOYHUB", Description = "menu key = " .. tostring(currentKey.Name), Lifetime = 3 })
	end,
})

settingsRight:Header({ Text = "ui" })
settingsRight:Paragraph({ Header = "menu", Body = "GUI Glow and Notifications are on the Menu tab." })

settingsRight:Header({ Text = "config" })
settingsRight:Paragraph({ Header = "named configs", Body = "Scroll down to the bottom of Settings for named Save / Load configs. Saves everything: appearance, options, binds, modes and active states." })

local CONFIG_DIR = "soyhub_configs/"
local function cfgCleanup(fn)
	if STATE.registerCleanup then STATE.registerCleanup(fn) end
end
if makefolder then pcall(function() makefolder(CONFIG_DIR) end) end
-- Keep spaces and normal characters so the typed name matches the list and LOAD.
local function configKey(name)
	local s = tostring(name or ""):gsub("[%c/\\:*?\"<>|]", "_")
	s = string.gsub(s, "^%s+", ""):gsub("%s+$", "")
	return string.sub(s, 1, 60)
end
local function configPath(name) return CONFIG_DIR .. configKey(name) .. ".json" end
local AUTOLOAD_FILE = CONFIG_DIR .. "_autoload.txt"
local function getAutoLoadName()
	if not readfile then return nil end
	local ok, txt = pcall(readfile, AUTOLOAD_FILE)
	if ok and type(txt) == "string" then
		local n = configKey(txt)
		if n ~= "" then return n end
	end
	return nil
end
local function setAutoLoadName(name)
	if not writefile or not delfile then return end
	local key = name and configKey(name) or ""
	if key == "" then pcall(delfile, AUTOLOAD_FILE)
	else pcall(writefile, AUTOLOAD_FILE, key) end
end
local function encodeConfig(data)
	if HttpService and HttpService.JSONEncode then
		local ok, res = pcall(function() return HttpService:JSONEncode(data) end)
		if ok then return res end
	end
	local parts = { "local d = {}" }
	for k, v in pairs(data) do
		if type(v) == "string" then parts[#parts+1] = "d[" .. string.format("%q", k) .. "]=" .. string.format("%q", v)
		elseif type(v) == "number" or type(v) == "boolean" then parts[#parts+1] = "d[" .. string.format("%q", k) .. "]=" .. tostring(v) end
	end
	parts[#parts+1] = "return d"
	return table.concat(parts, "\n")
end
local function decodeConfig(text)
	if HttpService and HttpService.JSONDecode then
		local ok, res = pcall(function() return HttpService:JSONDecode(text) end)
		if ok and type(res) == "table" then return res end
	end
	local ok, fn = pcall(loadstring, text)
	if ok and fn then
		local ok2, res = pcall(fn)
		if ok2 and type(res) == "table" then return res end
	end
	return nil
end
-- Lossless scalar serialization so Color3 / boolean / number / Enum binds survive JSON.
local function encodeVal(v)
	if typeof(v) == "Color3" then
		return { __type = "Color3", r = v.R, g = v.G, b = v.B }
	elseif typeof(v) == "EnumItem" then
		return { __type = "Enum", enum = "Enum." .. tostring(v.EnumType), name = tostring(v.Name) }
	end
	return v
end
local function decodeVal(v)
	if type(v) == "table" then
		if v.__type == "Color3" then
			return Color3.new(tonumber(v.r) or 0, tonumber(v.g) or 0, tonumber(v.b) or 0)
		elseif v.__type == "Enum" then
			local et = string.match(tostring(v.enum), "^Enum%.([%w_]+)$")
			local enum = et and Enum[et]
			return enum and enum[v.name] or nil
		end
		return nil
	end
	return v
end
local function encodeKey(k)
	if typeof(k) == "EnumItem" then
		return { __type = "Enum", enum = "Enum." .. tostring(k.EnumType), name = tostring(k.Name) }
	end
	return nil
end
local function decodeKey(v)
	if type(v) == "string" then
		local et, kn = string.match(v, "^Enum%.([%w_]+):(.+)$")
		local enum = et and Enum[et]
		return enum and enum[kn] or nil
	end
	return decodeVal(v)
end
local function saveSlot(rawName)
	local name = configKey(rawName)
	if name == "" or name == "empty" then return false end
	local snap = snapshotAppearance()
	local feats = STATE.features or {}
	local data = { version = 2, appearance = {}, opts = {}, features = {}, teamCheck = OPTS.teamCheck, savedAt = os.date("%Y-%m-%d %H:%M") }
	for k, v in pairs(snap) do
		if type(v) ~= "table" or (type(v) == "table" and v.__type) then data.appearance[k] = encodeVal(v) end
	end
	for k, v in pairs(OPTS) do
		if type(v) == "boolean" or type(v) == "number" or type(v) == "string"
			or typeof(v) == "Color3" or typeof(v) == "EnumItem" then
			if k ~= "selectedSlot" then data.opts[k] = encodeVal(v) end
		end
	end
	for id, f in pairs(feats) do
		data.features[id] = {
			mode = f.mode,
			key = encodeKey(f.key),
			state = f.state == true,
			active = f.active == true,
		}
	end
	local path = configPath(name)
	local ok = false
	pcall(function()
		local encoded = encodeConfig(data)
		if type(encoded) ~= "string" or #encoded == 0 then error("config encode failed") end
		writefile(path, encoded)
		local check = readfile(path)
		ok = type(check) == "string" and #check > 0
	end)
	if ok then
		Window:Notify({ Title = "SOYHUB", Description = "saved config: " .. name, Lifetime = 2 })
	else
		Window:Notify({ Title = "SOYHUB", Description = "save failed: " .. name, Lifetime = 3 })
	end
	return ok
end
STATE.saveSlot = saveSlot
local function loadSlot(rawName)
	local name = configKey(rawName)
	if name == "" or name == "empty" then return false end
	local ok, text = pcall(function() return readfile(configPath(name)) end)
	if not ok or not text then
		Window:Notify({ Title = "SOYHUB", Description = "config not found: " .. name, Lifetime = 3 })
		return false
	end
	local data = decodeConfig(text)
	if type(data) ~= "table" then return false end
	pushUndo("load config: " .. name)
	if type(data.appearance) == "table" then
		for k, raw in pairs(data.appearance) do
			if not REMOVED_APPEARANCE_KEYS[k] then
				local v = decodeVal(raw)
				if v ~= nil then appearance[k] = v end
			end
		end
	end
	if type(data.opts) == "table" then
		for k, raw in pairs(data.opts) do
			local v = decodeVal(raw)
			if v ~= nil then OPTS[k] = v end
		end
	end
	if data.teamCheck ~= nil then
		OPTS.teamCheck = data.teamCheck
		for _, mirror in ipairs(STATE.teamCheckMirrors or {}) do pcall(function() mirror:UpdateState(data.teamCheck) end) end
	end
	if type(data.features) == "table" then
		local feats = STATE.features or {}
		for id, saved in pairs(data.features) do
			local f = feats[id]
			if f and saved then
				if saved.mode then f.mode = saved.mode end
				local savedKey = decodeKey(saved.key)
				if savedKey ~= nil then f.key = savedKey end
				f.state = (saved.state == true) or (f.mode == "Always")
				refreshFeatureDisplay(f)
				syncFeature(f)
				pcall(function() if f.toggleObj then f.toggleObj:UpdateState(f.state) end end)
			end
		end
	end
	if STATE.applyUIPreset then STATE.applyUIPreset(appearance.uiPreset or "SoyHub Default", true) end
	if not (STATE.isKnownLogoStyle and STATE.isKnownLogoStyle(appearance.logoStyle)) then
		appearance.logoStyle = "Ribbon S"
	end
	if logoDropdown then
		logoCallbackBusy = true
		pcall(function() logoDropdown:UpdateSelection(appearance.logoStyle) end)
		logoCallbackBusy = false
	end
	syncThemeDropdown(appearance.theme)
	buildBackground(appearance.background or "None")
	buildAmbient()
	Window:Notify({ Title = "SOYHUB", Description = "loaded config: " .. name, Lifetime = 2 })
	return true
end
STATE.loadSlot = loadSlot
-- Keep logo-shop / global-palette appearance choices across reloads even when
-- the user does not press Save again: update only the appearance block of the
-- active auto-load config, leaving features/options exactly as saved.
STATE.persistAppearanceLive = function()
	if not readfile or not writefile then return false end
	local name = getAutoLoadName()
	if not name or name == "" then return false end
	local path = configPath(name)
	local okRead, text = pcall(readfile, path)
	if not okRead or type(text) ~= "string" then return false end
	local data = decodeConfig(text)
	if type(data) ~= "table" then data = { version = 2 } end
	data.appearance = {}
	for k, v in pairs(snapshotAppearance()) do
		data.appearance[k] = encodeVal(v)
	end
	data.savedAt = os.date("%Y-%m-%d %H:%M")
	local okWrite = pcall(function() writefile(path, encodeConfig(data)) end)
	return okWrite
end
STATE.autoLoadConfig = function()
	local name = getAutoLoadName()
	if not name then return false end
	local ok = pcall(loadSlot, name)
	if ok and STATE.configUI then
		STATE.configUI.autoPick.Text = "AUTO: " .. name
		STATE.configUI.nameBox.Text = name
	end
	return ok
end

-- Single named Config section at the bottom of Settings (inside Settings' own
-- tabContent so it scrolls with Settings and is never rebuilt by Maclib).
-- Stores appearance, all options, feature modes/binds and active states.
local configUI = nil
local function getSettingsTabRight()
	local tabMap = STATE.macTabs
	if type(tabMap) ~= "table" then return nil end
	for tab, info in pairs(tabMap) do
		local nameObj = tab:FindFirstChild("TabSwitcherName")
		if nameObj and nameObj.Text == "Settings" and info.tabContent then
			local sc = info.tabContent:FindFirstChild("ElementsScrolling")
			local right = sc and sc:FindFirstChild("Right")
			if right then return right end
		end
	end
	return nil
end

local function cfgColor(key, fallback)
	local c = appearance[key] or fallback
	return c
end

local function cfgStyle()
	if not configUI then return end
	local accent = cfgColor("accent", Color3.fromRGB(92, 255, 138))
	local inputCol = cfgColor("input", Color3.fromRGB(16, 30, 22))
	local textCol = cfgColor("text", Color3.new(1, 1, 1))
	local dimCol = cfgColor("dim", Color3.fromRGB(110, 170, 130))
	local font = appearance.uiFont or "Code"
	configUI.title.TextColor3 = accent
	configUI.title.Font = font
	configUI.nameBox.BackgroundColor3 = inputCol
	configUI.nameBox.TextColor3 = textCol
	configUI.nameBox.Font = font
	configUI.status.TextColor3 = dimCol
	configUI.status.Font = font
	configUI.autoLbl.TextColor3 = dimCol
	configUI.autoLbl.Font = font
	configUI.autoPick.TextColor3 = textCol
	configUI.autoPick.Font = font
	local autoSel = getAutoLoadName()
	configUI.autoPick.Text = autoSel and ("AUTO: " .. autoSel) or "OFF"
	for _, b in ipairs({ configUI.saveBtn, configUI.loadBtn, configUI.delBtn, configUI.refreshBtn, configUI.autoPick }) do
		b.BackgroundColor3 = inputCol
		b.TextColor3 = textCol
		b.Font = font
		local st = b:FindFirstChildOfClass("UIStroke")
		if st then st.Color = accent end
	end
	for _, row in ipairs(configUI.rows) do
		row.nameLbl.TextColor3 = textCol
		row.nameLbl.Font = font
		row.loadBtn.TextColor3 = accent
		row.loadBtn.Font = font
		row.delBtn.TextColor3 = dimCol
		row.delBtn.Font = font
	end
end
STATE.styleConfigUI = cfgStyle

local function cfgButton(parent, name, text, width)
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.new(0, width, 0, 24)
	btn.BackgroundColor3 = cfgColor("input", Color3.fromRGB(16, 30, 22))
	btn.BackgroundTransparency = 0.1
	btn.BorderSizePixel = 0
	btn.Text = text
	btn.TextColor3 = cfgColor("text", Color3.new(1, 1, 1))
	btn.TextSize = 10
	btn.Font = appearance.uiFont or "Code"
	btn.AutoButtonColor = true
	btn.ZIndex = 12
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Stroke"
	stroke.Color = cfgColor("accent", Color3.fromRGB(92, 255, 138))
	stroke.Thickness = 1
	stroke.Transparency = 0.35
	stroke.Parent = btn
	btn.Parent = parent
	return btn
end

local function cfgRefreshList()
	if not configUI then return end
	local names = {}
	if listfiles then
		pcall(function()
			for _, f in ipairs(listfiles(CONFIG_DIR)) do
				local n = string.match(f, "([^/\\]+)%.json$")
				if n and n ~= "empty" then table.insert(names, n) end
			end
		end)
	end
	table.sort(names)
	local sig = table.concat(names, "|")
	if configUI.lastSig == sig then return end
	configUI.lastSig = sig
	for _, row in ipairs(configUI.rows) do
		pcall(function() row.frame:Destroy() end)
	end
	table.clear(configUI.rows)
	if #names == 0 then
		configUI.emptyLabel.Visible = true
		return
	end
	configUI.emptyLabel.Visible = false
	for _, name in ipairs(names) do
		local rowFrame = Instance.new("Frame")
		rowFrame.Name = "Cfg_" .. name
		rowFrame.Size = UDim2.new(1, -4, 0, 26)
		rowFrame.BackgroundColor3 = cfgColor("input", Color3.fromRGB(16, 30, 22))
		rowFrame.BackgroundTransparency = 0.5
		rowFrame.BorderSizePixel = 0
		rowFrame.ZIndex = 12
		rowFrame.Parent = configUI.list

		local line = Instance.new("Frame")
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.new(0, 0, 1, -1)
		line.BackgroundColor3 = cfgColor("accent", Color3.fromRGB(92, 255, 138))
		line.BackgroundTransparency = 0.75
		line.BorderSizePixel = 0
		line.ZIndex = 13
		line.Parent = rowFrame

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(1, -82, 0, 24)
		nameLbl.Position = UDim2.new(0, 8, 0, 1)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Text = name
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.TextColor3 = cfgColor("text", Color3.new(1, 1, 1))
		nameLbl.TextSize = 11
		nameLbl.Font = appearance.uiFont or "Code"
		nameLbl.ZIndex = 13
		nameLbl.Parent = rowFrame

		local delBtn = cfgButton(rowFrame, "Del", "X", 24)
		delBtn.Position = UDim2.new(1, -28, 0, 1)
		delBtn.TextColor3 = cfgColor("dim", Color3.fromRGB(110, 170, 130))
		local loadBtn = cfgButton(rowFrame, "Load", "LOAD", 50)
		loadBtn.Position = UDim2.new(1, -56, 0, 1)
		local conn1 = loadBtn.MouseButton1Click:Connect(function()
			configUI.nameBox.Text = name
			loadSlot(name)
			cfgRefreshList()
			cfgStyle()
		end)
		local conn2 = delBtn.MouseButton1Click:Connect(function()
			pcall(function() delfile(configPath(name)) end)
			configUI.status.Text = "deleted: " .. name
			cfgRefreshList()
		end)
		cfgCleanup(conn1)
		cfgCleanup(conn2)
		table.insert(configUI.rows, { frame = rowFrame, nameLbl = nameLbl, loadBtn = loadBtn, delBtn = delBtn })
	end
	local autoSel = getAutoLoadName()
	configUI.autoPick.Text = autoSel and ("AUTO: " .. autoSel) or "OFF"
	cfgStyle()
end

local function buildNamedConfigUI()
	if configUI then return end
	local right = getSettingsTabRight()
	if not right then
		task.spawn(function()
			for _ = 1, 50 do
				task.wait(0.1)
				if configUI then return end
				if getSettingsTabRight() then buildNamedConfigUI(); return end
			end
		end)
		return
	end
	local host = Instance.new("Frame")
	host.Name = "SoyHubNamedConfigs"
	host.Size = UDim2.new(1, 0, 0, 252)
	host.BackgroundTransparency = 1
	host.BorderSizePixel = 0
	host.ZIndex = 10
	host.Parent = right

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = host

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.LayoutOrder = 1
	title.Size = UDim2.new(1, 0, 0, 16)
	title.BackgroundTransparency = 1
	title.Text = "NAMED CONFIGS"
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextSize = 11
	title.Font = appearance.headerFont or appearance.uiFont or "Code"
	title.TextColor3 = cfgColor("accent", Color3.fromRGB(92, 255, 138))
	title.ZIndex = 12
	title.Parent = host

	local inputRow = Instance.new("Frame")
	inputRow.Name = "InputRow"
	inputRow.LayoutOrder = 2
	inputRow.Size = UDim2.new(1, 0, 0, 24)
	inputRow.BackgroundTransparency = 1
	inputRow.BorderSizePixel = 0
	inputRow.ZIndex = 12
	inputRow.Parent = host

	local nameBox = Instance.new("TextBox")
	nameBox.Name = "ConfigName"
	nameBox.Size = UDim2.new(1, -4, 0, 24)
	nameBox.Position = UDim2.new(0, 2, 0, 0)
	nameBox.BackgroundColor3 = cfgColor("input", Color3.fromRGB(16, 30, 22))
	nameBox.BackgroundTransparency = 0.1
	nameBox.BorderSizePixel = 0
	nameBox.Text = ""
	nameBox.PlaceholderText = "config name..."
	nameBox.TextColor3 = cfgColor("text", Color3.new(1, 1, 1))
	nameBox.TextSize = 11
	nameBox.Font = appearance.uiFont or "Code"
	nameBox.TextXAlignment = Enum.TextXAlignment.Left
	nameBox.ClearTextOnFocus = false
	nameBox.ZIndex = 13
	local boxStroke = Instance.new("UIStroke")
	boxStroke.Color = cfgColor("accent", Color3.fromRGB(92, 255, 138))
	boxStroke.Thickness = 1
	boxStroke.Transparency = 0.4
	boxStroke.Parent = nameBox
	nameBox.Parent = inputRow

	local btnRow = Instance.new("Frame")
	btnRow.Name = "ButtonRow"
	btnRow.LayoutOrder = 3
	btnRow.Size = UDim2.new(1, 0, 0, 24)
	btnRow.BackgroundTransparency = 1
	btnRow.BorderSizePixel = 0
	btnRow.ZIndex = 12
	btnRow.Parent = host

	local saveBtn = cfgButton(btnRow, "Save", "SAVE", 44)
	saveBtn.Position = UDim2.new(0, 2, 0, 0)
	local loadBtn = cfgButton(btnRow, "Load", "LOAD", 44)
	loadBtn.Position = UDim2.new(0, 49, 0, 0)
	local delBtn = cfgButton(btnRow, "Delete", "DEL", 36)
	delBtn.Position = UDim2.new(0, 96, 0, 0)
	delBtn.TextColor3 = cfgColor("dim", Color3.fromRGB(110, 170, 130))
	local refreshBtn = cfgButton(btnRow, "Refresh", "REFRESH", 56)
	refreshBtn.Position = UDim2.new(0, 135, 0, 0)
	refreshBtn.TextSize = 9

	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.LayoutOrder = 4
	status.Size = UDim2.new(1, 0, 0, 14)
	status.BackgroundTransparency = 1
	status.Text = ""
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextSize = 9
	status.Font = appearance.uiFont or "Code"
	status.TextColor3 = cfgColor("dim", Color3.fromRGB(110, 170, 130))
	status.ZIndex = 12
	status.Parent = host

	local list = Instance.new("ScrollingFrame")
	list.Name = "ConfigList"
	list.LayoutOrder = 5
	list.Size = UDim2.new(1, 0, 0, 112)
	list.BackgroundColor3 = cfgColor("input", Color3.fromRGB(16, 30, 22))
	list.BackgroundTransparency = 0.65
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 3
	list.ScrollBarImageColor3 = cfgColor("accent", Color3.fromRGB(92, 255, 138))
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.ZIndex = 12
	list.Parent = host
	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 4)
	listLayout.Parent = list
	local listPad = Instance.new("UIPadding")
	listPad.PaddingLeft = UDim.new(0, 2)
	listPad.PaddingRight = UDim.new(0, 2)
	listPad.PaddingTop = UDim.new(0, 2)
	listPad.Parent = list

	local emptyLabel = Instance.new("TextLabel")
	emptyLabel.Name = "Empty"
	emptyLabel.Size = UDim2.new(1, 0, 0, 24)
	emptyLabel.BackgroundTransparency = 1
	emptyLabel.Text = "no saved configs yet"
	emptyLabel.TextSize = 10
	emptyLabel.Font = appearance.uiFont or "Code"
	emptyLabel.TextColor3 = cfgColor("dim", Color3.fromRGB(110, 170, 130))
	emptyLabel.ZIndex = 12
	emptyLabel.Parent = list

	local autoRow = Instance.new("Frame")
	autoRow.Name = "AutoLoadRow"
	autoRow.LayoutOrder = 6
	autoRow.Size = UDim2.new(1, 0, 0, 22)
	autoRow.BackgroundTransparency = 1
	autoRow.BorderSizePixel = 0
	autoRow.ZIndex = 12
	autoRow.Parent = host

	local autoLbl = Instance.new("TextLabel")
	autoLbl.Name = "AutoLoadLabel"
	autoLbl.Size = UDim2.new(0, 62, 0, 20)
	autoLbl.Position = UDim2.new(0, 2, 0, 1)
	autoLbl.BackgroundTransparency = 1
	autoLbl.Text = "AUTO-LOAD"
	autoLbl.TextXAlignment = Enum.TextXAlignment.Left
	autoLbl.TextSize = 9
	autoLbl.Font = appearance.uiFont or "Code"
	autoLbl.TextColor3 = cfgColor("dim", Color3.fromRGB(110, 170, 130))
	autoLbl.ZIndex = 12
	autoLbl.Parent = autoRow

	local autoPick = cfgButton(autoRow, "AutoLoadPick", "OFF", 127)
	autoPick.Position = UDim2.new(0, 64, 0, 0)
	autoPick.Size = UDim2.new(1, -66, 0, 22)
	autoPick.TextSize = 9
	autoPick.TextXAlignment = Enum.TextXAlignment.Left
	local autoPad = Instance.new("UIPadding")
	autoPad.PaddingLeft = UDim.new(0, 6)
	autoPad.Parent = autoPick

	configUI = {
		host = host, title = title, nameBox = nameBox, status = status,
		saveBtn = saveBtn, loadBtn = loadBtn, delBtn = delBtn, refreshBtn = refreshBtn,
		autoLbl = autoLbl, autoPick = autoPick,
		list = list, emptyLabel = emptyLabel, rows = {},
	}
	local function currentName()
		local s = string.gsub(tostring(nameBox.Text or ""), "^%s+", "")
		s = string.gsub(s, "%s+$", "")
		return s
	end
	local function doSave()
		local name = currentName()
		if name == "" then
			status.Text = "type a config name first"
			return
		end
		if saveSlot(name) then
			status.Text = "saved: " .. name
			cfgRefreshList()
		end
	end
	local function doLoad()
		local name = currentName()
		if name == "" then
			status.Text = "type or pick a config name"
			return
		end
		if loadSlot(name) then
			status.Text = "loaded: " .. name
			cfgStyle()
		end
	end
	local c1 = saveBtn.MouseButton1Click:Connect(doSave)
	local c2 = loadBtn.MouseButton1Click:Connect(doLoad)
	local c3 = delBtn.MouseButton1Click:Connect(function()
		local name = currentName()
		if name == "" then status.Text = "type a config name first" return end
		pcall(function() delfile(configPath(name)) end)
		status.Text = "deleted: " .. name
		cfgRefreshList()
	end)
	local c4 = nameBox.FocusLost:Connect(function(enter)
		if enter then doSave() end
	end)
	local c5 = refreshBtn.MouseButton1Click:Connect(function()
		cfgRefreshList()
		local autoSel = getAutoLoadName()
		autoPick.Text = autoSel and ("AUTO: " .. autoSel) or "OFF"
		status.Text = "refreshed"
	end)
	local c6 = autoPick.MouseButton1Click:Connect(function()
		local names = {}
		if listfiles then
			pcall(function()
				for _, f in ipairs(listfiles(CONFIG_DIR)) do
					local n = string.match(f, "([^/\\]+)%.json$")
					if n and n ~= "empty" then table.insert(names, n) end
				end
			end)
		end
		table.sort(names)
		local cur = getAutoLoadName()
		local nextName = nil
		for i, n in ipairs(names) do
			if not cur then nextName = n; break end
			if n == cur then nextName = names[i + 1]; break end
		end
		setAutoLoadName(nextName)
		autoPick.Text = nextName and ("AUTO: " .. nextName) or "OFF"
		status.Text = nextName and ("auto-load: " .. nextName) or "auto-load: OFF"
	end)
	cfgCleanup(c1); cfgCleanup(c2); cfgCleanup(c3); cfgCleanup(c4); cfgCleanup(c5); cfgCleanup(c6)
	STATE.configUI = configUI
	STATE.refreshConfigList = cfgRefreshList
	cfgRefreshList()
	cfgStyle()
	task.spawn(function()
		while configUI and configUI.host.Parent do
			task.wait(1)
			if activeTabName == "Settings" then pcall(cfgRefreshList) end
		end
	end)
end
STATE.buildNamedConfigUI = buildNamedConfigUI
local colorsLeft = tabs.Colors:Section({ Side = "Left" })
local colorsRight = tabs.Colors:Section({ Side = "Right" })
colorsLeft:Header({ Name = "esp visible colors" })
colorsLeft:Colorpicker({ Name = "Box Visible", Default = (OPTS.espBoxColorVisible) or Color3.fromRGB(120,255,160), Callback = function(v) OPTS.espBoxColorVisible = v; pcall(clearEsp) end }, "EspBoxColorVisible")
colorsLeft:Colorpicker({ Name = "Name Visible", Default = (OPTS.espNameColorVisible) or Color3.fromRGB(120,255,160), Callback = function(v) OPTS.espNameColorVisible = v end }, "EspNameColorVisible")
colorsLeft:Colorpicker({ Name = "Skeleton Visible", Default = (OPTS.espSkeletonColorVisible) or Color3.fromRGB(120,255,160), Callback = function(v) OPTS.espSkeletonColorVisible = v end }, "EspSkeletonColorVisible")
colorsLeft:Colorpicker({ Name = "Tracer Visible", Default = (OPTS.espTracerColorVisible) or Color3.fromRGB(120,255,160), Callback = function(v) OPTS.espTracerColorVisible = v end }, "EspTracerColorVisible")
colorsLeft:Colorpicker({ Name = "Distance Visible", Default = (OPTS.espDistanceColorVisible) or Color3.fromRGB(120,255,160), Callback = function(v) OPTS.espDistanceColorVisible = v end }, "EspDistanceColorVisible")
colorsLeft:Colorpicker({ Name = "Head Dot Visible", Default = (OPTS.espHeadDotColorVisible) or Color3.fromRGB(120,255,160), Callback = function(v) OPTS.espHeadDotColorVisible = v end }, "EspHeadDotColorVisible")
colorsLeft:Header({ Name = "chams colors" })
colorsLeft:Colorpicker({ Name = "Chams Fill Visible", Default = (OPTS.chamsFillVisible) or Color3.fromRGB(120,255,160), Callback = function(v) OPTS.chamsFillVisible = v end }, "ChamsFillVisible")
colorsLeft:Colorpicker({ Name = "Chams Fill Hidden", Default = (OPTS.chamsFillHidden) or Color3.fromRGB(255,110,110), Callback = function(v) OPTS.chamsFillHidden = v end }, "ChamsFillHidden")
colorsLeft:Colorpicker({ Name = "Chams Outline Visible", Default = (OPTS.chamsOutlineVisible) or Color3.fromRGB(120,255,160), Callback = function(v) OPTS.chamsOutlineVisible = v end }, "ChamsOutlineVisible")
colorsLeft:Colorpicker({ Name = "Chams Outline Hidden", Default = (OPTS.chamsOutlineHidden) or Color3.fromRGB(255,110,110), Callback = function(v) OPTS.chamsOutlineHidden = v end }, "ChamsOutlineHidden")

colorsRight:Header({ Name = "esp hidden colors" })
colorsRight:Colorpicker({ Name = "Box Hidden", Default = (OPTS.espBoxColorHidden) or Color3.fromRGB(255,110,110), Callback = function(v) OPTS.espBoxColorHidden = v; pcall(clearEsp) end }, "EspBoxColorHidden")
colorsRight:Colorpicker({ Name = "Name Hidden", Default = (OPTS.espNameColorHidden) or Color3.fromRGB(255,110,110), Callback = function(v) OPTS.espNameColorHidden = v end }, "EspNameColorHidden")
colorsRight:Colorpicker({ Name = "Skeleton Hidden", Default = (OPTS.espSkeletonColorHidden) or Color3.fromRGB(255,110,110), Callback = function(v) OPTS.espSkeletonColorHidden = v end }, "EspSkeletonColorHidden")
colorsRight:Colorpicker({ Name = "Tracer Hidden", Default = (OPTS.espTracerColorHidden) or Color3.fromRGB(255,110,110), Callback = function(v) OPTS.espTracerColorHidden = v end }, "EspTracerColorHidden")
colorsRight:Colorpicker({ Name = "Distance Hidden", Default = (OPTS.espDistanceColorHidden) or Color3.fromRGB(255,110,110), Callback = function(v) OPTS.espDistanceColorHidden = v end }, "EspDistanceColorHidden")
colorsRight:Colorpicker({ Name = "Head Dot Hidden", Default = (OPTS.espHeadDotColorHidden) or Color3.fromRGB(255,110,110), Callback = function(v) OPTS.espHeadDotColorHidden = v end }, "EspHeadDotColorHidden")
colorsRight:Header({ Name = "world / misc colors" })
colorsRight:Colorpicker({ Name = "Loot Text Color", Default = (OPTS.lootTextColor) or Color3.fromRGB(255,255,255), Callback = function(v) OPTS.lootTextColor = v end }, "LootTextColor")
colorsRight:Colorpicker({ Name = "World Accent Color", Default = (OPTS.worldAccentColor) or Color3.fromRGB(255,255,255), Callback = function(v) OPTS.worldAccentColor = v end }, "WorldAccentColor")

settingsLeft:Header({ Text = "script" })
settingsLeft:Button({
	Name = "Unload SoyHub",
	Callback = function()
		pcall(function()
			STATE.unloaded = true
			if STATE.bgLoop then STATE.bgLoop:Disconnect() STATE.bgLoop = nil end
			if STATE.ambientLoop then STATE.ambientLoop:Disconnect() STATE.ambientLoop = nil end
			if STATE.uiScaleLockConn then STATE.uiScaleLockConn:Disconnect() STATE.uiScaleLockConn = nil end
			if STATE.sizeEnforceConn then STATE.sizeEnforceConn:Disconnect() STATE.sizeEnforceConn = nil end
			for _, v in pairs(STATE) do
				if typeof(v) == "RBXScriptConnection" then pcall(function() v:Disconnect() end) end
			end
			local gui = getMaclibScreenGui()
			if gui then pcall(function() gui:Destroy() end) end
			local g = getgenv and getgenv().__SoyHubGui
			if g and g.Parent then pcall(function() g:Destroy() end) end
			if getgenv then getgenv().__SoyHubUIState = nil end
		end)
	end,
})

end

-- =========================
-- ADVANCED FEATURE CONTROLLERS (toggle / hold / always + right-click menu)
-- =========================
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer
local Character = LocalPlayer and LocalPlayer.Character
local function getChar()
	local c = LocalPlayer and LocalPlayer.Character
	if c and c.Parent then Character = c end
	return Character
end
local function getHumanoid()
	local c = getChar()
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function getRoot()
	local c = getChar()
	return c and c:FindFirstChild("HumanoidRootPart")
end

local FEATURES = {}
local featureOrder = {}
local activePanic = false

STATE.features = FEATURES
STATE.featureConns = STATE.featureConns or {}
STATE.featureDrawings = STATE.featureDrawings or {}
STATE.featureSaved = STATE.featureSaved or {}

local function registerCleanup(fn)
	if typeof(fn) == "RBXScriptConnection" then
		table.insert(STATE.featureConns, function() fn:Disconnect() end)
	else
		table.insert(STATE.featureConns, fn)
	end
end
STATE.registerCleanup = registerCleanup

local function restoreAllFeatures()
	activePanic = true
	for _, f in ipairs(featureOrder) do
		f.state = false
		if f.active then
			f.active = false
			pcall(function() if f.cfg.apply then f.cfg.apply(false, f) end end)
		end
		pcall(function() if f.toggleObj then f.toggleObj:UpdateState(false) end end)
	end
	for _, fn in ipairs(STATE.featureConns) do pcall(fn) end
	STATE.featureConns = {}
	for _, d in ipairs(STATE.featureDrawings) do
		pcall(function()
			if typeof(d) == "Instance" then d:Destroy()
			elseif type(d.Remove) == "function" then d:Remove()
			elseif type(d.Destroy) == "function" then d:Destroy() end
		end)
	end
	STATE.featureDrawings = {}
	table.clear(STATE.drawPool or {})
	for k, v in pairs(STATE.featureSaved) do
		pcall(function() STATE.featureSaved[k] = nil end)
	end
end
STATE.refreshAllBadges = function()
	for _, f in ipairs(featureOrder) do refreshFeatureDisplay(f) end
	if openFeature then updateModeMenuText() end
end
STATE.restoreAllFeatures = restoreAllFeatures

-- ---------- Keybind widget + right-click mode popup (ImGui-style) ----------
local oldModeGui = gethui() and gethui():FindFirstChild("SoyHubModeMenu")
if oldModeGui then oldModeGui:Destroy() end

local modeHost = getMaclibScreenGui() or gethui()
local modeLink = Instance.new("Frame")
modeLink.Name = "SoyHubModeLink"
pcall(function() modeLink.BackgroundColor3 = Color3.fromRGB(80, 255, 150) end)
modeLink.BorderSizePixel = 0
modeLink.Visible = false
modeLink.ZIndex = 99
modeLink.Parent = modeHost

local modeFrame = Instance.new("Frame")
modeFrame.Name = "SoyHubModeMenu"
modeFrame.Size = UDim2.fromOffset(196, 146)
modeFrame.Visible = false
pcall(function() modeFrame.BackgroundColor3 = Color3.fromRGB(10, 15, 12) end)
modeFrame.BackgroundTransparency = 0.04
modeFrame.BorderSizePixel = 0
modeFrame.ZIndex = 200
modeFrame.Parent = modeHost
local modeCorner = Instance.new("UICorner")
modeCorner.CornerRadius = UDim.new(0, 8)
modeCorner.Parent = modeFrame
local modeStroke = Instance.new("UIStroke")
modeStroke.Name = "ModeStroke"
modeStroke.Color = Color3.fromRGB(80, 255, 150)
modeStroke.Thickness = 1.2
modeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
modeStroke.Parent = modeFrame

local function roundedBtn(name, text, x, y, w, h)
	local b = Instance.new("TextButton")
	b.Name = name
	pcall(function() b.BackgroundColor3 = Color3.fromRGB(20, 30, 24) end)
	b.BackgroundTransparency = 0.05
	b.BorderSizePixel = 0
	b.Font = Enum.Font.Code
	b.TextSize = 10
	b.TextXAlignment = Enum.TextXAlignment.Center
	b.TextYAlignment = Enum.TextYAlignment.Center
	b.TextColor3 = Color3.fromRGB(220, 245, 228)
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.ZIndex = 201
	b.Text = text
	b.AutoButtonColor = false
	b.Parent = modeFrame
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = b
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(70, 110, 85)
	st.Thickness = 1
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = b
	return b
end

local modeTitle = Instance.new("TextLabel")
modeTitle.Name = "Title"
modeTitle.BackgroundTransparency = 1
modeTitle.BorderSizePixel = 0
modeTitle.Font = Enum.Font.Code
modeTitle.TextSize = 10
modeTitle.TextXAlignment = Enum.TextXAlignment.Center
modeTitle.TextYAlignment = Enum.TextYAlignment.Center
modeTitle.TextColor3 = Color3.fromRGB(220, 255, 230)
modeTitle.Position = UDim2.fromOffset(6, 3)
modeTitle.Size = UDim2.new(1, -12, 0, 16)
modeTitle.ZIndex = 201
modeTitle.Parent = modeFrame

local modeBtns = {}
local modeOptions = {
	{ key = "Toggle", text = "TOGGLE" },
	{ key = "Hold",   text = "HOLD" },
	{ key = "Always", text = "ALWAYS" },
}
for i, opt in ipairs(modeOptions) do
	local col = (i - 1) % 2
	local row = math.floor((i - 1) / 2)
	local b = roundedBtn("ModeBtn_" .. opt.key, opt.text, 8 + col * 92, 22 + row * 24, 88, 20)
	modeBtns[opt.key] = b
end

local modeSep = Instance.new("Frame")
modeSep.Name = "Sep"
pcall(function() modeSep.BackgroundColor3 = Color3.fromRGB(70, 110, 85) end)
modeSep.BackgroundTransparency = 0.35
modeSep.BorderSizePixel = 0
modeSep.Position = UDim2.fromOffset(8, 72)
modeSep.Size = UDim2.fromOffset(180, 1)
modeSep.ZIndex = 201
modeSep.Parent = modeFrame

local modeQuick = {}
local quickDefs = {
	{ key = "Key",  text = "KEY/MOUSE", x = 8,   w = 80 },
	{ key = "LMB",  text = "LMB",       x = 93,  w = 31 },
	{ key = "RMB",  text = "RMB",       x = 128, w = 31 },
	{ key = "MMB",  text = "MMB",       x = 163, w = 25 },
}
for _, q in ipairs(quickDefs) do
	modeQuick[q.key] = roundedBtn("BindBtn_" .. q.key, q.text, q.x, 78, q.w, 20)
end

local modeUnbindBtn = roundedBtn("BindBtn_Unbind", "UNBIND", 8, 102, 180, 18)
for _, b in ipairs({modeUnbindBtn}) do
	b.TextSize = 9
	pcall(function() b.BackgroundColor3 = Color3.fromRGB(58, 22, 24) end)
	b.TextColor3 = Color3.fromRGB(255, 170, 170)
	local st = b:FindFirstChildOfClass("UIStroke")
	if st then st.Color = Color3.fromRGB(180, 70, 75) st.Transparency = 0.1 end
end

local modeStatus = Instance.new("TextLabel")
modeStatus.Name = "Status"
modeStatus.BackgroundTransparency = 1
modeStatus.Font = Enum.Font.Code
modeStatus.TextSize = 9
modeStatus.TextXAlignment = Enum.TextXAlignment.Center
modeStatus.TextColor3 = Color3.fromRGB(130, 180, 145)
modeStatus.Position = UDim2.fromOffset(6, 124)
modeStatus.Size = UDim2.new(1, -12, 0, 12)
modeStatus.ZIndex = 201
modeStatus.Parent = modeFrame

local modeFoot = Instance.new("TextLabel")
modeFoot.Name = "Foot"
modeFoot.BackgroundTransparency = 1
modeFoot.Font = Enum.Font.Code
modeFoot.TextSize = 8
modeFoot.TextXAlignment = Enum.TextXAlignment.Center
modeFoot.TextColor3 = Color3.fromRGB(110, 150, 125)
modeFoot.Text = "> esc unbinds  |  right-click to open"
modeFoot.Position = UDim2.fromOffset(6, 136)
modeFoot.Size = UDim2.new(1, -12, 0, 10)
modeFoot.ZIndex = 201
modeFoot.Parent = modeFrame

modeFrame.Size = UDim2.fromOffset(196, 150)

local openFeature = nil
local modeAnchor = nil
local bindingMode = false
local bindConn = nil
local modeBaseConn = nil
local modeArmedAt = 0
local modeOpenedAt = 0

-- keep synthetic mouse1 input from toggling LMB-bound features
STATE.syntheticMouse1 = false
STATE.mouse1pressSafe = function()
	STATE.syntheticMouse1 = true
	return pcall(mouse1press)
end
STATE.mouse1releaseSafe = function()
	local r = pcall(mouse1release)
	STATE.syntheticMouse1 = false
	return r
end
STATE.mouse1clickSafe = function()
	STATE.syntheticMouse1 = true
	local r = pcall(mouse1click)
	STATE.syntheticMouse1 = false
	return r
end

local shortKeys = {
	LeftControl = "LCtrl", RightControl = "RCtrl", LeftShift = "LShift", RightShift = "RShift",
	LeftAlt = "LAlt", RightAlt = "RAlt", Space = "Space", Enter = "Enter", Backspace = "Bksp",
	Escape = "Esc", CapsLock = "Caps", Tab = "Tab",
}
function keyLabel(k)
	if not k then return "?" end
	if k == Enum.UserInputType.MouseButton2 then return "RMB" end
	if k == Enum.UserInputType.MouseButton1 then return "LMB" end
	if k == Enum.UserInputType.MouseButton3 then return "MMB" end
	if k.EnumType == Enum.KeyCode then
		local n = tostring(k.Name or "?")
		return shortKeys[n] or (#n > 6 and string.sub(n, 1, 6) or n)
	end
	return "?"
end

function formatBadge(f)
	if f.mode == "Always" then return "ON" end
	if not f.key then return "NONE" end
	return keyLabel(f.key)
end

local function formatFeatureName(f)
	return f.name
end

function inMenuArea(pos)
	local b = getBase()
	if b and b.Visible then
		local ap, as = b.AbsolutePosition, b.AbsoluteSize
		if pos.X >= ap.X and pos.X <= ap.X + as.X and pos.Y >= ap.Y and pos.Y <= ap.Y + as.Y then return true end
	end
	if modeFrame.Visible then
		local ap, as = modeFrame.AbsolutePosition, modeFrame.AbsoluteSize
		if pos.X >= ap.X and pos.X <= ap.X + as.X and pos.Y >= ap.Y and pos.Y <= ap.Y + as.Y then return true end
	end
	return false
end

local modeClickPos = Vector2.new(0, 0)
function repositionMode()
	if not modeFrame.Visible then return end
	local b = getBase()
	if not b then return end
	local c = Workspace.CurrentCamera
	local vp = c and c.ViewportSize or Vector2.new(1920, 1080)
	local sx, sy = modeFrame.AbsoluteSize.X, modeFrame.AbsoluteSize.Y
	local bx, by = b.AbsolutePosition.X, b.AbsolutePosition.Y
	local bw, bh = b.AbsoluteSize.X, b.AbsoluteSize.Y
	-- open right where the user right-clicked, kept cleanly on top of the menu
	local x = math.clamp(modeClickPos.X - 24, bx + 6, math.max(bx + 6, bx + bw - sx - 6))
	local y = math.clamp(modeClickPos.Y - 18, by + 6, math.max(by + 6, by + bh - sy - 6))
	x = math.clamp(x, 4, math.max(4, vp.X - sx - 4))
	y = math.clamp(y, 4, math.max(4, vp.Y - sy - 4))
	modeFrame.Position = UDim2.fromOffset(x, y)
	local offX = modeFrame.AbsolutePosition.X - x
	local offY = modeFrame.AbsolutePosition.Y - y
	modeFrame.Position = UDim2.fromOffset(x - offX, y - offY)
	modeLink.Visible = false
end

function updateModeMenuText()
	if not openFeature then return end
	local f = openFeature
	modeTitle.Text = "> " .. f.name
	modeTitle.Text = "> " .. f.name .. "  [" .. formatBadge(f) .. "]"
	for _, opt in ipairs(modeOptions) do
		local b = modeBtns[opt.key]
		if b then
			local isSel = (opt.key == f.mode)
			pcall(function() b.BackgroundColor3 = isSel and (appearance.accent or Color3.fromRGB(92,255,138)):Lerp(appearance.section or Color3.fromRGB(12,22,16), 0.62) or (appearance.input or Color3.fromRGB(16,30,22)) end)
			b.TextColor3 = isSel and appearance.text or appearance.dim
			local st = b:FindFirstChildOfClass("UIStroke")
			if st then st.Color = isSel and appearance.accent or appearance.dim; st.Transparency = isSel and 0 or 0.45 end
			setIfChanged(b, "Font", getUIFont(appearance.uiFont))
		end
	end
	for qk, b in pairs(modeQuick) do
		local isSel = (qk == "LMB" and f.key == Enum.UserInputType.MouseButton1)
			or (qk == "RMB" and f.key == Enum.UserInputType.MouseButton2)
			or (qk == "MMB" and f.key == Enum.UserInputType.MouseButton3)
			or (qk == "Key" and bindingMode)
		pcall(function() b.BackgroundColor3 = isSel and (appearance.accent or Color3.fromRGB(92,255,138)):Lerp(appearance.section or Color3.fromRGB(12,22,16), 0.65) or (appearance.input or Color3.fromRGB(16,30,22)) end)
		b.TextColor3 = isSel and appearance.text or appearance.dim
		setIfChanged(b, "Font", getUIFont(appearance.uiFont))
	end
	modeTitle.TextColor3 = appearance.text or Color3.fromRGB(220,255,228)
	modeStatus.TextColor3 = appearance.dim or Color3.fromRGB(110,170,130)
	modeFoot.TextColor3 = appearance.dim or Color3.fromRGB(110,170,130)
	pcall(function() modeSep.BackgroundColor3 = appearance.dim or Color3.fromRGB(110,160,125) end)
	pcall(function() modeLink.BackgroundColor3 = appearance.accent or Color3.fromRGB(92,255,138) end)
	modeStroke.Color = (UI_PRESETS[appearance.uiPreset] and UI_PRESETS[appearance.uiPreset].strokeTint) or appearance.accent
	if bindingMode then
		modeStatus.Text = "press any key or LMB / RMB / MMB..."
	else
		local modeNames = { Toggle = "TOGGLE", Hold = "HOLD", Always = "ALWAYS" }
		modeStatus.Text = "mode: " .. (modeNames[f.mode] or tostring(f.mode))
	end
end
STATE.styleModeMenu = updateModeMenuText

function refreshFeatureDisplay(f)
	pcall(function()
		if f.toggleObj then f.toggleObj:UpdateName(formatFeatureName(f)) end
	end)
	if f.frame then
		-- Maclib's own tween owns TogglerHead.Position; don't fight it here.
		local badge = f.frame:FindFirstChild("SoyHubBindBadge")
		if badge then
			badge.Text = formatBadge(f)
			badge.TextColor3 = f.active and appearance.text or appearance.dim
			local stroke = badge:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = f.active and appearance.accent or appearance.dim
				stroke.Transparency = f.active and 0 or 0.45
			end
			pcall(function() badge.BackgroundColor3 = f.active and (appearance.accent or Color3.fromRGB(92,255,138)):Lerp(appearance.section or Color3.fromRGB(12,22,16), 0.75) or (appearance.input or Color3.fromRGB(16,30,22)) end)
		end
		local icon = f.frame:FindFirstChild("SoyHubFeatureIcon")
		if icon then icon.ImageColor3 = f.active and appearance.accent or appearance.accent:Lerp(appearance.dim, 0.45) end
		local nameObj = f.frame:FindFirstChild("ToggleName")
		if nameObj and nameObj:IsA("TextLabel") then
			nameObj.TextColor3 = f.active and appearance.text or appearance.text:Lerp(appearance.accent, 0.32)
			local startX = icon and 27 or 8
			local reserve = badge and (WidgetKit.SWITCH_BADGE_RESERVE + startX) or (WidgetKit.SWITCH_LABEL_RESERVE + startX)
			local rw = f.frame.AbsoluteSize.X
			if rw < 80 then rw = 271 end
			fitTextSize(nameObj, 13, 11, math.max(80, rw - reserve), 2)
		end
	end
	if openFeature == f then updateModeMenuText() end
end

function computeActive(f)
	if activePanic then return false end
	if f.mode == "Always" then return true end
	if f.mode == "Press" then return (f.pressUntil or 0) > os.clock() end
	if f.mode == "Hold" then
		if f.key then
			if f.key == Enum.UserInputType.MouseButton1 and STATE.syntheticMouse1 then return false end
			if f.key.EnumType == Enum.KeyCode then
				return UserInputService:IsKeyDown(f.key)
			elseif f.key.EnumType == Enum.UserInputType then
				return UserInputService:IsMouseButtonPressed(f.key)
			end
		end
		return false
	end
	return f.state == true
end

function syncFeature(f)
	local want = computeActive(f)
	if want ~= f.active then
		f.active = want
		if f.cfg.apply then pcall(f.cfg.apply, want, f) end
		refreshFeatureDisplay(f)
	end
end
STATE.syncFeature = syncFeature

function closeModeMenu()
	modeFrame.Visible = false
	modeLink.Visible = false
	if modeBaseConn then modeBaseConn:Disconnect(); modeBaseConn = nil end
	if bindConn then bindConn:Disconnect(); bindConn = nil end
	openFeature = nil
	modeAnchor = nil
	bindingMode = false
	modeArmedAt = 0
	modeStatus.Text = ""
end
registerCleanup(closeModeMenu)

function openModeMenu(f, pos, rowFrame)
	if not f then return end
	modeClickPos = pos or UserInputService:GetMouseLocation()
	openFeature = f
	modeAnchor = rowFrame or f.frame
	bindingMode = false
	if bindConn then bindConn:Disconnect(); bindConn = nil end
	modeStatus.Text = ""
	modeFrame.Visible = true
	modeOpenedAt = os.clock()
	if modeBaseConn then modeBaseConn:Disconnect() end
	local b = getBase()
	if b then
		modeBaseConn = b:GetPropertyChangedSignal("Position"):Connect(repositionMode)
	end
	repositionMode()
	updateModeMenuText()
end

function startRebind(f)
	if not f then return end
	if not modeFrame.Visible then openModeMenu(f) end
	bindingMode = true
	openFeature = f
	modeArmedAt = os.clock() + 0.18
	modeStatus.Text = "press a key or mouse button now..."
	if bindConn then bindConn:Disconnect() end
	bindConn = UserInputService.InputBegan:Connect(function(input)
		if not bindingMode then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement then return end
		local isKey = input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode ~= Enum.KeyCode.Unknown
		local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.MouseButton2
			or input.UserInputType == Enum.UserInputType.MouseButton3
		if not isKey and not isMouse then return end
		-- ignore only the initial left click that opened KEY/MOUSE binding mode
		if input.UserInputType == Enum.UserInputType.MouseButton1 and os.clock() < modeArmedAt then return end
		if isKey and input.KeyCode == Enum.KeyCode.Escape then
			-- Escape is reserved: never bind it, completely unbind this feature instead
			f.key = nil
			f.mode = "Toggle"
			f.state = false
			f.pressUntil = 0
			pcall(function() if f.toggleObj then f.toggleObj:UpdateState(false) end end)
			syncFeature(f)
			bindingMode = false
			if bindConn then bindConn:Disconnect(); bindConn = nil end
			refreshFeatureDisplay(f)
			updateModeMenuText()
			modeStatus.Text = "escape cannot be bound - feature unbound"
			return
		end
		f.key = isKey and input.KeyCode or input.UserInputType
		bindingMode = false
		if bindConn then bindConn:Disconnect(); bindConn = nil end
		refreshFeatureDisplay(f)
		updateModeMenuText()
		modeStatus.Text = "bound to " .. keyLabel(f.key)
	end)
	updateModeMenuText()
end

function setFeatureMode(f, key)
	if not f then return end
	local validModes = { Toggle = true, Press = true, Hold = true, Always = true }
	local validQuick = { Key = true, LMB = true, RMB = true, MMB = true }
	if not validModes[key] and not validQuick[key] then return end
	if key == "Key" then
		startRebind(f)
		return
	end
	if key == "LMB" or key == "RMB" or key == "MMB" then
		f.key = (key == "LMB" and Enum.UserInputType.MouseButton1)
			or (key == "RMB" and Enum.UserInputType.MouseButton2)
			or Enum.UserInputType.MouseButton3
		modeStatus.Text = "bound to " .. keyLabel(f.key)
	else
		f.mode = key
		modeStatus.Text = "mode: " .. key
		if key == "Hold" or key == "Press" then
			f.state = false
			f.held = false
			f.pressUntil = 0
			pcall(function() if f.toggleObj then f.toggleObj:UpdateState(false) end end)
		elseif key == "Toggle" then
			-- keep current state
		elseif key == "Always" then
			f.state = true
		end
	end
	bindingMode = false
	if bindConn then bindConn:Disconnect(); bindConn = nil end
	refreshFeatureDisplay(f)
	syncFeature(f)
	if f.mode == "Always" then
		pcall(function() if f.toggleObj then f.toggleObj:UpdateState(true) end end)
		f.state = true
	elseif f.mode == "Toggle" then
		pcall(function() if f.toggleObj then f.toggleObj:UpdateState(f.state) end end)
	end
	updateModeMenuText()
end

for key, btn in pairs(modeBtns) do
	btn.MouseButton1Click:Connect(function()
		setFeatureMode(openFeature, key)
	end)
end
for key, btn in pairs(modeQuick) do
	btn.MouseButton1Click:Connect(function()
		setFeatureMode(openFeature, key)
	end)
end

modeUnbindBtn.MouseButton1Click:Connect(function()
	local f = openFeature
	if not f then return end
	f.key = nil
	f.held = false
	f.state = false
	f.pressUntil = 0
	if f.mode == "Always" then f.mode = "Toggle" end
	pcall(function() if f.toggleObj then f.toggleObj:UpdateState(false) end end)
	bindingMode = false
	if bindConn then bindConn:Disconnect(); bindConn = nil end
	syncFeature(f)
	refreshFeatureDisplay(f)
	updateModeMenuText()
	modeStatus.Text = "unbinded"
end)



STATE.debugControllers = {
	startRebind = startRebind,
	openModeMenu = openModeMenu,
	closeModeMenu = closeModeMenu,
	setFeatureMode = setFeatureMode,
	syncFeature = syncFeature,
	computeActive = computeActive,
	refreshFeatureDisplay = refreshFeatureDisplay,
	keyLabel = keyLabel,
	hitTestFeature = hitTestFeature,
	formatBadge = formatBadge,
}

-- global bind handling: Toggle / Press / Hold for keyboard and LMB / RMB / MMB
function matchesInput(f, input)
	if not f.key or f.key == Enum.KeyCode.Escape then return false end
	if f.key.EnumType == Enum.KeyCode then
		return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == f.key
	end
	return input.UserInputType == f.key
end
local function isRendered(gui, root)
	if not gui or not gui:IsA("GuiObject") then return false end
	local cur = gui
	while cur and cur ~= root do
		if not cur.Visible then return false end
		local sz = cur.AbsoluteSize
		if sz.X <= 0 or sz.Y <= 0 then return false end
		cur = cur.Parent
	end
	return cur == root
end

local function hitTestFeature(pos)
	local base = getBase()
	local best, bestScore = nil, math.huge
	for _, f in ipairs(featureOrder) do
		local fr = f.frame
		if fr and not f.noBind and isRendered(fr, base) then
			local ap, as = fr.AbsolutePosition, fr.AbsoluteSize
			if pos.X >= ap.X and pos.X <= ap.X + as.X + 30 and pos.Y >= ap.Y and pos.Y <= ap.Y + as.Y then
				-- only accept points not clipped out by a scroll frame
				local clipped = false
				local cur = fr.Parent
				while cur and cur ~= base do
					if cur:IsA("ScrollingFrame") then
						local cp, cs = cur.AbsolutePosition, cur.AbsoluteSize
						if pos.X < cp.X or pos.X > cp.X + cs.X or pos.Y < cp.Y or pos.Y > cp.Y + cs.Y then
							clipped = true
							break
						end
					end
					cur = cur.Parent
				end
				if not clipped then
					local badge = fr:FindFirstChild("SoyHubBindBadge")
					local bc = badge and (badge.AbsolutePosition + badge.AbsoluteSize / 2)
						or Vector2.new(ap.X + as.X - 20, ap.Y + as.Y / 2)
					local score = (pos - bc).Magnitude
					if score < bestScore then bestScore = score; best = f end
				end
			end
		end
	end
	return best
end

if STATE.debugControllers then
	STATE.debugControllers.hitTestFeature = hitTestFeature
	STATE.debugControllers.formatBadge = formatBadge
end

registerCleanup(UserInputService.InputBegan:Connect(function(input, gpe)
	if activePanic then return end
	-- bindings open only from the bind badge button (see registerFeature)
	if gpe or bindingMode then return end
	local isKey = input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode ~= Enum.KeyCode.Unknown
	local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.MouseButton2
		or input.UserInputType == Enum.UserInputType.MouseButton3
	if not isKey and not isMouse then return end
	if isMouse and (inMenuArea(input.Position) or STATE.syntheticMouse1) then return end
	for _, f in ipairs(featureOrder) do
		if matchesInput(f, input) then
			if f.mode == "Toggle" then
				f.state = not f.state
				pcall(function() if f.toggleObj then f.toggleObj:UpdateState(f.state) end end)
				syncFeature(f)
			elseif f.mode == "Press" then
				f.pressUntil = os.clock() + 0.18
				syncFeature(f)
			end
		end
	end
end))

-- close popup immediately on any mouse press outside it (including clicks consumed by GUI/game)
registerCleanup(UserInputService.InputBegan:Connect(function(input)
	if not modeFrame.Visible or bindingMode then return end
	local ut = input.UserInputType
	if ut ~= Enum.UserInputType.MouseButton1
		and ut ~= Enum.UserInputType.MouseButton2
		and ut ~= Enum.UserInputType.MouseButton3 then return end
	local ap, as = modeFrame.AbsolutePosition, modeFrame.AbsoluteSize
	local p = input.Position
	if p.X < ap.X or p.X > ap.X + as.X or p.Y < ap.Y or p.Y > ap.Y + as.Y then
		STATE.closeModeMenu()
	end
end))

function registerFeature(id, cfg)
	if FEATURES[id] then return FEATURES[id] end
	local section = cfg.section
	if not section then return nil end
	local noBind = cfg.noBind or noBindSections[section] == true
	local f = {
		id = id,
		name = cfg.name,
		noBind = noBind,
		mode = cfg.mode or "Toggle",
		key = cfg.key or nil,
		state = cfg.default == true,
		active = false,
		cfg = cfg,
		opts = cfg.opts or {},
		toggleObj = nil,
		frame = nil,
	}
	-- Maclib Section() returns a function table; get its underlying Frame via upvalue
	local sectionFrame
	pcall(function()
		local v = debug.getupvalue(section.Toggle, 1)
		if typeof(v) == "Instance" and v:IsA("GuiObject") then sectionFrame = v end
	end)

	local toggleObj = section:Toggle({
		Name = formatFeatureName(f),
		Default = f.state,
		Callback = function(v)
			f.state = v == true
			-- manual switch should always win: turning OFF disables regardless of mode/bind
			if f.mode ~= "Always" then
				if f.state == false then
					f.held = false
					f.pressUntil = 0
					f.active = false
					if f.cfg.apply then pcall(f.cfg.apply, false, f) end
					refreshFeatureDisplay(f)
				else
					-- turning ON manually
					if f.mode == "Toggle" then
						f.active = true
						if f.cfg.apply then pcall(f.cfg.apply, true, f) end
						refreshFeatureDisplay(f)
					else
						-- Hold/Press: keep mode/key; let sync decide (key may already be held)
						f.active = computeActive(f)
						if f.cfg.apply then pcall(f.cfg.apply, f.active, f) end
						refreshFeatureDisplay(f)
					end
				end
			else
				syncFeature(f)
			end
		end,
	}, id .. "_Feature")
	f.toggleObj = toggleObj

	-- find the Maclib toggle frame created for this feature
	local frame
	local searchRoot = sectionFrame or getBase()
	if searchRoot then
		local list = searchRoot:IsA("Frame") and searchRoot:GetChildren() or searchRoot:GetDescendants()
		for _, d in ipairs(list) do
			if d:IsA("Frame") and d.Name == "Toggle" then
				local n = d:FindFirstChild("ToggleName")
				if n and string.find(n.Text, f.name, 1, true) == 1 then frame = d end
			end
		end
	end
	f.frame = frame

	if frame then
		local nameObj = frame:FindFirstChild("ToggleName")
		if nameObj and nameObj:IsA("TextLabel") then
			nameObj.Position = UDim2.new(0, 24, 0.5, 0)
			nameObj.Size = UDim2.new(1, -110, 0, 0)
			nameObj.TextXAlignment = Enum.TextXAlignment.Left
			nameObj.TextWrapped = false
			pcall(function() nameObj.TextTruncate = Enum.TextTruncate.AtEnd end)
		end

		local icon = Instance.new("ImageLabel")
		icon.Name = "SoyHubFeatureIcon"
		icon.BackgroundTransparency = 1
		icon.BorderSizePixel = 0
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 4, 0.5, 0)
		icon.Size = UDim2.fromOffset(14, 14)
		icon.ScaleType = Enum.ScaleType.Fit
		icon.Image = cfg.icon or "rbxassetid://7734058803"
		icon.ImageColor3 = (appearance.accent or Color3.fromRGB(92,255,138)):Lerp(appearance.dim or Color3.fromRGB(110,170,130), 0.45)
		icon.ZIndex = 5
		icon.Parent = frame

		if not noBind then
		local badge = Instance.new("TextButton")
		badge.Name = "SoyHubBindBadge"
		badge.AnchorPoint = Vector2.new(1, 0.5)
		badge.Position = UDim2.new(1, WidgetKit.SWITCH_BADGE_RIGHT, 0.5, 0)
		badge.Size = UDim2.fromOffset(40, 18)
		pcall(function() badge.BackgroundColor3 = appearance.input or Color3.fromRGB(16,30,22) end)
		badge.BackgroundTransparency = 0
		badge.BorderSizePixel = 0
		badge.AutoButtonColor = false
		badge.Font = getUIFont(appearance.uiFont)
		badge.TextSize = 9
		badge.Text = formatBadge(f)
		badge.TextColor3 = appearance.dim or Color3.fromRGB(110,170,130)
		badge.TextXAlignment = Enum.TextXAlignment.Center
		badge.TextYAlignment = Enum.TextYAlignment.Center
		badge.ZIndex = 6
		badge.Parent = frame
		local bStroke = Instance.new("UIStroke")
		bStroke.Color = appearance.dim
		bStroke.Thickness = 1
		bStroke.Transparency = 0.45
		bStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		bStroke.Parent = badge

		registerCleanup(badge.MouseButton1Click:Connect(function()
			openModeMenu(f, badge.AbsolutePosition + badge.AbsoluteSize/2, frame)
		end))
		end
	end

	FEATURES[id] = f
	featureOrder[#featureOrder + 1] = f
	return f
end

-- Single main feature loop (RenderStepped so overrides land after game physics)
registerCleanup(RunService.RenderStepped:Connect(function(dt)
	if activePanic then return end
	STATE.silentFireActive = shouldSilentFire()
	for _, f in ipairs(featureOrder) do
		syncFeature(f)
		if f.active and f.cfg.tick then
			pcall(f.cfg.tick, dt, f)
		end
	end
end))

-- shared settings/options bag for feature modules
local _oldOpts = OPTS
OPTS = {
	aimKey = Enum.KeyCode.E,
	aimEnabled = false,
	fovRadius = 120,
	aimMaxDist = 20000,
	fovVisible = true,
	aimBone = "Head",
	smoothness = 0.35,
	teamCheck = false,
	visibilityCheck = false,
	noRecoil = false,
	noSpread = false,
	wallbang = false,
	hitboxExpand = 10,
	hbeBone = "Head",
	hitboxChams = false,
	hitboxChamsTransparency = 0.55,
	instaHit = false,
	killAura = false,
	killAuraRadius = 18,
	killAllLoop = true,
	killAllRange = 20000,
	triggerDelay = 45,
	rapidFireMult = 2.0,
	triggerMode = "Hold",
	speedValue = 32,
	cframeSpeed = false,
	flySpeed = 55,
	superSlideSpeed = 55,
	jumpPower = 70,
	clickTpKey = Enum.KeyCode.LeftControl,
	espEnabled = false,
	espBoxes = true,
	espSkeleton = false,
	espHealth = true,
	espWeapon = true,
	espCarried = true,
	lootEsp = false,
	chams = false,
	chamsTint = "Auto",
	tracers = false,
	fullbright = false,
	infiniteStamina = false,
	antiRagdoll = false,
	autoRob = false,
	remoteLoot = false,
	autoSell = false,
	antiAfk = false,
	streamerMode = false,
	watermark = false,
}
-- Preserve color/default fields assigned earlier on the shared OPTS table.
for k, v in pairs(_oldOpts) do
	if OPTS[k] == nil then OPTS[k] = v end
end

STATE.featureOpts = OPTS

-- ---------- shared feature helpers ----------
local cam = Workspace.CurrentCamera
function getCamera()
	local c = Workspace.CurrentCamera
	if c then cam = c end
	return c
end

function getMouse()
	return LocalPlayer and LocalPlayer:GetMouse()
end

function saveOriginal(obj, prop)
	if not obj then return end
	local key = tostring(obj:GetFullName()) .. "|" .. prop
	if STATE.featureSaved[key] == nil then
		local ok, val = pcall(function() return obj[prop] end)
		if ok then STATE.featureSaved[key] = val end
	end
	return STATE.featureSaved[key]
end

function drawPool()
	if not STATE.drawPool then STATE.drawPool = {} end
	return STATE.drawPool
end

function getDraw(id, key, kind)
	local pool = drawPool()
	pool[id] = pool[id] or {}
	if not pool[id][key] then
		local ok, d = pcall(function() return Drawing.new(kind) end)
		if ok and d then
			pool[id][key] = d
			table.insert(STATE.featureDrawings, d)
		end
	end
	return pool[id][key]
end

function hideDrawGroup(id)
	local pool = drawPool()[id]
	if not pool then return end
	for _, d in pairs(pool) do
		pcall(function() d.Visible = false end)
	end
end

function clearDrawGroup(id)
	local pool = drawPool()[id]
	if not pool then return end
	for _, d in pairs(pool) do pcall(function() d:Remove() end) end
	drawPool()[id] = nil
end

-- Global team check: one switch used by aim, ESP, troll, HVH, everything
function isFriendly(plr)
	if not plr or plr == LocalPlayer then return true end
	if not OPTS.teamCheck then return false end
	local function teamOf(p)
		if not p then return nil end
		local t = p:GetAttribute("Team")
		if t ~= nil and t ~= "" then return t end
		if p.Team then return p.Team.Name or tostring(p.Team) end
		return nil
	end
	local mine = teamOf(LocalPlayer)
	local theirs = teamOf(plr)
	if mine == nil or theirs == nil then return false end
	if theirs ~= mine then return false end
	local hasEnemyTeam = false
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer then
			local pt = teamOf(p)
			if pt ~= nil and pt ~= mine then hasEnemyTeam = true break end
		end
	end
	-- same team only counts as friendly when a real enemy team exists
	if not hasEnemyTeam then return false end
	return true
end

-- Safe zones (Police Station, The Yard, safe houses, etc.): ROB RUNNERS sets
-- LocalPlayer attribute "Zone" to "Green" while protected and "Red" in hot
-- zones. Any auto-fire feature must stay completely silent there so it never
-- wastes ammo, makes noise, or tries to shoot protected players.
function STATE.inSafeZone()
	local lp = LocalPlayer
	if not lp then return false end
	local z = lp:GetAttribute("Zone")
	if z == nil then return false end
	return tostring(z) ~= "Red"
end

-- The game's own Hostile(plr) module (same one AimAssist / server damage rules use).
local hostileFn = nil
do
	local ok, fn = pcall(function()
		local client = LocalPlayer and LocalPlayer.PlayerScripts:FindFirstChild("Client")
		local hm = client and client:FindFirstChild("Hostile")
		return hm and require(hm) or nil
	end)
	if ok and type(fn) == "function" then hostileFn = fn end
end

-- Exact server-side target eligibility (AimAssistController copies the same rules):
-- alive, hostile, not downed/jailed/shielded/tutorial.
function isCombatTarget(plr, char)
	if not plr or plr == LocalPlayer then return false end
	local c = char or plr.Character
	if not c then return false end
	local h = c:FindFirstChildOfClass("Humanoid")
	local r = c:FindFirstChild("HumanoidRootPart")
	if not h or not r or h.Health <= 0 then return false end
	if isFriendly(plr) then return false end
	if hostileFn then
		local ok, hostile = pcall(hostileFn, plr)
		if ok and hostile == false then return false end
	end
	if c:GetAttribute("Dead") == true or c:GetAttribute("Downed") == true then return false end
	if plr:GetAttribute("Jailed") == true then return false end
	local shieldUntil = tonumber(c:GetAttribute("ShieldUntil")) or 0
	if shieldUntil > workspace:GetServerTimeNow() then return false end
	if plr:GetAttribute("TutorialStep") ~= nil then return false end
	return true
end

-- Knocked / downed players: the game sets Character attribute "Downed" = true
-- while they are on the ground (alive with 1 HP, waiting for revive / bleed-out).
-- AimAssist skips them, but bullets can still finish them, so the combat combo
-- treats them as low-priority finisher targets.
function isKnockedChar(char)
	if not char then return false end
	local d = char:GetAttribute("Downed")
	if d == true then return true end
	if type(d) == "number" then return d ~= 0 end
	if type(d) == "string" then
		local low = d:lower()
		return low ~= "" and low ~= "false" and low ~= "0"
	end
	return d ~= nil and d ~= false
end

function isKnockedTarget(plr, char)
	if not plr or plr == LocalPlayer then return false end
	local c = char or plr.Character
	if not c or not isKnockedChar(c) then return false end
	local h = c:FindFirstChildOfClass("Humanoid")
	local r = c:FindFirstChild("HumanoidRootPart")
	if not h or not r or h.Health <= 0 then return false end
	if c:GetAttribute("Dead") == true or c:GetAttribute("Corpsed") == true then return false end
	if isFriendly(plr) then return false end
	if hostileFn then
		local ok, hostile = pcall(hostileFn, plr)
		if ok and hostile == false then return false end
	end
	if plr:GetAttribute("Jailed") == true then return false end
	local shieldUntil = tonumber(c:GetAttribute("ShieldUntil")) or 0
	if shieldUntil > workspace:GetServerTimeNow() then return false end
	if plr:GetAttribute("TutorialStep") ~= nil then return false end
	return true
end

function getTargetChars(includeSelf, combatOnly)
	local out = {}
	local serverNow = combatOnly and workspace:GetServerTimeNow() or nil
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer or includeSelf then
			local c = plr.Character
			local h = c and c:FindFirstChildOfClass("Humanoid")
			local r = c and c:FindFirstChild("HumanoidRootPart")
			if h and r and h.Health > 0 and not isFriendly(plr) then
				local ok = true
				local knocked = isKnockedChar(c)
				if combatOnly then
					ok = isCombatTarget(plr, c)
					if not ok then
						ok = isKnockedTarget(plr, c)
						knocked = ok
					end
					if ok and serverNow then
						local shieldUntil = tonumber(c:GetAttribute("ShieldUntil")) or 0
						if shieldUntil > serverNow then ok = false end
					end
				end
				if ok then
					table.insert(out, {
						player = plr, char = c, hum = h, root = r,
						head = c:FindFirstChild("Head"), knocked = knocked,
					})
				end
			end
		end
	end
	return out
end

-- The vehicle model the local player is currently seated in (nil when on foot).
-- The game's own WeaponController bullet raycast ignores the shooter's vehicle
-- with the exact expression Humanoid.SeatPart:FindFirstAncestorOfClass("Model")
-- (both in fire() and in the vehicle camera), so drive-by shots pass through
-- the car's own body/windows. Our visibility checks, crosshair test and Silent
-- Aim rewrite must ignore that same model too: the third-person car camera sits
-- behind the car and its ray to a target crosses the car body, which used to
-- mark every target "not visible" and skip the Silent Aim rewrite, so bullets
-- just followed the crosshair (very obvious with No Spread / No Recoil) and
-- Triggerbot kept firing without any hits.
function getLocalVehicleModel()
	local ch = LocalPlayer and LocalPlayer.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if not seat then return nil end
	local model = seat:FindFirstAncestorOfClass("Model")
	if model and model ~= ch then return model end
	return nil
end

-- The vehicle model a target is sitting in (nil when on foot). The game's own
-- bullet code lets shots pass into vehicle occupants: when the primary ray hits
-- a vehicle body it re-raycasts up to 9 studs through the car against the
-- occupant characters only. Our visibility / Silent Aim reachability checks
-- must ignore the TARGET's vehicle for the same reason: otherwise a target in
-- a car is always "blocked by their own car" and the shot is never rewritten,
-- so car-vs-car fights just fire straight along the crosshair and miss.
function getTargetVehicleModel(char)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	if not seat then return nil end
	local model = seat:FindFirstAncestorOfClass("Model")
	if model and model ~= char then return model end
	return nil
end

local function getVehicleModelOfPart(inst)
	local vehFolder = Workspace:FindFirstChild("Vehicles")
	if not vehFolder or not inst or not inst:IsDescendantOf(vehFolder) then return nil end
	local cur = inst:FindFirstAncestorOfClass("Model")
	while cur do
		if cur.Parent == vehFolder then return cur end
		cur = cur:FindFirstAncestorOfClass("Model")
	end
	return nil
end

local function occupantTargetInVehicle(vehicleModel)
	if not vehicleModel then return nil end
	local myChar = getChar()
	for _, d in ipairs(vehicleModel:GetDescendants()) do
		if d:IsA("Seat") or d:IsA("VehicleSeat") then
			local occ = d.Occupant
			local oc = occ and occ.Parent
			if oc and oc ~= myChar then
				local opl = Players:GetPlayerFromCharacter(oc)
				if opl and occ.Health > 0 and (isCombatTarget(opl, oc) or isKnockedTarget(opl, oc)) then
					return {
						player = opl, char = oc, hum = occ,
						root = oc:FindFirstChild("HumanoidRootPart"),
						head = oc:FindFirstChild("Head"),
						knocked = isKnockedChar(oc),
					}
				end
			end
		end
	end
	return nil
end

-- Approximate origin of the game's own bullet raycast (WeaponController origin):
-- third-person hip fire starts at the character's Head; first-person / scoped
-- fire starts at the eye/camera.
function getShotOrigin()
	local ch = getChar()
	if not ch then return nil end
	local head = ch:FindFirstChild("Head")
	if not head then return nil end
	local cam = getCamera()
	if cam and (cam.CFrame.Position - head.Position).Magnitude < 4 then
		return cam.CFrame.Position
	end
	return head.Position + Vector3.new(0, -0.10000000149011612, 0)
end

function isTargetVisible(t, part)
	local cam = getCamera()
	if not cam or not part then return false end
	local origin = cam.CFrame.Position
	local dir = part.Position - origin
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local ignore = { cam }
	local myChar = LocalPlayer and LocalPlayer.Character
	if myChar then table.insert(ignore, myChar) end
	local myVeh = getLocalVehicleModel()
	if myVeh then table.insert(ignore, myVeh) end
	if t and t.char then
		table.insert(ignore, t.char)
		local tVeh = getTargetVehicleModel(t.char)
		if tVeh then table.insert(ignore, tVeh) end
	end
	params.FilterDescendantsInstances = ignore
	local res = Workspace:Raycast(origin, dir, params)
	return res == nil
end

function getAimPart(t, bone)
	if bone == "Head" then return t.head or t.root end
	if bone == "Torso" then return t.char:FindFirstChild("UpperTorso") or t.char:FindFirstChild("Torso") or t.root end
	if bone == "HumanoidRootPart" then return t.root end
	if bone == "Random" then
		local parts = { t.head, t.root, t.char:FindFirstChild("UpperTorso") or t.char:FindFirstChild("Torso") }
		local valid = {}
		for _, p in ipairs(parts) do if p then table.insert(valid, p) end end
		return valid[math.random(1, math.max(1, #valid))]
	end
	-- Closest Part: pick part nearest to camera
	local cur = getCamera()
	local best, bestD = nil, math.huge
	for _, p in ipairs(t.char:GetDescendants()) do
		if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
			local d = cur and (p.Position - cur.CFrame.Position).Magnitude or 0
			if d < bestD then bestD, best = d, p end
		end
	end
	return best or t.root
end

local VIS_RAY_PARAMS = nil
local VIS_RAY_BASE = nil
local function getVisRayParams()
	if not VIS_RAY_PARAMS then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.IgnoreWater = true
		pcall(function()
			if PhysicsService:IsCollisionGroupRegistered("Bullet") then params.CollisionGroup = "Bullet" end
		end)
		local base = {}
		-- Match the game's own bullet raycast filter: Effects, Loot and Zones are
		-- non-solid client folders the game skips, but Workspace:Raycast still hits
		-- them by default and would falsely mark clear targets as blocked.
		for _, nm in ipairs({ "Effects", "Loot", "Zones" }) do
			local f = Workspace:FindFirstChild(nm)
			if f then table.insert(base, f) end
		end
		VIS_RAY_PARAMS = params
		VIS_RAY_BASE = base
	end
	return VIS_RAY_PARAMS, VIS_RAY_BASE
end

function raycastVisible(origin, targetPos, ignore)
	if OPTS.wallbang then return true end
	local c = getCamera()
	if not c then return false end
	local params, base = getVisRayParams()
	local list = table.clone(base)
	local myChar = LocalPlayer and LocalPlayer.Character
	if myChar then table.insert(list, myChar) end
	-- Drive-by shooting: bullets start from the seated character inside the
	-- vehicle, and the game's own raycast ignores the shooter's vehicle model.
	local myVeh = getLocalVehicleModel()
	if myVeh then table.insert(list, myVeh) end
	local function addIgnored(v)
		table.insert(list, v)
		-- If the ignored instance is a character model, also ignore the vehicle
		-- they are seated in (car-vs-car shots enter occupant characters).
		if typeof(v) == "Instance" and v:IsA("Model") and v:FindFirstChildOfClass("Humanoid") then
			local tv = getTargetVehicleModel(v)
			if tv then table.insert(list, tv) end
		end
	end
	if ignore then
		if typeof(ignore) == "table" then
			for _, v in ipairs(ignore) do addIgnored(v) end
		else
			addIgnored(ignore)
		end
	end
	params.FilterDescendantsInstances = list
	local dir = targetPos - origin
	local dist = dir.Magnitude
	if dist < 0.01 then return true end
	local hit = Workspace:Raycast(origin, dir, params)
	if not hit then return true end
	return (hit.Position - origin).Magnitude >= dist - 1.5
end

-- Entry point of a ray on the UNEXPANDED (server-valid) part box. Hitbox
-- Expander resizes parts on this client only; the server still validates shots
-- against the original Size, so rewritten hits must carry the original-size
-- surface point instead of the expanded box or the part centre.
function serverHitPoint(part, origin, dir)
	if not part or not part.Parent then return nil end
	local d = dir
	if typeof(d) ~= "Vector3" or d.Magnitude < 1e-6 then
		d = part.Position - origin
		if d.Magnitude < 1e-6 then return part.Position end
		d = d.Unit
	end
	local base = (type(getHbeBaseSize) == "function" and getHbeBaseSize(part)) or part.Size
	local cf = part.CFrame
	local rel = cf:PointToObjectSpace(origin)
	local rd = cf:VectorToObjectSpace(d)
	local hx, hy, hz = base.X * 0.5, base.Y * 0.5, base.Z * 0.5
	local tmin, tmax = -math.huge, math.huge
	local function slab(o, v, h)
		if math.abs(v) < 1e-6 then
			return math.abs(o) <= h
		end
		local t1, t2 = (-h - o) / v, (h - o) / v
		if t1 > t2 then t1, t2 = t2, t1 end
		if t1 > tmin then tmin = t1 end
		if t2 < tmax then tmax = t2 end
		return tmin <= tmax
	end
	if not slab(rel.X, rd.X, hx) then return nil end
	if not slab(rel.Y, rd.Y, hy) then return nil end
	if not slab(rel.Z, rd.Z, hz) then return nil end
	if tmax < 0 then return nil end
	local t = tmin >= 0 and tmin or tmax
	return origin + d * t
end

function nearestTarget(screenPos, maxDist)
	local cur = getCamera()
	if not cur then return nil end
	local mousePos = screenPos or UserInputService:GetMouseLocation()
	local best, bestScore = nil, math.huge
	-- Convert off-screen angles into pixel-equivalent distance so a high FOV can
	-- reach targets 180 degrees behind the camera (up to full 360 coverage).
	local pxPerDeg = cur.ViewportSize.X / math.max(30, cur.FieldOfView)
	local look = cur.CFrame.LookVector
	local camPos = cur.CFrame.Position
	for _, t in ipairs(getTargetChars(false)) do
		local part = getAimPart(t, OPTS.aimBone)
		if part then
			local toPart = part.Position - camPos
			if toPart.Magnitude > 0.01 and toPart.Magnitude <= (OPTS.aimMaxDist or 20000) then
				local score
				local vp, inFront = cur:WorldToViewportPoint(part.Position)
				if inFront then
					score = Vector2.new(vp.X - mousePos.X, vp.Y - mousePos.Y).Magnitude
				else
					local angle = math.deg(math.acos(math.clamp(look:Dot(toPart.Unit), -1, 1)))
					score = angle * pxPerDeg
				end
				if score <= (maxDist or OPTS.fovRadius) and score < bestScore then
					if not OPTS.visibilityCheck or raycastVisible(camPos, part.Position, t.char) then
						bestScore = score
						best = { target = t, part = part, screenDist = score, worldPos = part.Position }
					end
				end
			end
		end
	end
	return best
end


-- =========================
-- ROB RUNNER GAME INTEGRATION (discovered client systems)
-- =========================
local GAME_HOOKS = {}
local gameRemotes = ReplicatedStorage:FindFirstChild("Remotes")
GAME_HOOKS.actionRemote = gameRemotes and gameRemotes:FindFirstChild("Action")
GAME_HOOKS.fireRemote = gameRemotes and gameRemotes:FindFirstChild("Fire")
GAME_HOOKS.reloadRemote = gameRemotes and gameRemotes:FindFirstChild("Reload")
GAME_HOOKS.reloadCancelRemote = gameRemotes and gameRemotes:FindFirstChild("ReloadCancel")
GAME_HOOKS.motionRemote = gameRemotes and gameRemotes:FindFirstChild("Motion")
GAME_HOOKS.pushRemote = gameRemotes and gameRemotes:FindFirstChild("Push")
GAME_HOOKS.gameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
GAME_HOOKS.weaponConfigs = require(ReplicatedStorage.Shared.Config.Weapons)
local okStore, clientStore = pcall(function() return require(LocalPlayer.PlayerScripts.Client.Store) end)
GAME_HOOKS.clientStore = okStore and clientStore or nil
GAME_HOOKS.movementController = LocalPlayer.PlayerScripts:FindFirstChild("Client")
	and LocalPlayer.PlayerScripts.Client.Controllers:FindFirstChild("MovementController")

-- Server push listeners used by the damage defense system and reload helpers.
-- The game sends Push("Damaged", {From = Vector3}) whenever the local player
-- takes damage (the HUD uses the same event for its damage direction arcs).
STATE.lastDamagedAt = STATE.lastDamagedAt or 0
STATE.lastDamageFrom = STATE.lastDamageFrom or nil
STATE.defenseHitId = STATE.defenseHitId or 0
STATE.lastEquippedSlot = STATE.lastEquippedSlot
STATE.lastEquippedAt = STATE.lastEquippedAt or 0
if GAME_HOOKS.pushRemote then
	registerCleanup(GAME_HOOKS.pushRemote.OnClientEvent:Connect(function(name, ...)
		if name == "Damaged" then
			local payload = ...
			local from = payload
			if type(payload) == "table" then from = payload.From end
			STATE.lastDamagedAt = os.clock()
			STATE.lastDamagedPayload = type(payload) == "table" and payload or nil
			STATE.lastDamageFrom = typeof(from) == "Vector3" and from or nil
			STATE.defenseHitId = (STATE.defenseHitId or 0) + 1
		elseif name == "Equipped" then
			STATE.lastEquippedSlot = tostring((...))
			STATE.lastEquippedAt = os.clock()
		elseif name == "ReloadStart" then
			STATE.lastReloadStartAt = os.clock()
			STATE.lastReloadStartSlot = tostring((...))
		elseif name == "Ammo" then
			STATE.lastAmmoPushAt = os.clock()
			STATE.lastAmmoPushSlot = tostring((...))
			-- The server acknowledges ReloadCancel with an Ammo push for the slot.
			-- Only then is it safe to drop the local fire lock (no silent shots).
			if STATE.reloadCancelPendingAt and STATE.lastAmmoPushAt >= STATE.reloadCancelPendingAt then
				STATE.reloadCancelPendingAt = nil
				local ctrl = STATE.reloadController
				if ctrl and ctrl.step and ctrl.lockIdx then
					pcall(function() debug.setupvalue(ctrl.step, ctrl.lockIdx, 0) end)
				end
				if ctrl and ctrl.store and type(ctrl.store.Set) == "function" then
					pcall(function() ctrl.store.Set("Reloading", nil) end)
				end
			end
		elseif name == "ReloadCancel" or name == "ReloadCancelled" then
			STATE.lastReloadCancelAckAt = os.clock()
			if STATE.reloadCancelPendingAt then
				STATE.reloadCancelPendingAt = nil
				local ctrl = STATE.reloadController
				if ctrl and ctrl.step and ctrl.lockIdx then
					pcall(function() debug.setupvalue(ctrl.step, ctrl.lockIdx, 0) end)
				end
			end
		end
	end))
end

function getMovementApi()
	if not GAME_HOOKS.movementController then return nil end
	local ok, api = pcall(function() return require(GAME_HOOKS.movementController) end)
	return ok and api or nil
end
GAME_HOOKS.getMovementApi = getMovementApi

function getEquippedWeaponId()
	local c = getChar()
	if not c then return nil end
	local id = c:GetAttribute("Weapon")
	if type(id) == "string" and id ~= "" and GAME_HOOKS.weaponConfigs.List and GAME_HOOKS.weaponConfigs.List[id] then return id end
	return nil
end
GAME_HOOKS.getEquippedWeaponId = getEquippedWeaponId

function getWeaponCfg()
	local id = getEquippedWeaponId()
	return id and GAME_HOOKS.weaponConfigs.List and GAME_HOOKS.weaponConfigs.List[id] or nil
end
GAME_HOOKS.getWeaponCfg = getWeaponCfg

-- ROB RUNNER weapon modes (all 27 configs): Auto=17, Semi=7, Bolt=2, Pump=1.
-- Detect from live config Mode/Class so new guns and names work automatically.
-- Equipped weapon range (cached briefly). Silent Aim only acquires targets that
-- the server can actually register a hit on; far-away players beyond weapon range
-- were being aimed at and fired at uselessly, flooding Fire remotes with rejects.
function equippedWeaponRange()
	local id = type(GAME_HOOKS.getEquippedWeaponId) == "function" and GAME_HOOKS.getEquippedWeaponId() or nil
	local now = os.clock()
	local c = STATE.weaponRangeCache
	if c and c.id == id and now - c.t < 0.5 then return c.range end
	local range = 700
	if id and type(GAME_HOOKS.weaponStatFor) == "function" then
		local stat = GAME_HOOKS.weaponStatFor(id)
		if type(stat) == "table" and tonumber(stat.Range) then range = tonumber(stat.Range) end
	end
	STATE.weaponRangeCache = { id = id, range = range, t = now }
	return range
end

function getWeaponFireInfo()
	local w = getWeaponCfg()
	if not w then return { mode = "Auto", class = "Unknown", semi = false, melee = false, id = "", interval = 0.12 } end
	local mode = tostring(w.Mode or "Auto")
	local class = tostring(w.Class or "")
	local melee = w.Melee == true or class == "Knife" or mode == "Melee"
	-- Semi only when the LIVE mode is not Auto: Semi to Full Auto patches every
	-- config's Mode to "Auto", so the game's own hold-to-fire loop drives the
	-- gun and we must not pulse synthetic clicks on top of it.
	local semi = mode ~= "Auto" and not melee
	-- Read the LIVE patched WeaponStats interval (applyWeaponMods already applies
	-- Rapid Fire to both RPM and FireInterval); never double-apply Rapid Fire here.
	local interval = 0.12
	local id = tostring(w.Id or "")
	pcall(function()
		local stat = id ~= "" and type(GAME_HOOKS.weaponStatFor) == "function" and GAME_HOOKS.weaponStatFor(id) or nil
		if type(stat) == "table" and type(stat.FireInterval) == "number" and stat.FireInterval > 0 then
			interval = stat.FireInterval
		elseif type(GAME_HOOKS.weaponConfigs.FireInterval) == "function" then
			local v = GAME_HOOKS.weaponConfigs.FireInterval(w)
			if type(v) == "number" and v > 0 then interval = v end
		end
	end)
	interval = math.clamp(interval, 0.018, 1)
	return { mode = mode, class = class, semi = semi, melee = melee, id = id, interval = interval }
end
GAME_HOOKS.getWeaponFireInfo = getWeaponFireInfo

-- Client-side fire mods: Semi to Full Auto (mode patch + spam) and Rapid Fire (interval patch).
-- All originals are remembered and restored on disable / cleanup / reload.
STATE.origWeaponModes = STATE.origWeaponModes or {}
STATE.origStatIntervals = STATE.origStatIntervals or {}
STATE.origStatReloadTimes = STATE.origStatReloadTimes or {}
STATE.origStatAccuracy = STATE.origStatAccuracy or {}

STATE.restoreWeaponMods = function()
	for id, mode in pairs(STATE.origWeaponModes or {}) do
		pcall(function()
			local list = GAME_HOOKS.weaponConfigs and GAME_HOOKS.weaponConfigs.List
			if list and list[id] then list[id].Mode = mode end
		end)
	end
	table.clear(STATE.origWeaponModes or {})
	for id, rpm in pairs(STATE.origWeaponRPMs or {}) do
		pcall(function()
			local list = GAME_HOOKS.weaponConfigs and GAME_HOOKS.weaponConfigs.List
			if list and list[id] then list[id].RPM = rpm end
		end)
	end
	table.clear(STATE.origWeaponRPMs or {})
	for stat, fi in pairs(STATE.origStatIntervals or {}) do
		pcall(function() stat.FireInterval = fi end)
	end
	table.clear(STATE.origStatIntervals or {})
	for stat, rt in pairs(STATE.origStatReloadTimes or {}) do
		pcall(function() stat.ReloadTime = rt end)
	end
	table.clear(STATE.origStatReloadTimes or {})
	for stat, acc in pairs(STATE.origStatAccuracy or {}) do
		pcall(function()
			for field, val in pairs(acc) do stat[field] = val end
		end)
	end
	table.clear(STATE.origStatAccuracy or {})
end

local function applyWeaponMods()
	local semiFeat = FEATURES and FEATURES["Semi to Full Auto"]
	local rapidFeat = FEATURES and FEATURES["Rapid Fire"]
	local silentFeat = FEATURES and FEATURES["Silent Aim"]
	local semiOn = (semiFeat and semiFeat.active) or false
	local rapidOn = rapidFeat and rapidFeat.active or false
	local silentOn = silentFeat and silentFeat.active or false
	-- Silent Aim carries built-in instant/fast-hit convergence: zero spread/recoil
	-- and a faster capped fire interval so bullets land immediately on target.
	local fastOn = silentOn or OPTS.instaHit == true
	local rapidMult = rapidOn and math.clamp(tonumber(OPTS.rapidFireMult) or 2, 1, 5) or 1
	local mult = math.max(rapidMult, fastOn and 1.5 or 1)

	-- Make semi-auto guns (snipers, shotguns, pistols) hold-to-fire like full auto
	pcall(function()
		local list = GAME_HOOKS.weaponConfigs and GAME_HOOKS.weaponConfigs.List
		if list then
			for id, w in pairs(list) do
				if type(w) == "table" then
					if STATE.origWeaponModes[id] == nil then STATE.origWeaponModes[id] = w.Mode end
					local want = semiOn and "Auto" or STATE.origWeaponModes[id]
					if w.Mode ~= want then w.Mode = want end
				end
			end
		end
	end)

	-- Patch both the weapon configs' RPM and the live WeaponStats cache so the
	-- game's own fire loop (v3.FireInterval) actually runs at the Rapid Fire rate.
	pcall(function()
		local list = GAME_HOOKS.weaponConfigs and GAME_HOOKS.weaponConfigs.List
		if list then
			if STATE.origWeaponRPMs == nil then STATE.origWeaponRPMs = {} end
			for id, w in pairs(list) do
				if type(w) == "table" and type(w.RPM) == "number" and w.RPM > 0 then
					if STATE.origWeaponRPMs[id] == nil then STATE.origWeaponRPMs[id] = w.RPM end
					local want = math.min(STATE.origWeaponRPMs[id] * math.max(1, mult), 1200)
					if math.abs(w.RPM - want) > 1e-3 then w.RPM = want end
				end
			end
		end
	end)

	pcall(function()
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		local combat = shared and shared:FindFirstChild("Combat")
		local mod = combat and combat:FindFirstChild("WeaponStats") and require(combat.WeaponStats)
		if type(mod) ~= "table" or type(mod.Compute) ~= "function" then return end
		local cache = debug.getupvalue(mod.Compute, 4)
		if type(cache) ~= "table" then return end
		for _, stat in pairs(cache) do
			if type(stat) == "table" then
				if type(stat.FireInterval) == "number" then
					if STATE.origStatIntervals[stat] == nil then STATE.origStatIntervals[stat] = stat.FireInterval end
					-- Full rapid speed: 1/mult of native, floored at 35% native.
					-- Hard floor 0.03s (~33 rps) so 4x Rapid Fire can't flood the server at 50+ remotes/s.
					local want = math.max(STATE.origStatIntervals[stat] * 0.35, STATE.origStatIntervals[stat] / mult, 0.03)
					if math.abs(stat.FireInterval - want) > 1e-5 then stat.FireInterval = want end
				end
				-- Never touch ReloadTime here: the server keeps the real reload timer,
				-- so shrinking it client-side only desyncs the mag and causes rejected shots.
				-- Zero spread/recoil on rapid/silent/insta so bullets stay on the
				-- authoritative hitsArray direction and don't cause invalid hits.
				local noSpreadOn = FEATURES and FEATURES["No Spread"] and FEATURES["No Spread"].active or false
				if noSpreadOn or fastOn then
					if STATE.origStatAccuracy[stat] == nil then
						STATE.origStatAccuracy[stat] = {
							HipSpread = stat.HipSpread,
							AimSpread = stat.AimSpread,
							RecoilVertical = stat.RecoilVertical,
							RecoilHorizontal = stat.RecoilHorizontal,
						}
					end
					for _, field in ipairs({ "HipSpread", "AimSpread", "RecoilVertical", "RecoilHorizontal" }) do
						if type(stat[field]) == "number" and stat[field] ~= 0 then stat[field] = 0 end
					end
				elseif STATE.origStatAccuracy[stat] then
					for field, val in pairs(STATE.origStatAccuracy[stat]) do stat[field] = val end
					STATE.origStatAccuracy[stat] = nil
				end
			end
		end
	end)
end
GAME_HOOKS.applyWeaponMods = applyWeaponMods

function GAME_HOOKS.weaponStatFor(id, attachments)
	local ok, mod = pcall(function()
		return require(ReplicatedStorage.Shared.Combat.WeaponStats)
	end)
	if ok and type(mod) == "table" and type(mod.Compute) == "function" then
		local ok2, stat = pcall(mod.Compute, id, attachments or {})
		if ok2 and type(stat) == "table" then return stat end
	end
	return nil
end

-- Detect genuinely full-auto guns so Semi to Full Auto idles (never spams) when one is equipped.
local function equippedIsFullAuto()
	local w = getWeaponCfg()
	if not w then return false end
	local origMode = STATE.origWeaponModes[w.Id] or w.Mode
	return origMode == "Auto" and w.Class ~= "Shotgun" and w.Class ~= "Sniper"
		and w.Class ~= "Knife" and w.Melee ~= true
end
STATE.equippedIsFullAuto = equippedIsFullAuto

-- Reach the game's own WeaponController fire closure (real LocalShot/sound/ammo/server
-- path) plus its Store/Audio handles. No global reload lock or ReloadTime patching.
local function getReloadController()
	-- Validate the cached controller: STATE survives script re-execution, so an
	-- older build's entry may be missing the new AudioController / stamp fields.
	local cached = STATE.reloadController
	if cached and type(cached.fireFn) == "function" and cached.cancelStampIdx == 13
		and type(cached.audio) == "table"
		and cached.store and type(cached.store.Get) == "function"
		and cached.wc and type(cached.wc.Reload) == "function" then
		return cached
	end
	local ok, ctrl = pcall(function()
		local wcScript = LocalPlayer.PlayerScripts.Client.Controllers:FindFirstChild("WeaponController")
		local wc = require(wcScript)
		local step = filtergc("function", { Constants = { "ReloadCancel" } }, true)
		if type(step) ~= "function" then return nil end
		local info = debug.getinfo(step)
		if not (info.short_src and info.short_src:find("WeaponController", 1, true)) then return nil end
		local reload = wc and wc.Reload
		if type(reload) ~= "function" then return nil end
		local lockIdx
		local reloadApi
		local fireFn
		for i = 1, info.nups do
			local v = debug.getupvalue(step, i)
			if type(v) == "number" then
				local prev = v
				pcall(function() debug.setupvalue(step, i, 98765.5) end)
				local shared = debug.getupvalue(reload, 2)
				pcall(function() debug.setupvalue(step, i, prev) end)
				if shared == 98765.5 then lockIdx = i break end
			end
		end
		for i = 1, info.nups do
			local v = debug.getupvalue(step, i)
			if type(v) == "function" then
				local okc, cs = pcall(debug.getconstants, v)
				if okc and type(cs) == "table" then
					local hasWeapon, hasInTest = false, false
					for _, c in ipairs(cs) do
						if c == "Weapon" then hasWeapon = true
						elseif c == "InTestRange" then hasInTest = true end
					end
					if hasWeapon and hasInTest then fireFn = v break end
				end
			end
		end
		for i = 1, info.nups do
			local v = debug.getupvalue(step, i)
			if type(v) == "table" and v ~= wc and type(v.Reload) == "function" then
				reloadApi = v
				break
			end
		end
		if not lockIdx then return nil end
		return {
			step = step, lockIdx = lockIdx,
			-- step upvalue layout (WeaponController, current game build):
			-- 4 Store, 7 InputController, 9 MovementController, 11 reload lock,
			-- 12 AudioController, 13 ReloadCancel timestamp (ignores stale ReloadStart).
			store = debug.getupvalue(step, 4),
			input = debug.getupvalue(step, 7),
			movement = debug.getupvalue(step, 9),
			audio = debug.getupvalue(step, 12),
			cancelStampIdx = 13,
			reloadCancel = GAME_HOOKS.reloadCancelRemote,
			wc = wc,
			reloadApi = reloadApi,
			fireFn = fireFn,
		}
	end)
	if ok and ctrl then STATE.reloadController = ctrl end
	return ok and ctrl or nil
end

function STATE.equippedMagInfo()
	local ctrl = getReloadController()
	if not ctrl or not ctrl.store or type(ctrl.store.Get) ~= "function" then return nil end
	local store = ctrl.store
	local slot = store.Get("EquippedSlot")
	local inv = store.Get("Inventory")
	local pocket = type(inv) == "table" and type(inv.Pockets) == "table" and slot and inv.Pockets[slot] or nil
	if type(pocket) ~= "table" or pocket.Kind ~= "Weapon" then return nil, slot, nil, store, ctrl end
	return tonumber(pocket.Mag) or 0, slot, pocket, store, ctrl
end

function STATE.isReloadingActive(ctrl)
	ctrl = ctrl or getReloadController()
	if not ctrl or not ctrl.store or type(ctrl.store.Get) ~= "function" then return false end
	local now = os.clock()
	-- Safety: never let an unanswered cancel request leave a stuck pending flag.
	if STATE.reloadCancelPendingAt and now - STATE.reloadCancelPendingAt >= 0.16 then
		STATE.reloadCancelPendingAt = nil
		pcall(function() debug.setupvalue(ctrl.step, ctrl.lockIdx, 0) end)
	end
	local lock = debug.getupvalue(ctrl.step, ctrl.lockIdx)
	local rel = ctrl.store.Get("Reloading")
	local relActive = type(rel) == "table" and type(rel.Until) == "number" and now < rel.Until
	local lockActive = type(lock) == "number" and now < lock
	if rel ~= nil and not relActive and not lockActive then
		-- Clear a stale client-side Reloading entry (e.g. server rejected/cancelled it).
		pcall(function() ctrl.store.Set("Reloading", nil) end)
	end
	return relActive or lockActive
end

-- Cancel a reload on BOTH sides so the next shot is accepted by the server.
-- Returns TRUE only when it is safe to fire (the server acked with Ammo or the
-- short fallback elapsed). While the cancel is in flight the local fire lock is
-- KEPT engaged (now + 0.16s) so Triggerbot / manual fire can NEVER decrement the
-- client magazine for shots the server still rejects (silent shots / mag drain).
-- Never called with an empty magazine: the server rejects fire during reload;
-- empty magazines are handled by switching to a loaded backup weapon instead.
function STATE.cancelReloadForFire(ctrl)
	ctrl = ctrl or getReloadController()
	if not ctrl or not ctrl.store or type(ctrl.store.Get) ~= "function" then return false end
	local now = os.clock()
	local pendingAt = STATE.reloadCancelPendingAt
	if pendingAt then
		local slot = tostring(ctrl.store.Get("EquippedSlot") or "")
		local ack = (STATE.lastAmmoPushAt or 0) >= pendingAt
			and (STATE.lastAmmoPushSlot == nil or STATE.lastAmmoPushSlot == slot or STATE.lastAmmoPushSlot == "nil")
		if ack or now - pendingAt >= 0.16 then
			STATE.reloadCancelPendingAt = nil
			pcall(function() debug.setupvalue(ctrl.step, ctrl.lockIdx, 0) end)
			pcall(function() ctrl.store.Set("Reloading", nil) end)
			return true
		end
		return false
	end
	if not STATE.isReloadingActive(ctrl) then
		-- Still make sure no stale client lock lingers.
		pcall(function() debug.setupvalue(ctrl.step, ctrl.lockIdx, 0) end)
		return true
	end
	STATE.reloadCancelPendingAt = now
	if ctrl.cancelStampIdx then
		-- Ignore a stale server ReloadStart for the next 0.6s (game's own guard).
		pcall(function() debug.setupvalue(ctrl.step, ctrl.cancelStampIdx, now) end)
	end
	-- Keep a short local lock instead of clearing it immediately: local fire()
	-- refuses shots until the server ack arrives, so mag never drains silently.
	pcall(function() debug.setupvalue(ctrl.step, ctrl.lockIdx, now + 0.16) end)
	pcall(function() if ctrl.reloadCancel then ctrl.reloadCancel:FireServer() end end)
	pcall(function() ctrl.store.Set("Reloading", nil) end)
	pcall(function()
		if ctrl.audio and type(ctrl.audio.CancelReload) == "function" then ctrl.audio:CancelReload() end
	end)
	STATE.autoReloadCancelCount = (STATE.autoReloadCancelCount or 0) + 1
	return false
end

function STATE.findBackupWeaponSlot(ctrl, currentSlot)
	ctrl = ctrl or getReloadController()
	if not ctrl or not ctrl.store or type(ctrl.store.Get) ~= "function" then return nil end
	local inv = ctrl.store.Get("Inventory")
	local pockets = type(inv) == "table" and type(inv.Pockets) == "table" and inv.Pockets or nil
	if type(pockets) ~= "table" then return nil end
	local cfgs = GAME_HOOKS.weaponConfigs and GAME_HOOKS.weaponConfigs.List or {}
	local bestSlot, bestScore = nil, -1
	for key, pocket in pairs(pockets) do
		local k = tostring(key)
		if k ~= tostring(currentSlot) and type(pocket) == "table" and pocket.Kind == "Weapon" then
			local cfg = cfgs[pocket.Id]
			local melee = type(cfg) == "table" and (cfg.Melee == true or cfg.Class == "Knife")
			local mag = tonumber(pocket.Mag) or 0
			if not melee and mag > 0 then
				-- Prefer the loaded weapon with the most rounds; slot number breaks ties.
				local score = mag * 100 - (tonumber(k) or 99)
				if score > bestScore then bestScore = score; bestSlot = k end
			end
		end
	end
	return bestSlot
end

-- Refill the authoritative client Inventory pocket (WeaponController.equipped() reads
-- Store("Inventory").Pockets[EquippedSlot].Mag every shot). Firing ReloadCancel used to
-- abort the server's own reload before it credited ammo, leaving the mag unchanged.
STATE.refillMag = function(force)
	local ctrl = getReloadController()
	if not ctrl or type(ctrl.store.Get) ~= "function" or type(ctrl.store.Set) ~= "function" then return false end
	local ammo = ctrl.store.Get("Ammo")
	local inv = ctrl.store.Get("Inventory")
	local slot = ctrl.store.Get("EquippedSlot")
	if type(inv) == "table" and type(inv.Pockets) == "table" and type(slot) == "string" then
		local pocket = inv.Pockets[slot]
		if type(pocket) == "table" and pocket.Kind == "Weapon" then
			local cur = tonumber(pocket.Mag) or 0
			-- Normal play: only top up once the magazine is actually empty, so
			-- ammo visibly drains and the game/server reload cycle stays in sync.
			if not force and cur > 0 then return false end
			local stat = type(GAME_HOOKS.weaponStatFor) == "function" and GAME_HOOKS.weaponStatFor(pocket.Id) or nil
			local maxMag = (type(stat) == "table" and stat.Mag) or (type(ammo) == "table" and ammo.Max) or pocket.Mag or 0
			if maxMag > 0 and cur < maxMag then
				pocket.Mag = maxMag
				ctrl.store.Set("Inventory", inv)
			end
			if type(ammo) == "table" and ammo.Max then
				ctrl.store.Set("Ammo", { Mag = maxMag, Reserve = ammo.Reserve, Max = maxMag })
			end
			return true
		end
	end
	if type(ammo) == "table" and ammo.Max then
		ctrl.store.Set("Ammo", { Mag = ammo.Max, Reserve = ammo.Reserve, Max = ammo.Max })
	end
	return false
end

registerCleanup(RunService.RenderStepped:Connect(function()
	if activePanic then return end
	local now = os.clock()
	if now - (STATE.lastWeaponModTick or 0) < 0.2 then return end
	STATE.lastWeaponModTick = now
	applyWeaponMods()
end))

function getEquippedWeaponName(plr)
	local c = plr and plr.Character
	local id = c and c:GetAttribute("Weapon")
	if type(id) ~= "string" or id == "" then return nil end
	local w = GAME_HOOKS.weaponConfigs.List and GAME_HOOKS.weaponConfigs.List[id]
	return (w and w.Name) or id
end

-- ROB RUNNER outfits are custom MeshParts inside the character:
-- Body1 / Body2 / AttachmentPart / Handle / HeadGuard. Highlight(Adornee = char)
-- covers all of them; these helpers make ESP bounds and carried-item tags aware too.
local WARDROBE_PARTS = { Body1 = true, Body2 = true, AttachmentPart = true, Handle = true, HeadGuard = true }
local GEAR_EXCLUDE = { HumanoidRootPart = true, Gun = true, Mag = true, Stock = true, Holster = true, Status = true }
local CARGO_LABELS = {
	Box = "CARGO BOX", SmallSafe = "SMALL SAFE", BigSafe = "BIG SAFE", Premium = "PREMIUM CARGO",
	["Cargo Box"] = "CARGO BOX", ["Small Safe"] = "SMALL SAFE", ["Big Safe"] = "BIG SAFE",
	-- Palm City / ROB RUN cargo & loot ids (ReplicatedStorage.Shared.Config.Cargo)
	MoneyBag = "MONEY BAG", BankBag = "BANK BAG", Briefcase = "BRIEFCASE",
	JewelBox = "JEWEL BOX", WatchCase = "WATCH CASE", DiamondCase = "DIAMOND CASE",
	PortableSafe = "PORTABLE SAFE", GoldSafe = "GOLD SAFE", Crown = "ROYAL CROWN",
	GoldPanther = "GOLDEN PANTHER",
}
local CARGO_COLORS = {
	["CARGO BOX"] = Color3.fromRGB(95, 225, 255),
	["SMALL SAFE"] = Color3.fromRGB(190, 130, 255),
	["BIG SAFE"] = Color3.fromRGB(255, 190, 80),
	["PREMIUM CARGO"] = Color3.fromRGB(255, 215, 100),
	["MONEY BAG"] = Color3.fromRGB(120, 255, 160),
	["BANK BAG"] = Color3.fromRGB(120, 255, 160),
	["BRIEFCASE"] = Color3.fromRGB(190, 130, 255),
	["JEWEL BOX"] = Color3.fromRGB(120, 220, 255),
	["WATCH CASE"] = Color3.fromRGB(120, 220, 255),
	["DIAMOND CASE"] = Color3.fromRGB(120, 220, 255),
	["PORTABLE SAFE"] = Color3.fromRGB(255, 190, 80),
	["GOLD SAFE"] = Color3.fromRGB(255, 215, 100),
	["ROYAL CROWN"] = Color3.fromRGB(255, 215, 100),
	["GOLDEN PANTHER"] = Color3.fromRGB(255, 215, 100),
}

function getWardrobeParts(char)
	local out = {}
	if not char then return out end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") and (WARDROBE_PARTS[d.Name] or (d.Parent and d.Parent:IsA("Accessory"))) and d.Transparency < 0.95 then
			table.insert(out, d)
		end
	end
	return out
end
STATE.getWardrobeParts = getWardrobeParts

function getCarriedLabel(char)
	if not char then return nil end
	local cargo = char:GetAttribute("Cargo")
	if type(cargo) == "string" and cargo ~= "" then
		return CARGO_LABELS[cargo] or string.upper(cargo)
	end
	local carrying = char:GetAttribute("Carrying")
	if type(carrying) == "string" and carrying ~= "" then
		return CARGO_LABELS[carrying] or string.upper(carrying)
	end
	return nil
end
STATE.getCarriedLabel = getCarriedLabel

function netInvoke(name, ...)
	if not GAME_HOOKS.actionRemote then return nil end
	local args = { ... }
	local ok, res = pcall(function() return GAME_HOOKS.actionRemote:InvokeServer(name, table.unpack(args, 1, #args)) end)
	return ok and res or nil
end
GAME_HOOKS.netInvoke = netInvoke

-- Discover actual POIs from MapData (Bank, 24/7 Mart, Aurum Jewelers, Casino, Fence, etc.)
GAME_HOOKS.locations = {}
local poisFolder = ReplicatedStorage:FindFirstChild("MapData") and ReplicatedStorage.MapData:FindFirstChild("Pois")
if poisFolder then
	local seen = {}
	for _, poi in ipairs(poisFolder:GetChildren()) do
		local name = poi:GetAttribute("Name")
		local pos = poi:GetAttribute("Position")
		if type(name) == "string" and typeof(pos) == "Vector3" and not seen[name] then
			seen[name] = true
			table.insert(GAME_HOOKS.locations, { Name = name, Pos = pos })
		end
	end
end
local cHQ = Workspace:FindFirstChild("Map", true)
if cHQ then
	local spawn = cHQ:FindFirstChild("CriminalsSpawn", true)
	if spawn then table.insert(GAME_HOOKS.locations, { Name = "Criminals HQ", Pos = spawn.Position }) end
	local pSpawn = cHQ:FindFirstChild("PoliceSpawn", true)
	if pSpawn then table.insert(GAME_HOOKS.locations, { Name = "Police Spawn", Pos = pSpawn.Position }) end
end
if #GAME_HOOKS.locations == 0 then
	GAME_HOOKS.locations = { { Name = "Spawn", Pos = Vector3.new(0, 10, 0) } }
end

-- Team check uses ROB RUNNER's Team attribute (Criminals / Police)
function gameIsFriendly(plr)
	if not plr or plr == LocalPlayer then return true end
	if not OPTS.teamCheck then return false end
	local myTeam = LocalPlayer:GetAttribute("Team") or (LocalPlayer.Team and LocalPlayer.Team.Name)
	local theirTeam = plr:GetAttribute("Team") or (plr.Team and plr.Team.Name)
	if myTeam and theirTeam and myTeam == theirTeam then return true end
	if LocalPlayer.Team and plr.Team and LocalPlayer.Team == plr.Team then return true end
	return false
end
GAME_HOOKS.isFriendly = isFriendly

OPTS.gameIsFriendly = gameIsFriendly


-- =========================
-- =========================
-- FEATURE UI + IMPLEMENTATIONS (organized two-column layout)
-- =========================
local lastAim = nil
local currentAim = nil
local hbeSaved = {}
local lastAura = 0
local lastTrigger = 0
local triggerHeld = false
local silentOldIndex = nil
local silentMouse = nil
local recoilLastPitch = nil
local recoilLastShot = 0
local flyBodyVel = nil
local flyBodyGyro = nil
local vehBodyVel = nil
local vehBodyGyro = nil
local afkLast = 0
local espLast = 0
local chamsLast = 0
lootLast = 0
local lastClickTp = 0
local hitMarkerUntil = 0
local antiAimPhase = 0
local backtrackHistory = {}
local savedSelfSizes = {}

-- visual/ESP options
OPTS.espBoxStyle = "Corner"
OPTS.espName = true
OPTS.espUsername = true
OPTS.espNameStyle = "Clean"
OPTS.espSkeletonStyle = "Full"
OPTS.espThickness = 1
OPTS.espMaxDist = 3000
OPTS.espHealthBar = true
OPTS.espDistance = false
OPTS.espTracers = false
OPTS.espHeadDot = true
OPTS.espOffscreen = false
OPTS.espBoxColor = Color3.fromRGB(92, 255, 138)
OPTS.espNameColor = Color3.fromRGB(255, 255, 255)
OPTS.espSkeletonColor = Color3.fromRGB(92, 255, 138)
OPTS.espTracerColor = Color3.fromRGB(92, 255, 138)
OPTS.espDistanceColor = Color3.fromRGB(190, 255, 210)
OPTS.espHeadDotColor = Color3.fromRGB(92, 255, 138)
OPTS.espBoxColorVisible = Color3.fromRGB(120, 255, 160)
OPTS.espBoxColorHidden = Color3.fromRGB(255, 110, 110)
OPTS.espNameColorVisible = Color3.fromRGB(255, 255, 255)
OPTS.espNameColorHidden = Color3.fromRGB(255, 190, 190)
OPTS.espSkeletonColorVisible = Color3.fromRGB(120, 255, 160)
OPTS.espSkeletonColorHidden = Color3.fromRGB(255, 110, 110)
OPTS.espTracerColorVisible = Color3.fromRGB(120, 255, 160)
OPTS.espTracerColorHidden = Color3.fromRGB(255, 110, 110)
OPTS.espDistanceColorVisible = Color3.fromRGB(190, 255, 210)
OPTS.espDistanceColorHidden = Color3.fromRGB(255, 180, 180)
OPTS.espHeadDotColorVisible = Color3.fromRGB(120, 255, 160)
OPTS.espHeadDotColorHidden = Color3.fromRGB(255, 110, 110)
OPTS.chamsFillVisible = Color3.fromRGB(80, 180, 255)
OPTS.chamsFillHidden = Color3.fromRGB(255, 90, 90)
OPTS.chamsOutlineVisible = Color3.fromRGB(255, 255, 255)
OPTS.chamsOutlineHidden = Color3.fromRGB(255, 200, 120)
OPTS.lootTextColor = Color3.fromRGB(120, 255, 120)
OPTS.worldAccentColor = Color3.fromRGB(92, 255, 138)
STATE.lootFilterOptions = {
	"All Loot", "Drillable Safes", "Palm City Sites", "Cargo & Safes",
	"Plot Storage", "Cash & Valuables", "Active Prompts",
}
OPTS.lootFilter = "All Loot"
OPTS.espWorldPois = false
OPTS.espRobberySites = false
OPTS.espCargoWorld = false
OPTS.espFence = false
OPTS.chams = false
OPTS.selfChams = false
OPTS.gunChams = false
OPTS.chamsStyle = "Galaxy"
OPTS.chamsOutline = OPTS.chamsOutline ~= false
OPTS.chamsOutlineStyle = OPTS.chamsOutlineStyle or "Solid"
OPTS.chamsTransparency = 0.5
OPTS.chamsSpeed = 1
OPTS.lootEsp = false
OPTS.customCrosshair = false
OPTS.galaxyAura = false
OPTS.vehicleFly = false
OPTS.vehicleFlySpeed = 75
OPTS.noClip = false
OPTS.autoSprint = false
OPTS.bunnyHop = false
OPTS.antiAim = false
OPTS.antiAimMode = "Jitter"
OPTS.antiAimSpeed = 1
OPTS.aaInsanity = 6
OPTS.antiHit = false
OPTS.antiSelection = false
OPTS.fakeLag = false
OPTS.magicBullet = false
OPTS.bulletManipulator = false
OPTS.backtrack = false
OPTS.selfHitbox = false

function makeSection(tabName, side)
	return tabs[tabName]:Section({ Side = side })
end
function makeHeader(sec, text)
	sec:Header({ Text = text })
end
function makeHint(sec, header, body)
	sec:Paragraph({ Header = header, Body = body })
end

local function getTool()
	local c = getChar()
	if c then
		for _, obj in ipairs(c:GetChildren()) do
			if obj:IsA("Tool") then return obj end
		end
	end
	local bp = LocalPlayer and LocalPlayer.Backpack
	if bp then
		for _, obj in ipairs(bp:GetChildren()) do
			if obj:IsA("Tool") then return obj end
		end
	end
	return nil
end

function getCurrentSeat()
	local c = getChar()
	if not c then return nil, nil end
	for _, obj in ipairs(c:GetDescendants()) do
		if obj:IsA("VehicleSeat") or obj:IsA("Seat") then
			return obj, obj
		end
	end
	return nil, nil
end

function attemptDamage(target, amount)
	if STATE.inSafeZone() then return end
	if GAME_HOOKS.damageRemote then
		pcall(function() GAME_HOOKS.damageRemote:FireServer(target.hum, amount) end)
	end
	pcall(function() target.hum:TakeDamage(amount) end)
end

function getVisualPalette()
	local style = appearance.visualStyle or "Cool"
	local accent = appearance.accent or Color3.fromRGB(92, 255, 138)
	local palette = {
		Cool = { box = accent:Lerp(Color3.new(1,1,1), 0.3), dim = accent, text = Color3.new(1,1,1), hp = Color3.fromRGB(90, 255, 160), thickness = 1.5, outline = true },
		Cartoony = { box = Color3.fromRGB(255, 210, 70), dim = Color3.fromRGB(255, 180, 50), text = Color3.new(1,1,1), hp = Color3.fromRGB(255, 110, 140), thickness = 2, outline = true },
		Niche = { box = Color3.fromRGB(215, 230, 245), dim = Color3.fromRGB(150, 175, 200), text = Color3.new(1,1,1), hp = Color3.fromRGB(120, 220, 255), thickness = 1.5, outline = true },
		Pixelated = { box = accent, dim = accent, text = Color3.new(1,1,1), hp = Color3.fromRGB(140, 255, 140), thickness = 2, outline = true },
		Smooth = { box = accent:Lerp(Color3.new(1,1,1), 0.45), dim = accent, text = Color3.new(1,1,1), hp = accent:Lerp(Color3.new(1,1,1), 0.3), thickness = 1.5, outline = true },
		Hacker = { box = Color3.fromRGB(70, 255, 120), dim = Color3.fromRGB(40, 200, 90), text = Color3.fromRGB(235, 255, 240), hp = Color3.fromRGB(50, 230, 100), thickness = 1.5, outline = true },
	}
	return palette[style] or palette.Cool
end

do
-- =========================
-- COMBAT / AIM TAB
-- =========================
local combatLeft = makeSection("CombatAim", "Left")
local combatRight = makeSection("CombatAim", "Right")

makeHeader(combatLeft, "aim & trigger")
makeHint(combatLeft, "controls", "Click the NONE/key box next to a feature to set TOGGLE / HOLD / ALWAYS and bind a key or mouse button.")

registerFeature("Aimbot / Aimlock", {
	name = "Aimbot", section = combatLeft, icon = ICON.aim,
	mode = "Hold",
	apply = function(on) if not on then currentAim = nil end end,
	tick = function(dt, f)
		local c = getCamera()
		if not c then return end
		local mp = UserInputService:GetMouseLocation()
		local best = nearestTarget(mp, OPTS.fovRadius)
		currentAim = best
		if not best then return end
		local vp = c:WorldToViewportPoint(best.part.Position)
		local dx, dy = vp.X - mp.X, vp.Y - mp.Y
		local strength = math.clamp(1 - OPTS.smoothness, 0.05, 1)
		pcall(function() mousemoverel(dx * strength, dy * strength) end)
	end,
})

-- Silent Aim: ROB RUNNER fires through Net.Get("Fire"):FireServer(mode, origin, hitsArray, ...).
-- Only rewrite that specific remote's hitsArray (scoped __namecall hook below).
-- Never hook Instance __index or Workspace:Raycast: Real's hookmetamethod hooks the
-- shared Instance metatable, which freezes the character/camera and breaks aspect ratio.
STATE.silentMouseHookInstalled = function() return false end

registerFeature("Silent Aim", {
	name = "Silent Aim", section = combatLeft, icon = ICON.silent,
	mode = "Toggle",
	apply = function(on)
		applyWeaponMods()
	end,
	tick = function(dt, f)
		currentAim = STATE.smartSilentTarget(UserInputService:GetMouseLocation())
	end,
})

-- Triggerbot / Auto Fire drive the game's own WeaponController fire closure so
-- every shot plays LocalShot audio + muzzle flash, decrements the real magazine
-- and goes through the same server validation as a manual shot. The old
-- synthetic-mouse/direct-remote fallback was silent, skipped LocalShot and
-- dumped magazines at nothing whenever no real target was acquired.
local function nativeFire()
	local ctrl = getReloadController()
	local fn = ctrl and ctrl.fireFn
	if type(fn) ~= "function" then return false end
	local ok, err = pcall(fn)
	STATE.lastNativeFire = { ok = ok, err = ok and nil or tostring(err), t = os.clock() }
	return ok
end
STATE.nativeFire = nativeFire

shouldSilentFire = function() return false end

local HBE_PARTS = { "Head", "HumanoidRootPart", "UpperTorso", "Torso" }
local HBE_BONE_OPTIONS = { "Head", "HumanoidRootPart", "Head + HumanoidRootPart", "Head + Torso", "Torso", "All Parts" }
function hbePartsFor(t)
	local sel = OPTS.hbeBone or "Head"
	local names
	if sel == "Head" then names = { "Head" }
	elseif sel == "HumanoidRootPart" then names = { "HumanoidRootPart" }
	elseif sel == "Head + HumanoidRootPart" then names = { "Head", "HumanoidRootPart" }
	elseif sel == "Head + Torso" then names = { "Head", "UpperTorso", "Torso" }
	elseif sel == "Torso" then names = { "UpperTorso", "Torso" }
	else names = HBE_PARTS end
	local out = {}
	for _, nm in ipairs(names) do
		local p = t.char:FindFirstChild(nm)
		if p and p:IsA("BasePart") then table.insert(out, { part = p, name = nm }) end
	end
	return out
end

-- Crosshair hit test that knows the expanded hitboxes (studs), including the
-- protruding part of an expanded box around a corner when Only Visible is off.
local function crosshairOnTarget(cam, mp)
	local now = os.clock()
	if STATE.crosshairCacheAt and now - STATE.crosshairCacheAt < 0.016 and STATE.crosshairCacheMp == mp then
		return STATE.crosshairCacheVal
	end
	local ray = cam:ViewportPointToRay(mp.X, mp.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local char = getChar()
	local exclude = {}
	if char then table.insert(exclude, char) end
	local veh = getLocalVehicleModel()
	if veh then table.insert(exclude, veh) end
	params.FilterDescendantsInstances = exclude
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 700, params)
	if hit and hit.Instance then
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		local hum = model and model:FindFirstChildOfClass("Humanoid")
		local plr = model and Players:GetPlayerFromCharacter(model)
		if plr and hum and hum.Health > 0 and (isCombatTarget(plr, model) or isKnockedTarget(plr, model)) then
			STATE.crosshairCacheAt = now; STATE.crosshairCacheMp = mp; STATE.crosshairCacheVal = true
			STATE.crosshairLastTarget = {
				player = plr, char = model, hum = hum,
				root = model:FindFirstChild("HumanoidRootPart"),
				head = model:FindFirstChild("Head"),
				knocked = isKnockedChar(model),
			}
			STATE.crosshairLastKnocked = STATE.crosshairLastTarget.knocked
			return true
		end
	end
	local studs = tonumber(OPTS.hitboxExpand) or 0
	if studs <= 0 or OPTS.visibilityCheck then
		STATE.crosshairCacheAt = now; STATE.crosshairCacheMp = mp; STATE.crosshairCacheVal = false
		STATE.crosshairLastKnocked = false
		return false
	end
	local include = {}
	local includeOwner = {}
	for _, t in ipairs(getTargetChars(false, true)) do
		for _, entry in ipairs(hbePartsFor(t)) do
			table.insert(include, entry.part)
			includeOwner[entry.part] = t
		end
	end
	if #include == 0 then
		STATE.crosshairLastKnocked = false
		STATE.crosshairLastTarget = nil
		return false
	end
	local boxParams = RaycastParams.new()
	boxParams.FilterType = Enum.RaycastFilterType.Include
	boxParams.FilterDescendantsInstances = include
	local boxHit = Workspace:Raycast(ray.Origin, ray.Direction * 700, boxParams)
	if boxHit then
		local owner = includeOwner[boxHit.Instance]
		STATE.crosshairCacheAt = now; STATE.crosshairCacheMp = mp; STATE.crosshairCacheVal = true
		STATE.crosshairLastTarget = owner
		STATE.crosshairLastKnocked = owner and owner.knocked == true or false
		return true
	end
	-- Screen-space overlap fallback for the expanded hitboxes (works even when the
	-- ray starts from the camera while the game fires from the shoulder/head).
	local studs = tonumber(OPTS.hitboxExpand) or 0
	local cam = getCamera()
	if cam and studs > 0 then
		for _, t in ipairs(getTargetChars(false, true)) do
			for _, entry in ipairs(hbePartsFor(t)) do
				local p = entry.part
				local baseSize = (type(getHbeBaseSize) == "function" and getHbeBaseSize(p)) or p.Size
				local size = baseSize + Vector3.new(studs, studs, studs)
				local vp, ok = cam:WorldToViewportPoint(p.Position)
				if ok and vp.Z > 0 then
					local dist = math.max(1, (p.Position - cam.CFrame.Position).Magnitude)
					local rad = math.clamp((math.max(size.X, size.Y) * 0.5) / dist * cam.ViewportSize.Y * 0.55, 4, 90)
					if Vector2.new(vp.X - mp.X, vp.Y - mp.Y).Magnitude <= rad
						and (not OPTS.visibilityCheck or raycastVisible(cam.CFrame.Position, p.Position, t.char)) then
						STATE.crosshairCacheAt = now; STATE.crosshairCacheMp = mp; STATE.crosshairCacheVal = true
						STATE.crosshairLastTarget = t
						STATE.crosshairLastKnocked = t.knocked == true or isKnockedChar(t.char)
						return true
					end
				end
			end
		end
	end
	STATE.crosshairCacheAt = now; STATE.crosshairCacheMp = mp; STATE.crosshairCacheVal = false
	STATE.crosshairLastKnocked = false
	return false
end

-- Diagnostic-only invalid-shot tracking: never throttle Rapid Fire or release
-- the trigger on a miss. Releasing mouse1 on an invalid streak made the gun go
-- silent and pinned the fire interval back to native pace.
local lastValidHitAt = os.clock()
local lastSeenMag = nil
local invalidStreak = 0
local function updateInvalidDetection()
	local store = GAME_HOOKS.clientStore
	if not store or type(store.Get) ~= "function" then return end
	local hm = store.Get("HitMarker")
	if type(hm) == "table" and type(hm.At) == "number" and hm.At > lastValidHitAt then
		lastValidHitAt = hm.At
		invalidStreak = 0
		STATE.invalidStreak = 0
	end
	local ammo = store.Get("Ammo")
	local mag = type(ammo) == "table" and ammo.Mag or nil
	if type(mag) == "number" and type(lastSeenMag) == "number" and mag < lastSeenMag then
		local c = getCamera()
		local aiming = currentAim or (c and crosshairOnTarget(c, UserInputService:GetMouseLocation()) or false)
		if aiming and os.clock() - lastValidHitAt > 0.16 then
			invalidStreak = invalidStreak + 1
			STATE.invalidStreak = invalidStreak
		else
			invalidStreak = 0
			STATE.invalidStreak = 0
		end
	end
	if type(mag) == "number" then lastSeenMag = mag end
end
registerCleanup(RunService.RenderStepped:Connect(function()
	if activePanic then return end
	updateInvalidDetection()
end))

-- Triggerbot and Auto Fire are the exact same feature, with separate
-- toggles/binds so they can be bound to two different keys.
local function triggerbotApply(on)
	STATE.triggerReleaseAt = nil
	STATE.triggerSemiArmed = true
end
local function triggerbotTick(dt, f)
	if STATE.inSafeZone() then
		STATE.triggerReleaseAt = nil
		return
	end
	local c = getCamera()
	if not c then return end
	local fire = GAME_HOOKS.getWeaponFireInfo()
	if fire.melee then return end
	local mp = UserInputService:GetMouseLocation()
	local aim = STATE.smartSilentTarget(mp)
	-- Only fire when there is something the shot can actually reach: a target
	-- with clear line of sight inside the FOV circle, or an HBE box under the
	-- crosshair. Hidden/behind-wall targets no longer drain the magazine.
	local hittable = (aim and aim.visible == true) or crosshairOnTarget(c, mp)
	if not hittable then return end
	-- Mid-reload assist (only when a visible target is in the FOV circle /
	-- under the crosshair):
	--   * rounds left in the magazine -> cancel the reload cleanly, wait for
	--     the server ReloadCancel ack (no silent shots), then fire.
	--   * empty magazine -> pull out the best loaded backup gun immediately
	--     and keep beaming with it (the game's own SelectSlot/Equip path).
	local ctrlNow = getReloadController()
	if ctrlNow and ctrlNow.store and type(ctrlNow.store.Get) == "function" then
		local mag, rslot = STATE.equippedMagInfo()
		if mag then
			local reloadActive = STATE.isReloadingActive(ctrlNow) or STATE.reloadCancelPendingAt ~= nil
			if reloadActive and mag > 0 then
				if not STATE.cancelReloadForFire(ctrlNow) then return end
				STATE.midReloadCancels = (STATE.midReloadCancels or 0) + 1
			elseif mag <= 0 then
				local backup = STATE.findBackupWeaponSlot(ctrlNow, rslot)
				if backup then
					local tnow = os.clock()
					if not (STATE.midReloadSwitchSlot == tostring(backup) and tnow - (STATE.midReloadSwitchAt or 0) < 0.18) then
						STATE.midReloadSwitchAt = tnow
						STATE.midReloadSwitchSlot = tostring(backup)
						STATE.midReloadSwitches = (STATE.midReloadSwitches or 0) + 1
						pcall(function()
							if ctrlNow.wc and type(ctrlNow.wc.SelectSlot) == "function" then
								ctrlNow.wc:SelectSlot(tonumber(backup))
							end
						end)
					end
				elseif not reloadActive then
					pcall(function()
						if ctrlNow.wc and type(ctrlNow.wc.Reload) == "function" then ctrlNow.wc:Reload() end
					end)
				end
				return
			end
		end
	end
	local now = os.clock() * 1000
	-- Knocked / downed target: finish with a short 2-bullet burst (health is 1,
	-- so the first hit normally kills). Never hold the trigger and dump a whole
	-- magazine into a downed body; if the hits don't register after two bursts,
	-- pause targeting that body for a bit.
	local target = (aim and aim.visible == true) and aim.target or STATE.crosshairLastTarget
	local knocked = target and target.player and target.char
		and (target.knocked == true or isKnockedChar(target.char))
		and isKnockedTarget(target.player, target.char)
	if knocked then
		local bursts = STATE.knockedBursts
		if not bursts then bursts = {}; STATE.knockedBursts = bursts end
		local uid = target.player.UserId
		local st = bursts[uid]
		local hp = (target.hum and target.hum.Health) or 1
		if not st then
			st = { shots = 0, last = 0, hp = hp, dryRounds = 0, blockUntil = 0 }
			bursts[uid] = st
		end
		-- forget old burst states for targets we haven't seen in a while
		if now - st.last > 5000 then
			st.shots = 0; st.dryRounds = 0; st.blockUntil = 0; st.hp = hp
		end
		if now < st.blockUntil then return end
		if hp ~= st.hp then
			st.hp = hp
			st.dryRounds = 0
			st.shots = 0
		end
		if st.shots >= 2 then
			if now - st.last < 320 then return end
			if hp == st.hp then st.dryRounds = (st.dryRounds or 0) + 1 end
			st.shots = 0
			if (st.dryRounds or 0) >= 2 then
				st.dryRounds = 0
				-- 4 bullets did not finish this downed body: leave it alone for a
				-- few seconds instead of ever draining a magazine into it.
				st.blockUntil = now + 5000
				return
			end
		end
		if st.shots > 0 and now - st.last < 58 then return end
		st.shots = st.shots + 1
		st.last = now
		lastTrigger = now
		nativeFire()
		STATE.knockedShots = STATE.knockedShots or {}
		local rec = {
			t = os.clock(), uid = uid, name = target.player.Name,
			hp = hp, shot = st.shots, phase = st.dryRounds or 0,
		}
		table.insert(STATE.knockedShots, rec)
		if #STATE.knockedShots > 30 then table.remove(STATE.knockedShots, 1) end
		local humRef, charRef, plrRef = target.hum, target.char, target.player
		task.delay(0.3, function()
			local ok, res = pcall(function()
				local curPl = Players:GetPlayerByUserId(uid)
				local curChar = curPl and curPl.Character
				return {
					hpAfter = humRef and humRef.Parent and humRef.Health or nil,
					downed = curChar and curChar:GetAttribute("Downed") or nil,
					dead = curChar and curChar:GetAttribute("Dead") or nil,
					corpsed = curChar and curChar:GetAttribute("Corpsed") or nil,
					respawned = curChar ~= charRef,
					alive = curChar ~= nil,
				}
			end)
			if ok and type(res) == "table" then
				rec.hpAfter = res.hpAfter
				rec.downed = res.downed
				rec.dead = res.dead
				rec.corpsed = res.corpsed
				rec.respawned = res.respawned
				rec.alive = res.alive
			end
		end)
		return
	end
	local trigDelay = OPTS.triggerDelay or 45
	if fire.semi then trigDelay = math.max(trigDelay, fire.interval * 1000 + 20) end
	if FEATURES["Rapid Fire"] and FEATURES["Rapid Fire"].active then
		trigDelay = math.min(trigDelay, math.max(20, fire.interval * 1000))
	end
	if now - lastTrigger < trigDelay then return end
	lastTrigger = now
	nativeFire()
end

registerFeature("Triggerbot", {
	name = "Triggerbot", section = combatLeft, icon = ICON.trigger,
	mode = "Toggle", apply = triggerbotApply, tick = triggerbotTick,
})

combatLeft:Slider({
	Name = "Trigger Delay", Default = OPTS.triggerDelay, Minimum = 0, Maximum = 500,
	DisplayMethod = "Round", Precision = 0, Suffix = " ms",
	Callback = function(v) OPTS.triggerDelay = v end,
}, "TriggerDelay")

registerFeature("Auto Shoot", {
	name = "Auto Fire", section = combatLeft, icon = ICON.shoot,
	mode = "Toggle", apply = triggerbotApply, tick = triggerbotTick,
})

combatLeft:Slider({
	Name = "Shoot Delay", Default = 120, Minimum = 40, Maximum = 600,
	DisplayMethod = "Round", Precision = 0, Suffix = " ms",
	Callback = function(v) OPTS.autoShootDelay = v end,
}, "AutoShootDelay")

-- Fire mods: place Semi to Full Auto and Rapid Fire side by side so they can be paired.
registerFeature("Rapid Fire", {
	name = "Rapid Fire", section = combatLeft, icon = ICON.speed,
	mode = "Toggle",
	apply = function(on)
		applyWeaponMods()
	end,
})
combatLeft:Slider({
	Name = "Rapid Fire Speed", Default = OPTS.rapidFireMult, Minimum = 1.2, Maximum = 4,
	DisplayMethod = "Value", Precision = 1, Suffix = "x",
	Callback = function(v) OPTS.rapidFireMult = v; applyWeaponMods() end,
}, "RapidFireSpeed")

registerFeature("Semi to Full Auto", {
	name = "Semi to Full Auto", section = combatLeft, icon = ICON.shoot,
	mode = "Toggle",
	apply = function(on)
		applyWeaponMods()
	end,
	tick = function(dt, f)
		if not f.active then return end
		-- applyWeaponMods patches every semi/bolt/pump config Mode to "Auto",
		-- which lets the game's own hold-to-fire loop run at FireInterval.
		-- Never send synthetic press/release clicks on top: that fought the
		-- hold loop and made full-auto guns stutter like a semi.
		local w = getWeaponCfg()
		if w and type(w.Mode) == "string" and w.Mode ~= "Auto" then
			w.Mode = "Auto"
		end
	end,
})

-- =========================
-- DAMAGE DEFENSE: reacts the moment the game reports damage to the local
-- player (Push "Damaged" plus a Humanoid health-drop fallback).
--   * reloading with rounds left -> cancel the reload cleanly on both sides
--     (ReloadCancel remote + lock/Store clear) and return fire immediately.
--   * reloading with an empty magazine -> swap to the best loaded backup gun
--     through the game's own SelectSlot/Equip path (which cancels the reload).
--   * empty and not reloading -> start the normal server-authoritative reload.
-- Shots go through WeaponController's real fire closure (nativeFire) and the
-- same Silent Aim hitsArray rewrite as Triggerbot / Auto Fire, aimed at the
-- attacker when they are actually visible from the real bullet origin.
-- (Scoped in do..end so its locals are upvalues instead of main-chunk registers.)
-- =========================
do
STATE.defenseStats = STATE.defenseStats or { triggers = 0, cancels = 0, switches = 0, reloads = 0, shots = 0 }
STATE.defenseUntil = STATE.defenseUntil or 0
STATE.defenseTarget = STATE.defenseTarget or nil

local defenseSeenHitId = 0
local defenseLastHealth = nil
local defenseLastChar = nil
local defenseSwitchAt = 0
local defenseSwitchSlot = nil

local function defenseNote(action, detail)
	STATE.defenseLastAction = { action = action, detail = detail, t = os.clock() }
end

function STATE.triggerDamageDefense(fromPos, source)
	if STATE.inSafeZone() then return end
	local now = os.clock()
	STATE.defenseUntil = now + 1.8
	STATE.defenseFrom = typeof(fromPos) == "Vector3" and fromPos or nil
	STATE.defenseSource = source or "damage"
	STATE.defenseTargetCacheUntil = 0
	STATE.defenseTarget = nil
	STATE.defenseStats.triggers = STATE.defenseStats.triggers + 1
	defenseNote("trigger", source or "damage")
end

local function defensePartVisible(origin, part, t, effStuds)
	if not origin then return false end
	local vis = raycastVisible(origin, part.Position, t.char)
	if not vis and effStuds > 0 then
		local nearPos = part.Position + (origin - part.Position).Unit * (effStuds * 0.5)
		vis = raycastVisible(origin, nearPos, t.char)
	end
	return vis
end

function STATE.findDefenseTarget(fromPos)
	local now = os.clock()
	if STATE.defenseTargetCacheUntil and now < STATE.defenseTargetCacheUntil
		and STATE.defenseTargetCacheFrom == fromPos
		and STATE.defenseTargetCacheHit == STATE.defenseHitId then
		return STATE.defenseTarget
	end
	local cam = getCamera()
	if not cam then return nil end
	local camPos = cam.CFrame.Position
	local shotOrigin = getShotOrigin()
	local effStuds = 0
	local hbeFeat = STATE.features and STATE.features["Hitbox Expander (HBE)"]
	if hbeFeat and hbeFeat.active then effStuds = tonumber(OPTS.hitboxExpand) or 0 end
	local maxDist = math.min(tonumber(OPTS.aimMaxDist) or 20000, (equippedWeaponRange() or 700) + 25)
	local mp = UserInputService:GetMouseLocation()
	local best, bestScore = nil, math.huge
	for _, t in ipairs(getTargetChars(false, true)) do
		local seen, candidates = {}, {}
		local aimPart = getAimPart(t, OPTS.aimBone)
		if aimPart then candidates[1] = aimPart; seen[aimPart] = true end
		if effStuds > 0 then
			for _, entry in ipairs(hbePartsFor(t)) do
				local p = entry.part
				if p and not seen[p] then seen[p] = true; candidates[#candidates + 1] = p end
			end
		end
		local chosen
		for _, part in ipairs(candidates) do
			if part and part.Parent then
				local dist = (part.Position - camPos).Magnitude
				if dist > 0.01 and dist <= maxDist then
					local vis = defensePartVisible(camPos, part, t, effStuds)
					if vis and shotOrigin and (shotOrigin - camPos).Magnitude > 1.5 then
						vis = defensePartVisible(shotOrigin, part, t, effStuds)
					end
					if vis then chosen = part; break end
				end
			end
		end
		if chosen then
			local rootPos = (t.root and t.root.Position) or chosen.Position
			local dist = (chosen.Position - camPos).Magnitude
			local vp = cam:WorldToViewportPoint(chosen.Position)
			local screenDist = vp and math.sqrt((vp.X - mp.X) ^ 2 + (vp.Y - mp.Y) ^ 2) or 400
			local score
			if typeof(fromPos) == "Vector3" then
				-- The game reports the attacker's world position in Damaged.From:
				-- the visible enemy standing closest to it wins.
				local attackerDist = (rootPos - fromPos).Magnitude
				score = attackerDist * 20 + screenDist * 0.005 + dist * 0.001 + (t.knocked and 30 or 0)
			else
				score = dist * 0.1 + screenDist * 0.02 + (t.knocked and 30 or 0)
			end
			if score < bestScore then
				bestScore = score
				best = { target = t, part = chosen, visible = true, worldPos = chosen.Position, screenDist = screenDist }
			end
		end
	end
	STATE.defenseTarget = best
	STATE.defenseTargetCacheUntil = now + 0.04
	STATE.defenseTargetCacheFrom = fromPos
	STATE.defenseTargetCacheHit = STATE.defenseHitId
	return best
end

function STATE.getDefenseActiveTarget()
	if os.clock() >= (STATE.defenseUntil or 0) then return nil end
	local f = STATE.features and STATE.features["Damage Defense"]
	if not (f and f.active) then return nil end
	local t = STATE.defenseTarget
	if t and t.visible == true and t.part and t.part.Parent
		and t.target and t.target.char and t.target.char.Parent then
		return t
	end
	return nil
end

local function defenseTrySwitch(ctrl, slot, now)
	if not slot then return false end
	if defenseSwitchAt > 0 and now - defenseSwitchAt < 0.18 and defenseSwitchSlot == slot then return false end
	defenseSwitchAt = now
	defenseSwitchSlot = slot
	local ok = pcall(function()
		if ctrl.wc and type(ctrl.wc.SelectSlot) == "function" then
			ctrl.wc:SelectSlot(tonumber(slot))
		end
	end)
	if ok then
		STATE.defenseStats.switches = STATE.defenseStats.switches + 1
		defenseNote("switch", tostring(slot))
		return true
	end
	return false
end

local function defenseTick(dt, f)
	local now = os.clock()
	local char = getChar()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if char ~= defenseLastChar then
		defenseLastChar = char
		defenseLastHealth = hum and hum.Health or nil
	end
	if STATE.inSafeZone() then
		STATE.defenseTarget = nil
		STATE.defenseUntil = 0
		defenseLastHealth = hum and hum.Health or nil
		return
	end
	-- The game's own hit notification (the HUD uses the same event).
	local hitId = STATE.defenseHitId or 0
	if hitId ~= defenseSeenHitId then
		defenseSeenHitId = hitId
		STATE.triggerDamageDefense(STATE.lastDamageFrom, "push")
	end
	-- Fallback for damage that arrives without a Damaged.From payload.
	local hp = hum and hum.Health or nil
	if hp and defenseLastHealth and hp < defenseLastHealth - 0.05 and now - (STATE.lastDamagedAt or 0) > 0.12 then
		STATE.triggerDamageDefense(nil, "health")
	end
	defenseLastHealth = hp
	if now >= (STATE.defenseUntil or 0) then
		STATE.defenseTarget = nil
		return
	end
	if not char or not hum or hum.Health <= 0 then STATE.defenseTarget = nil return end
	if char:GetAttribute("Downed") == true then STATE.defenseTarget = nil return end
	local ctrl = getReloadController()
	if not ctrl or not ctrl.store or type(ctrl.store.Get) ~= "function" then return end
	local store = ctrl.store
	local slot = store.Get("EquippedSlot")
	local inv = store.Get("Inventory")
	local pocket = type(inv) == "table" and type(inv.Pockets) == "table" and slot and inv.Pockets[slot] or nil
	local isWeapon = type(pocket) == "table" and pocket.Kind == "Weapon"
	local fire = GAME_HOOKS.getWeaponFireInfo()
	-- Holding a melee / usable / empty slot: pull out a loaded gun first.
	if not isWeapon or not fire or fire.melee then
		local backup = STATE.findBackupWeaponSlot(ctrl, slot)
		if backup then defenseTrySwitch(ctrl, backup, now) end
		STATE.defenseTarget = nil
		return
	end
	local mag = tonumber(pocket.Mag) or 0
	local reloading = STATE.isReloadingActive(ctrl)
	if mag <= 0 then
		local backup = STATE.findBackupWeaponSlot(ctrl, slot)
		if backup then
			-- Empty while reloading (or dry): immediately pull out the best
			-- loaded backup gun, even when the attacker is not in sight yet.
			-- SelectSlot clears the local reload lock and cancels the reload.
			local before = tostring(slot)
			if defenseTrySwitch(ctrl, backup, now) and tostring(ctrl.store.Get("EquippedSlot")) ~= before then
				defenseNote("switch_empty", tostring(backup))
			end
		end
		STATE.defenseTarget = nil
		return
	end
	-- Rounds remain: the moment damage lands during a reload, ALWAYS cancel the
	-- reload so the rest of the magazine is usable (even if the shooter is not
	-- visible yet). cancelReloadForFire keeps the local fire lock until the
	-- server acks, so no silent local mag drain.
	if reloading or STATE.reloadCancelPendingAt then
		local ready = STATE.cancelReloadForFire(ctrl)
		if not ready then
			STATE.defenseTarget = nil
			return
		end
		STATE.defenseStats.cancels = STATE.defenseStats.cancels + 1
		defenseNote("cancel", tostring(slot))
	end
	local fromPos = typeof(STATE.defenseFrom) == "Vector3" and STATE.defenseFrom or nil
	local target = STATE.findDefenseTarget(fromPos)
	if not target then
		STATE.defenseTarget = nil
		return
	end
	if not target.part.Parent or not target.target.hum or target.target.hum.Health <= 0 then
		STATE.defenseTargetCacheUntil = 0
		return
	end
	STATE.defenseTarget = target
	local ms = now * 1000
	local delay = 0
	if fire.semi then delay = fire.interval * 1000 + 20 end
	if FEATURES["Rapid Fire"] and FEATURES["Rapid Fire"].active then
		delay = math.min(delay, math.max(20, fire.interval * 1000))
	end
	if ms - (lastTrigger or 0) < delay then return end
	lastTrigger = ms
	currentAim = target
	STATE.defenseStats.shots = STATE.defenseStats.shots + 1
	STATE.defenseLastShot = {
		t = now, target = target.target.player and target.target.player.Name,
		part = target.part.Name, slot = tostring(slot),
	}
	nativeFire()
end

registerFeature("Damage Defense", {
	name = "Damage Defense", section = combatLeft, icon = ICON.norecoil,
	mode = "Toggle", tick = defenseTick,
})
end

registerFeature("Auto Kill", {
	name = "Auto Kill", section = combatLeft, icon = ICON.kill,
	mode = "Toggle",
	tick = function(dt, f)
		if STATE.inSafeZone() then return end
		local now = os.clock()
		if now - (OPTS.lastAutoKill or 0) < 0.5 then return end
		local root = getRoot()
		if not root then return end
		local best, bestD = nil, math.huge
		for _, t in ipairs(getTargetChars(false)) do
			local d = (t.root.Position - root.Position).Magnitude
			if d < bestD and d <= OPTS.killAuraRadius then best, bestD = t, d end
		end
		if best then
			OPTS.lastAutoKill = now
			attemptDamage(best, 25)
		end
	end,
})

registerFeature("Kill Aura / Reach", {
	name = "Kill Aura", section = combatLeft, icon = ICON.hbe,
	mode = "Toggle",
	tick = function(dt, f)
		if STATE.inSafeZone() then return end
		local now = os.clock()
		if now - lastAura < 0.25 then return end
		lastAura = now
		local root = getRoot()
		if not root then return end
		for _, t in ipairs(getTargetChars(false)) do
			if (t.root.Position - root.Position).Magnitude <= OPTS.killAuraRadius then
				attemptDamage(t, 12)
			end
		end
	end,
})

combatLeft:Slider({
	Name = "Aura Range", Default = OPTS.killAuraRadius, Minimum = 5, Maximum = 60,
	DisplayMethod = "Round", Precision = 0, Suffix = " studs",
	Callback = function(v) OPTS.killAuraRadius = v end,
}, "AuraRadius")

function getHbeBaseSize(part)
	return hbeSaved[part] or part.Size
end
local function restoreHbe()
	for part, size in pairs(hbeSaved) do
		pcall(function() if part.Parent then part.Size = size end end)
	end
	table.clear(hbeSaved)
end

registerFeature("Hitbox Expander (HBE)", {
	name = "Hitbox Expand", section = combatLeft, icon = ICON.bone,
	mode = "Toggle",
	apply = function(on)
		if not on then restoreHbe() end
	end,
	-- HBE is VIRTUAL: never resize other players' real BaseParts on this client.
	-- Resizing replicated character parts (the old p.Size = base + studs loop)
	-- made Roblox stop applying CFrame/position replication to those characters:
	-- everyone hunched up with giant/offset heads and froze in place on both the
	-- world and ESP until panic restored the original sizes. Aim/FOV scoring,
	-- crosshair hit-testing and Hitbox Chams all compute the expanded size
	-- mathematically, and Silent Aim sends the server-valid surface point on the
	-- original part, so no workspace mutation is needed.
	tick = function(dt, f)
		-- Safety: undo any sizes left behind by an older build.
		if next(hbeSaved) ~= nil then restoreHbe() end
	end,
})

combatLeft:Slider({
	Name = "Hitbox Size", Default = OPTS.hitboxExpand, Minimum = 0, Maximum = 40,
	DisplayMethod = "Round", Precision = 0, Suffix = " studs",
	Callback = function(v)
		OPTS.hitboxExpand = v
		if v <= 0 then restoreHbe() end
	end,
}, "HitboxSize")

combatLeft:Dropdown({
	Name = "Hitbox Bones", Search = false, Multi = false, Required = true,
	Options = HBE_BONE_OPTIONS, Default = 1,
	Callback = function(v)
		OPTS.hbeBone = v
		restoreHbe()
	end,
}, "HitboxBones")

-- HBE visuals: the selected hitbox bone is drawn at its expanded size as a
-- visual-only clone welded to the bone (never resizing real Character parts),
-- so Head HBE visibly expands the enemy's head like Cookie's hitbox expander.
-- The old 2D projected hitbox boxes stay removed. Internal feature id stays
-- "Visualise Hitbox Chams" so existing saved configs keep restoring it.
-- Hitbox Chams has its own fill style, visible/hidden fill colors, outline
-- toggle, outline styles and visible/hidden outline colors, completely
-- separate from the regular Chams feature.
do
	OPTS.hbChamsStyle = OPTS.hbChamsStyle or "Solid"
	OPTS.hbChamsOutlineStyle = OPTS.hbChamsOutlineStyle or "Solid"
	OPTS.hbChamsOutline = OPTS.hbChamsOutline ~= false
	OPTS.hbChamsFillVisible = OPTS.hbChamsFillVisible or Color3.fromRGB(92, 255, 138)
	OPTS.hbChamsFillHidden = OPTS.hbChamsFillHidden or Color3.fromRGB(255, 110, 110)
	OPTS.hbChamsOutlineVisible = OPTS.hbChamsOutlineVisible or Color3.fromRGB(255, 255, 255)
	OPTS.hbChamsOutlineHidden = OPTS.hbChamsOutlineHidden or Color3.fromRGB(255, 200, 120)

	local hbChamsObjs = {}
	local hbChamsFolder = nil
	local hbChamsLastCleanup = 0
	local function cleanupLegacyHitboxBoxes()
		for _, plr in ipairs(Players:GetPlayers()) do
			local ch = plr.Character
			if ch then
				for _, d in ipairs(ch:GetDescendants()) do
					if d.Name == "SoyHubHitboxChams" and d:IsA("BoxHandleAdornment") then
						pcall(function() d:Destroy() end)
					end
				end
			end
		end
	end
	local function clearHitboxChams()
		for _, obj in pairs(hbChamsObjs) do
			if obj.hl then pcall(function() obj.hl:Destroy() end) end
			if obj.clone then pcall(function() obj.clone:Destroy() end) end
		end
		table.clear(hbChamsObjs)
		if hbChamsFolder then pcall(function() hbChamsFolder:Destroy() end) end
		hbChamsFolder = nil
	end
	local function getHbChamsFolder()
		local cam = getCamera()
		local root = cam or Workspace
		if not hbChamsFolder or hbChamsFolder.Parent ~= root then
			if hbChamsFolder then pcall(function() hbChamsFolder:Destroy() end) end
			hbChamsFolder = Instance.new("Folder")
			hbChamsFolder.Name = "SoyHubHitboxVisuals"
			hbChamsFolder.Parent = root
		end
		return hbChamsFolder
	end
	local function makeHbVisual(part, folder)
		local okc, clone = pcall(function() return part:Clone() end)
		if not okc or not clone then return nil end
		local keep = {
			SurfaceAppearance = true, Decal = true, Texture = true,
			SpecialMesh = true, FileMesh = true,
		}
		local kill = {}
		for _, d in ipairs(clone:GetDescendants()) do
			if not keep[d.ClassName] then kill[#kill + 1] = d end
		end
		for _, d in ipairs(kill) do pcall(function() d:Destroy() end) end
		clone.Name = "SoyHubHbeVisual"
		clone.Anchored = true
		clone.CanCollide = false
		clone.CanTouch = false
		clone.CanQuery = false
		clone.Massless = true
		clone.CastShadow = false
		if part.Transparency >= 0.95 then
			clone.Transparency = 0
			clone.Material = Enum.Material.SmoothPlastic
			clone.Color = Color3.fromRGB(255, 255, 255)
		else
			clone.Transparency = math.clamp(part.Transparency, 0, 1)
		end
		clone.Parent = folder
		local hl = Instance.new("Highlight")
		hl.Name = "SoyHubHbeCham"
		hl.Adornee = clone
		hl.Enabled = true
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Parent = clone
		return clone, hl
	end

	registerFeature("Visualise Hitbox Chams", {
		name = "Hitbox Chams", section = combatLeft, icon = ICON.chams,
		mode = "Toggle",
		apply = function(on)
			cleanupLegacyHitboxBoxes()
			if not on then clearHitboxChams() end
		end,
		tick = function(dt, f)
			local now = os.clock()
			if now - hbChamsLastCleanup > 0.5 then
				hbChamsLastCleanup = now
				cleanupLegacyHitboxBoxes()
			end
			local studs = tonumber(OPTS.hitboxExpand) or 0
			if studs <= 0 then clearHitboxChams() return end
			local cam = getCamera()
			local folder = getHbChamsFolder()
			local trans = math.clamp(tonumber(OPTS.hitboxChamsTransparency) or 0.55, 0, 1)
			local outlineOn = OPTS.hbChamsOutline ~= false
			local tsec = now * (tonumber(OPTS.chamsSpeed) or 1)
			local seen = {}
			local idx = 0
			for _, t in ipairs(getTargetChars(false)) do
				for _, entry in ipairs(hbePartsFor(t)) do
					local name, p = entry.name, entry.part
					local key = tostring(t.player.UserId) .. "_" .. name
					seen[key] = true
					idx = idx + 1
					local obj = hbChamsObjs[key]
					if not obj or obj.part ~= p or not obj.clone or obj.clone.Parent == nil then
						if obj then
							if obj.hl then pcall(function() obj.hl:Destroy() end) end
							if obj.clone then pcall(function() obj.clone:Destroy() end) end
						end
						local clone, hl = makeHbVisual(p, folder)
						if clone and hl then
							obj = { part = p, clone = clone, hl = hl, lastColor = 0, visible = false, lastVisCheck = 0 }
							hbChamsObjs[key] = obj
						else
							obj = nil
						end
					end
					if obj then
						pcall(function()
							obj.clone.CFrame = p.CFrame
							obj.clone.Size = getHbeBaseSize(p) + Vector3.new(studs, studs, studs)
						end)
						if now - (obj.lastColor or 0) >= 0.03 then
							obj.lastColor = now
							if now - (obj.lastVisCheck or 0) >= 0.1 then
								obj.lastVisCheck = now
								obj.visible = (cam and raycastVisible(cam.CFrame.Position, p.Position, t.char)) or false
							end
							local ratio = math.clamp(t.hum.Health / math.max(1, t.hum.MaxHealth), 0, 1)
							local fill, outline
							if type(STATE.computeHbeChamColors) == "function" then
								fill, outline = STATE.computeHbeChamColors(tsec, idx, ratio, obj.visible == true)
							end
							local fCol = obj.visible and (OPTS.hbChamsFillVisible or Color3.fromRGB(92, 255, 138)) or (OPTS.hbChamsFillHidden or Color3.fromRGB(255, 110, 110))
							local oCol = obj.visible and (OPTS.hbChamsOutlineVisible or Color3.new(1, 1, 1)) or (OPTS.hbChamsOutlineHidden or Color3.fromRGB(255, 200, 120))
							fill = fill or fCol
							outline = outline or oCol
							pcall(function()
								obj.hl.FillColor = fill
								obj.hl.OutlineColor = outline
								obj.hl.FillTransparency = trans
								obj.hl.OutlineTransparency = outlineOn and 0 or 1
								obj.hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
								obj.hl.Enabled = true
								if p.Transparency >= 0.95 then obj.clone.Color = Color3.fromRGB(255, 255, 255) end
							end)
						end
					end
				end
			end
			for key, obj in pairs(hbChamsObjs) do
				if not seen[key] then
					if obj.hl then pcall(function() obj.hl:Destroy() end) end
					if obj.clone then pcall(function() obj.clone:Destroy() end) end
					hbChamsObjs[key] = nil
				end
			end
		end,
	})
	registerCleanup(clearHitboxChams)

	combatLeft:Slider({
		Name = "Hitbox Chams Transparency", Default = math.floor((OPTS.hitboxChamsTransparency or 0.55) * 100),
		Minimum = 0, Maximum = 100, DisplayMethod = "Round", Precision = 0, Suffix = "%",
		Callback = function(v) OPTS.hitboxChamsTransparency = v / 100 end,
	}, "HitboxChamsTransparency")
	combatLeft:Dropdown({
		Name = "Hitbox Chams Style", Search = false, Multi = false, Required = true,
		Options = { "Solid", "Galaxy", "Nebula", "Psychedelic", "Void", "Aurora", "Glitch", "Inferno",
			"Matrix", "Spectrum", "Rainbow", "Neon", "Ghost", "Fresnel", "X-Ray", "Plasma", "Health" }, Default = 1,
		Callback = function(v) OPTS.hbChamsStyle = v end,
	}, "HBEChamsStyle")
	combatLeft:Colorpicker({ Name = "HBE Fill Visible", Default = OPTS.hbChamsFillVisible, Callback = function(v) OPTS.hbChamsFillVisible = v end }, "HBEChamsFillVisible")
	combatLeft:Colorpicker({ Name = "HBE Fill Hidden", Default = OPTS.hbChamsFillHidden, Callback = function(v) OPTS.hbChamsFillHidden = v end }, "HBEChamsFillHidden")
	combatLeft:Toggle({ Name = "Hitbox Chams Outlines", Default = OPTS.hbChamsOutline, Callback = function(v) OPTS.hbChamsOutline = v end }, "HBEChamsOutlines")
	combatLeft:Dropdown({
		Name = "HBE Outline Style", Search = false, Multi = false, Required = true,
		Options = { "Solid", "Pulse", "Rainbow", "Gradient", "Health", "Match Fill" }, Default = 1,
		Callback = function(v) OPTS.hbChamsOutlineStyle = v end,
	}, "HBEOutlineStyle")
	combatLeft:Colorpicker({ Name = "HBE Outline Visible", Default = OPTS.hbChamsOutlineVisible, Callback = function(v) OPTS.hbChamsOutlineVisible = v end }, "HBEChamsOutlineVisible")
	combatLeft:Colorpicker({ Name = "HBE Outline Hidden", Default = OPTS.hbChamsOutlineHidden, Callback = function(v) OPTS.hbChamsOutlineHidden = v end }, "HBEChamsOutlineHidden")
end

makeHeader(combatRight, "aiming & filters")

registerFeature("FOV Circle", {
	name = "FOV Circle", section = combatRight, icon = ICON.fov,
	mode = "Toggle", default = false,
	apply = function(on) if not on then hideDrawGroup("FOV") end end,
	tick = function(dt, f)
		local circle = getDraw("FOV", "main", "Circle")
		local label = getDraw("FOV", "coverage", "Text")
		if not circle then return end
		local mp = UserInputService:GetMouseLocation()
		local pal = getVisualPalette()
		local vp = getCamera() and getCamera().ViewportSize or Vector2.new(1000, 600)
		local screenR = math.min(vp.X, vp.Y) * 0.46
		local r = OPTS.fovRadius or 120
		-- Full radius: at 360Â° FOV the circle extends past the screen edges on purpose.
		circle.Position = Vector2.new(mp.X, mp.Y)
		circle.Radius = r
		circle.Color = pal.box
		circle.Thickness = 1
		circle.Filled = false
		circle.Transparency = 0.55
		circle.Visible = true
		if label then
			local pxPerDeg = vp.X / math.max(30, getCamera().FieldOfView)
			local deg = math.min(360, math.floor(r / pxPerDeg + 0.5))
			if r >= 8000 then deg = 360 end
			label.Text = r > screenR and ("FOV " .. deg .. "Â° (360Â° behind included)") or ("FOV " .. deg .. "Â°")
			label.Position = Vector2.new(vp.X * 0.5, 26)
			label.Color = pal.box
			label.Size = 14
			label.Center = true
			label.Visible = true
		end
	end,
})

combatRight:Slider({
	Name = "FOV Radius", Default = OPTS.fovRadius, Minimum = 30, Maximum = 8000,
	DisplayMethod = "Round", Precision = 0, Suffix = " px",
	Callback = function(v) OPTS.fovRadius = v end,
}, "FovRadius")
combatRight:Slider({
	Name = "Aim Distance", Default = OPTS.aimMaxDist, Minimum = 100, Maximum = 20000,
	DisplayMethod = "Round", Precision = 0, Suffix = " studs",
	Callback = function(v) OPTS.aimMaxDist = v end,
}, "AimDistance")

combatRight:Paragraph({ Header = "target bone (aim + silent)", Body = "One shared target bone for Aimbot and Silent Aim." })
combatRight:Dropdown({
	Name = "Target Bone", Search = false, Multi = false, Required = true,
	Options = { "Head", "Torso", "HumanoidRootPart", "Closest Part", "Random" }, Default = 1,
	Callback = function(v) OPTS.aimBone = v end,
}, "TargetBone")

combatRight:Slider({
	Name = "Smoothness", Default = OPTS.smoothness, Minimum = 0, Maximum = 0.95,
	DisplayMethod = "Value", Precision = 2,
	Callback = function(v) OPTS.smoothness = v end,
}, "AimSmoothness")

combatRight:Toggle({
	Name = "Only Visible (Aim + Silent)", Default = OPTS.visibilityCheck,
	Callback = function(v) OPTS.visibilityCheck = v end,
}, "AimVisibilityCheck")

-- Fast Bullet / Insta Hit: folds instant hitscan convergence into Silent Aim
-- (all pellets to one authoritative aim point, zero spread/recoil, capped fast fire).
registerFeature("Fast Bullet / Insta Hit", {
	name = "Fast Bullet / Instahit", section = combatRight, icon = ICON.speed,
	mode = "Toggle",
	apply = function(on)
		OPTS.instaHit = on == true
		applyWeaponMods()
	end,
})

registerFeature("No Recoil", {
	name = "No Recoil", section = combatRight, icon = ICON.norecoil,
	mode = "Toggle",
	tick = function(dt, f)
		local c = getCamera()
		if not c then return end
		local look = c.CFrame.LookVector
		local pitch = math.asin(math.clamp(look.Y, -1, 1))
		local firing = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
		if firing then recoilLastShot = os.clock() end
		if recoilLastPitch and firing and pitch - recoilLastPitch > 0.025 and os.clock() - recoilLastShot < 0.18 then
			local pos = c.CFrame.Position
			local yaw = math.atan2(-look.X, -look.Z)
			local cp = math.cos(recoilLastPitch)
			local fixedDir = Vector3.new(-math.sin(yaw) * cp, math.sin(recoilLastPitch), -math.cos(yaw) * cp)
			pcall(function() c.CFrame = CFrame.lookAt(pos, pos + fixedDir * 100) end)
		end
		recoilLastPitch = pitch
	end,
})

registerFeature("No Spread", {
	name = "No Spread", section = combatRight, icon = ICON.aim,
	mode = "Toggle",
	apply = function(on) applyWeaponMods() end,
})

registerFeature("Wallbang / Penetration", {
	name = "Wallbang", section = combatRight, icon = ICON.wall,
	mode = "Toggle",
	apply = function(on) OPTS.wallbang = on end,
})

;(function() -- Outskirts zombie helpers + Zombie Auto Farm (own scope keeps main chunk registers low)
function zombieIsAlive(z)
	if not z or not z.Parent then return false end
	local h = z:GetAttribute("Health")
	if h ~= nil then return (tonumber(h) or 0) > 0 end
	if z:GetAttribute("Fallen") ~= nil then return false end
	local hum = z:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

function zombieAimPart(z)
	if not z then return nil end
	for _, nm in ipairs({ "UpperTorso", "Head", "LowerTorso", "HumanoidRootPart", "Torso" }) do
		local p = z:FindFirstChild(nm)
		if p and p:IsA("BasePart") then return p end
	end
	return nil
end

function zombieRootPart(z)
	if not z then return nil end
	local r = z:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then return r end
	return zombieAimPart(z)
end

function getZombieModels()
	local folder = Workspace:FindFirstChild("Zombies")
	local list = {}
	if not folder then return list end
	for _, z in ipairs(folder:GetChildren()) do
		if z:IsA("Model") and zombieIsAlive(z) then list[#list + 1] = z end
	end
	return list
end

-- Zombie ESP defaults (real Health attribute on ROB RUNNERS zombies is 1..0 HP fraction)
OPTS.zespBoxStyle = OPTS.zespBoxStyle or "Corner"
OPTS.zespName = OPTS.zespName ~= false
OPTS.zespHealthBar = OPTS.zespHealthBar ~= false
OPTS.zespDistance = OPTS.zespDistance ~= false
OPTS.zespTracers = OPTS.zespTracers == true
OPTS.zespRange = tonumber(OPTS.zespRange) or 500
-- Zombie Auto Farm defaults
OPTS.zfarmWeapon = OPTS.zfarmWeapon or "Auto Best"
OPTS.zfarmKillRange = tonumber(OPTS.zfarmKillRange) or 32
OPTS.zfarmSearchRange = tonumber(OPTS.zfarmSearchRange) or 280
OPTS.zfarmWakeDist = tonumber(OPTS.zfarmWakeDist) or 58
OPTS.zfarmSpeed = tonumber(OPTS.zfarmSpeed) or 40
OPTS.zfarmFoxPet = OPTS.zfarmFoxPet ~= false
OPTS.zfarmLootBodies = OPTS.zfarmLootBodies ~= false

local STEP_INTERVAL = 0.22
local zf = STATE.zfarm or {}
STATE.zfarm = zf
zf.kills = zf.kills or 0
zf.status = zf.status or "idle"

local function farmSetStatus(msg) zf.status = msg end

local function flatDist(a, b)
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- In-plot detection: the game sets LocalPlayer "Hexagon" ONLY inside Outskirts plots.
-- In the city Hexagon is nil (Zone/ZoneName are set instead); PlotHexagon lingers, so it is never used.
local function farmInOutskirts()
	local hex = LocalPlayer:GetAttribute("Hexagon")
	if type(hex) ~= "string" or hex == "" then return nil end
	local O = Workspace:FindFirstChild("Outskirts")
	if not O then return nil end
	return hex, O
end

local function farmGroundY(char, x, fromY, z)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { char }
	for _, nm in ipairs({ "Zombies", "Effects", "Loot" }) do
		local f = Workspace:FindFirstChild(nm)
		if f then ex[#ex + 1] = f end
	end
	rp.FilterDescendantsInstances = ex
	rp.IgnoreWater = true
	local hit = Workspace:Raycast(Vector3.new(x, fromY + 8, z), Vector3.new(0, -60, 0), rp)
	if not hit then return nil end
	return hit.Position.Y, hit.Material, hit.Instance
end

local function farmHotbarSize()
	local ok, items = pcall(function() return require(ReplicatedStorage.Shared.Config.Items) end)
	return (ok and type(items) == "table" and tonumber(items.HotbarSize)) or 5
end

local function farmPocketInfo(ctrl)
	if not ctrl or not ctrl.store or type(ctrl.store.Get) ~= "function" then return nil end
	local inv = ctrl.store.Get("Inventory")
	local pockets = type(inv) == "table" and type(inv.Pockets) == "table" and inv.Pockets or nil
	if not pockets then return nil end
	return pockets, ctrl.store.Get("EquippedSlot"), ctrl.store
end

local function farmCfg(id)
	local list = GAME_HOOKS.weaponConfigs and GAME_HOOKS.weaponConfigs.List
	return type(list) == "table" and list[id] or nil
end

local function farmIsGun(cfg)
	if type(cfg) ~= "table" then return false end
	if cfg.Melee == true or cfg.Class == "Knife" then return false end
	return true
end

local function farmDps(cfg)
	if type(cfg) ~= "table" then return 0 end
	local dmg = tonumber(cfg.Damage) or 0
	local rpm = tonumber(cfg.RPM) or 0
	if dmg <= 0 or rpm <= 0 then return 0 end
	return dmg * rpm / 60
end

local function farmWeaponLabel(id)
	local cfg = farmCfg(id)
	if type(cfg) == "table" and cfg.Name then return tostring(cfg.Name) .. " (" .. tostring(id) .. ")" end
	return tostring(id or "?")
end

-- Only hotbar pockets (Items.HotbarSize = 5) can be selected with the game's own SelectSlot.
-- A gun with an empty mag but reserve ammo keeps its full score (the farm reloads it and keeps
-- firing); the old empty-mag penalty made Auto Best swap away from the HK416 to a nearly empty
-- M82 mid-reload and back again (slot-swap thrash, reloads wasted). Only fully dry guns
-- (mag + reserve = 0) are skipped, so a loaded backup still auto-swaps in when the main is dry.
local function farmPickAutoBest(pockets, hotbar, curNum)
	local bestSlot, bestId, bestScore = nil, nil, -1
	local curScore = -1
	for i = 1, hotbar do
		local p = pockets[tostring(i)]
		local cfg = type(p) == "table" and p.Kind == "Weapon" and farmCfg(p.Id) or nil
		if farmIsGun(cfg) then
			local mag = tonumber(p.Mag) or 0
			local res = tonumber(p.Reserve) or 0
			local ammo = mag + res
			if ammo > 0 then
				local score = farmDps(cfg) + math.min(ammo, 400) * 0.015
				if i == curNum then curScore = score end
				if score > bestScore then bestScore = score; bestSlot = i; bestId = p.Id end
			end
		end
	end
	if bestSlot and curNum and curScore >= 0 and curScore >= bestScore * 0.97 then
		local curP = pockets[tostring(curNum)]
		if curP then return curNum, curP.Id end
	end
	return bestSlot, bestId
end

local function farmPickWeapon(ctrl)
	local pockets, curSlot = farmPocketInfo(ctrl)
	if not pockets then return nil end
	local hotbar = farmHotbarSize()
	local curNum = tonumber(curSlot)
	if curNum and curNum > hotbar then curNum = nil end
	local want = tostring(OPTS.zfarmWeapon or "Auto Best")
	if want == "Current" then
		if curNum then
			local p = pockets[tostring(curNum)]
			local cfg = type(p) == "table" and p.Kind == "Weapon" and farmCfg(p.Id) or nil
			if farmIsGun(cfg) and ((tonumber(p.Mag) or 0) + (tonumber(p.Reserve) or 0)) > 0 then
				return curNum, p.Id, nil
			end
		end
		want = "Auto Best"
	end
	if want ~= "Auto Best" then
		local foundSlot
		for k, p in pairs(pockets) do
			if type(p) == "table" and p.Kind == "Weapon" and tostring(p.Id) == want then
				local kn = tonumber(k)
				if kn then
					if not foundSlot or kn < foundSlot then foundSlot = kn end
				end
			end
		end
		if foundSlot then
			local p = pockets[tostring(foundSlot)]
			local cfg = type(p) == "table" and farmCfg(p.Id) or nil
			if foundSlot > hotbar then
				local fbSlot, fbId = farmPickAutoBest(pockets, hotbar, curNum)
				return fbSlot, fbId, "backpack weapon " .. tostring(want) .. " (slot " .. tostring(foundSlot) .. ") is not on the 5-slot hotbar"
			end
			if type(p) == "table" and farmIsGun(cfg) and ((tonumber(p.Mag) or 0) + (tonumber(p.Reserve) or 0)) > 0 then
				return foundSlot, p.Id, nil
			end
		end
	end
	local slot, id = farmPickAutoBest(pockets, hotbar, curNum)
	if not slot then return nil, nil, "no loaded gun on the hotbar" end
	return slot, id, (want ~= "Auto Best") and ("requested " .. tostring(want) .. " not available; Auto Best") or nil
end

-- Auto-equip the Red Fox pet when the player owns one (Data.Pets.Owned is keyed by pet uid).
-- No-op when no Fox is owned. Remote invoke is spawned so it never yields the feature loop.
local function farmEnsureFox(ctrl)
	local now = os.clock()
	if now - (zf.petAt or 0) < 3 or zf.foxBusy then return end
	zf.petAt = now
	local data = type(ctrl.store.Data) == "function" and ctrl.store.Data() or nil
	local pets = type(data) == "table" and data.Pets or nil
	local owned = type(pets) == "table" and pets.Owned or nil
	if type(owned) ~= "table" or next(owned) == nil then zf.foxNote = "no pets owned" return end
	local okLib, PetsLib = pcall(function() return require(ReplicatedStorage.Shared.Lib.Pets) end)
	if not okLib or type(PetsLib) ~= "table" or type(PetsLib.Pet) ~= "function" then return end
	local foxUid = nil
	for uid in pairs(owned) do
		local okP, pet = pcall(PetsLib.Pet, pets, uid)
		if okP and type(pet) == "table" and pet.Kind == "Fox" then foxUid = uid break end
	end
	if not foxUid then zf.foxNote = "no Red Fox owned" return end
	if pets.Out == foxUid then zf.foxNote = "Red Fox out" return end
	zf.foxBusy = true
	task.spawn(function()
		local okI, res = pcall(function() return GAME_HOOKS.netInvoke("Pets.Out", foxUid) end)
		zf.foxBusy = false
		zf.petAt = os.clock()
		if okI and type(res) == "table" and res.ok then
			zf.foxNote = "equipped Red Fox"
		else
			zf.foxNote = "Fox equip failed: " .. tostring(type(res) == "table" and res.err or res)
		end
	end)
end

local function farmScanZombies(rootPos, range)
	local list = {}
	local now = os.clock()
	local vel = zf.zvel
	if not vel then vel = setmetatable({}, { __mode = "k" }); zf.zvel = vel end
	local seen = {}
	for _, z in ipairs(getZombieModels()) do
		local r = zombieRootPart(z)
		if r then
			local dist = flatDist(rootPos, r.Position)
			if dist <= range then
				local prev = vel[z]
				local closing = 0
				if not prev then
					prev = { pos = r.Position, t = now, vx = 0, vz = 0 }
					vel[z] = prev
				else
					-- Sample velocity on a fixed ~0.1s window (tick runs every frame; a raw
					-- per-frame dt would be < 0.02s and always read as zero).
					local dtv = now - prev.t
					if dtv >= 0.09 then
						local nvx = math.clamp((r.Position.X - prev.pos.X) / dtv, -95, 95)
						local nvz = math.clamp((r.Position.Z - prev.pos.Z) / dtv, -95, 95)
						prev.vx = prev.vx * 0.35 + nvx * 0.65
						prev.vz = prev.vz * 0.35 + nvz * 0.65
						prev.pos = r.Position
						prev.t = now
					end
					local dx, dz = rootPos.X - r.Position.X, rootPos.Z - r.Position.Z
					local m = math.sqrt(dx * dx + dz * dz)
					if m > 0.01 then closing = math.clamp((prev.vx * dx + prev.vz * dz) / m, -25, 60) end
				end
				seen[z] = true
				-- approaching zombies are pulled forward, then nearest first
				local score = dist - math.max(0, closing) * 1.35
				if z == zf.target then score -= 2.5 end
				list[#list + 1] = { z = z, root = r, dist = dist, closing = closing, score = score }
			end
		end
	end
	for z in pairs(vel) do
		if not seen[z] and (not z.Parent or not zombieIsAlive(z)) then vel[z] = nil end
	end
	table.sort(list, function(a, b) return a.score < b.score end)
	return list
end

local function farmPlaces(O, rootPos)
	local CS = game:GetService("CollectionService")
	local now = os.clock()
	if not zf.placesAt or now - zf.placesAt > 1.0 then
		zf.placesAt = now
		local list = {}
		for _, p in ipairs(CS:GetTagged("InfestedPlace")) do
			if p:IsDescendantOf(O) then
				local center = p:GetAttribute("Center")
				if typeof(center) == "Vector3" then list[#list + 1] = { inst = p, center = center } end
			end
		end
		zf.placesCache = list
	end
	local out = {}
	for _, e in ipairs(zf.placesCache or {}) do
		local p = e.inst
		if p.Parent then
			local st = tostring(p:GetAttribute("State") or "")
			local left = tonumber(p:GetAttribute("Left")) or 0
			local skipUntil = zf.placeSkip and zf.placeSkip[p] or 0
			if left > 0 and (st == "Awake" or st == "Full") and now >= skipUntil then
				local d = flatDist(rootPos, e.center)
				if d <= 1200 then
					out[#out + 1] = { inst = p, center = e.center, state = st, left = left, dist = d, title = tostring(p:GetAttribute("Title") or p.Name) }
				end
			end
		end
	end
	-- finish an already-awake place first, then the nearest dormant place to wake
	table.sort(out, function(a, b)
		local pa = (a.state == "Awake") and 0 or 1
		local pb = (b.state == "Awake") and 0 or 1
		if pa ~= pb then return pa < pb end
		return a.dist < b.dist
	end)
	return out
end

-- Fallen zombies keep an unsearched ProximityPrompt ("Search" / "Body", key E, hold 0) inside
-- their UpperTorso. Searching sets the zombie's "Searched" attribute to true, disables the
-- prompt and pays cash straight to Data.Cash. Hold-open / hold-end triggers it just like the
-- player holding E; each search is confirmed via the Searched attribute before counting it.
local function farmCash()
	local ctrl = STATE.reloadController
	if ctrl and ctrl.store and type(ctrl.store.Data) == "function" then
		local ok, d = pcall(ctrl.store.Data)
		if ok and type(d) == "table" then return tonumber(d.Cash) or 0 end
	end
	return nil
end

local function farmLootTargets(rootPos, range)
	local folder = Workspace:FindFirstChild("Zombies")
	local list = {}
	if not folder then return list end
	local now = os.clock()
	local skip = zf.lootSkip
	if skip then
		for k, untilT in pairs(skip) do
			if now >= untilT or not k.Parent then skip[k] = nil end
		end
	end
	for _, z in ipairs(folder:GetChildren()) do
		if z:IsA("Model") and z:GetAttribute("Searched") ~= true and not (skip and skip[z] and now < skip[z]) then
			local h = z:GetAttribute("Health")
			local dead = (h ~= nil and (tonumber(h) or 0) <= 0) or z:GetAttribute("Fallen") ~= nil
			if dead then
				local part = z:FindFirstChild("UpperTorso")
				if not (part and part:IsA("BasePart")) then part = z:FindFirstChild("HumanoidRootPart") end
				if part and part:IsA("BasePart") then
					local prompt = part:FindFirstChildOfClass("ProximityPrompt") or z:FindFirstChildWhichIsA("ProximityPrompt", true)
					if prompt and prompt.Enabled then
						local dist = flatDist(rootPos, part.Position)
						if dist <= range then
							list[#list + 1] = { z = z, part = part, prompt = prompt, dist = dist, kind = tostring(z:GetAttribute("Kind") or "Zombie") }
						end
					end
				end
			end
		end
	end
	table.sort(list, function(a, b) return a.dist < b.dist end)
	return list
end

-- Line-of-sight ray for farming only. raycastVisible() short-circuits to true while the PvP
-- Wallbang option is on, which would make the farm shoot walls whenever a combo is active, so
-- farm LOS always runs its own bullet-like raycast (same filter as the game's bullet ray).
local function farmClearShot(origin, targetPos, ignoreList)
	local rp = zf.losRP
	if not rp then
		rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.IgnoreWater = true
		pcall(function()
			if PhysicsService:IsCollisionGroupRegistered("Bullet") then rp.CollisionGroup = "Bullet" end
		end)
		zf.losRP = rp
	end
	local list = {}
	for _, nm in ipairs({ "Effects", "Loot", "Zones" }) do
		local f = Workspace:FindFirstChild(nm)
		if f then list[#list + 1] = f end
	end
	local ch = LocalPlayer and LocalPlayer.Character
	if ch then list[#list + 1] = ch end
	if ignoreList then
		for _, v in ipairs(ignoreList) do if v then list[#list + 1] = v end end
	end
	rp.FilterDescendantsInstances = list
	local dir = targetPos - origin
	local dist = dir.Magnitude
	if dist < 0.01 then return true end
	local hit = Workspace:Raycast(origin, dir, rp)
	if not hit then return true end
	return hit.Distance >= dist - 1.2
end

-- Walk-path probe used by farm movement: one ray from knee height here to knee height at the
-- destination. The game's solid scenery (racks, crates, shack walls) blocks walking but the
-- downward ground ray never sees it, while flat horizontal rays at fixed height wrongly block
-- gentle terrain slopes (climbing out of the lake basin, hills). A knee-to-knee ray clears
-- slopes and still catches walls/crates that stick up above leg height.
local function farmPathClear(char, pos, tx, tz, len, destGroundY)
	local rp = zf.horizRP
	if not rp then
		rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.IgnoreWater = true
		zf.horizRP = rp
	end
	local ex = { char }
	for _, nm in ipairs({ "Zombies", "Effects", "Loot", "Zones", "Souls" }) do
		local f = Workspace:FindFirstChild(nm)
		if f then ex[#ex + 1] = f end
	end
	rp.FilterDescendantsInstances = ex
	local from = Vector3.new(pos.X, pos.Y - 1.0, pos.Z)
	local to = Vector3.new(pos.X + tx * len, (destGroundY or (pos.Y - 3.25)) + 2.3, pos.Z + tz * len)
	local dir = to - from
	local hit = Workspace:Raycast(from, dir, rp)
	if not hit then return true end
	-- a hit right at the destination is just the ground we are stepping onto
	return hit.Distance >= dir.Magnitude - 0.8
end

-- Incremental CFrame ground stepping (16-stud single teleports rubber-band; <= ~10 studs every 0.22s
-- with a brief CFrame re-assert works, verified live at the plot). When the straight line is
-- blocked by scenery the step angle swings sideways (same side first, so it slides around the
-- obstacle instead of grinding into it), with a shorter fallback step for tight gaps. Water
-- voxels (lake/river) are never valid footing, and 8s without net progress reports "stuck" so
-- callers can drop a wall-shooting target or route to a different InfestedPlace.
local function farmMoveToward(root, char, targetPos, stopDist, dt)
	local now = os.clock()
	local pos = root.Position
	local dx, dz = targetPos.X - pos.X, targetPos.Z - pos.Z
	local d = math.sqrt(dx * dx + dz * dz)
	local stuckNow = false
	local mw = zf.moveWatch
	if not mw then
		zf.moveWatch = { x = pos.X, z = pos.Z, t = now, stuck = 0 }
	elseif now - mw.t >= 4.0 then
		if math.abs(pos.X - mw.x) + math.abs(pos.Z - mw.z) < 4 then
			mw.stuck = (mw.stuck or 0) + 1
		else
			mw.stuck = 0
		end
		mw.x, mw.z, mw.t = pos.X, pos.Z, now
		stuckNow = (mw.stuck or 0) >= 2
	end
	if d <= stopDist + 0.5 or d < 0.01 then
		zf.moveWatch = nil
		return false, d, false
	end
	zf.stepTimer = (zf.stepTimer or 0) - dt
	if zf.stepTimer > 0 then return false, d, stuckNow end
	local speed = math.clamp(tonumber(OPTS.zfarmSpeed) or 40, 8, 80)
	local stepLen = math.clamp(speed * STEP_INTERVAL, 3, 15)
	if stepLen > d - stopDist then stepLen = math.max(0.8, d - stopDist) end
	local ux, uz = dx / d, dz / d
	local sign = zf.avoidSign or 1
	local angles = { 0, 0.55 * sign, -0.55 * sign, 1.05 * sign, -1.05 * sign, 1.6 * sign, -1.6 * sign, 2.2 * sign, -2.2 * sign }
	local cf, picked = nil, nil
	for _, tryLen in ipairs({ stepLen, math.max(2.2, stepLen * 0.5) }) do
		for _, ang in ipairs(angles) do
			local tx, tz = ux, uz
			if ang ~= 0 then
				local cs, sn = math.cos(ang), math.sin(ang)
				tx, tz = ux * cs - uz * sn, ux * sn + uz * cs
			end
			local nx, nz = pos.X + tx * tryLen, pos.Z + tz * tryLen
			local gy, mat = farmGroundY(char, nx, pos.Y, nz)
			-- Climb at most ~4 studs per step (walks up banks/slopes in half steps but never
			-- pops onto roofs/towers); stepping down is always allowed so a tall perch can
			-- never trap the farm. Water terrain is never valid footing.
			local curGround = pos.Y - 3.25
			if gy and mat ~= Enum.Material.Water and gy <= curGround + 4.0
				and farmPathClear(char, pos, tx, tz, tryLen, gy) then
				cf = CFrame.new(nx, gy + 3.25, nz)
				picked = ang
				break
			end
		end
		if cf then break end
	end
	if not cf then
		zf.stepTimer = 0.1
		zf.stuckSteps = (zf.stuckSteps or 0) + 1
		return false, d, stuckNow or (zf.stuckSteps or 0) >= 14
	end
	if picked ~= 0 then
		zf.avoiding = true
		-- Keep sliding around the obstacle on the same side; only switch sides after a
		-- cooldown so the step does not jitter left-right-left in front of a wall.
		if picked * sign < 0 and now - (zf.avoidFlipAt or 0) > 1.4 then
			zf.avoidSign = -sign
			zf.avoidFlipAt = now
		end
	else
		zf.avoiding = false
	end
	root.CFrame = cf
	zf.pendingCF = cf
	zf.pendingAt = os.clock()
	zf.stepTimer = STEP_INTERVAL
	zf.steps = (zf.steps or 0) + 1
	return true, d - stepLen, stuckNow
end

-- Camera-aimed nativeFire: the game's real WeaponController fire closure. internalFire keeps the
-- scoped Fire hook out of zombie shots (Silent Aim targets players only) and the camera is restored.
-- WeaponController converges bullets from the Head to the spot where the CAMERA crosshair ray
-- hits the world (its wall ray excludes zombies), so a camera merely pointed parallel to
-- Head->target misses whenever the backdrop is close behind the zombie - the classic close-range
-- dry streak. Putting the camera directly on the Head->target line (behind the head, looking at
-- the target) makes the crosshair ray run along Head->target, so the bullet converges onto the
-- zombie at any distance and whatever is behind it.
local function farmAimAndFire(part)
	local camNow = getCamera()
	if not camNow or not part or not part.Parent then return false end
	local oldCF = camNow.CFrame
	local origin = (type(getShotOrigin) == "function" and getShotOrigin()) or oldCF.Position
	local dir = part.Position - origin
	local d = dir.Magnitude
	if d > 0.1 then
		local u = dir / d
		local back = math.clamp((oldCF.Position - origin).Magnitude, 6, 14)
		camNow.CFrame = CFrame.lookAt(origin - u * back, part.Position)
	end
	STATE.internalFire = true
	local ok = pcall(nativeFire)
	STATE.internalFire = false
	camNow.CFrame = oldCF
	zf.lastShotAt = os.clock()
	zf.shots = (zf.shots or 0) + 1
	return ok
end

local function farmResetTransient(clearTarget)
	zf.pendingCF = nil
	zf.stepTimer = 0
	zf.placesAt = nil
	if clearTarget then zf.target = nil; zf.targetAlive = false end
end

-- The player's own plot (Plot_1) has a fenced yard whose front gate auto-swings open only when
-- it is UNLOCKED and the owner stands right in front of it. After a respawn inside the yard the
-- farm cannot step through the fence, so when the gate is shut and we are on the yard side it
-- unlocks the gate through the same remote the laptop's "Front gate" switch uses, walks up to
-- the gap so the server opens it, then steps out to the outside point.
local function farmGateAssist(root, char, O, hex, dt, now)
	local h = O:FindFirstChild(hex)
	if not h then return false end
	local gate, plot
	for _, c in ipairs(h:GetChildren()) do
		if c.Name:match("^Plot") then
			local g = c:FindFirstChild("Gate")
			if g then gate = g; plot = c break end
		end
	end
	if not gate then return false end
	local ll, lr = gate:FindFirstChild("Leaf_Left"), gate:FindFirstChild("Leaf_Right")
	if not ll and not lr then return false end
	local locked = ll ~= nil and ll:GetAttribute("Locked") == true
	local open = (lr ~= nil and lr:GetAttribute("Open") == true) or (ll ~= nil and ll:GetAttribute("Open") == true)
	local buildings = plot:FindFirstChild("Buildings")
	local house = buildings and buildings:FindFirstChild("House")
	if not house then return false end
	-- Gate is a Folder (no GetPivot), so average its BaseParts; House is a Model and has GetPivot.
	local function pivotPos(inst)
		if not inst then return nil end
		local ok, cf = pcall(function() return inst:GetPivot() end)
		if ok and typeof(cf) == "CFrame" then return cf.Position end
		if inst:IsA("BasePart") then return inst.Position end
		local sum, n = Vector3.zero, 0
		for _, d in ipairs(inst:GetDescendants()) do
			if d:IsA("BasePart") then sum = sum + d.Position; n = n + 1 end
		end
		if n > 0 then return sum / n end
		return nil
	end
	local gatePos = pivotPos(gate)
	local housePos = pivotPos(house)
	if not gatePos or not housePos then return false end
	local ox, oz = gatePos.X - housePos.X, gatePos.Z - housePos.Z
	local om = math.sqrt(ox * ox + oz * oz)
	if om < 0.01 then return false end
	ox, oz = ox / om, oz / om -- outward: from the house toward the gate and out through it
	local pos = root.Position
	local side = (pos.X - gatePos.X) * ox + (pos.Z - gatePos.Z) * oz -- > 0 outside, < 0 inside the yard
	local gx, gz = gatePos.X, gatePos.Z
	local through = Vector3.new(gx + ox * 17, 0, gz + oz * 17)
	local ge = zf.gateExit
	if ge and ge.phase == "through" then
		-- mid-exit: keep steering to the outside point until we are clearly past the fence line
		if side > 7 then zf.gateExit = nil; return false end
		farmMoveToward(root, char, through, 2.5, dt)
		farmSetStatus("leaving plot through the front gate...")
		return true
	end
	if open or side > 1.5 then
		zf.gateExit = nil
		return false
	end
	local flatGate = math.sqrt((pos.X - gx) * (pos.X - gx) + (pos.Z - gz) * (pos.Z - gz))
	if flatGate > 260 then return false end
	if locked and now >= (zf.gateUnlockAt or 0) and not zf.gateBusy then
		zf.gateUnlockAt = now + 2.5
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local action = remotes and remotes:FindFirstChild("Action")
		if action then
			zf.gateBusy = true
			task.spawn(function()
				pcall(function() action:InvokeServer("Plots.Lock", "Gate", false) end)
				zf.gateBusy = false
				zf.gateUnlockAt = os.clock() + 1.0
			end)
		end
	end
	if not ge then ge = { phase = "approach" }; zf.gateExit = ge end
	if ge.phase == "approach" then
		if flatGate <= 3.2 then
			ge.phase = "open"
			ge.at = now
		else
			farmSetStatus(locked and "unlocking plot front gate..." or "walking to plot front gate...")
			farmMoveToward(root, char, Vector3.new(gx, gatePos.Y, gz), 1.8, dt)
			return true
		end
	end
	if ge.phase == "open" then
		if open then
			ge.phase = "through"
		else
			farmSetStatus(locked and "unlocking plot front gate..." or "opening plot front gate...")
			if now - (ge.at or now) > 7 then zf.gateExit = nil end
			return true
		end
	end
	farmMoveToward(root, char, through, 2.5, dt)
	farmSetStatus("leaving plot through the front gate...")
	if side > 7 then zf.gateExit = nil end
	return true
end

-- The Yard lobby is the city-side hub players land in after a death or a session kick. If the
-- farm is on and we end up there, walk out through the Front_Yard stairwell into the TO THE CITY
-- portal and pick our own plot on the travel map (the same Travel.Pick the GO button sends).
-- Zombies are never hunted in the city: this only travels back out to the Outskirts plot.
local function farmYardReturn(root, char, dt)
	local now = os.clock()
	local zone = tostring(LocalPlayer:GetAttribute("ZoneName") or "")
	local yr = zf.yardReturn
	if yr and zone ~= "The Yard" then zf.yardReturn = nil; return false end
	if not yr then
		if zone ~= "The Yard" then return false end
		if tostring(LocalPlayer:GetAttribute("Team") or "") == "Police" then return false end
		if Workspace:GetAttribute("OutskirtsOpen") == false then return false end
		local dest = LocalPlayer:GetAttribute("PlotHexagon")
		if type(dest) ~= "string" or dest == "" then return false end
		local map = Workspace:FindFirstChild("Map")
		local pc = map and map:FindFirstChild("Palm_City")
		local lobby = pc and pc:FindFirstChild("Lobby")
		local fy = lobby and lobby:FindFirstChild("Front_Yard")
		local stairs = fy and fy:FindFirstChild("City_Stairs")
		local trig = stairs and stairs:FindFirstChild("Portal_Trigger")
		if not (trig and trig:IsA("BasePart")) then return false end
		local solid = stairs:FindFirstChild("Solid")
		yr = {
			phase = "walk",
			trig = trig,
			dest = dest,
			shell = stairs:FindFirstChild("City_Stairs"),
			cover = fy:FindFirstChild("Ground") and fy.Ground:FindFirstChild("Stairs_Cover"),
			rail = solid and solid:FindFirstChild("Rail_North"),
		}
		zf.yardReturn = yr
	end
	-- re-assert the walk step here too (farmTick's pendingCF block is below the hex guard)
	if zf.pendingCF then
		local age = now - (zf.pendingAt or 0)
		if age >= 0.10 and age < 0.20 then
			pcall(function() root.CFrame = zf.pendingCF end)
		elseif age >= 0.20 then
			zf.pendingCF = nil
		end
	end
	local pos = root.Position
	local tp = yr.trig.Position
	if yr.phase == "walk" then
		local top = Vector3.new(0, 0, 1180.5)
		if flatDist(pos, top) > 3.5 then
			farmSetStatus("in the Yard lobby: walking to the portal home...")
			farmMoveToward(root, char, top, 2.0, dt)
			return true
		end
		yr.phase = "descend"
		zf.stepTimer = 0
		yr.lastZ = pos.Z
	end
	if yr.phase == "descend" or yr.phase == "reenter" then
		-- stairwell: ground ray that ignores the shell/cover/rail floating above the ramp
		local rp = yr.rayRP
		if not rp then
			rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.IgnoreWater = true
			yr.rayRP = rp
		end
		local ex = { char }
		for _, nm in ipairs({ "Zombies", "Effects", "Loot", "Zones", "Souls" }) do
			local f = Workspace:FindFirstChild(nm)
			if f then ex[#ex + 1] = f end
		end
		for _, v in ipairs({ yr.shell, yr.cover, yr.rail }) do
			if v then ex[#ex + 1] = v end
		end
		rp.FilterDescendantsInstances = ex
		if yr.lastCF and now - yr.lastCFAt >= 0.06 and now - yr.lastCFAt < 0.14 then
			pcall(function() root.CFrame = yr.lastCF end)
		end
		zf.stepTimer = (zf.stepTimer or 0) - dt
		if zf.stepTimer <= 0 then
			local nz
			if yr.phase == "descend" then
				nz = math.max(tp.Z + 0.5, pos.Z - 2.4)
			else
				nz = math.min(1154.5, pos.Z + 2.4)
			end
			local hit = Workspace:Raycast(Vector3.new(0, pos.Y + 4.6, nz), Vector3.new(0, -60, 0), rp)
			local gy = hit and hit.Position.Y
			if gy then
				local cf = CFrame.new(0, gy + 3.25, nz)
				root.CFrame = cf
				yr.lastCF = cf
				yr.lastCFAt = now
				zf.stepTimer = 0.15
				yr.lastZ = nz
			else
				zf.stepTimer = 0.1
			end
		end
		local curZ = yr.lastZ or pos.Z
		if yr.phase == "descend" then
			farmSetStatus("in the Yard lobby: taking the portal home...")
			if curZ <= tp.Z + 0.7 or pos.Z <= tp.Z + 0.7 then
				yr.phase = "portal"
				yr.at = now
				yr.nextPick = now + 0.6
				yr.errCount = 0
				yr.pickedAt = nil
			end
		else
			farmSetStatus("in the Yard lobby: stepping back into the portal...")
			if curZ >= 1154.0 or pos.Z >= 1154.0 then
				yr.phase = "descend"
				zf.stepTimer = 0
			end
		end
		return true
	end
	-- phase "portal": standing inside the trigger box; pick our own plot once the map is up
	farmSetStatus("in the Yard lobby: choosing " .. yr.dest .. " on the travel map...")
	if now - (yr.at or now) > 12 and not yr.pickedAt then
		yr.phase = "reenter"
		yr.at = nil
		zf.stepTimer = 0
		return true
	end
	if now >= (yr.nextPick or 0) and not yr.busy and not yr.pickedAt then
		yr.nextPick = now + 1.6
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local action = remotes and remotes:FindFirstChild("Action")
		if action then
			yr.busy = true
			local dest = yr.dest
			task.spawn(function()
				local ok, res = pcall(function() return action:InvokeServer("Travel.Pick", dest) end)
				yr.busy = false
				if ok and type(res) == "table" and res.ok then
					yr.pickedAt = os.clock()
					zf.closeMapUntil = os.clock() + 20
					zf.nextMapKeyAt = 0
				else
					yr.errCount = (yr.errCount or 0) + 1
					yr.lastErr = tostring(type(res) == "table" and res.err or res)
					if yr.errCount >= 2 and os.clock() - (yr.at or os.clock()) > 2.5 then
						yr.errCount = 0
						yr.phase = "reenter"
						yr.at = nil
						zf.stepTimer = 0
					end
				end
			end)
		end
	end
	if yr.pickedAt and now - yr.pickedAt > 6 and now - (yr.at or now) > 7 then
		-- pick accepted but no teleport arrived: walk back out and re-arm the portal
		yr.pickedAt = nil
		yr.phase = "reenter"
		yr.at = nil
		zf.stepTimer = 0
	end
	return true
end

-- The portal opens the game's TravelMap screen ("WHERE TO?" under RobRunnerMenus). The farm
-- picks its plot with the Travel.Pick remote directly, which teleports but leaves that screen
-- open (the game's own GO button also calls OnClose). Close it the same way the screen's
-- "BACKSPACE  Stay here" hint does, only while the map is actually showing and the game window
-- is focused (native input is ignored while the game is unfocused, so it retries for a while).
local function farmTravelMapVisible()
	local pg = LocalPlayer:FindFirstChild("PlayerGui")
	local menus = pg and pg:FindFirstChild("RobRunnerMenus")
	if not menus then return false end
	for _, d in ipairs(menus:GetDescendants()) do
		if d:IsA("TextLabel") and d.Visible and d.Text == "WHERE TO?" then return true end
	end
	return false
end

local function farmCloseTravelMap(now)
	local untilT = zf.closeMapUntil
	if not untilT then return end
	if now >= untilT then zf.closeMapUntil = nil; return end
	if now < (zf.nextMapKeyAt or 0) then return end
	if not farmTravelMapVisible() then zf.closeMapUntil = nil; return end
	zf.nextMapKeyAt = now + 0.45
	if type(isrbxactive) == "function" and isrbxactive() and type(keypress) == "function" then
		task.spawn(function()
			pcall(keypress, 0x08)
			task.wait(0.06)
			if type(keyrelease) == "function" then pcall(keyrelease, 0x08) end
		end)
	end
end

local function farmTick(dt, f)
	local now = os.clock()
	if zf.closeMapUntil then farmCloseTravelMap(now) end
	local hex, O = farmInOutskirts()
	local char = getChar()
	local root = getRoot()
	local hum = getHumanoid()
	if not hex then
		zf.target = nil
		if char and root and hum and hum.Health > 0 and farmYardReturn(root, char, dt) then return end
		zf.yardReturn = nil
		farmSetStatus("idle: not at an Outskirts plot (city blocked)")
		return
	end
	if zf.yardReturn then zf.yardReturn = nil end
	if not char or not root or not hum or hum.Health <= 0 then
		zf.target = nil
		farmSetStatus("waiting: respawning")
		return
	end
	if STATE.inSafeZone() then
		zf.target = nil
		farmSetStatus("waiting: safe zone")
		return
	end
	-- remember recent hits so blacklisted zombies that are actually attacking us get re-engaged
	local hpNow = hum.Health
	if zf.lastHp and hpNow < zf.lastHp - 0.5 then zf.lastHurtAt = now end
	zf.lastHp = hpNow
	if zf.pendingCF then
		local age = now - (zf.pendingAt or 0)
		if age >= 0.10 and age < 0.20 then
			pcall(function() root.CFrame = zf.pendingCF end)
		elseif age >= 0.20 then
			zf.pendingCF = nil
		end
	end
	-- kill bookkeeping: every zombie the farm actually shot at is tracked, so kills still get
	-- counted when the target flips between converging zombies (only watching zf.target
	-- missed most kills while a pack surrounded the player).
	local eng = zf.engaged
	if not eng then eng = setmetatable({}, { __mode = "k" }); zf.engaged = eng end
	for z in pairs(eng) do
		if not z.Parent or not zombieIsAlive(z) then
			eng[z] = nil
			if zf.target == z then zf.targetAlive = false end
			zf.kills = (zf.kills or 0) + 1
			zf.lastKillAt = now
			zf.lastKillKind = tostring(z:GetAttribute("Kind") or "Zombie")
		end
	end
	-- finish a body-search hold (released after a short press) and confirm the search landed
	if zf.lootHold and now - (zf.lootHold.at or 0) >= 0.09 then
		local p = zf.lootHold.prompt
		if p then pcall(function() p:InputHoldEnd() end) end
		zf.lootHold = nil
		zf.lootNextAt = now + 0.12
	end
	if zf.lootPending then
		local lp = zf.lootPending
		local done = (not lp.z) or (not lp.z.Parent) or lp.z:GetAttribute("Searched") == true or (lp.prompt and not lp.prompt.Enabled)
		if done then
			zf.searched = (zf.searched or 0) + 1
			local c = farmCash()
			if c and lp.cash then zf.cashLoot = (zf.cashLoot or 0) + math.max(0, c - lp.cash) end
			zf.lastSearchedAt = now
			zf.lastSearchedKind = lp.kind
			zf.lootPending = nil
			if lp.z and zf.lootFail then zf.lootFail[lp.z] = nil end
		elseif now - (lp.at or 0) > 0.9 then
			-- no Searched attribute landed: the prompt didn't activate (camera blocked by cover,
			-- body wedged against scenery, ...). Count a miss on this body; after 3 misses it is
			-- skipped for a while so one stubborn body can never stall looting forever.
			zf.lootPending = nil
			if lp.z and lp.z.Parent then
				local lf = zf.lootFail
				if not lf then lf = {}; zf.lootFail = lf end
				lf[lp.z] = (lf[lp.z] or 0) + 1
				if lf[lp.z] >= 3 then
					local skip = zf.lootSkip
					if not skip then skip = {}; zf.lootSkip = skip end
					skip[lp.z] = now + 45
					lf[lp.z] = nil
				end
			end
		end
	end
	local ctrl = getReloadController()
	local pockets, curSlot = farmPocketInfo(ctrl)
	if not ctrl or not pockets or not ctrl.wc then
		farmSetStatus("waiting: weapon controller")
		return
	end
	if tostring(curSlot) ~= tostring(zf.seenSlot) then
		if zf.seenSlot ~= nil and curSlot ~= nil then zf.slotChangedAt = now end
		zf.seenSlot = tostring(curSlot)
	end
	if OPTS.zfarmFoxPet ~= false then farmEnsureFox(ctrl) end
	-- ===== weapon selection (hotbar only, verified slots 1..5) =====
	local wantSlot, wantId, note = farmPickWeapon(ctrl)
	if wantSlot and tostring(wantSlot) ~= tostring(curSlot) then
		local dstr = tostring(wantSlot)
		if zf.blockedSlot == dstr and now < (zf.blockedUntil or 0) then
			note = "could not equip " .. farmWeaponLabel(wantId or "") .. "; using current gun"
		elseif zf.lastSwitchSlot == dstr and tostring(zf.lastSwitchFrom) == tostring(curSlot)
			and now - (zf.lastSwitchAt or 0) < 1.2 then
			farmSetStatus("switching to " .. farmWeaponLabel(wantId or "") .. " ...")
			return
		elseif zf.lastSwitchSlot == dstr and tostring(zf.lastSwitchFrom) == tostring(curSlot) then
			zf.blockedSlot = dstr
			zf.blockedUntil = now + 12
			note = "could not equip " .. farmWeaponLabel(wantId or "")
		else
			zf.lastSwitchSlot = dstr
			zf.lastSwitchFrom = tostring(curSlot)
			zf.lastSwitchAt = now
			local okS = pcall(function() ctrl.wc:SelectSlot(tonumber(wantSlot)) end)
			zf.switchAttempts = (zf.switchAttempts or 0) + 1
			if not okS then zf.blockedSlot = dstr; zf.blockedUntil = now + 12 end
			farmSetStatus("equipping " .. farmWeaponLabel(wantId or "") .. " ...")
			return
		end
	end
	pockets, curSlot = farmPocketInfo(ctrl)
	local curPocket = type(pockets) == "table" and pockets[tostring(curSlot)] or nil
	local curCfg = type(curPocket) == "table" and curPocket.Kind == "Weapon" and farmCfg(curPocket.Id) or nil
	if not farmIsGun(curCfg) then
		farmSetStatus(note or "no usable gun on the hotbar")
		return
	end
	local mag = tonumber(curPocket.Mag) or 0
	local reserve = tonumber(curPocket.Reserve) or 0
	local reloading = STATE.isReloadingActive(ctrl)
	if reloading and mag > 0 then
		-- ammo was just credited and the reload timer is wrapping up: let it finish instead of
		-- cancelling (a cancel round-trip here could bounce the magazine back to 0).
		farmSetStatus("finishing reload...")
		return
	end
	-- respawned inside the plot yard with the front gate shut? unlocking + walking out comes
	-- before hunting: zombies outside the fence can never be reached from in here.
	if farmGateAssist(root, char, O, hex, dt, now) then return end
	-- ===== zombie acquisition (approaching + nearest first, LOS-aware) =====
	local searchRange = math.clamp(tonumber(OPTS.zfarmSearchRange) or 280, 60, 800)
	local zlist = farmScanZombies(root.Position, searchRange)
	local killRange = math.clamp(tonumber(OPTS.zfarmKillRange) or 32, 15, 90)
	-- Only chase zombies close by: long-distance travel belongs to the InfestedPlace router
	-- (straight-line stepping after a zombie 100+ studs away walks into lakes and fences).
	local huntRange = math.min(searchRange, math.max(killRange + 30, 95))
	for i = #zlist, 1, -1 do
		if zlist[i].dist > huntRange then table.remove(zlist, i) end
	end
	-- Zombies that stay behind solid cover (a rack, fence or shack wall the ground ray never
	-- sees) are blacklisted briefly so the farm can slide around or pick another one instead
	-- of dry-hunting at "no LOS" forever.
	local bl = zf.blacklist
	if not bl then bl = {}; zf.blacklist = bl end
	local hurtRecently = zf.lastHurtAt ~= nil and now - zf.lastHurtAt < 1.5
	for k, untilT in pairs(bl) do
		if now >= untilT or not k.Parent or not zombieIsAlive(k) then
			bl[k] = nil
		elseif hurtRecently then
			-- Something is hurting us: never stand still and ignore a live zombie within melee
			-- reach just because it was skipped earlier (damage watchdog / LOS skip) - drop its
			-- blacklist entry so the farm fights back instead of dying over a loot body.
			local kr = zombieRootPart(k)
			if kr and flatDist(kr.Position, root.Position) <= 16 then bl[k] = nil end
		end
	end
	local origin = (type(getShotOrigin) == "function" and getShotOrigin()) or (root.Position + Vector3.new(0, 2, 0))
	local zfolderRef = Workspace:FindFirstChild("Zombies")
	local function entryLos(e)
		local p = zombieAimPart(e.z)
		if not p then return false end
		return farmClearShot(origin, p.Position, { e.z, zfolderRef })
	end
	local zentry, zlos = nil, false
	if #zlist > 0 then
		local visibleEntry, fallbackEntry = nil, nil
		for i = 1, math.min(#zlist, 10) do
			local e = zlist[i]
			if not bl[e.z] then
				if not fallbackEntry then fallbackEntry = e end
				if entryLos(e) then
					if e.dist <= killRange then zentry = e; zlos = true; break end
					if not visibleEntry then visibleEntry = e end
				end
			end
		end
		-- Never fall back to a blacklisted zombie: if every live zombie in range is a wall
		-- shooter or not taking damage, fall through to body looting / the next place.
		zentry = zentry or visibleEntry or fallbackEntry
		if zentry and not zlos then zlos = entryLos(zentry) end
	end
	if zentry then
		if zf.target ~= zentry.z then
			zf.target = zentry.z
			zf.targetAlive = true
			zf.noLosTime = 0
			zf.noLosTarget = nil
			zf.noLosSince = nil
			zf.noLosInitDist = nil
		end
		local z = zentry.z
		local kind = tostring(z:GetAttribute("Kind") or "Zombie")
		local dist = zentry.dist
		-- ===== ammo / reload / backup swap =====
		if mag <= 0 then
			if reloading then
				if dist < 18 then
					-- back away while reloading so melee zombies cannot reach us
					local rp = zentry.root.Position
					local away = Vector3.new(root.Position.X + (root.Position.X - rp.X) * 4, 0, root.Position.Z + (root.Position.Z - rp.Z) * 4)
					farmMoveToward(root, char, away, 0, dt)
					farmSetStatus("reloading... (backing off)")
				else
					farmSetStatus("reloading...")
				end
				return
			end
			if reserve > 0 then
				pcall(function() if ctrl.wc and type(ctrl.wc.Reload) == "function" then ctrl.wc:Reload() end end)
				zf.reloads = (zf.reloads or 0) + 1
				farmSetStatus("reloading " .. farmWeaponLabel(curPocket.Id) .. "...")
				return
			end
			local alt = STATE.findBackupWeaponSlot(ctrl, curSlot)
			if alt and tostring(alt) ~= tostring(curSlot) then
				pcall(function() ctrl.wc:SelectSlot(tonumber(alt)) end)
				farmSetStatus("out of ammo: swapping to backup...")
				return
			end
			farmSetStatus("out of ammo on the hotbar (restock/refill)")
			return
		end
		-- ===== engage or close distance =====
		local part = zombieAimPart(z)
		if not part then return end
		local los = zlos == true
		local canShoot = dist <= killRange and los
		if not canShoot then
			if not los then
				if zf.noLosTarget ~= z then
					zf.noLosTarget = z
					zf.noLosSince = now
					zf.noLosInitDist = dist
					zf.noLosTime = 0
				end
				if dist <= 8 then
					zf.noLosTime = (zf.noLosTime or 0) + dt
				else
					zf.noLosTime = 0
				end
				-- A zombie behind solid cover is only worth chasing for a few seconds: sidestepping
				-- around a rack/fence can oscillate in place forever (moveWatch only trips on net
				-- displacement, not a 7-stud back-and-forth), which used to pin the farm at
				-- "hunting Sprinter (9m, no LOS)" with zero kills. Give it up for a while so the
				-- farm loots bodies, tries another zombie, or pushes on to the next place.
				local speedNow = math.clamp(tonumber(OPTS.zfarmSpeed) or 40, 8, 80)
				local budget = 4.0 + ((zf.noLosInitDist or dist) / speedNow) * 1.25
				if zf.noLosTime > 2.0 or now - (zf.noLosSince or now) > budget then
					bl[z] = now + 12
					zf.noLosTime = 0
					zf.noLosTarget = nil
					zf.noLosSince = nil
					zf.noLosInitDist = nil
					zf.moveWatch = nil
					zf.stepTimer = 0
					zf.target = nil
					zf.targetAlive = false
					zf.dmgTarget = nil
					farmSetStatus("skipping " .. kind .. " (no line of sight)")
					return
				end
			else
				zf.noLosTime = 0
				zf.noLosTarget = nil
				zf.noLosSince = nil
			end
			-- Solid scenery between us and the target: walk on it (farmMoveToward swings the
			-- step sideways around blockers) until we have line of sight or are right next to it.
			local stop = los and math.max(12, killRange - 3) or 3.2
			local _, _, stuck = farmMoveToward(root, char, zentry.root.Position, stop, dt)
			if stuck then
				bl[z] = now + 25
				zf.target = nil
				zf.targetAlive = false
				zf.dmgTarget = nil
				farmSetStatus("skipping " .. kind .. " (can't reach)")
				return
			end
			farmSetStatus("hunting " .. kind .. " (" .. math.floor(dist) .. "m" .. (los and "" or ", no LOS") .. ")")
			return
		end
		zf.noLosTime = 0
		zf.noLosTarget = nil
		zf.noLosSince = nil
		zf.pendingCF = nil
		zf.stepTimer = 0
		local equipWait = (tonumber(curCfg.EquipTime) or 0.45) + 0.12
		if zf.slotChangedAt and now - zf.slotChangedAt < equipWait then
			if dist < 12 then
				local rp = zentry.root.Position
				local away = Vector3.new(root.Position.X + (root.Position.X - rp.X) * 4, 0, root.Position.Z + (root.Position.Z - rp.Z) * 4)
				farmMoveToward(root, char, away, 0, dt)
			end
			farmSetStatus("readying " .. farmWeaponLabel(curPocket.Id) .. "...")
			return
		end
		local fireInfo = GAME_HOOKS.getWeaponFireInfo()
		local interval = math.clamp(tonumber(fireInfo.interval) or 0.09, 0.05, 0.6)
		if fireInfo.semi then interval = math.max(interval + 0.04, 0.12) end
		if now - (zf.lastShotAt or 0) < interval then return end
		-- Damage watchdog: every zombie that can actually be hit changes Health/Flinch on a
		-- landed shot. A zombie stuck inside geometry (e.g. Freefall below a dock) never does;
		-- after 12 dry shots without a single change, blacklist it and stop wasting ammo.
		local sig = tostring(z:GetAttribute("Health")) .. ":" .. tostring(z:GetAttribute("Flinch"))
		if zf.dmgTarget ~= z or zf.dmgSig ~= sig then
			zf.dmgTarget = z
			zf.dmgSig = sig
			zf.dmgShots = zf.shots or 0
			zf.dmgAt = now
		end
		if (zf.shots or 0) - (zf.dmgShots or 0) >= 12 then
			bl[z] = now + 45
			zf.target = nil
			zf.targetAlive = false
			zf.dmgTarget = nil
			zf.dmgSig = nil
			farmSetStatus("skipping " .. kind .. " (not taking damage)")
			return
		end
		-- Kite: standing still lets a pack of melee zombies surround and shred us. Whenever any
		-- live zombie is inside ~9 studs, step away from the nearest one while still firing.
		if dist < 9.5 then
			local nearZ, nearD = nil, 1e9
			for _, e in ipairs(zlist) do
				if not bl[e.z] and e.dist < nearD then nearZ = e.z; nearD = e.dist end
			end
			local rp = nearZ and zombieRootPart(nearZ) or zentry.root
			if rp then
				local px, pz = root.Position.X, root.Position.Z
				local ax, az = px - rp.Position.X, pz - rp.Position.Z
				local m = math.sqrt(ax * ax + az * az)
				if m > 0.01 then
					farmMoveToward(root, char, Vector3.new(px + ax / m * 25, 0, pz + az / m * 25), 0, dt)
				end
			end
		end
		eng[z] = true
		farmAimAndFire(part)
		farmSetStatus("shooting " .. kind .. " (" .. math.floor(dist) .. "m) [" .. tostring(curPocket.Id) .. " " .. tostring(mag) .. "/" .. tostring(reserve) .. "]")
		return
	end
	-- ===== body search: no live targets nearby -> walk to fallen zombies and press Search =====
	if OPTS.zfarmLootBodies ~= false then
		local bodies = farmLootTargets(root.Position, math.max(searchRange, 420))
		local body = bodies[1]
		if body then
			if zf.lootHold or zf.lootPending then
				farmSetStatus("searching " .. body.kind .. " body...")
				return
			end
			-- Walk right up to the body before trying the prompt: ProximityPrompt:InputHoldBegin()
			-- does nothing while the prompt is not active for us, and a prompt 3-4 studs out with
			-- the camera looking at the back of a rock never became active (the farm used to sit
			-- at 4m failing the search every 1.2s forever).
			if body.dist > 2.4 then
				local _, _, stuck = farmMoveToward(root, char, body.part.Position, 1.8, dt)
				if stuck then
					zf.lootSkip = zf.lootSkip or {}
					zf.lootSkip[body.z] = now + 45
					zf.moveWatch = nil
					farmSetStatus("looting: can't reach " .. body.kind .. " body, skipping it")
					return
				end
				farmSetStatus("looting: walking to " .. body.kind .. " body (" .. math.floor(body.dist) .. "m)")
				return
			end
			if now >= (zf.lootNextAt or 0) then
				local cash = farmCash()
				local okB = pcall(function() body.prompt:InputHoldBegin() end)
				if okB then
					zf.lootHold = { prompt = body.prompt, at = now, z = body.z, cash = cash, kind = body.kind }
					zf.lootPending = { prompt = body.prompt, at = now, z = body.z, cash = cash, kind = body.kind }
					zf.lootAttempts = (zf.lootAttempts or 0) + 1
					farmSetStatus("searching " .. body.kind .. " body...")
					return
				end
				zf.lootNextAt = now + 0.3
			end
			farmSetStatus("searching " .. body.kind .. " body...")
			return
		end
	end
	-- ===== no zombies in search range: go wake / clear the nearest InfestedPlace =====
	local places = farmPlaces(O, root.Position)
	if #places == 0 then
		zf.target = nil
		farmSetStatus("no infested places left nearby (waiting for refill)")
		return
	end
	local p = places[1]
	if zf.placeInst ~= p.inst then
		zf.placeInst = p.inst
		zf.placeWait = 0
	end
	local wakeDist = math.clamp(tonumber(OPTS.zfarmWakeDist) or 58, 25, 130)
	local stopDist = p.state == "Awake" and math.min(wakeDist, 42) or wakeDist
	if p.dist > stopDist + 1.5 then
		zf.placeWait = 0
		local _, _, stuck = farmMoveToward(root, char, p.center, stopDist, dt)
		if stuck then
			zf.placeSkip = zf.placeSkip or {}
			zf.placeSkip[p.inst] = now + 30
			zf.placeInst = nil
			zf.moveWatch = nil
			farmSetStatus("can't reach " .. p.title .. "; trying another place")
			return
		end
		farmSetStatus("moving to " .. p.title .. " [" .. p.state .. "] (" .. math.floor(p.dist) .. "m)")
	else
		zf.placeWait = (zf.placeWait or 0) + dt
		if p.state == "Full" then
			if zf.placeWait > 2.0 then
				-- wake nudge: walk closer if the place has not flipped to Awake yet
				farmMoveToward(root, char, p.center, 22, dt)
			end
			if zf.placeWait > 9.0 then
				zf.placeSkip = zf.placeSkip or {}
				zf.placeSkip[p.inst] = now + 20
				zf.placeInst = nil
				zf.placeWait = 0
				farmSetStatus(p.title .. " is not waking; trying another place")
				return
			end
		elseif p.state == "Awake" and zf.placeWait > 2.5 then
			-- Awake with zombies "left" yet nothing reachable alive nearby: the remainder are
			-- dead or stuck/blacklisted. Cool the place down and hunt somewhere else.
			zf.placeSkip = zf.placeSkip or {}
			zf.placeSkip[p.inst] = now + 45
			zf.placeInst = nil
			zf.placeWait = 0
			farmSetStatus(p.title .. ": remaining zombies unreachable, trying another place")
			return
		end
		farmSetStatus("waiting for zombies at " .. p.title .. " [" .. p.state .. ", left " .. tostring(p.left) .. "]")
	end
end

makeHeader(combatRight, "zombie auto farm")
makeHint(combatRight, "zombie farm (outskirts)", "Max Fox note: ROB RUNNERS has no Fox gun. Red Fox is an Outskirts pet (finds extra souls, bites zombies). Farm uses your strongest hotbar gun (Auto Best = LK-55/HK416 class), auto-equips Red Fox when owned, then walks to fallen zombies and searches their bodies for cash. Only active at your Outskirts plot (never the city).")

registerFeature("Zombie Auto Farm", {
	name = "Zombie Farm", section = combatRight, icon = ICON.kill,
	mode = "Toggle",
	apply = function(on)
		local st = STATE.zfarm
		if not st then return end
		zf.target = nil
		zf.targetAlive = false
		zf.pendingCF = nil
		zf.stepTimer = 0
		zf.lastSwitchSlot = nil
		zf.lastSwitchFrom = nil
		zf.blockedSlot = nil
		zf.blockedUntil = 0
		zf.slotChangedAt = nil
		zf.lastShotAt = 0
		zf.placeInst = nil
		zf.placeWait = 0
		zf.blacklist = nil
		zf.noLosTime = 0
		zf.noLosTarget = nil
		zf.noLosSince = nil
		zf.noLosInitDist = nil
		zf.avoidSign = 1
		zf.avoiding = false
		zf.placeSkip = nil
		zf.lootSkip = nil
		zf.moveWatch = nil
		zf.gateExit = nil
		zf.gateUnlockAt = 0
		zf.yardReturn = nil
		zf.closeMapUntil = nil
		zf.nextMapKeyAt = 0
		zf.lastHp = nil
		zf.lastHurtAt = nil
		zf.avoidFlipAt = 0
		zf.stuckSteps = 0
		zf.dmgTarget = nil
		zf.dmgSig = nil
		zf.dmgShots = nil
		zf.engaged = nil
		if zf.lootHold then
			local p = zf.lootHold.prompt
			if p then pcall(function() p:InputHoldEnd() end) end
		end
		zf.lootHold = nil
		zf.lootPending = nil
		zf.lootNextAt = 0
		zf.lootFail = nil
		if on then
			zf.kills = 0
			zf.shots = 0
			zf.reloads = 0
			zf.searched = 0
			zf.cashLoot = 0
			zf.lootAttempts = 0
		end
		local slotNow = nil
		if STATE.equippedMagInfo then
			local okE, _, sl = pcall(STATE.equippedMagInfo)
			if okE then slotNow = sl end
		end
		zf.seenSlot = tostring(slotNow)
		if not on then zf.status = "idle" end
	end,
	tick = farmTick,
})

combatRight:Dropdown({
	Name = "Farm Weapon", Search = false, Multi = false, Required = true,
	Options = { "Auto Best", "HK416", "M82", "M240", "BADGER", "Current" }, Default = 1,
	Callback = function(v) OPTS.zfarmWeapon = v end,
}, "ZFarmWeapon")
combatRight:Slider({
	Name = "Farm Kill Range", Default = OPTS.zfarmKillRange, Minimum = 15, Maximum = 90,
	DisplayMethod = "Round", Precision = 0, Suffix = " studs",
	Callback = function(v) OPTS.zfarmKillRange = v end,
}, "ZFarmKillRange")
combatRight:Slider({
	Name = "Farm Search Range", Default = OPTS.zfarmSearchRange, Minimum = 60, Maximum = 800,
	DisplayMethod = "Round", Precision = 0, Suffix = " studs",
	Callback = function(v) OPTS.zfarmSearchRange = v end,
}, "ZFarmSearchRange")
combatRight:Slider({
	Name = "Farm Wake Distance", Default = OPTS.zfarmWakeDist, Minimum = 25, Maximum = 130,
	DisplayMethod = "Round", Precision = 0, Suffix = " studs",
	Callback = function(v) OPTS.zfarmWakeDist = v end,
}, "ZFarmWakeDist")
combatRight:Slider({
	Name = "Farm Move Speed", Default = OPTS.zfarmSpeed, Minimum = 12, Maximum = 80,
	DisplayMethod = "Round", Precision = 0, Suffix = " studs/s",
	Callback = function(v) OPTS.zfarmSpeed = v end,
}, "ZFarmSpeed")
combatRight:Toggle({
	Name = "Auto Equip Red Fox Pet", Default = OPTS.zfarmFoxPet,
	Callback = function(v) OPTS.zfarmFoxPet = v end,
}, "ZFarmFoxPet")
combatRight:Toggle({
	Name = "Search Bodies for Cash", Default = OPTS.zfarmLootBodies,
	Callback = function(v) OPTS.zfarmLootBodies = v end,
}, "ZFarmLoot")

STATE.zfarmPocketInfo = farmPocketInfo
STATE.zfarmCfg = farmCfg
STATE.zfarmIsGun = farmIsGun
STATE.zfarmDps = farmDps
STATE.zfarmHotbar = farmHotbarSize
STATE.zfarmLabel = farmWeaponLabel
end)()

;(function() -- PvP combat combos: one-click loadout stacks + sniper->auto Swap Burst (single existing Fire hook)
STATE.pvpComboSpecs = STATE.pvpComboSpecs or {}
STATE.pvpComboState = STATE.pvpComboState or { owners = {}, prev = {} }

local function pvpComboApply(comboId, on)
	local spec = STATE.pvpComboSpecs[comboId]
	local st = STATE.pvpComboState
	local features = STATE.features
	if not spec or not st or not features then return end
	if on then
		if activePanic then return end
		for _, fid in ipairs(spec.features) do
			local feat = features[fid]
			if feat then
				local owners = st.owners[fid]
				if not owners then owners = {}; st.owners[fid] = owners end
				if next(owners) == nil then
					st.prev[fid] = { state = feat.state == true }
				end
				owners[comboId] = true
				if feat.state ~= true then
					feat.state = true
					pcall(syncFeature, feat)
					pcall(function() if feat.toggleObj then feat.toggleObj:UpdateState(true) end end)
					pcall(refreshFeatureDisplay, feat)
				end
			end
		end
	else
		for _, fid in ipairs(spec.features) do
			local owners = st.owners[fid]
			if owners and owners[comboId] then
				owners[comboId] = nil
				if next(owners) == nil then
					st.owners[fid] = nil
					local feat = features[fid]
					local prev = st.prev[fid]
					st.prev[fid] = nil
					if feat and prev and not activePanic then
						feat.state = prev.state == true
						pcall(syncFeature, feat)
						pcall(function() if feat.toggleObj then feat.toggleObj:UpdateState(feat.state) end end)
						pcall(refreshFeatureDisplay, feat)
					end
				end
			end
		end
	end
end
STATE.pvpComboApply = pvpComboApply

makeHeader(combatRight, "pvp combat combos")
makeHint(combatRight, "all pvp combos", "One toggle stacks each combo through the existing Silent Aim / nativeFire pipeline (no extra Fire hooks). Turning a combo off restores whatever you had on before. Swap Burst: visible enemy in your FOV ring -> sniper shot -> quick-swap to your best auto gun -> burst.")

local PVP_COMBO_DEFS = {
	{
		id = "PvP Combo: One-Tap", name = "PvP One-Tap", icon = ICON.aim,
		features = { "Silent Aim", "Fast Bullet / Insta Hit", "No Spread", "No Recoil", "Wallbang / Penetration", "Hitbox Expander (HBE)" },
	},
	{
		id = "PvP Combo: Rage", name = "PvP Rage", icon = ICON.kill,
		features = { "Silent Aim", "Fast Bullet / Insta Hit", "No Spread", "No Recoil", "Wallbang / Penetration",
			"Hitbox Expander (HBE)", "Visualise Hitbox Chams", "Triggerbot", "Rapid Fire", "Semi to Full Auto",
			"Damage Defense", "Backtrack", "Magic Bullet", "Bullet Manipulator" },
	},
	{
		id = "PvP Combo: Legit", name = "PvP Legit", icon = ICON.silent,
		features = { "Silent Aim", "Fast Bullet / Insta Hit", "No Spread", "No Recoil", "Damage Defense" },
	},
	{
		id = "PvP Combo: Defense", name = "PvP Defense", icon = ICON.anti,
		features = { "Damage Defense", "No Recoil", "No Spread", "Anti-Aim", "Anti-Hit / Anti-Backtrack", "Anti-Selection", "Anti-Fling / No Velocity" },
	},
}

for _, def in ipairs(PVP_COMBO_DEFS) do
	STATE.pvpComboSpecs[def.id] = def
	registerFeature(def.id, {
		name = def.name, section = combatRight, icon = def.icon,
		mode = "Toggle",
		apply = function(on) pvpComboApply(def.id, on) end,
	})
end

local sc = STATE.swapCombo or {}
STATE.swapCombo = sc
sc.phase = sc.phase or "idle"
sc.shots = sc.shots or 0
sc.sniperShots = sc.sniperShots or 0
sc.swaps = sc.swaps or 0
sc.bursts = sc.bursts or 0
sc.attempts = sc.attempts or 0

local function swapHotbarWeapons(ctrl)
	local fine = STATE.zfarmPocketInfo
	if type(fine) ~= "function" then return nil end
	local pockets, curSlot = fine(ctrl)
	if not pockets then return nil end
	local hotbar = STATE.zfarmHotbar and STATE.zfarmHotbar() or 5
	local isGun, dps, getCfg = STATE.zfarmIsGun, STATE.zfarmDps, STATE.zfarmCfg
	local bestSlot, bestDps, sniperSlot, sniperDmg = nil, -1, nil, -1
	for i = 1, hotbar do
		local p = pockets[tostring(i)]
		local cfg = type(p) == "table" and p.Kind == "Weapon" and getCfg(p.Id) or nil
		if isGun(cfg) then
			local mag = tonumber(p.Mag) or 0
			local mode = tostring(cfg.Mode or "Auto")
			local dmg = tonumber(cfg.Damage) or 0
			if mag > 0 and mode == "Auto" and cfg.Class ~= "Sniper" and cfg.Class ~= "Shotgun" then
				local d = dps(cfg)
				if d > bestDps then bestDps = d; bestSlot = i end
			end
			if mag > 0 and (cfg.Class == "Sniper" or mode == "Bolt") and dmg >= 55 then
				if dmg > sniperDmg then sniperDmg = dmg; sniperSlot = i end
			end
		end
	end
	return bestSlot, sniperSlot, curSlot
end

local function swapSelect(ctrl, slot, now)
	if not slot or not ctrl or not ctrl.wc or type(ctrl.wc.SelectSlot) ~= "function" then return false end
	local sstr = tostring(slot)
	if sc.lastSwitchSlot == sstr and now - (sc.lastSwitchAt or 0) < 0.9 then return false end
	sc.lastSwitchSlot = sstr
	sc.lastSwitchAt = now
	pcall(function() ctrl.wc:SelectSlot(tonumber(slot)) end)
	sc.swaps = (sc.swaps or 0) + 1
	return true
end

local function swapAimFire(part)
	local cam = getCamera()
	if not cam or not part or not part.Parent then return false end
	local oldCF = cam.CFrame
	-- Aim the look direction from the real shot origin (head in third person) so parallax
	-- between the offset camera and the muzzle never pulls shots off the target.
	local origin = (type(getShotOrigin) == "function" and getShotOrigin()) or oldCF.Position
	local dir = part.Position - origin
	if dir.Magnitude > 0.1 then
		cam.CFrame = CFrame.lookAt(oldCF.Position, oldCF.Position + dir)
	end
	-- No internalFire here: with Silent Aim / Insta Hit combos active the scoped Fire hook
	-- rewrites these shots onto the acquired target; without them nativeFire uses this camera aim.
	local ok = pcall(nativeFire)
	cam.CFrame = oldCF
	sc.shots = (sc.shots or 0) + 1
	return ok
end

local function swapTargetValid(tt)
	if not tt or tt.visible ~= true or not tt.part or not tt.part.Parent then return false end
	local t = tt.target
	if not t or not t.player or not t.char or not t.char.Parent or not t.hum then return false end
	if t.hum.Health <= 0 or not isCombatTarget(t.player, t.char) then return false end
	return true
end

local function swapComboTick(dt, f)
	local now = os.clock()
	if STATE.inSafeZone() then sc.phase = "idle" return end
	local char, hum = getChar(), getHumanoid()
	if not char or not hum or hum.Health <= 0 then sc.phase = "idle" return end
	local ctrl = getReloadController()
	local bestSlot, sniperSlot, curSlot = swapHotbarWeapons(ctrl)
	if not bestSlot then sc.phase = "idle" return end
	local mp = UserInputService:GetMouseLocation()
	local function acquire()
		local tt = STATE.smartSilentTarget(mp)
		if tt and tt.visible == true and swapTargetValid(tt) then return tt end
		return nil
	end
	if sc.phase == "idle" then
		if now < (sc.cooldownUntil or 0) then return end
		local tt = acquire()
		if not tt then return end
		sc.target = tt
		sc.startedAt = now
		sc.attempts = (sc.attempts or 0) + 1
		if sniperSlot and sniperSlot ~= bestSlot then
			if tostring(curSlot) ~= tostring(sniperSlot) then
				swapSelect(ctrl, sniperSlot, now)
				sc.phase = "wait_sniper"
				sc.phaseAt = now
			else
				sc.phase = "sniper"
				sc.phaseAt = now
			end
		else
			if tostring(curSlot) ~= tostring(bestSlot) then
				swapSelect(ctrl, bestSlot, now)
				sc.phase = "wait_auto"
				sc.phaseAt = now
			else
				sc.phase = "burst"
				sc.phaseAt = now + 0.15
				sc.burstShots = 0
				sc.burstUntil = now + 1.6
			end
		end
		return
	elseif sc.phase == "wait_sniper" then
		if tostring(curSlot) == tostring(sniperSlot) then
			sc.phase = "sniper"
			sc.phaseAt = now
		elseif now - (sc.phaseAt or 0) > 0.9 then
			sc.phase = "idle"; sc.cooldownUntil = now + 0.5
			sc.lastSwitchSlot = nil
		end
		return
	elseif sc.phase == "wait_auto" then
		if tostring(curSlot) == tostring(bestSlot) then
			sc.phase = "burst"
			sc.phaseAt = now + 0.32
			sc.burstShots = 0
			sc.burstUntil = now + 1.8
			sc.bursts = (sc.bursts or 0) + 1
		elseif now - (sc.phaseAt or 0) > 0.9 then
			sc.phase = "idle"; sc.cooldownUntil = now + 0.5
			sc.lastSwitchSlot = nil
		end
		return
	elseif sc.phase == "sniper" then
		if now - (sc.phaseAt or 0) < 0.34 then return end
		local tt = sc.target
		if not swapTargetValid(tt) then
			sc.phase = "idle"; sc.cooldownUntil = now + 0.45
			return
		end
		local pockets = STATE.zfarmPocketInfo(ctrl)
		local p = pockets and pockets[tostring(curSlot)]
		if type(p) == "table" and (tonumber(p.Mag) or 0) > 0 then
			local head = tt.target.head or tt.part
			if head and head.Parent then
				swapAimFire(head)
				sc.sniperShots = (sc.sniperShots or 0) + 1
			end
		end
		if tostring(curSlot) ~= tostring(bestSlot) then
			sc.lastSwitchSlot = nil -- allow the immediate swap back to the auto gun
			swapSelect(ctrl, bestSlot, now)
			sc.phase = "wait_auto"
			sc.phaseAt = now
			sc.burstUntil = now + 2.0
		else
			sc.phase = "burst"
			sc.phaseAt = now + 0.18
			sc.burstShots = 0
			sc.burstUntil = now + 1.8
			sc.bursts = (sc.bursts or 0) + 1
		end
		return
	elseif sc.phase == "burst" then
		if now < (sc.phaseAt or 0) then return end
		local tt = sc.target
		if now > (sc.burstUntil or 0) or not swapTargetValid(tt) then
			sc.phase = "idle"; sc.cooldownUntil = now + 0.55
			return
		end
		local fireInfo = GAME_HOOKS.getWeaponFireInfo()
		local interval = math.clamp(tonumber(fireInfo.interval) or 0.08, 0.055, 0.5)
		if now - (sc.lastShotAt or 0) < interval then return end
		local pockets = STATE.zfarmPocketInfo(ctrl)
		local p = pockets and pockets[tostring(curSlot)]
		if type(p) ~= "table" or (tonumber(p.Mag) or 0) <= 0 then
			pcall(function() if ctrl.wc and type(ctrl.wc.Reload) == "function" then ctrl.wc:Reload() end end)
			sc.phase = "idle"; sc.cooldownUntil = now + 0.8
			return
		end
		sc.lastShotAt = now
		sc.burstShots = (sc.burstShots or 0) + 1
		swapAimFire(tt.part)
		return
	end
end

registerFeature("PvP Combo: Swap Burst", {
	name = "PvP Swap Burst", section = combatRight, icon = ICON.speed,
	mode = "Toggle",
	apply = function(on)
		sc.phase = "idle"
		sc.cooldownUntil = 0
		sc.target = nil
		sc.lastSwitchSlot = nil
	end,
	tick = swapComboTick,
})
end)()

end

do
-- =========================
-- MOVEMENT TAB
-- =========================
local moveLeft = makeSection("Movement", "Left")
local moveRight = makeSection("Movement", "Right")

makeHeader(moveLeft, "speed & flight")
makeHint(moveLeft, "hint", "Universal movement + ROB RUNNER speed overrides. Right-click toggles for mode / bind.")

registerFeature("Speed Hack", {
	name = "Speed Hack", section = moveLeft, icon = ICON.speed,
	mode = "Toggle",
	apply = function(on)
		local h = getHumanoid()
		if not h then return end
		if on then
			if STATE.featureSaved.WalkSpeed == nil then STATE.featureSaved.WalkSpeed = h.WalkSpeed end
			pcall(function() h.WalkSpeed = OPTS.speedValue end)
		else
			pcall(function() h.WalkSpeed = STATE.featureSaved.WalkSpeed or 16 end)
		end
	end,
	tick = function(dt, f)
		local h = getHumanoid()
		if h and h.WalkSpeed ~= OPTS.speedValue then
			pcall(function() h.WalkSpeed = OPTS.speedValue end)
		end
	end,
})

moveLeft:Slider({
	Name = "WalkSpeed", Default = OPTS.speedValue, Minimum = 16, Maximum = 120,
	DisplayMethod = "Round", Precision = 0,
	Callback = function(v) OPTS.speedValue = v end,
}, "WalkSpeed")

registerFeature("CFrame Speed", {
	name = "CFrame Speed", section = moveLeft, icon = ICON.fast or ICON.speed,
	mode = "Toggle",
	tick = function(dt, f)
		local c, h, root = getChar(), getHumanoid(), getRoot()
		if not c or not h or not root then return end
		local dir = h.MoveDirection
		if dir.Magnitude > 0.1 then
			local extra = math.max(0, OPTS.speedValue - (STATE.featureSaved.WalkSpeed or 16))
			pcall(function() root.CFrame = root.CFrame + dir.Unit * extra * dt * 0.65 end)
		end
	end,
})

registerFeature("Fly", {
	name = "Fly", section = moveLeft, icon = ICON.fly,
	mode = "Toggle",
	apply = function(on)
		local c, root = getChar(), getRoot()
		if not c then return end
		if on then
			if root then
				flyBodyGyro = Instance.new("BodyGyro")
				flyBodyGyro.Name = "SoyHubFlyGyro"
				flyBodyGyro.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
				flyBodyGyro.P = 3000
				flyBodyGyro.D = 200
				flyBodyGyro.CFrame = root.CFrame
				flyBodyGyro.Parent = root
				flyBodyVel = Instance.new("BodyVelocity")
				flyBodyVel.Name = "SoyHubFlyVel"
				flyBodyVel.MaxForce = Vector3.new(9e9, 9e9, 9e9)
				flyBodyVel.Velocity = Vector3.zero
				flyBodyVel.Parent = root
				table.insert(STATE.featureDrawings, flyBodyGyro)
				table.insert(STATE.featureDrawings, flyBodyVel)
			end
		else
			if flyBodyVel then pcall(function() flyBodyVel:Destroy() end) flyBodyVel = nil end
			if flyBodyGyro then pcall(function() flyBodyGyro:Destroy() end) flyBodyGyro = nil end
		end
	end,
	tick = function(dt, f)
		local c, root = getCamera(), getRoot()
		if not c or not root then return end
		if flyBodyGyro then flyBodyGyro.CFrame = c.CFrame end
		local dir = Vector3.zero
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += c.CFrame.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= c.CFrame.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= c.CFrame.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += c.CFrame.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.new(0, 1, 0) end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then dir -= Vector3.new(0, 1, 0) end
		if flyBodyVel then flyBodyVel.Velocity = dir.Magnitude > 0 and dir.Unit * OPTS.flySpeed or Vector3.zero end
	end,
})

moveLeft:Slider({
	Name = "Fly Speed", Default = OPTS.flySpeed, Minimum = 20, Maximum = 150,
	DisplayMethod = "Round", Precision = 0,
	Callback = function(v) OPTS.flySpeed = v end,
}, "FlySpeed")

registerFeature("Vehicle Fly", {
	name = "Vehicle Fly", section = moveLeft, icon = ICON.vehicle,
	mode = "Toggle",
	apply = function(on)
		if vehBodyVel then pcall(function() vehBodyVel:Destroy() end) vehBodyVel = nil end
		if vehBodyGyro then pcall(function() vehBodyGyro:Destroy() end) vehBodyGyro = nil end
		if not on then return end
		local _, seat = getCurrentSeat()
		if not seat then return end
		vehBodyGyro = Instance.new("BodyGyro")
		vehBodyGyro.Name = "SoyHubVehicleGyro"
		vehBodyGyro.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
		vehBodyGyro.P = 2500
		vehBodyGyro.CFrame = seat.CFrame
		vehBodyGyro.Parent = seat
		vehBodyVel = Instance.new("BodyVelocity")
		vehBodyVel.Name = "SoyHubVehicleVel"
		vehBodyVel.MaxForce = Vector3.new(9e9, 9e9, 9e9)
		vehBodyVel.Velocity = Vector3.zero
		vehBodyVel.Parent = seat
		table.insert(STATE.featureDrawings, vehBodyGyro)
		table.insert(STATE.featureDrawings, vehBodyVel)
	end,
	tick = function(dt, f)
		local c, seat = getCamera(), select(2, getCurrentSeat())
		if not seat then return end
		if not vehBodyVel or vehBodyVel.Parent ~= seat then
			f.cfg.apply(true, f)
			_, seat = getCurrentSeat()
		end
		if not seat or not vehBodyVel then return end
		vehBodyGyro.CFrame = c and c.CFrame or seat.CFrame
		local dir = Vector3.zero
		if c then
			if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += c.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= c.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= c.CFrame.RightVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += c.CFrame.RightVector end
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.new(0, 1, 0) end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then dir -= Vector3.new(0, 1, 0) end
		vehBodyVel.Velocity = dir.Magnitude > 0 and dir.Unit * OPTS.vehicleFlySpeed or Vector3.zero
	end,
})

moveLeft:Slider({
	Name = "Veh Fly Speed", Default = OPTS.vehicleFlySpeed, Minimum = 20, Maximum = 200,
	DisplayMethod = "Round", Precision = 0,
	Callback = function(v) OPTS.vehicleFlySpeed = v end,
}, "VehicleFlySpeed")

registerFeature("Super Slide", {
	name = "Super Slide", section = moveLeft, icon = ICON.speed,
	mode = "Toggle", noBind = true,
	apply = function(on)
		if not on then
			local st = STATE.superSlide
			if st and st.active then
				local hum = getHumanoid()
				if hum then
					if st.baseHip then pcall(function() hum.HipHeight = st.baseHip end) end
					if st.baseWalk then pcall(function() hum.WalkSpeed = st.baseWalk end) end
				end
				local char = getChar()
				if char then pcall(function() char:SetAttribute("Sliding", false) end) end
				pcall(function() if GAME_HOOKS.clientStore then GAME_HOOKS.clientStore.Set("Sliding", false) end end)
			end
			STATE.superSlide = nil
		end
	end,
	tick = function(dt, f)
		local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
			or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
		local slideKey = UserInputService:IsKeyDown(Enum.KeyCode.C)
			or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
		if not shift or not slideKey then
			if STATE.superSlide and STATE.superSlide.active then f.cfg.apply(false, f) end
			return
		end
		local c, root, hum, char = getCamera(), getRoot(), getHumanoid(), getChar()
		if not c or not root or not hum or not char then return end
		local dir = Vector3.new(hum.MoveDirection.X, 0, hum.MoveDirection.Z)
		if dir.Magnitude < 0.25 then
			dir = Vector3.zero
			if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += c.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= c.CFrame.LookVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= c.CFrame.RightVector end
			if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += c.CFrame.RightVector end
			dir = Vector3.new(dir.X, 0, dir.Z)
		end
		if dir.Magnitude < 0.1 then dir = Vector3.new(c.CFrame.LookVector.X, 0, c.CFrame.LookVector.Z) end
		dir = dir.Unit
		local st = STATE.superSlide
		if not st then st = { active = false, lastFire = 0, baseHip = hum.HipHeight, baseWalk = hum.WalkSpeed }; STATE.superSlide = st end
		local api = GAME_HOOKS.getMovementApi()
		pcall(function() if api and api.Refill then api.Refill() end end)
		if not st.active then
			st.active = true
			st.baseHip = hum.HipHeight
			st.baseWalk = hum.WalkSpeed
			local mv = GAME_HOOKS.gameConfig and GAME_HOOKS.gameConfig.Movement
			pcall(function() hum.HipHeight = st.baseHip - (mv and mv.SlideHipDrop or 1.4) end)
			pcall(function() if GAME_HOOKS.clientStore then GAME_HOOKS.clientStore.Set("Sliding", true) end end)
			pcall(function() char:SetAttribute("Sliding", true) end)
		end
		local speed = OPTS.superSlideSpeed or 55
		pcall(function()
			hum.WalkSpeed = speed
			hum:Move(dir, false)
			local vel = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = dir * speed + Vector3.new(0, vel.Y, 0)
		end)
		local now = os.clock()
		if now - st.lastFire > 0.4 then
			st.lastFire = now
			pcall(function() if GAME_HOOKS.motionRemote then GAME_HOOKS.motionRemote:FireServer("Slide") end end)
		end
	end,
})

moveLeft:Slider({
	Name = "Slide Speed", Default = OPTS.superSlideSpeed, Minimum = 30, Maximum = 120,
	DisplayMethod = "Round", Precision = 0,
	Callback = function(v) OPTS.superSlideSpeed = v end,
}, "SuperSlideSpeed")

registerFeature("Infinite Stamina", {
	name = "Inf. Stamina", section = moveLeft, icon = ICON.stamina,
	mode = "Toggle",
	tick = function(dt, f)
		local lp = LocalPlayer
		if not lp then return end
		for _, attr in ipairs({ "Stamina", "stamina", "Energy", "Sprint" }) do
			local v = lp:GetAttribute(attr)
			if type(v) == "number" and v < 100 then pcall(function() lp:SetAttribute(attr, 100) end) end
		end
		if GAME_HOOKS.staminaTarget then pcall(GAME_HOOKS.staminaTarget, true) end
	end,
})

registerFeature("Auto Sprint", {
	name = "Auto Sprint", section = moveLeft, icon = ICON.wind or ICON.speed,
	mode = "Toggle",
	tick = function(dt, f)
		local h = getHumanoid()
		if not h or h.MoveDirection.Magnitude < 0.1 then return end
		if h:GetState() ~= Enum.HumanoidStateType.Running then return end
		pcall(function() h.WalkSpeed = math.max(h.WalkSpeed, OPTS.speedValue) end)
	end,
})

registerFeature("Noclip", {
	name = "Noclip", section = moveLeft, icon = ICON.ghost,
	mode = "Toggle",
	apply = function(on)
		if not on then
			for k, rec in pairs(STATE.featureSaved) do
				if string.find(k, "|CanCollide$", 1, false) then
					local obj = Workspace:FindFirstChild(string.sub(k, 1, #k - 11), true)
					if obj then pcall(function() obj.CanCollide = rec end) end
				end
			end
		end
	end,
	tick = function(dt, f)
		local c = getChar()
		if not c then return end
		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") and p.CanCollide then
				saveOriginal(p, "CanCollide")
				pcall(function() p.CanCollide = false end)
			end
		end
	end,
})

makeHeader(moveRight, "jumping & teleport")

-- Hold Space for smooth infinite lift. Never inject JumpRequest / ChangeState or
-- zero the game's jump cooldown on the ground: that spammed non-stop jumps and
-- ground-check physics every frame (the cause of the lag + bouncing).
-- A Line-mode LinearVelocity enforces vertical lift only, so horizontal WASD
-- movement stays natural, pushback can't cancel the climb, and releasing Space
-- disables the constraint completely (zero idle work, zero bouncing).
local infJumpAtt, infJumpLV
local function clearInfJumpConstraint()
	if infJumpLV then pcall(function() infJumpLV:Destroy() end); infJumpLV = nil end
	if infJumpAtt then pcall(function() infJumpAtt:Destroy() end); infJumpAtt = nil end
end
registerCleanup(clearInfJumpConstraint)
registerFeature("Infinite Jump", {
	name = "Inf. Jump", section = moveRight, icon = ICON.jump,
	mode = "Toggle",
	apply = function(on)
		if not on then clearInfJumpConstraint() end
	end,
	tick = function(dt, f)
		local holding = UserInputService:IsKeyDown(Enum.KeyCode.Space)
		if not holding then
			if infJumpLV then pcall(function() infJumpLV.Enabled = false end) end
			return
		end
		local root = getRoot()
		if not root then return end
		if not infJumpAtt or infJumpAtt.Parent ~= root or not infJumpLV or infJumpLV.Parent ~= root then
			clearInfJumpConstraint()
			infJumpAtt = Instance.new("Attachment")
			infJumpAtt.Name = "SoyInfJumpAtt"
			infJumpAtt.Parent = root
			infJumpLV = Instance.new("LinearVelocity")
			infJumpLV.Name = "SoyInfJumpLV"
			infJumpLV.Attachment0 = infJumpAtt
			infJumpLV.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
			infJumpLV.LineDirection = Vector3.new(0, 1, 0)
			infJumpLV.LineVelocity = 34
			infJumpLV.MaxForce = 100000
			infJumpLV.Enabled = false
			infJumpLV.Parent = root
		end
		pcall(function() infJumpLV.Enabled = true end)
	end,
})

registerFeature("High Jump", {
	name = "High Jump", section = moveRight, icon = ICON.jump,
	mode = "Toggle",
	apply = function(on)
		local h = getHumanoid()
		if not h then return end
		if on then
			if STATE.featureSaved.JumpPower == nil then STATE.featureSaved.JumpPower = h.JumpPower end
			pcall(function() h.UseJumpPower = true; h.JumpPower = OPTS.jumpPower end)
		else
			pcall(function() h.JumpPower = STATE.featureSaved.JumpPower or 50 end)
		end
	end,
	tick = function(dt, f)
		local h = getHumanoid()
		if h and h.JumpPower ~= OPTS.jumpPower then
			pcall(function() h.JumpPower = OPTS.jumpPower end)
		end
	end,
})

moveRight:Slider({
	Name = "Jump Power", Default = OPTS.jumpPower, Minimum = 50, Maximum = 200,
	DisplayMethod = "Round", Precision = 0,
	Callback = function(v) OPTS.jumpPower = v end,
}, "JumpPower")

registerFeature("Bunny Hop", {
	name = "Bunny Hop", section = moveRight, icon = ICON.speed,
	mode = "Toggle",
	tick = function(dt, f)
		local h = getHumanoid()
		if h and h:GetState() == Enum.HumanoidStateType.Landed and h.MoveDirection.Magnitude > 0.1 then
			pcall(function() h:ChangeState(Enum.HumanoidStateType.Jumping) end)
		end
	end,
})

registerFeature("Click TP (Ctrl + Click)", {
	name = "Click TP", section = moveRight, icon = ICON.tp,
	mode = "Toggle",
	tick = function(dt, f)
		local now = os.clock()
		if now - lastClickTp < 0.25 then return end
		if not UserInputService:IsKeyDown(OPTS.clickTpKey) then return end
		if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return end
		local c, root = getCamera(), getRoot()
		if not c or not root then return end
		local mp = UserInputService:GetMouseLocation()
		local ray = c:ViewportPointToRay(mp.X, mp.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = getChar() and { getChar() } or {}
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 500, params)
		if hit then
			lastClickTp = now
			pcall(function() root.CFrame = CFrame.new(hit.Position + Vector3.new(0, 3, 0)) end)
		end
	end,
})

local playerNames = {}
local function refreshPlayerNames()
	playerNames = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer then table.insert(playerNames, p.Name) end
	end
	if #playerNames == 0 then playerNames = { "none" } end
end
refreshPlayerNames()
moveRight:Dropdown({
	Name = "TP Player", Search = true, Multi = false, Required = true,
	Options = playerNames, Default = 1,
	Callback = function(v) OPTS.tpTarget = v end,
}, "TpPlayerSelect")
registerCleanup(Players.PlayerAdded:Connect(refreshPlayerNames))
registerCleanup(Players.PlayerRemoving:Connect(refreshPlayerNames))
registerCleanup(UserInputService.InputBegan:Connect(function(input, gpe)
	if gpe or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	local selected = OPTS.tpTarget or playerNames[1]
	local plr = Players:FindFirstChild(selected)
	if not plr or not plr.Character then return end
	local root, tRoot = getRoot(), plr.Character:FindFirstChild("HumanoidRootPart")
	if not root or not tRoot then return end
	if input.KeyCode == Enum.KeyCode.Z then
		pcall(function() root.CFrame = tRoot.CFrame * CFrame.new(0, 0, -4) end)
	elseif input.KeyCode == Enum.KeyCode.X then
		pcall(function() root.CFrame = tRoot.CFrame + Vector3.new(0, 8, 0) end)
	end
end))
moveRight:SubLabel({ Text = "Z = behind selected player | X = above" })

registerFeature("Anti-Ragdoll / No Fall Damage", {
	name = "Anti-Ragdoll", section = moveRight, icon = ICON.anti,
	mode = "Toggle",
	apply = function(on)
		local h = getHumanoid()
		if not h then return end
		pcall(function()
			h:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, not on)
			h:SetStateEnabled(Enum.HumanoidStateType.FallingDown, not on)
			if on then h.PlatformStand = false end
		end)
	end,
	tick = function(dt, f)
		local h = getHumanoid()
		if h and h.PlatformStand then pcall(function() h.PlatformStand = false end) end
	end,
})

makeHeader(moveRight, "locations")
do
	function teleportTo(pos)
		local root = getRoot()
		if root then pcall(function() root.CFrame = CFrame.new(pos + Vector3.new(0, 4, 0)) end) end
	end
	for _, loc in ipairs(GAME_HOOKS.locations) do
		moveRight:Button({
			Name = "TP: " .. loc.Name,
			Callback = function() teleportTo(loc.Pos) end,
		}, "Tp_" .. loc.Name:gsub("%W", "_"))
	end
end

end

do
-- =========================
-- VISUAL TAB (custom ESP, chams & unique visuals)
-- =========================
local visualLeft = makeSection("Visual", "Left")
local visualRight = makeSection("Visual", "Right")
noBindSections[visualLeft] = true
noBindSections[visualRight] = true

makeHeader(visualLeft, "player esp")
makeHint(visualLeft, "visuals", "ESP + visible/hidden colors. Only Visible is in Combat/Aim and applies to aim + silent aim.")

chamsHighlights = {}
function clearEsp()
	hideDrawGroup("ESP")
	hideDrawGroup("LOOT")
	hideDrawGroup("CROSS")
	hideDrawGroup("ZESP")
	for _, h in pairs(chamsHighlights) do pcall(function() h:Destroy() end) end
	table.clear(chamsHighlights)
	for _, h in ipairs(STATE.featureDrawings) do
		if typeof(h) == "Instance" and h:IsA("Highlight") then pcall(function() h:Destroy() end) end
	end
end

function setDraw(d, props)
	if not d then return end
	for k, v in pairs(props) do
		pcall(function() d[k] = v end)
	end
	d.Visible = true
end

-- Cache of each character's visible body parts (used for wardrobe-aware ESP
-- bounds). Scanning char:GetDescendants() every frame for every player was the
-- single heaviest ESP cost; membership rarely changes, positions stay live.
STATE.espBodyCache = STATE.espBodyCache or setmetatable({}, { __mode = "k" })
local function espBodyParts(char, rootPos)
	local now = os.clock()
	local entry = STATE.espBodyCache[char]
	if entry and now - entry.t < 1.0 then return entry.parts end
	local parts = {}
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") and part.Transparency < 0.9 and not GEAR_EXCLUDE[part.Name] then
			if (part.Position - rootPos).Magnitude <= 5.5 then
				parts[#parts + 1] = part
			end
		end
	end
	STATE.espBodyCache[char] = { parts = parts, t = now }
	return parts
end

function updateEsp()
	local now = os.clock()
	if now - espLast < 0.028 then return end
	espLast = now
	local c = getCamera()
	if not c then return end
	local pal = getVisualPalette()
	local font = getVisualFont(appearance.espFont)
	local boxStyle = OPTS.espBoxStyle
	local nameStyle = OPTS.espNameStyle
	local skelStyle = OPTS.espSkeletonStyle
	local boxCol = OPTS.espBoxColor or pal.box
	local nameCol = OPTS.espNameColor or pal.text
	local skelCol = OPTS.espSkeletonColor or pal.box
	local tracerCol = OPTS.espTracerColor or pal.box
	local distCol = OPTS.espDistanceColor or pal.dim
	local headDotCol = OPTS.espHeadDotColor or pal.box
	local used = {}
	local idx = 0
	local vpSize = c.ViewportSize

	for _, t in ipairs(getTargetChars(false)) do
		local root, head = t.root, t.head
		if root and head then
			local dist = (root.Position - c.CFrame.Position).Magnitude
			if dist <= OPTS.espMaxDist then
				local headP = head.Position + Vector3.new(0, 0.35, 0)
				local feetP = root.Position - Vector3.new(0, 2.6, 0)
				local topVp, inTop = c:WorldToViewportPoint(headP)
				local botVp, inBot = c:WorldToViewportPoint(feetP)
				if inTop and inBot and topVp.Z > 0 and botVp.Z > 0 then
					idx += 1
					-- Wardrobe-aware bounds: core body + nearby outfit meshes only, so
					-- held guns/cargo never blow the box up into a huge splotch.
					local minX, minY = math.min(topVp.X, botVp.X) - 6, math.min(topVp.Y, botVp.Y) - 5
					local maxX, maxY = math.max(topVp.X, botVp.X) + 6, math.max(topVp.Y, botVp.Y) + 5
					local rootPos = root.Position
					for _, part in ipairs(espBodyParts(t.char, rootPos)) do
						local vp, onScreen = c:WorldToViewportPoint(part.Position)
						if onScreen and vp.Z > 0 then
							local partDist = math.max(1, (c.CFrame.Position - part.Position).Magnitude)
							local pad = math.clamp(part.Size.Magnitude * 40 / partDist, 1, 8)
							if vp.X - pad < minX then minX = vp.X - pad end
							if vp.X + pad > maxX then maxX = vp.X + pad end
							if vp.Y - pad < minY then minY = vp.Y - pad end
							if vp.Y + pad > maxY then maxY = vp.Y + pad end
						end
					end
					local h = math.clamp(maxY - minY, 24, 420)
					local w = math.clamp(maxX - minX, 12, 160)
					local cx = (minX + maxX) * 0.5
					local cy = (minY + maxY) * 0.5
					local x0, x1 = cx - w * 0.5, cx + w * 0.5
					local y0, y1 = cy - h * 0.5, cy + h * 0.5
					local hpRatio = math.clamp(t.hum.Health / math.max(1, t.hum.MaxHealth), 0, 1)
					local maxDist = math.max(1, (c.CFrame.Position - headP).Magnitude)
					local hpCol = Color3.fromRGB(255, 80, 90):Lerp(Color3.fromRGB(90, 255, 150), hpRatio)
					local visible = raycastVisible(c.CFrame.Position, (head or root).Position, t.char)
					local boxColNow = visible and (OPTS.espBoxColorVisible or boxCol) or (OPTS.espBoxColorHidden or boxCol)
					local nameColNow = visible and (OPTS.espNameColorVisible or nameCol) or (OPTS.espNameColorHidden or nameCol)
					local skelColNow = visible and (OPTS.espSkeletonColorVisible or skelCol) or (OPTS.espSkeletonColorHidden or skelCol)
					local tracerColNow = visible and (OPTS.espTracerColorVisible or tracerCol) or (OPTS.espTracerColorHidden or tracerCol)
					local distColNow = visible and (OPTS.espDistanceColorVisible or distCol) or (OPTS.espDistanceColorHidden or distCol)
					local headDotColNow = visible and (OPTS.espHeadDotColorVisible or headDotCol) or (OPTS.espHeadDotColorHidden or headDotCol)

					-- BOX STYLES (respect visible / hidden colors; crisp, never splotchy)
					local key = "u" .. tostring(t.player.UserId) .. "_"
										-- Every ESP element is fully opaque: visible vs hidden is shown by
					-- colour only (no washed-out see-through lines/text).
					local boxTrans = 0
					local boxThick = math.max(1, math.min(2, pal.thickness or 1))
					if boxStyle == "Corner" then
						local g = math.clamp(math.min(w, h) * 0.22, 5, 14)
						local segs = {
							{ Vector2.new(x0, y0 + g), Vector2.new(x0, y0), Vector2.new(x0 + g, y0) },
							{ Vector2.new(x1 - g, y0), Vector2.new(x1, y0), Vector2.new(x1, y0 + g) },
							{ Vector2.new(x0, y1 - g), Vector2.new(x0, y1), Vector2.new(x0 + g, y1) },
							{ Vector2.new(x1 - g, y1), Vector2.new(x1, y1), Vector2.new(x1, y1 - g) },
						}
						for si, pts in ipairs(segs) do
							for pi = 1, 2 do
								local k = key .. "c" .. si .. pi
								setDraw(getDraw("ESP", k, "Line"), {
									From = pts[pi], To = pts[pi + 1], Color = boxColNow,
									Thickness = boxThick, Transparency = boxTrans,
								})
								used[k] = true
							end
						end
					elseif boxStyle == "Full" or boxStyle == "Double" then
						local k = key .. "box"
						setDraw(getDraw("ESP", k, "Square"), {
							Position = Vector2.new(x0, y0), Size = Vector2.new(w, h),
							Color = boxColNow, Thickness = boxThick, Filled = false, Transparency = boxTrans,
						})
						used[k] = true
						if boxStyle == "Double" then
							local k2 = key .. "box2"
							setDraw(getDraw("ESP", k2, "Square"), {
								Position = Vector2.new(x0 + 2, y0 + 2), Size = Vector2.new(math.max(2, w - 4), math.max(2, h - 4)),
								Color = boxColNow:Lerp(Color3.new(1, 1, 1), 0.35), Thickness = 1, Filled = false, Transparency = 0,
							})
							used[k2] = true
						end
					elseif boxStyle == "Minimal" then
						for _, bar in ipairs({ { Vector2.new(x0, y0), Vector2.new(x1, y0) }, { Vector2.new(x0, y1), Vector2.new(x1, y1) } }) do
							local k = key .. "m" .. tostring(bar[1].Y)
							setDraw(getDraw("ESP", k, "Line"), {
								From = bar[1], To = bar[2], Color = boxColNow,
								Thickness = boxThick, Transparency = boxTrans,
							})
							used[k] = true
						end
					end

					-- HEALTH BAR (outside box, clean gap)
					if OPTS.espHealthBar then
						local kTrack = key .. "hptrack"
						local kFill = key .. "hpfill"
						setDraw(getDraw("ESP", kTrack, "Square"), {
							Position = Vector2.new(x0 - 8, y0), Size = Vector2.new(3, h),
							Color = Color3.fromRGB(10, 12, 16), Filled = true, Thickness = 1, Transparency = 0,
						})
						setDraw(getDraw("ESP", kFill, "Square"), {
							Position = Vector2.new(x0 - 8, y0 + h * (1 - hpRatio)), Size = Vector2.new(3, math.max(1, h * hpRatio)),
							Color = hpCol, Filled = true, Thickness = 1, Transparency = 0,
						})
						used[kTrack] = true
						used[kFill] = true
					end

					-- NAME ESP (DisplayName) + USERNAME ESP (@Name), stacked cleanly above the box
					local labelY = y0 - 14
					local displayName = t.player.DisplayName or t.player.Name
					if OPTS.espName ~= false and nameStyle ~= "None" then
						local k = key .. "name"
						local label
						if nameStyle == "Clean" then
							label = displayName .. "  " .. math.floor(t.hum.Health)
						elseif nameStyle == "Tagged" then
							local myTeam = LocalPlayer and LocalPlayer:GetAttribute("Team") or "P"
							local tag = myTeam == "Criminals" and "CRM" or (myTeam == "Police" and "POL" or "ENEMY")
							label = "[" .. tag .. "] " .. displayName
						elseif nameStyle == "Detailed" then
							label = displayName .. " | " .. math.floor(t.hum.Health) .. "hp | " .. math.floor(dist) .. "m"
						else
							label = displayName
						end
						setDraw(getDraw("ESP", k, "Text"), {
							Text = label, Position = Vector2.new(cx, labelY),
							Color = nameColNow, Size = 13, Font = font, Outline = true, OutlineColor = Color3.new(0, 0, 0),
							Center = true, Transparency = 0,
						})
						used[k] = true
						labelY -= 14
					end
					if OPTS.espUsername ~= false then
						local ku = key .. "username"
						setDraw(getDraw("ESP", ku, "Text"), {
							Text = "@" .. tostring(t.player.Name), Position = Vector2.new(cx, labelY),
							Color = nameColNow, Size = 11, Font = font, Outline = true, OutlineColor = Color3.new(0, 0, 0),
							Center = true, Transparency = 0,
						})
						used[ku] = true
						labelY -= 13
					end

					-- EQUIPPED WEAPON (crisp accented tag above name)
					if OPTS.espWeapon and nameStyle ~= "None" then
						local wname = getEquippedWeaponName(t.player)
						if wname then
							local k = key .. "weapon"
							setDraw(getDraw("ESP", k, "Text"), {
								Text = "[" .. wname .. "]", Position = Vector2.new(cx, labelY),
								Color = appearance.accent or boxColNow, Size = 10, Font = font,
								Outline = true, OutlineColor = Color3.new(0, 0, 0),
								Center = true, Transparency = 0,
							})
							used[k] = true
							labelY -= 12
						end
					end

					-- CARRIED LOOT (cargo box / small safe / big safe in hands)
					local carried = OPTS.espCarried ~= false and getCarriedLabel(t.char) or nil
					if carried then
						local kc = key .. "carried"
						setDraw(getDraw("ESP", kc, "Text"), {
							Text = "[" .. carried .. "]", Position = Vector2.new(cx, labelY),
							Color = CARGO_COLORS[carried] or Color3.fromRGB(255, 200, 100),
							Size = 11, Font = font, Outline = true, OutlineColor = Color3.new(0, 0, 0),
							Center = true, Transparency = 0,
						})
						used[kc] = true
					end

					-- DISTANCE (below box)
					if OPTS.espDistance and nameStyle ~= "Detailed" then
						local k = key .. "dist"
						setDraw(getDraw("ESP", k, "Text"), {
							Text = math.floor(dist) .. "m", Position = Vector2.new(cx, y1 + 5),
							Color = distColNow or pal.dim or pal.box, Size = 10, Font = font, Outline = true,
							OutlineColor = Color3.new(0, 0, 0), Center = true, Transparency = 0,
						})
						used[k] = true
					end

					-- HEAD DOT
					if OPTS.espHeadDot then
						local k = key .. "head"
						setDraw(getDraw("ESP", k, "Circle"), {
							Position = Vector2.new(topVp.X, topVp.Y), Radius = 2.5,
							Color = headDotColNow or pal.text, Thickness = 1.5, Filled = true,
							Transparency = 0,
						})
						used[k] = true
					end

					-- TRACERS
					if OPTS.espTracers then
						local k = key .. "tracer"
						setDraw(getDraw("ESP", k, "Line"), {
							From = Vector2.new(vpSize.X * 0.5, vpSize.Y), To = Vector2.new(cx, y1),
							Color = tracerColNow or pal.box,
							Thickness = 1, Transparency = 0,
						})
						used[k] = true
					end

					-- SKELETON STYLES
					if skelStyle ~= "None" then
						local joints
						local function jp(name)
							local p = t.char:FindFirstChild(name)
							if not p or not p:IsA("BasePart") then return nil end
							local v, ok = c:WorldToViewportPoint(p.Position)
							return ok and v.Z > 0 and Vector2.new(v.X, v.Y) or nil
						end
						if t.char:FindFirstChild("UpperTorso") then
							joints = {
								{ "Head", "Neck" }, { "Neck", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
								{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
								{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
								{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
								{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
							}
							-- R15 Neck is a Motor6D; use head position directly
						else
							joints = {
								{ "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
								{ "Torso", "Left Leg" }, { "Torso", "Right Leg" },
							}
						end
						local limit = (skelStyle == "Spine") and 3 or #joints
						local boneIdx = 0
						for bi = 1, limit do
							local aName, bName = joints[bi][1], joints[bi][2]
							local pA = aName == "Neck" and Vector2.new(topVp.X, topVp.Y + 6) or jp(aName)
							local pB = bName == "Neck" and Vector2.new(topVp.X, topVp.Y + 6) or jp(bName)
							if pA and pB then
								boneIdx += 1
								local k = key .. "s" .. boneIdx
								setDraw(getDraw("ESP", k, "Line"), {
									From = pA, To = pB, Color = skelColNow or pal.box,
									Thickness = 1, Transparency = 0,
								})
								used[k] = true
							end
						end
					end
				elseif OPTS.espOffscreen then
					-- clean edge indicator for targets behind/off-screen
					idx += 1
					local k = key .. "off"
					local dir = (root.Position - c.CFrame.Position)
					local look = c.CFrame.LookVector
					local right = c.CFrame.RightVector
					local sx = dir:Dot(right)
					local sy = -dir:Dot(c.CFrame.UpVector)
					local ang = math.atan2(sy, sx)
					local ex = math.clamp(vpSize.X * 0.5 + math.cos(ang) * (vpSize.X * 0.44), 24, vpSize.X - 24)
					local ey = math.clamp(vpSize.Y * 0.5 + math.sin(ang) * (vpSize.Y * 0.44), 24, vpSize.Y - 24)
					local arrow = dir:Dot(look) < 0 and "<" or ">"
					setDraw(getDraw("ESP", k, "Text"), {
						Text = arrow, Position = Vector2.new(ex, ey), Color = pal.box,
						Size = 13, Font = font, Outline = true, OutlineColor = Color3.new(0, 0, 0),
						Center = true, Transparency = 0,
					})
					used[k] = true
				end
			end
		end
	end

	for key, d in pairs(drawPool()["ESP"] or {}) do
		if not used[key] then pcall(function() d.Visible = false end) end
	end
end

local chamsPalette = {
	Solid = function(t, i)
		return appearance.accent or Color3.fromRGB(92, 255, 138), Color3.fromRGB(235, 255, 240)
	end,
	Galaxy = function(t, i)
		local p = t * 0.55 + i * 0.6
		return Color3.fromHSV((0.72 + math.sin(p) * 0.10) % 1, 0.72, 0.48 + math.sin(p * 1.6) * 0.12),
			Color3.fromHSV((0.52 + math.cos(p * 0.9) * 0.14) % 1, 0.85, 0.9)
	end,
	Rainbow = function(t, i)
		return Color3.fromHSV((t * 0.25 + i * 0.14) % 1, 0.75, 0.55), Color3.fromHSV((t * 0.25 + i * 0.14 + 0.12) % 1, 0.9, 0.95)
	end,
	Neon = function(t, i)
		return Color3.fromRGB(12, 18, 30), Color3.fromHSV((t * 0.18 + i * 0.08) % 1, 0.85, 1)
	end,
	Ghost = function(t, i)
		return Color3.fromRGB(220, 232, 255), Color3.fromRGB(255, 255, 255)
	end,
	Fresnel = function(t, i)
		return Color3.fromRGB(24, 30, 40), appearance.accent or Color3.fromRGB(120, 220, 255)
	end,
	["X-Ray"] = function(t, i)
		return Color3.fromRGB(90, 255, 150), Color3.fromRGB(200, 255, 220)
	end,
	Health = function(t, i, ratio)
		return Color3.fromRGB(255, 70, 90):Lerp(Color3.fromRGB(80, 255, 140), ratio or 1), Color3.fromRGB(235, 245, 255)
	end,
	Plasma = function(t, i)
		return Color3.fromHSV((0.88 + math.sin(t * 0.8 + i) * 0.08) % 1, 0.9, 0.65), Color3.fromRGB(120, 230, 255)
	end,
	-- trippy / psychedelic chams
	Psychedelic = function(t, i)
		local p = t * 0.65 + i * 0.19
		return Color3.fromHSV((t * 0.42 + i * 0.21) % 1, 0.92, 0.55 + math.sin(p * 2.2) * 0.2),
			Color3.fromHSV((t * 0.42 + i * 0.21 + 0.45) % 1, 0.95, 1)
	end,
	Void = function(t, i)
		local p = math.sin(t * 1.4 + i) * 0.06
		return Color3.fromHSV((0.76 + p) % 1, 0.95, 0.22), Color3.fromHSV((0.86 + p) % 1, 1, 0.95)
	end,
	Aurora = function(t, i)
		local p = t * 0.35 + i * 0.4
		return Color3.fromHSV((0.42 + math.sin(p) * 0.22) % 1, 0.85, 0.55),
			Color3.fromHSV((0.58 + math.cos(p) * 0.18) % 1, 0.9, 1)
	end,
	Glitch = function(t, i)
		local step = math.floor(t * 14 + i * 3)
		local h = ((step * 0.371 + i * 0.13) % 1)
		return Color3.fromHSV(h, 0.95, 0.5), Color3.fromHSV((h + 0.5) % 1, 1, 1)
	end,
	Inferno = function(t, i)
		local p = t * 1.1 + i * 0.5
		return Color3.fromHSV((0.02 + math.sin(p) * 0.035) % 1, 1, 0.45 + math.sin(p * 2) * 0.2),
			Color3.fromHSV((0.11 + math.cos(p) * 0.04) % 1, 1, 1)
	end,
	Matrix = function(t, i)
		local p = (math.sin(t * 2 + i) + 1) * 0.5
		return Color3.fromRGB(2, 12, 5), Color3.fromRGB(math.floor(20 + p * 60), 255, math.floor(60 + p * 90))
	end,
	Spectrum = function(t, i)
		local h = (t * 0.35 + i * 0.1) % 1
		return Color3.fromHSV(h, 0.85, 0.5), Color3.fromHSV((h + 0.08) % 1, 0.9, 1)
	end,
	Nebula = function(t, i)
		local p = t * 0.3 + i * 0.55
		local h = (0.72 + math.sin(p) * 0.14 + math.cos(p * 0.6) * 0.06) % 1
		return Color3.fromHSV(h, 0.88, 0.42 + math.sin(p * 1.7) * 0.14),
			Color3.fromHSV((0.52 + math.sin(p * 1.3) * 0.16) % 1, 0.92, 1)
	end,
}

local chamsTintHues = {
	Auto = nil, Emerald = 0.38, Cyan = 0.52, Violet = 0.75,
	Magenta = 0.88, Crimson = 0.99, Amber = 0.11, Ice = 0.57,
}

-- Shared chams palette/tint/speed/visible-hidden colors for player, self and gun chams
local function computeChamColors(t, i, ratio, visible)
	local fn = chamsPalette[OPTS.chamsStyle or "Galaxy"] or chamsPalette.Galaxy
	local fill, outline = fn(t, i, ratio)
	if OPTS.chamsVisibilityColors then
		local fCol = visible and (OPTS.chamsFillVisible or fill) or (OPTS.chamsFillHidden or fill)
		local oCol = visible and (OPTS.chamsOutlineVisible or outline) or (OPTS.chamsOutlineHidden or outline)
		fill = fill:Lerp(fCol, 0.8)
		outline = outline:Lerp(oCol, 0.8)
	end
	local tintHue = chamsTintHues[OPTS.chamsTint or "Auto"]
	if tintHue then
		fill = fill:Lerp(Color3.fromHSV(tintHue, 0.9, 0.45), 0.7)
		outline = outline:Lerp(Color3.fromHSV(tintHue, 0.95, 1), 0.7)
	end
	-- Regular Chams outline styles (independent from Hitbox Chams styles).
	-- Solid uses the chosen Chams Outline Visible / Hidden color (or palette).
	local ost = OPTS.chamsOutlineStyle or "Solid"
	if ost == "Match Fill" then
		outline = fill
	elseif ost == "Pulse" then
		local b = 0.55 + 0.45 * math.sin(t * 6 + i)
		outline = outline:Lerp(Color3.new(1, 1, 1), math.clamp(1 - b, 0, 0.6))
	elseif ost == "Rainbow" then
		outline = Color3.fromHSV((t * 0.35 + i * 0.17) % 1, 0.85, 1)
	elseif ost == "Gradient" then
		local k = (math.sin(t * 2.5 + i) + 1) * 0.5
		outline = outline:Lerp(fill, k)
	elseif ost == "Health" then
		outline = Color3.fromRGB(255, 70, 90):Lerp(Color3.fromRGB(80, 255, 140), ratio or 1)
	end
	return fill, outline
end

-- HBE Chams own look: completely independent style/tint/outline colors from the
-- regular Chams feature. Only called by the Hitbox Chams tick.
STATE.computeHbeChamColors = function(t, i, ratio, visible)
	local fillCol = visible and (OPTS.hbChamsFillVisible or Color3.fromRGB(92, 255, 138))
		or (OPTS.hbChamsFillHidden or Color3.fromRGB(255, 110, 110))
	local outlineCol = visible and (OPTS.hbChamsOutlineVisible or Color3.new(1, 1, 1))
		or (OPTS.hbChamsOutlineHidden or Color3.fromRGB(255, 200, 120))
	local style = OPTS.hbChamsStyle or "Solid"
	local fill = fillCol
	if style ~= "Solid" and chamsPalette[style] then
		local pf = chamsPalette[style](t, i, ratio)
		fill = fillCol:Lerp(pf, 0.45)
	end
	local ost = OPTS.hbChamsOutlineStyle or "Solid"
	local outline = outlineCol
	if ost == "Match Fill" then
		outline = fill
	elseif ost == "Pulse" then
		local b = 0.55 + 0.45 * math.sin(t * 6 + i)
		outline = outlineCol:Lerp(Color3.new(1, 1, 1), math.clamp(1 - b, 0, 0.6))
	elseif ost == "Rainbow" then
		outline = Color3.fromHSV((t * 0.35 + i * 0.17) % 1, 0.85, 1)
	elseif ost == "Gradient" then
		local k = (math.sin(t * 2.5 + i) + 1) * 0.5
		outline = outlineCol:Lerp(fill, k)
	elseif ost == "Health" then
		outline = Color3.fromRGB(255, 70, 90):Lerp(Color3.fromRGB(80, 255, 140), ratio or 1)
	end
	return fill, outline
end

function updateChams()
	local now = os.clock()
	if now - chamsLast < 0.045 then return end
	chamsLast = now
	local t = now * (OPTS.chamsSpeed or 1)
	local seen = {}
	for i, target in ipairs(getTargetChars(false)) do
		seen[target.player.UserId] = true
		local hl = chamsHighlights[target.player.UserId]
		if OPTS.chams then
			if not hl or hl.Parent ~= target.char then
				if hl then pcall(function() hl:Destroy() end) end
				hl = Instance.new("Highlight")
				hl.Name = "SoyHubChams"
				-- Highlight(Adornee = char) covers every descendant BasePart, including
				-- ROB RUNNER's custom wardrobe/outfit MeshParts (Body1, Body2,
				-- AttachmentPart, Handle accessories) and carried gear.
				hl.Adornee = target.char
				hl.Enabled = true
				hl.FillTransparency = OPTS.chamsTransparency or 0.5
				hl.OutlineTransparency = (OPTS.chamsOutline ~= false) and 0 or 1
				hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				hl.Parent = target.char
				STATE.wardrobeAwareCounts = STATE.wardrobeAwareCounts or {}
				STATE.wardrobeAwareCounts[target.player.UserId] = #getWardrobeParts(target.char)
				chamsHighlights[target.player.UserId] = hl
				table.insert(STATE.featureDrawings, hl)
			end
			local ratio = math.clamp(target.hum.Health / math.max(1, target.hum.MaxHealth), 0, 1)
			local camNow = getCamera()
			local aimPart = target.head or target.root
			local vis = (camNow and aimPart) and raycastVisible(camNow.CFrame.Position, aimPart.Position, target.char) or false
			local fill, outline = computeChamColors(t, i, ratio, vis)
			pcall(function()
				hl.FillColor = fill
				hl.OutlineColor = outline
				hl.FillTransparency = OPTS.chamsTransparency or 0.5
				hl.OutlineTransparency = (OPTS.chamsOutline ~= false) and 0 or 1
				hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			end)
		end
	end
	for uid, hl in pairs(chamsHighlights) do
		if not seen[uid] or not OPTS.chams then
			pcall(function() hl:Destroy() end)
			chamsHighlights[uid] = nil
		end
	end
end

local selfChamHL = nil
function updateSelfChams()
	local char = getChar()
	if not (OPTS.selfChams and char) then
		if selfChamHL then pcall(function() selfChamHL:Destroy() end); selfChamHL = nil end
		return
	end
	if not selfChamHL or selfChamHL.Parent ~= char then
		if selfChamHL then pcall(function() selfChamHL:Destroy() end) end
		selfChamHL = Instance.new("Highlight")
		selfChamHL.Name = "SoyHubSelfChams"
		selfChamHL.Adornee = char
		selfChamHL.FillTransparency = OPTS.chamsTransparency or 0.5
		selfChamHL.OutlineTransparency = (OPTS.chamsOutline ~= false) and 0 or 1
		selfChamHL.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		selfChamHL.Parent = char
		table.insert(STATE.featureDrawings, selfChamHL)
	end
	local fill, outline = computeChamColors(os.clock() * (OPTS.chamsSpeed or 1), 0, 1, true)
	pcall(function()
		selfChamHL.FillColor = fill
		selfChamHL.OutlineColor = outline
		selfChamHL.FillTransparency = OPTS.chamsTransparency or 0.5
		selfChamHL.OutlineTransparency = (OPTS.chamsOutline ~= false) and 0 or 1
		selfChamHL.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	end)
end

local gunChamHL = nil
local function getGunAdornee()
	local char = getChar()
	if not char then return nil end
	local gun = char:FindFirstChild("Gun")
	if gun and (gun:IsA("Model") or gun:IsA("BasePart")) then return gun end
	for _, obj in ipairs(char:GetChildren()) do
		if obj:IsA("Tool") then return obj end
	end
	return nil
end
function updateGunChams()
	local adornee = OPTS.gunChams and getGunAdornee() or nil
	if not adornee then
		if gunChamHL then pcall(function() gunChamHL:Destroy() end); gunChamHL = nil end
		return
	end
	if not gunChamHL or gunChamHL.Parent ~= adornee then
		if gunChamHL then pcall(function() gunChamHL:Destroy() end) end
		gunChamHL = Instance.new("Highlight")
		gunChamHL.Name = "SoyHubGunChams"
		gunChamHL.Adornee = adornee
		gunChamHL.FillTransparency = OPTS.chamsTransparency or 0.5
		gunChamHL.OutlineTransparency = (OPTS.chamsOutline ~= false) and 0 or 1
		gunChamHL.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		gunChamHL.Parent = adornee
		table.insert(STATE.featureDrawings, gunChamHL)
	end
	local fill, outline = computeChamColors(os.clock() * (OPTS.chamsSpeed or 1), 1, 1, true)
	pcall(function()
		gunChamHL.FillColor = fill
		gunChamHL.OutlineColor = outline
		gunChamHL.FillTransparency = OPTS.chamsTransparency or 0.5
		gunChamHL.OutlineTransparency = (OPTS.chamsOutline ~= false) and 0 or 1
		gunChamHL.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	end)
end

function updateCrosshair()
	local used = {}
	if OPTS.customCrosshair then
		local mp = UserInputService:GetMouseLocation()
		local pal = getVisualPalette()
		local gap, len = 5, 7
		local segs = {
			{ Vector2.new(mp.X - gap - len, mp.Y), Vector2.new(mp.X - gap, mp.Y) },
			{ Vector2.new(mp.X + gap, mp.Y), Vector2.new(mp.X + gap + len, mp.Y) },
			{ Vector2.new(mp.X, mp.Y - gap - len), Vector2.new(mp.X, mp.Y - gap) },
			{ Vector2.new(mp.X, mp.Y + gap), Vector2.new(mp.X, mp.Y + gap + len) },
		}
		for i, s in ipairs(segs) do
			local k = "ch" .. i
			setDraw(getDraw("CROSS", k, "Line"), { From = s[1], To = s[2], Color = pal.box, Thickness = pal.thickness, Transparency = 0.1 })
			used[k] = true
		end
		local k = "chdot"
		setDraw(getDraw("CROSS", k, "Circle"), { Position = Vector2.new(mp.X, mp.Y), Radius = 1, Color = pal.box, Filled = true, Transparency = 0.1 })
		used[k] = true
		if os.clock() < hitMarkerUntil then
			local d = 6
			local hits = {
				{ Vector2.new(mp.X - d, mp.Y - d), Vector2.new(mp.X - 2, mp.Y - 2) },
				{ Vector2.new(mp.X + d, mp.Y - d), Vector2.new(mp.X + 2, mp.Y - 2) },
				{ Vector2.new(mp.X - d, mp.Y + d), Vector2.new(mp.X - 2, mp.Y + 2) },
				{ Vector2.new(mp.X + d, mp.Y + d), Vector2.new(mp.X + 2, mp.Y + 2) },
			}
			for i, s in ipairs(hits) do
				local hk = "hit" .. i
				setDraw(getDraw("CROSS", hk, "Line"), { From = s[1], To = s[2], Color = Color3.fromRGB(255, 90, 110), Thickness = 2, Transparency = 0 })
				used[hk] = true
			end
		end
	end
	for k, d in pairs(drawPool()["CROSS"] or {}) do
		if not used[k] then pcall(function() d.Visible = false end) end
	end
end

registerFeature("Player ESP", {
	name = "Player ESP", section = visualLeft, icon = ICON.esp,
	mode = "Toggle",
	apply = function(on) clearEsp() end,
	tick = function()
		updateEsp()
		updateChams()
	end,
})

visualLeft:Dropdown({
	Name = "Box Style", Search = false, Multi = false, Required = true,
	Options = { "Corner", "Full", "Double", "Minimal", "None" }, Default = 1,
	Callback = function(v) OPTS.espBoxStyle = v end,
}, "EspBoxStyle")
visualLeft:Toggle({ Name = "Name ESP", Default = OPTS.espName, Callback = function(v) OPTS.espName = v end }, "EspName")
visualLeft:Toggle({ Name = "Username ESP", Default = OPTS.espUsername, Callback = function(v) OPTS.espUsername = v end }, "EspUsername")
visualLeft:Dropdown({
	Name = "Name Style", Search = false, Multi = false, Required = true,
	Options = { "Clean", "Tagged", "Detailed", "Minimal", "None" }, Default = 1,
	Callback = function(v) OPTS.espNameStyle = v end,
}, "EspNameStyle")
visualLeft:Dropdown({
	Name = "Skeleton Style", Search = false, Multi = false, Required = true,
	Options = { "Full", "Spine", "None" }, Default = 1,
	Callback = function(v) OPTS.espSkeletonStyle = v end,
}, "EspSkeletonStyle")
visualLeft:Toggle({ Name = "Weapon", Default = OPTS.espWeapon, Callback = function(v) OPTS.espWeapon = v end }, "EspWeapon")
visualLeft:Toggle({ Name = "Carried Loot", Default = OPTS.espCarried, Callback = function(v) OPTS.espCarried = v end }, "EspCarried")
visualLeft:Toggle({ Name = "Health Bar", Default = OPTS.espHealthBar, Callback = function(v) OPTS.espHealthBar = v end }, "EspHealthBar")
visualLeft:Toggle({ Name = "Distance", Default = OPTS.espDistance, Callback = function(v) OPTS.espDistance = v end }, "EspDistance")
visualLeft:Toggle({ Name = "Tracers", Default = OPTS.espTracers, Callback = function(v) OPTS.espTracers = v end }, "EspTracers")
visualLeft:Toggle({ Name = "Head Dot", Default = OPTS.espHeadDot, Callback = function(v) OPTS.espHeadDot = v end }, "EspHeadDot")
visualLeft:Toggle({ Name = "Off-Screen Arrows", Default = OPTS.espOffscreen, Callback = function(v) OPTS.espOffscreen = v end }, "EspOffscreen")
-- Visible / hidden ESP + Chams color presets (no need to leave the Visual tab)
makeHeader(visualLeft, "visible / hidden colors")
makeHint(visualLeft, "color presets", "Pick a full preset or set each option below. Red / Blue = red when visible, blue when hidden.")
visualLeft:Dropdown({
	Name = "Color Preset", Search = false, Multi = false, Required = true,
	Options = STATE.visualPresetList, Default = 1,
	Callback = function(v) STATE.applyVisualPreset(v) end,
}, "VisualColorPreset")
local function addColorDropdown(section, label, optKey)
	section:Dropdown({
		Name = label, Search = false, Multi = false, Required = true,
		Options = STATE.visualSwatchNames, Default = 1,
		Callback = function(v)
			if v == "Preset" or v == nil then return end
			local col = STATE.visualSwatches[v]
			if col then
				OPTS[optKey] = col
				if optKey:find("chams", 1, true) then OPTS.chamsVisibilityColors = true end
				pcall(function() if clearEsp then clearEsp() end end)
			end
		end,
	}, "Color_" .. optKey)
end
for i = 1, 12 do
	local lbl, key = STATE.visualColorOptions[i][1], STATE.visualColorOptions[i][2]
	addColorDropdown(visualLeft, lbl, key)
end

visualLeft:Slider({
	Name = "ESP Range", Default = OPTS.espMaxDist, Minimum = 100, Maximum = 20000,
	DisplayMethod = "Round", Precision = 0, Suffix = " studs",
	Callback = function(v) OPTS.espMaxDist = v end,
}, "EspMaxDist")

;(function() -- Palm City / ROB RUN loot module (own function scope, keeps main chunk under 200 registers)
-- Palm City / ROB RUN loot map: drillable safes (Bank Office_Safe, Casino Safe_114/120,
-- Jewelry/Bank safes), PortableSafe cargo, Outskirts Plot Storage_Safe, POIs and Yard portal.
-- Cached so spawned SafeDrill / robbery parts appear without hammering GetDescendants.
local safeCache, safeCacheAt = {}, 0
local lootChamHighlights = {}
local VALUABLE_WORDS = { "cash", "money", "gold", "jewel", "diamond", "watch", "chip", "bag", "stack", "bar", "ring", "gem", "art" }
local function isValuableText(txt)
	for _, w in ipairs(VALUABLE_WORDS) do if txt:find(w, 1, true) then return true end end
	return false
end
local function lootAllowed(cat)
	local f = OPTS.lootFilter or "All Loot"
	if f == "All Loot" then return true end
	if f == "Drillable Safes" then return cat == "safes" end
	if f == "Palm City Sites" then return cat == "sites" end
	if f == "Cargo & Safes" then return cat == "safes" or cat == "cargo" end
	if f == "Plot Storage" then return cat == "plots" end
	if f == "Cash & Valuables" then return cat == "valuables" or cat == "prompts" end
	if f == "Active Prompts" then return cat == "prompts" end
	return true
end
local function firstPart(inst)
	if inst:IsA("BasePart") then return inst end
	if inst:IsA("Model") and inst.PrimaryPart then return inst.PrimaryPart end
	for _, x in ipairs(inst:GetDescendants()) do if x:IsA("BasePart") then return x end end
	return nil
end
local function classifySafeNode(inst)
	local n = string.lower(inst.Name)
	local f = string.lower(inst:GetFullName())
	if not (n:find("safe") or n:find("drill")) then return nil end
	if f:find("outskirts") then return "PLOT STORAGE", "plots" end
	if f:find("workspace.cargo") then return "PORTABLE SAFE", "cargo" end
	if n == "office_safe" or n == "loot_bigsafe" or n:find("bigsafe") then return "BIG SAFE (DRILL)", "safes" end
	if n == "safe_114" or n == "safe_120" or n == "loot_safe" or n:find("safe_") then return "SAFE (DRILL)", "safes" end
	if n == "safedrill" or n == "safedoor" or n == "safedoormodel" then return "SAFE DRILL", "safes" end
	return "DRILLABLE SAFE", "safes"
end
local function getDrillableSafes()
	local now = os.clock()
	if now - safeCacheAt < 1.5 and #safeCache > 0 then return safeCache end
	safeCacheAt = now
	local out, seen, spots = {}, {}, {}
	local roots = {}
	for _, name in ipairs({ "Map", "Cargo", "Outskirts" }) do
		local r = Workspace:FindFirstChild(name)
		if r then table.insert(roots, r) end
	end
	for _, r in ipairs(roots) do
		for _, d in ipairs(r:GetDescendants()) do
			if d:IsA("Model") or d:IsA("Folder") then
				local label, cat = classifySafeNode(d)
				if label and not seen[d] then
					local skip = false
					local anc = d.Parent
					while anc and anc ~= r do
						if seen[anc] then skip = true break end
						anc = anc.Parent
					end
					if not skip then
						local p = firstPart(d)
						if p then
							local pos = p.Position
							local dup = false
							for _, sp in ipairs(spots) do
								if sp.cat == cat and (sp.pos - pos).Magnitude < 5 then dup = true break end
							end
							if not dup then
								seen[d] = true
								table.insert(spots, { pos = pos, cat = cat })
								table.insert(out, { model = d, part = p, label = label, category = cat })
							end
						end
					end
				end
			end
		end
	end
	-- Static Palm City POIs even while the city is streamed out
	local pois = game.ReplicatedStorage:FindFirstChild("MapData")
		and game.ReplicatedStorage.MapData:FindFirstChild("Pois")
	if pois then
		for _, cfg in ipairs(pois:GetChildren()) do
			local pos = cfg:GetAttribute("Position")
			local name = cfg:GetAttribute("Name")
			if typeof(pos) == "Vector3" and name then
				table.insert(out, { pos = pos, label = string.upper(name), category = "sites" })
			end
		end
	end
	-- Yard <-> Outskirts Portal
	local mapRoot = Workspace:FindFirstChild("Map")
	if mapRoot then
		for _, d in ipairs(mapRoot:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == "Portal_Screen" then
				table.insert(out, { part = d, model = d.Parent, label = "YARD PORTAL", category = "sites" })
				break
			end
		end
	end
	safeCache = out
	return out
end
STATE.getDrillableSafes = getDrillableSafes

local function lootNodeColor(vis)
	if OPTS.chamsVisibilityColors then
		return vis and (OPTS.chamsFillVisible or OPTS.lootTextColor) or (OPTS.chamsFillHidden or OPTS.lootTextColor)
	end
	return vis and (OPTS.lootChamColorVisible or OPTS.lootTextColor) or (OPTS.lootChamColorHidden or OPTS.lootTextColor)
end

-- Fence / sell-table state (ROB RUNNERS): Fence.Info gives live trunk bag value and
-- the current payout offer ("money on the table"); selling can drop physical cash on
-- Drop_Sites.The_Fence.Payout_Tables, which is picked up with nearby grab prompts.
local fenceInfoCache, fenceInfoAt = {}, 0
local fencePosCache, fencePosAt = nil, 0
local groundBagsCache, groundBagsAt = {}, 0
STATE.fenceInfo = fenceInfoCache
local function fmtMoney(n)
	local s = tostring(math.floor(tonumber(n) or 0))
	return s:reverse():gsub("%d%d%d", "%1,"):gsub(",$", ""):reverse()
end
local function bagMoney(b)
	if type(b) ~= "table" then return 0 end
	for _, key in ipairs({ "Cash", "Worth", "Value", "Amount", "Payout", "Total" }) do
		local v = b[key]
		if type(v) == "number" and v > 0 then return v end
	end
	if type(b.items) == "table" then
		local sum = 0
		for _, it in pairs(b.items) do
			if type(it) == "table" and type(it.Cash) == "number" then sum += it.Cash end
		end
		if sum > 0 then return sum end
	end
	return 0
end
local function bagPos(b)
	if type(b) ~= "table" then return nil end
	for _, key in ipairs({ "Pos", "Position", "At", "CFrame" }) do
		local v = b[key]
		if typeof(v) == "Vector3" then return v end
		if typeof(v) == "CFrame" then return v.Position end
	end
	return nil
end
local function getFenceInfo()
	local now = os.clock()
	if now - fenceInfoAt < 1.5 then return fenceInfoCache end
	fenceInfoAt = now
	if GAME_HOOKS.actionRemote then
		local res = GAME_HOOKS.netInvoke("Fence.Info")
		if type(res) == "table" and res.ok then fenceInfoCache = res end
	end
	STATE.fenceInfo = fenceInfoCache
	return fenceInfoCache
end
local function getGroundBags()
	local now = os.clock()
	if now - groundBagsAt < 1.0 then return groundBagsCache end
	groundBagsAt = now
	if GAME_HOOKS.actionRemote then
		local res = GAME_HOOKS.netInvoke("Inv.Ground")
		if type(res) == "table" and type(res.bags) == "table" then groundBagsCache = res.bags end
	end
	return groundBagsCache
end
local function getFenceLocation()
	local now = os.clock()
	if fencePosCache and now - fencePosAt < 3 then return fencePosCache end
	fencePosAt = now
	local pois = game.ReplicatedStorage:FindFirstChild("MapData")
		and game.ReplicatedStorage.MapData:FindFirstChild("Pois")
	if pois then
		for _, cfg in ipairs(pois:GetChildren()) do
			if cfg:GetAttribute("Type") == "Fence" then
				local pos = cfg:GetAttribute("Position")
				if typeof(pos) == "Vector3" then fencePosCache = pos return pos end
			end
		end
	end
	local tables = Workspace:FindFirstChild("Map")
		and Workspace.Map:FindFirstChild("Palm_City")
		and Workspace.Map.Palm_City:FindFirstChild("Drop_Sites")
		and Workspace.Map.Palm_City.Drop_Sites:FindFirstChild("The_Fence")
	if tables then
		local p = firstPart(tables)
		if p then fencePosCache = p.Position return p.Position end
	end
	return nil
end
-- Payouts are split into stacks (Cargo.CashPerStack = 2500, MaxStacks = 24), so sum
-- every physical stack on the fence table plus any ground bags reported by Inv.Ground.
local function getFenceTableCash()
	local fpos = getFenceLocation()
	local folder = Workspace:FindFirstChild("Map")
		and Workspace.Map:FindFirstChild("Palm_City")
		and Workspace.Map.Palm_City:FindFirstChild("Drop_Sites")
		and Workspace.Map.Palm_City.Drop_Sites:FindFirstChild("The_Fence")
	local stacks = {}
	if folder then
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("BasePart") or d:IsA("Model") or d:IsA("Folder") then
				for _, key in ipairs({ "Cash", "Value", "Worth", "Amount", "Payout" }) do
					local v = d:GetAttribute(key)
					if type(v) == "number" and v > 0 then
						local p = firstPart(d)
						table.insert(stacks, { amount = v, pos = p and p.Position or nil })
						break
					end
				end
			end
		end
	end
	for _, b in ipairs(getGroundBags()) do
		local money = bagMoney(b)
		local pos = bagPos(b)
		if money > 0 and (not fpos or not pos or (pos - fpos).Magnitude <= 45) then
			local dup = false
			for _, s in ipairs(stacks) do
				if s.amount == money and s.pos and pos and (s.pos - pos).Magnitude < 2 then dup = true break end
			end
			if not dup then table.insert(stacks, { amount = money, pos = pos }) end
		end
	end
	local total = 0
	for _, s in ipairs(stacks) do total += s.amount end
	return total, #stacks, stacks
end
local function getVehicleNear(pos, maxDist)
	if not pos then return false, nil end
	for _, v in ipairs(Workspace:FindFirstChild("Vehicles") and Workspace.Vehicles:GetChildren() or {}) do
		if v:IsA("Model") and (v:GetAttribute("Owner") == LocalPlayer.UserId or v:GetAttribute("Driver") == LocalPlayer.UserId) then
			local p = v.PrimaryPart or firstPart(v)
			if p and (p.Position - pos).Magnitude <= maxDist then return true, v end
		end
	end
	return false, nil
end
local function isNearFence(maxDist)
	local pos = getFenceLocation()
	if not pos then return false, nil end
	local root = getRoot()
	if root and (root.Position - pos).Magnitude <= maxDist then return true, pos end
	local near, veh = getVehicleNear(pos, maxDist)
	return near, pos
end
STATE.fmtMoney = fmtMoney
STATE.getFenceInfo = getFenceInfo
STATE.getFenceLocation = getFenceLocation
STATE.getFenceTableCash = getFenceTableCash
STATE.getGroundBags = getGroundBags
STATE.bagMoney = bagMoney
STATE.bagPos = bagPos
STATE.getVehicleNear = getVehicleNear
STATE.isNearFence = isNearFence
STATE.invalidateFenceCache = function() fenceInfoAt, groundBagsAt = 0, 0 end

local function drawStaticNode(s, c, root, font, pal, drawUsed, want)
	if not lootAllowed(s.category) then return end
	local px = s.pos or (s.part and s.part.Position)
	if not px then return end
	local d = root and (px - root.Position).Magnitude or 0
	if d > OPTS.espMaxDist then return end
	local vp, inFront = c:WorldToViewportPoint(px)
	if not inFront or vp.Z <= 0 then return end
	local k = "safec_" .. tostring(s.label) .. "_" .. (s.part and tostring(s.part:GetFullName()) or tostring(px))
	drawUsed[k] = true
	local vis = s.part and isTargetVisible({ char = nil }, s.part) or false
	local col = lootNodeColor(vis)
	setDraw(getDraw("LOOT", k, "Text"), {
		Text = "[" .. s.label .. "] " .. math.floor(d) .. "m",
		Position = Vector2.new(vp.X, vp.Y - 24),
		Color = col, Size = 10, Font = font,
		Outline = pal.outline, Center = true, Transparency = 0,
	})
	if want and s.model and s.part and (s.category == "safes" or s.category == "cargo" or s.category == "plots") then
		local hl = lootChamHighlights[k]
		if not hl or hl.Parent ~= s.model then
			if hl then pcall(function() hl:Destroy() end) end
			hl = Instance.new("Highlight")
			hl.Name = "SoyHubSafeChams"
			hl.Adornee = s.model
			hl.FillTransparency = OPTS.lootChamTransparency or 0.45
			hl.OutlineTransparency = 0.05
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.Parent = s.model
			lootChamHighlights[k] = hl
			table.insert(STATE.featureDrawings, hl)
		end
		pcall(function()
			hl.FillColor = col
			hl.OutlineColor = col:Lerp(Color3.new(1, 1, 1), 0.35)
			hl.FillTransparency = OPTS.lootChamTransparency or 0.45
		end)
		return k
	end
	return nil
end

local function updateLootChams(nodes, drawUsed, pal, font, c, root)
	local want = OPTS.lootChams and (FEATURES["Item & Loot ESP"] and FEATURES["Item & Loot ESP"].active)
	local candidates = {}
	for _, s in ipairs(nodes) do
		if s.category == "sites" and not (OPTS.espWorldPois or OPTS.lootFilter == "Palm City Sites") then continue end
		if s.category == "sites" and OPTS.espFence and s.label == "THE FENCE" then continue end
		local px = s.pos or (s.part and s.part.Position)
		if px then
			local d = root and (px - root.Position).Magnitude or 0
			if d <= OPTS.espMaxDist then table.insert(candidates, { s = s, d = d }) end
		end
	end
	table.sort(candidates, function(a, b) return a.d < b.d end)
	local live, hlCount = {}, 0
	for i, cand in ipairs(candidates) do
		if i > 24 then break end
		local k = drawStaticNode(cand.s, c, root, font, pal, drawUsed, want and hlCount < 12)
		if k then live[k] = true hlCount += 1 end
	end
	for k, hl in pairs(lootChamHighlights) do
		if not live[k] then
			pcall(function() hl:Destroy() end)
			lootChamHighlights[k] = nil
		end
	end
end

local function drawExtraWorldWaypoints(c, root, font, pal, used)
	local function put(k, label, px, col, offset)
		local d = root and (px - root.Position).Magnitude or 0
		if d > OPTS.espMaxDist then return end
		local vp, ok = c:WorldToViewportPoint(px)
		if not ok or vp.Z <= 0 then return end
		used[k] = true
		setDraw(getDraw("LOOT", k, "Text"), {
			Text = "[" .. label .. "] " .. math.floor(d) .. "m",
			Position = Vector2.new(vp.X, vp.Y - (offset or 10)),
			Color = col, Size = 10, Font = font,
			Outline = pal.outline, Center = true, Transparency = 0.12,
		})
	end
	if OPTS.espRobberySites and (OPTS.lootFilter == "All Loot" or OPTS.lootFilter == "Palm City Sites") then
		local robberies = Workspace:FindFirstChild("Map")
			and Workspace.Map:FindFirstChild("City_Systems")
			and Workspace.Map.City_Systems:FindFirstChild("Robberies")
		if robberies then
			for _, m in ipairs(robberies:GetChildren()) do
				local name, kind = m:GetAttribute("Name"), m:GetAttribute("Type")
				if name then
					local p = m:FindFirstChild("Center") or m:FindFirstChild("Room") or m:FindFirstChild("Exit")
					if p and p:IsA("BasePart") then
						put("site_" .. m.Name, string.upper(name) .. (kind and (" | " .. string.upper(kind)) or ""), p.Position,
							lootNodeColor(isTargetVisible({ char = nil }, p)), 38)
					end
				end
			end
		end
	end
	if OPTS.espCargoWorld and (OPTS.lootFilter == "All Loot" or OPTS.lootFilter == "Cargo & Safes" or OPTS.lootFilter == "Plot Storage") then
		for _, s in ipairs(getDrillableSafes()) do
			if s.category == "cargo" or s.category == "plots" then
				local px = s.pos or (s.part and s.part.Position)
				if px then
					put("cargo_" .. s.label .. "_" .. (s.part and tostring(s.part:GetFullName()) or tostring(px)),
						s.label, px, OPTS.lootTextColor or Color3.fromRGB(255, 210, 90), 34)
				end
			end
		end
	end
	if OPTS.espFence and (OPTS.lootFilter == "All Loot" or OPTS.lootFilter == "Palm City Sites") then
		local fpos = getFenceLocation()
		if fpos then
			local info = getFenceInfo()
			local tableCash, stackCount, stacks = getFenceTableCash()
			local offer = tonumber(info.offer) or 0
			local bag = tonumber(info.bag) or 0
			local heat = tonumber(info.heat) or 0
			local weight = tonumber(info.weight) or 0
			local capacity = tonumber(info.capacity) or 24
			local shown = math.max(tableCash, offer)
			local d = root and (fpos - root.Position).Magnitude or 0
			if d <= OPTS.espMaxDist then
				local vp, ok = c:WorldToViewportPoint(fpos + Vector3.new(0, 6, 0))
				if ok and vp.Z > 0 then
					local col = lootNodeColor(isTargetVisible({ char = nil }, { Position = fpos }))
					local lines = {
						"[THE FENCE] " .. math.floor(d) .. "m",
						"TABLE $" .. fmtMoney(shown) .. (stackCount > 0 and (" (" .. stackCount .. " STACKS)") or ""),
						"TRUNK $" .. fmtMoney(bag) .. "  HEAT " .. math.floor(heat) .. "%",
						"BAG " .. math.floor(weight) .. "/" .. capacity,
					}
					for li, txt in ipairs(lines) do
						local k = "fence_" .. li
						used[k] = true
						setDraw(getDraw("LOOT", k, "Text"), {
							Text = txt, Position = Vector2.new(vp.X, vp.Y - 46 - (li - 1) * 14),
							Color = li == 2 and (OPTS.lootTextColor or Color3.fromRGB(255, 210, 90)) or (li == 1 and col or (OPTS.worldAccentColor or col)),
							Size = 10, Font = font, Outline = pal.outline, Center = true, Transparency = 0,
						})
					end
				end
			end
			for si, st in ipairs(stacks) do
				if st.pos and stackCount > 1 then
					put("fencestack_" .. si, "$" .. fmtMoney(st.amount), st.pos, OPTS.lootTextColor or Color3.fromRGB(255, 210, 90), 16)
				end
			end
		end
	end
end

registerFeature("Item & Loot ESP", {
	name = "Loot ESP", section = visualLeft, icon = ICON.loot,
	mode = "Toggle",
	apply = function(on) if not on then hideDrawGroup("LOOT") end end,
	tick = function(dt, f)
		local now = os.clock()
		if now - lootLast < 0.25 then return end
		lootLast = now
		local c, root = getCamera(), getRoot()
		if not c then return end
		local pal = getVisualPalette()
		local font = getVisualFont(appearance.espFont)
		local idx, used = 0, {}
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj:IsA("ProximityPrompt") and obj.Parent and obj.Parent:IsA("BasePart") then
				local objTxt, actTxt = obj.ObjectText or "", obj.ActionText or ""
				local txt = string.lower(objTxt .. " " .. actTxt)
				local cat = isValuableText(txt) and "valuables" or "prompts"
				if not lootAllowed(cat) then continue end
				local d = root and (obj.Parent.Position - root.Position).Magnitude or 0
				local hasAttr = obj.Parent:GetAttribute("Loot") ~= nil or obj:GetAttribute("Kind") ~= nil or obj:GetAttribute("Task") ~= nil
				local meaningful = (objTxt ~= "" and objTxt ~= "Interact")
					or (actTxt ~= "" and actTxt ~= "Interact" and (not actTxt:find("Needs ") or d <= 60))
				if not hasAttr and not meaningful then continue end
				if d <= OPTS.espMaxDist then
					local vp, inFront = c:WorldToViewportPoint(obj.Parent.Position)
					if inFront and vp.Z > 0 then
						idx += 1
						if idx > 22 then break end
						local k = "loot" .. idx
						local vis = isTargetVisible({ char = nil }, obj.Parent)
						local col = lootNodeColor(vis)
						local lootAttr = tostring(obj.Parent:GetAttribute("Loot") or "")
						local leftCount = tonumber(obj.Parent:GetAttribute("Left")) or 0
						local label = (objTxt ~= "" and objTxt ~= "Interact") and objTxt
							or (actTxt ~= "" and actTxt ~= "Interact" and actTxt)
							or (lootAttr ~= "" and (lootAttr:gsub("(%l)(%u)", "%1 %2"):upper() .. (leftCount > 0 and (" x" .. leftCount) or "")))
							or "LOOT"
						setDraw(getDraw("LOOT", k, "Text"), {
							Text = "[" .. label .. "] " .. math.floor(d) .. "m",
							Position = Vector2.new(vp.X, vp.Y - 10), Color = cat == "valuables" and col or OPTS.lootTextColor,
							Size = 10, Font = font, Outline = pal.outline, Center = true, Transparency = 0.12,
						})
						used[k] = true
					end
				end
			end
		end
		updateLootChams(getDrillableSafes(), used, pal, font, c, root)
		drawExtraWorldWaypoints(c, root, font, pal, used)
		for k, d2 in pairs(drawPool()["LOOT"] or {}) do
			if not used[k] then pcall(function() d2.Visible = false end) end
		end
	end,
})
visualLeft:Dropdown({
	Name = "Loot Filter", Search = false, Multi = false, Required = true,
	Options = STATE.lootFilterOptions, Default = 1,
	Callback = function(v) OPTS.lootFilter = v end,
}, "LootFilter")
visualLeft:Toggle({ Name = "World POIs / Portal", Default = OPTS.espWorldPois, Callback = function(v) OPTS.espWorldPois = v end }, "EspWorldPois")
visualLeft:Toggle({ Name = "Robbery Sites", Default = OPTS.espRobberySites, Callback = function(v) OPTS.espRobberySites = v end }, "EspRobberySites")
visualLeft:Toggle({ Name = "Cargo / Plot Storage", Default = OPTS.espCargoWorld, Callback = function(v) OPTS.espCargoWorld = v end }, "EspCargoWorld")
visualLeft:Toggle({ Name = "Fence ESP / Table Cash", Default = OPTS.espFence, Callback = function(v) OPTS.espFence = v end }, "EspFence")
visualLeft:Toggle({
	Name = "Safe / Loot Chams", Default = OPTS.lootChams,
	Callback = function(v) OPTS.lootChams = v end,
}, "LootChams")
end)() -- end Palm City loot module

registerFeature("Custom Crosshair & Hit Marker", {
	name = "Crosshair", section = visualLeft, icon = ICON.aim,
	mode = "Toggle",
	apply = function(on)
		if not on then hideDrawGroup("CROSS") end
	end,
	tick = updateCrosshair,
})

;(function() -- Zombie ESP (Outskirts): own scope keeps main chunk registers low
makeHeader(visualRight, "zombie esp")
makeHint(visualRight, "zombie esp (outskirts)", "Draws live zombies at your plot: box, kind + level, real health bar (zombie Health attribute), distance, tracers. Highlighted = visible, red = behind cover.")

function updateZombieEsp()
	local now = os.clock()
	if now - (STATE.zespLast or 0) < 0.03 then return end
	STATE.zespLast = now
	local c = getCamera()
	local pool = drawPool()["ZESP"]
	local function hideAll()
		if not pool then return end
		for _, d in pairs(pool) do pcall(function() d.Visible = false end) end
	end
	if not c then hideAll() return end
	local folder = Workspace:FindFirstChild("Zombies")
	local myChar = getChar()
	local myRoot = getRoot()
	if not folder or not myRoot then hideAll() return end
	local pal = getVisualPalette()
	local font = getVisualFont(appearance.espFont)
	local boxStyle = tostring(OPTS.zespBoxStyle or "Corner")
	local maxDist = math.clamp(tonumber(OPTS.zespRange) or 500, 30, 3000)
	local visBox = Color3.fromRGB(255, 176, 72)
	local hidBox = Color3.fromRGB(255, 88, 88)
	local visText = Color3.fromRGB(255, 236, 200)
	local hidText = Color3.fromRGB(255, 190, 190)
	local visDist = Color3.fromRGB(255, 214, 150)
	local hidDist = Color3.fromRGB(255, 170, 170)
	local hpGood = Color3.fromRGB(90, 255, 150)
	local hpBad = Color3.fromRGB(255, 80, 90)
	local used = {}
	local idx = 0
	local vpSize = c.ViewportSize
	local camPos = c.CFrame.Position
	local keyMap = STATE.zespKeys
	if not keyMap then keyMap = setmetatable({}, { __mode = "k" }); STATE.zespKeys = keyMap end
	local bodyCache = STATE.zespBodyCache
	if not bodyCache then bodyCache = setmetatable({}, { __mode = "k" }); STATE.zespBodyCache = bodyCache end
	local boxThick = math.max(1, math.min(2, (pal and pal.thickness) or 1))
	for _, z in ipairs(folder:GetChildren()) do
		if z:IsA("Model") and zombieIsAlive(z) then
			local root = zombieRootPart(z)
			if root then
				local dist = (root.Position - camPos).Magnitude
				if dist <= maxDist then
					local headPart = z:FindFirstChild("Head")
					local headPos = (headPart and headPart:IsA("BasePart")) and headPart.Position or (root.Position + Vector3.new(0, 2, 0))
					local topVp, inTop = c:WorldToViewportPoint(headPos + Vector3.new(0, 0.35, 0))
					local botVp, inBot = c:WorldToViewportPoint(root.Position - Vector3.new(0, 2.75, 0))
					if inTop and inBot and topVp.Z > 0 and botVp.Z > 0 then
						idx += 1
						local id = keyMap[z]
						if not id then
							STATE.zespKeyNext = (STATE.zespKeyNext or 0) + 1
							id = STATE.zespKeyNext
							keyMap[z] = id
						end
						local key = "z" .. tostring(id) .. "_"
						local minX, minY = math.min(topVp.X, botVp.X) - 7, math.min(topVp.Y, botVp.Y) - 5
						local maxX, maxY = math.max(topVp.X, botVp.X) + 7, math.max(topVp.Y, botVp.Y) + 5
						local rootPos = root.Position
						local cached = bodyCache[z]
						if not cached or now - cached.t > 1.0 then
							local parts = {}
							for _, d in ipairs(z:GetDescendants()) do
								if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and d.Transparency < 0.9 then
									if (d.Position - rootPos).Magnitude <= 5.5 then parts[#parts + 1] = d end
								end
							end
							cached = { parts = parts, t = now }
							bodyCache[z] = cached
						end
						for _, part in ipairs(cached.parts) do
							local vp, on = c:WorldToViewportPoint(part.Position)
							if on and vp.Z > 0 then
								local pd = math.max(1, (camPos - part.Position).Magnitude)
								local pad = math.clamp(part.Size.Magnitude * 42 / pd, 1, 9)
								if vp.X - pad < minX then minX = vp.X - pad end
								if vp.X + pad > maxX then maxX = vp.X + pad end
								if vp.Y - pad < minY then minY = vp.Y - pad end
								if vp.Y + pad > maxY then maxY = vp.Y + pad end
							end
						end
						local h = math.clamp(maxY - minY, 22, 420)
						local w = math.clamp(maxX - minX, 12, 180)
						local cx, cy = (minX + maxX) * 0.5, (minY + maxY) * 0.5
						local x0, x1, y0, y1 = cx - w * 0.5, cx + w * 0.5, cy - h * 0.5, cy + h * 0.5
						local visible = true
						if type(raycastVisible) == "function" then
							local list = { z }
							if myChar then list[#list + 1] = myChar end
							visible = raycastVisible(camPos, headPos, list)
						end
						local bcol = visible and visBox or hidBox
						local ncol = visible and visText or hidText
						local dcol = visible and visDist or hidDist
						-- box styles identical to Player ESP
						if boxStyle == "Corner" then
							local g = math.clamp(math.min(w, h) * 0.22, 5, 14)
							local segs = {
								{ Vector2.new(x0, y0 + g), Vector2.new(x0, y0), Vector2.new(x0 + g, y0) },
								{ Vector2.new(x1 - g, y0), Vector2.new(x1, y0), Vector2.new(x1, y0 + g) },
								{ Vector2.new(x0, y1 - g), Vector2.new(x0, y1), Vector2.new(x0 + g, y1) },
								{ Vector2.new(x1 - g, y1), Vector2.new(x1, y1), Vector2.new(x1, y1 - g) },
							}
							for si, pts in ipairs(segs) do
								for pi = 1, 2 do
									local k = key .. "c" .. si .. pi
									setDraw(getDraw("ZESP", k, "Line"), {
										From = pts[pi], To = pts[pi + 1], Color = bcol,
										Thickness = boxThick, Transparency = 0,
									})
									used[k] = true
								end
							end
						elseif boxStyle == "Full" or boxStyle == "Double" then
							local k = key .. "box"
							setDraw(getDraw("ZESP", k, "Square"), {
								Position = Vector2.new(x0, y0), Size = Vector2.new(w, h),
								Color = bcol, Thickness = boxThick, Filled = false, Transparency = 0,
							})
							used[k] = true
							if boxStyle == "Double" then
								local k2 = key .. "box2"
								setDraw(getDraw("ZESP", k2, "Square"), {
									Position = Vector2.new(x0 + 2, y0 + 2), Size = Vector2.new(math.max(2, w - 4), math.max(2, h - 4)),
									Color = bcol:Lerp(Color3.new(1, 1, 1), 0.35), Thickness = 1, Filled = false, Transparency = 0,
								})
								used[k2] = true
							end
						elseif boxStyle == "Minimal" then
							local k1, k2 = key .. "m1", key .. "m2"
							setDraw(getDraw("ZESP", k1, "Line"), { From = Vector2.new(x0, y0), To = Vector2.new(x1, y0), Color = bcol, Thickness = boxThick, Transparency = 0 })
							setDraw(getDraw("ZESP", k2, "Line"), { From = Vector2.new(x0, y1), To = Vector2.new(x1, y1), Color = bcol, Thickness = boxThick, Transparency = 0 })
							used[k1] = true
							used[k2] = true
						end
						local hpRatio = math.clamp(tonumber(z:GetAttribute("Health")) or 1, 0, 1)
						if OPTS.zespHealthBar ~= false and boxStyle ~= "None" then
							local kT, kF = key .. "hpt", key .. "hpf"
							setDraw(getDraw("ZESP", kT, "Square"), {
								Position = Vector2.new(x0 - 8, y0), Size = Vector2.new(3, h),
								Color = Color3.fromRGB(10, 12, 16), Filled = true, Thickness = 1, Transparency = 0,
							})
							setDraw(getDraw("ZESP", kF, "Square"), {
								Position = Vector2.new(x0 - 8, y0 + h * (1 - hpRatio)), Size = Vector2.new(3, math.max(1, h * hpRatio)),
								Color = hpBad:Lerp(hpGood, hpRatio), Filled = true, Thickness = 1, Transparency = 0,
							})
							used[kT] = true
							used[kF] = true
						end
						local labelY = y0 - 14
						if OPTS.zespName ~= false then
							local kind = tostring(z:GetAttribute("Kind") or "Zombie")
							local lvl = tonumber(z:GetAttribute("Level")) or 0
							local k = key .. "name"
							setDraw(getDraw("ZESP", k, "Text"), {
								Text = kind .. " Lv" .. tostring(lvl) .. "  " .. math.floor(hpRatio * 100) .. "%",
								Position = Vector2.new(cx, labelY), Color = ncol, Size = 12, Font = font,
								Outline = true, OutlineColor = Color3.new(0, 0, 0), Center = true, Transparency = 0,
							})
							used[k] = true
							labelY -= 13
						end
						if OPTS.zespDistance ~= false then
							local k = key .. "dist"
							setDraw(getDraw("ZESP", k, "Text"), {
								Text = math.floor(dist + 0.5) .. "m", Position = Vector2.new(cx, y1 + 4),
								Color = dcol, Size = 10, Font = font, Outline = true, OutlineColor = Color3.new(0, 0, 0),
								Center = true, Transparency = 0,
							})
							used[k] = true
						end
						if OPTS.zespTracers == true then
							local k = key .. "tracer"
							setDraw(getDraw("ZESP", k, "Line"), {
								From = Vector2.new(vpSize.X * 0.5, vpSize.Y), To = Vector2.new(cx, y1),
								Color = bcol, Thickness = 1, Transparency = 0,
							})
							used[k] = true
						end
					end
				end
			end
		end
	end
	-- Hide drawings whose zombie is gone and remove them once they have been idle for a
	-- while: the pool otherwise keeps every zombie ever drawn (one new key per zombie model,
	-- 13 Drawings each), which grows into thousands of objects over a long farm session.
	local lastUsed = STATE.zespLastUsed
	if not lastUsed then lastUsed = {}; STATE.zespLastUsed = lastUsed end
	local zpool = drawPool()["ZESP"] or {}
	for key, d in pairs(zpool) do
		if used[key] then
			lastUsed[key] = now
		else
			pcall(function() d.Visible = false end)
			local last = lastUsed[key] or now
			lastUsed[key] = last
			if now - last > 12 then
				pcall(function() d:Remove() end)
				zpool[key] = nil
				lastUsed[key] = nil
			end
		end
	end
end

registerFeature("Zombie ESP", {
	name = "Zombie ESP", section = visualRight, icon = ICON.esp,
	mode = "Toggle",
	apply = function(on) hideDrawGroup("ZESP") end,
	tick = function() updateZombieEsp() end,
})
visualRight:Dropdown({
	Name = "Zombie Box Style", Search = false, Multi = false, Required = true,
	Options = { "Corner", "Full", "Double", "Minimal", "None" }, Default = 1,
	Callback = function(v) OPTS.zespBoxStyle = v end,
}, "ZEspBoxStyle")
visualRight:Toggle({ Name = "Zombie Name + Level", Default = OPTS.zespName, Callback = function(v) OPTS.zespName = v end }, "ZEspName")
visualRight:Toggle({ Name = "Zombie Health Bar", Default = OPTS.zespHealthBar, Callback = function(v) OPTS.zespHealthBar = v end }, "ZEspHealthBar")
visualRight:Toggle({ Name = "Zombie Distance", Default = OPTS.zespDistance, Callback = function(v) OPTS.zespDistance = v end }, "ZEspDistance")
visualRight:Toggle({ Name = "Zombie Tracers", Default = OPTS.zespTracers, Callback = function(v) OPTS.zespTracers = v end }, "ZEspTracers")
visualRight:Slider({
	Name = "Zombie ESP Range", Default = OPTS.zespRange, Minimum = 50, Maximum = 2000,
	DisplayMethod = "Round", Precision = 0, Suffix = " studs",
	Callback = function(v) OPTS.zespRange = v end,
}, "ZEspRange")
end)()

makeHeader(visualRight, "chams & styles")
makeHint(visualRight, "chams", "Full-character coverage: custom outfits, Body1/Body2 clothes, accessories & carried gear.")

registerFeature("Chams", {
	name = "Chams", section = visualRight, icon = ICON.chams,
	mode = "Toggle",
	apply = function(on) OPTS.chams = on; if not on then updateChams() end end,
	tick = updateChams,
})

visualRight:Dropdown({
	Name = "Chams Style", Search = false, Multi = false, Required = true,
	Options = { "Solid", "Galaxy", "Nebula", "Psychedelic", "Void", "Aurora", "Glitch", "Inferno",
		"Matrix", "Spectrum", "Rainbow", "Neon", "Ghost", "Fresnel", "X-Ray", "Plasma", "Health" }, Default = 1,
	Callback = function(v) OPTS.chamsStyle = v end,
}, "ChamsStyle")
visualRight:Dropdown({
	Name = "Chams Tint", Search = false, Multi = false, Required = true,
	Options = { "Auto", "Emerald", "Cyan", "Violet", "Magenta", "Crimson", "Amber", "Ice" }, Default = 1,
	Callback = function(v) OPTS.chamsTint = v end,
}, "ChamsTint")
visualRight:Slider({
	Name = "Chams Alpha", Default = OPTS.chamsTransparency, Minimum = 0, Maximum = 0.95,
	DisplayMethod = "Value", Precision = 2,
	Callback = function(v) OPTS.chamsTransparency = v end,
}, "ChamsTransparency")
visualRight:Slider({
	Name = "Chams Speed", Default = OPTS.chamsSpeed, Minimum = 0.1, Maximum = 3,
	DisplayMethod = "Value", Precision = 1, Suffix = "x",
	Callback = function(v) OPTS.chamsSpeed = v end,
}, "ChamsSpeed")
visualRight:Toggle({
	Name = "Chams Outlines", Default = OPTS.chamsOutline,
	Callback = function(v) OPTS.chamsOutline = v end,
}, "ChamsOutlines")
visualRight:Dropdown({
	Name = "Chams Outline Style", Search = false, Multi = false, Required = true,
	Options = { "Solid", "Pulse", "Rainbow", "Gradient", "Health", "Match Fill" }, Default = 1,
	Callback = function(v) OPTS.chamsOutlineStyle = v end,
}, "ChamsOutlineStyle")

makeHeader(visualRight, "chams visible / hidden colors")
for i = 13, 18 do
	local lbl, key = STATE.visualColorOptions[i][1], STATE.visualColorOptions[i][2]
	addColorDropdown(visualRight, lbl, key)
end

registerFeature("Self Chams", {
	name = "Self Chams", section = visualRight, icon = ICON.chams,
	mode = "Toggle",
	apply = function(on) OPTS.selfChams = on; if not on then updateSelfChams() end end,
	tick = updateSelfChams,
})
registerFeature("Gun Chams", {
	name = "Gun Chams", section = visualRight, icon = ICON.chams,
	mode = "Toggle",
	apply = function(on) OPTS.gunChams = on; if not on then updateGunChams() end end,
	tick = updateGunChams,
})

registerFeature("Fullbright & No Fog", {
	name = "Fullbright", section = visualRight, icon = ICON.light,
	mode = "Toggle",
	apply = function(on)
		if on then
			for _, prop in ipairs({ "Ambient", "OutdoorAmbient", "Brightness", "ClockTime", "FogEnd", "FogStart", "GlobalShadows" }) do
				saveOriginal(Lighting, prop)
			end
			pcall(function()
				Lighting.Ambient = Color3.fromRGB(255, 255, 255)
				Lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
				Lighting.Brightness = 3
				Lighting.ClockTime = 14
				Lighting.FogEnd = 100000
				Lighting.FogStart = 0
				Lighting.GlobalShadows = false
			end)
		else
			pcall(function()
				for _, prop in ipairs({ "Ambient", "OutdoorAmbient", "Brightness", "ClockTime", "FogEnd", "FogStart", "GlobalShadows" }) do
					local key = tostring(Lighting:GetFullName()) .. "|" .. prop
					if STATE.featureSaved[key] ~= nil then Lighting[prop] = STATE.featureSaved[key] end
				end
			end)
		end
	end,
})

visualRight:Button({
	Name = "Menu Styles",
	Callback = function() if STATE.selectTab then STATE.selectTab("Menu") end end,
}, "VisOpenMenu")

end

do
-- =========================
-- TROLL TAB
-- =========================
local trollLeft = makeSection("Troll", "Left")
local trollRight = makeSection("Troll", "Right")

makeHeader(trollLeft, "target trolls")
makeHint(trollLeft, "target", "Pick a player below. Local-only visual trolls always work; remote ones depend on the game server.")

local trollNames = {}
function refreshTrollNames()
	trollNames = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer then table.insert(trollNames, p.Name) end
	end
	if #trollNames == 0 then trollNames = { "none" } end
end
refreshTrollNames()
trollLeft:Dropdown({
	Name = "Target", Search = true, Multi = false, Required = true,
	Options = trollNames, Default = 1,
	Callback = function(v) OPTS.trollTarget = v end,
}, "TrollTarget")
registerCleanup(Players.PlayerAdded:Connect(refreshTrollNames))
registerCleanup(Players.PlayerRemoving:Connect(refreshTrollNames))
function getTrollChar()
	local p = Players:FindFirstChild(OPTS.trollTarget or trollNames[1])
	return p and p.Character or nil
end
function getTrollRoot()
	local c = getTrollChar()
	return c and c:FindFirstChild("HumanoidRootPart") or nil
end

-- "Kill All": authoritative multi-target bullet volley to EVERY reachable player,
-- never the local user. Uses the same Fire remote / hitsArray format as Silent Aim
-- so the server validates real Head + torso part hits at full aim/ESP range.
local killAllShotAt = 0
local function killAllVolley()
	if STATE.inSafeZone() then return 0 end
	local c = getCamera()
	if not c then return 0 end
	local origin = c.CFrame.Position
	local maxRange = math.max(tonumber(OPTS.killAllRange) or 20000,
		tonumber(OPTS.aimMaxDist) or 20000, tonumber(OPTS.espMaxDist) or 3000)
	local hits, targets = {}, {}
	local selfChar = getChar()
	for _, t in ipairs(getTargetChars(false)) do
		-- Hard safety: never target, damage, or fire at the user running Kill All.
		if t.player == LocalPlayer or t.char == selfChar then continue end
		if not t.hum or t.hum.Health <= 0 then continue end
		local parts = {}
		local head = getAimPart(t, "Head")
		local torso = t.char:FindFirstChild("UpperTorso") or t.char:FindFirstChild("Torso") or t.root
		if head then table.insert(parts, head) end
		if torso and torso ~= head then table.insert(parts, torso) end
		for _, part in ipairs(parts) do
			local d = (part.Position - origin).Magnitude
			if d <= maxRange then
				local delta = part.Position - origin
				if delta.Magnitude > 0.01 then
					local surf = serverHitPoint(part, origin, delta.Unit) or part.Position
					table.insert(hits, { Direction = delta.Unit, Hit = part, Position = surf })
				end
			end
		end
		if #parts > 0 then table.insert(targets, t) end
	end
	if #hits == 0 then return 0 end
	local weaponId = GAME_HOOKS.getEquippedWeaponId()
	if not weaponId or not GAME_HOOKS.fireRemote then
		-- No weapon equipped: last-resort local damage attempt (never on self).
		for _, t in ipairs(targets) do
			if t.player ~= LocalPlayer then attemptDamage(t, 60) end
		end
		return #targets
	end
	-- Keep the magazine non-empty so the server never rejects the volley.
	local store = GAME_HOOKS.clientStore
	if store and STATE.refillMag then
		pcall(function()
			local ammo = store.Get("Ammo")
			if type(ammo) == "table" and type(ammo.Mag) == "number" and ammo.Mag <= 0 then
				STATE.refillMag(true)
			end
		end)
	end
	STATE.internalFire = true
	pcall(function()
		GAME_HOOKS.fireRemote:FireServer(weaponId, origin, hits,
			{ Sliding = false, Airborne = false })
	end)
	STATE.internalFire = false
	return #targets
end

registerFeature("Kill All", {
	name = "Kill All", section = trollLeft, icon = ICON.kill,
	mode = "Toggle",
	apply = function(on)
		if on and OPTS.killAllLoop == false then
			killAllShotAt = os.clock()
			killAllVolley()
		end
	end,
	tick = function(dt, f)
		if OPTS.killAllLoop == false then return end
		local now = os.clock()
		local fire = GAME_HOOKS.getWeaponFireInfo()
		local interval = math.max(0.12, math.min((fire and fire.interval) or 0.15, 0.25))
		if now - killAllShotAt < interval then return end
		killAllShotAt = now
		killAllVolley()
	end,
})

trollLeft:Toggle({
	Name = "Kill All Loop", Default = OPTS.killAllLoop,
	Callback = function(v) OPTS.killAllLoop = v end,
}, "KillAllLoop")

trollLeft:Slider({
	Name = "Kill All Range", Default = OPTS.killAllRange, Minimum = 100, Maximum = 20000,
	DisplayMethod = "Round", Precision = 0, Suffix = " studs",
	Callback = function(v) OPTS.killAllRange = v end,
}, "KillAllRange")

local trollSaved = {}
local cageParts = {}
local function clearCage()
	for _, p in ipairs(cageParts) do pcall(function() p:Destroy() end) end
	cageParts = {}
end

registerFeature("Fling Player", {
	name = "Fling", section = trollLeft, icon = ICON.troll,
	mode = "Hold",
	tick = function(dt, f)
		local now = os.clock()
		if now - (OPTS.lastFling or 0) < 0.35 then return end
		local root = getTrollRoot()
		if not root then return end
		OPTS.lastFling = now
		pcall(function()
			root.Velocity = Vector3.new(math.random(-40, 40), 65, math.random(-40, 40))
		end)
	end,
})

registerFeature("Freeze Player", {
	name = "Freeze", section = trollLeft, icon = ICON.lock,
	mode = "Toggle",
	apply = function(on)
		if not on then
			for obj, old in pairs(trollSaved) do
				pcall(function() if obj.Parent then obj.Anchored = old end end)
			end
			table.clear(trollSaved)
		end
	end,
	tick = function(dt, f)
		local root = getTrollRoot()
		if root and not trollSaved[root] then
			trollSaved[root] = root.Anchored
			pcall(function() root.Anchored = true end)
		end
	end,
})

registerFeature("Ragdoll Player", {
	name = "Ragdoll", section = trollLeft, icon = ICON.kill,
	mode = "Toggle",
	apply = function(on)
		local c = getTrollChar()
		if c then pcall(function() c:SetAttribute("Ragdoll", on) end) end
	end,
	tick = function(dt, f)
		local c = getTrollChar()
		if c then pcall(function() c:SetAttribute("Ragdoll", true) end) end
	end,
})

registerFeature("Bring to Me", {
	name = "Bring to Me", section = trollLeft, icon = ICON.tp,
	mode = "Hold",
	tick = function(dt, f)
		local now = os.clock()
		if now - (OPTS.lastBring or 0) < 0.35 then return end
		local root, myRoot = getTrollRoot(), getRoot()
		if not root or not myRoot then return end
		OPTS.lastBring = now
		pcall(function() root.CFrame = myRoot.CFrame * CFrame.new(0, 1, -4) end)
	end,
})

registerFeature("Orbit Target", {
	name = "Orbit Target", section = trollLeft, icon = ICON.fly,
	mode = "Toggle",
	tick = function(dt, f)
		local root, myRoot = getTrollRoot(), getRoot()
		if not root or not myRoot then return end
		antiAimPhase += dt * (OPTS.antiAimSpeed or 1) * 2
		local pos = myRoot.Position + Vector3.new(math.cos(antiAimPhase) * 10, 2, math.sin(antiAimPhase) * 10)
		pcall(function() root.CFrame = CFrame.new(pos) end)
	end,
})

registerFeature("Trap / Cage", {
	name = "Cage Trap", section = trollLeft, icon = ICON.wall,
	mode = "Toggle",
	apply = function(on)
		if not on then clearCage() end
	end,
	tick = function(dt, f)
		if #cageParts > 0 then return end
		local root = getTrollRoot()
		if not root then return end
		local base = root.Position
		local offsets = {
			Vector3.new(5, 0, 0), Vector3.new(-5, 0, 0),
			Vector3.new(0, 0, 5), Vector3.new(0, 0, -5),
		}
		for _, off in ipairs(offsets) do
			local part = Instance.new("Part")
			part.Name = "SoyHubCage"
			part.Anchored = true
			part.CanCollide = true
			part.Transparency = 0.92
			part.Size = off.X ~= 0 and Vector3.new(0.5, 10, 10) or Vector3.new(10, 10, 0.5)
			part.CFrame = CFrame.new(base + off)
			part.Parent = Workspace
			table.insert(cageParts, part)
			table.insert(STATE.featureDrawings, part)
		end
	end,
})

makeHeader(trollRight, "self / fun")

registerFeature("Giant Mode", {
	name = "Giant Mode", section = trollRight, icon = ICON.ghost,
	mode = "Toggle",
	apply = function(on)
		local h = getHumanoid()
		if not h then return end
		if on then
			if savedSelfSizes.H == nil then
				savedSelfSizes = { H = h.HeightScale, W = h.WidthScale, D = h.DepthScale }
			end
			pcall(function()
				h.HeightScale = OPTS.bodyScale
				h.WidthScale = OPTS.bodyScale
				h.DepthScale = OPTS.bodyScale
			end)
		else
			pcall(function()
				h.HeightScale = savedSelfSizes.H or 1
				h.WidthScale = savedSelfSizes.W or 1
				h.DepthScale = savedSelfSizes.D or 1
			end)
		end
	end,
	tick = function(dt, f)
		local h = getHumanoid()
		if h then
			pcall(function()
				h.HeightScale = OPTS.bodyScale
				h.WidthScale = OPTS.bodyScale
				h.DepthScale = OPTS.bodyScale
			end)
		end
	end,
})

trollRight:Slider({
	Name = "Body Scale", Default = 1.6, Minimum = 0.5, Maximum = 3.5,
	DisplayMethod = "Value", Precision = 1, Suffix = "x",
	Callback = function(v) OPTS.bodyScale = v end,
}, "BodyScale")

registerFeature("Invisible / Chameleon", {
	name = "Invisible", section = trollRight, icon = ICON.eyeOff,
	mode = "Toggle",
	apply = function(on)
		local c = getChar()
		if not c then return end
		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
				if not on then
					local key = tostring(p:GetFullName()) .. "|Transparency"
					if STATE.featureSaved[key] ~= nil then pcall(function() p.Transparency = STATE.featureSaved[key] end) end
				else
					saveOriginal(p, "Transparency")
					pcall(function() p.Transparency = 1 end)
				end
			end
		end
	end,
})

registerFeature("Fake Death / Ragdoll", {
	name = "Fake Death", section = trollRight, icon = ICON.skull,
	mode = "Toggle",
	apply = function(on)
		local c, h = getChar(), getHumanoid()
		pcall(function() if c then c:SetAttribute("Ragdoll", on) end end)
		pcall(function() if h then h.PlatformStand = on end end)
	end,
})

-- Spin Bot merged into Anti-Aim modes

registerFeature("Fake [ADMIN] Tag", {
	name = "Admin Tag", section = trollRight, icon = ICON.admin,
	mode = "Toggle",
	apply = function(on)
		if trollBillboard then pcall(function() trollBillboard:Destroy() end) trollBillboard = nil end
		if not on then return end
		local head = getChar() and getChar():FindFirstChild("Head")
		if not head then return end
		local bg = Instance.new("BillboardGui")
		bg.Name = "SoyHubAdminTag"
		bg.Size = UDim2.fromOffset(140, 24)
		bg.StudsOffset = Vector3.new(0, 2.5, 0)
		bg.AlwaysOnTop = true
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = getUIFont(appearance.uiFont)
		lbl.TextSize = 14
		lbl.Text = "[ADMIN] " .. (LocalPlayer and LocalPlayer.Name or "you")
		lbl.TextColor3 = Color3.fromRGB(255, 215, 80)
		lbl.TextStrokeTransparency = 0.3
		lbl.Parent = bg
		bg.Parent = head
		trollBillboard = bg
		table.insert(STATE.featureDrawings, bg)
	end,
})

-- =========================
-- TELEPORT / LIVE LOBBY FEED
-- =========================
makeHeader(trollRight, "teleport / live lobby")
makeHint(trollRight, "live feed", "Everyone currently in the lobby. Left-click a row to teleport to them, right-click to bring them to you.")
trollRight:Dropdown({
	Name = "Teleport To", Search = true, Multi = false, Required = true,
	Options = trollNames, Default = 1,
	Callback = function(v) OPTS.tpTarget = v end,
}, "TrollTeleportTo")
trollRight:Button({
	Name = "Teleport to Target",
	Callback = function()
		local myRoot = getRoot()
		local targetRoot = getTrollRoot()
		if myRoot and targetRoot then
			pcall(function() myRoot.CFrame = targetRoot.CFrame * CFrame.new(0, 2.5, 4) end)
		end
	end,
}, "TrollTeleportBtn")
trollRight:Toggle({
	Name = "Live Lobby Feed", Default = true,
	Callback = function(v) OPTS.trollLiveFeed = v end,
}, "TrollLiveFeed")
OPTS.trollLiveFeed = true

local trollSectionFrame
pcall(function()
	local v = debug.getupvalue(trollRight.Toggle, 1)
	if typeof(v) == "Instance" and v:IsA("GuiObject") then trollSectionFrame = v end
end)
local feedFrame, feedList, feedRows = nil, nil, {}
if trollSectionFrame then
	feedFrame = Instance.new("ScrollingFrame")
	feedFrame.Name = "SoyHubLobbyFeed"
	feedFrame.Size = UDim2.new(1, -4, 0, 176)
	feedFrame.BackgroundTransparency = 1
	feedFrame.BorderSizePixel = 0
	feedFrame.ScrollBarThickness = 3
	feedFrame.CanvasSize = UDim2.new()
	feedFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	feedFrame.AutomaticSize = Enum.AutomaticSize.None
	local feedLayout = Instance.new("UIListLayout")
	feedLayout.Padding = UDim.new(0, 4)
	feedLayout.SortOrder = Enum.SortOrder.LayoutOrder
	feedLayout.Parent = feedFrame
	local feedPad = Instance.new("UIPadding")
	feedPad.PaddingLeft = UDim.new(0, 2)
	feedPad.PaddingRight = UDim.new(0, 2)
	feedPad.PaddingTop = UDim.new(0, 4)
	feedPad.Parent = feedFrame
	feedList = feedFrame
	feedFrame.Parent = trollSectionFrame
	registerCleanup(function() if feedFrame then feedFrame:Destroy() end end)
end
local function makeFeedRow(p)
	local btn = Instance.new("TextButton")
	btn.Name = "Feed_" .. tostring(p.UserId)
	btn.Size = UDim2.new(1, -2, 0, 26)
	btn.BackgroundColor3 = Color3.fromRGB(28, 30, 34)
	btn.BackgroundTransparency = 0.2
	btn.BorderSizePixel = 0
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.TextXAlignment = Enum.TextXAlignment.Left
	btn.TextSize = 12
	btn.Font = getUIFont(appearance.uiFont)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = btn
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 6)
	pad.Parent = btn
	btn.MouseButton1Click:Connect(function()
		local myRoot, targetRoot = getRoot(), p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if myRoot and targetRoot then pcall(function() myRoot.CFrame = targetRoot.CFrame * CFrame.new(0, 2.5, 4) end) end
	end)
	btn.MouseButton2Click:Connect(function()
		local myRoot, targetRoot = getRoot(), p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if myRoot and targetRoot then pcall(function() targetRoot.CFrame = myRoot.CFrame * CFrame.new(0, 2.5, 4) end) end
	end)
	return btn
end
local feedConn = game:GetService("RunService").Heartbeat:Connect(function()
	if not OPTS.trollLiveFeed or activeTabName ~= "Troll" or not feedList or not feedList.Parent then return end
	local now = os.clock()
	if now - (STATE.lastFeedRefresh or 0) < 0.5 then return end
	STATE.lastFeedRefresh = now
	local myRoot = getRoot()
	local active = {}
	for _, p in ipairs(Players:GetPlayers()) do
		active[p.UserId] = true
		local row = feedRows[p.UserId]
		if not row or row.Parent ~= feedList then
			row = makeFeedRow(p)
			row.Parent = feedList
			feedRows[p.UserId] = row
		end
		local tr = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		local dist = (myRoot and tr) and math.floor((tr.Position - myRoot.Position).Magnitude) or -1
		local team = tostring(p:GetAttribute("Team") or "")
		local tag = p == LocalPlayer and " [YOU]" or ""
		row.Text = p.Name .. tag .. "  |  " .. (team ~= "" and team or "?") .. "  |  " .. dist .. "m  (TP / Bring)"
	end
	for uid, row in pairs(feedRows) do
		if not active[uid] then row:Destroy() feedRows[uid] = nil end
	end
end)
registerCleanup(feedConn)

end

do
-- =========================
-- HVH TAB
-- =========================
local hvhLeft = makeSection("HVH", "Left")
local hvhRight = makeSection("HVH", "Right")

makeHeader(hvhLeft, "anti-aim / defense")
makeHint(hvhLeft, "hvh", "Client-side defensive & angle manipulation. Visual spin/jitter uses your character rig, never the camera.")

local aaBodyGyro = nil
local aaRandNext, aaRandYaw, aaRandPitch = 0, 0, 0
local function aaPitchAngle()
	local m = OPTS.aaPitch or "None"
	if m == "Down" then return math.rad(89) end
	if m == "Up" then return math.rad(-89) end
	if m == "Jitter" then return math.rad(math.random(-89, 89)) end
	if m == "Random" then return math.rad(math.random(-45, 45)) end
	if m == "Forward" then return math.rad(0) end
	return 0
end
OPTS.aaShowLocal = false
registerFeature("Anti-Aim", {
	name = "Anti-Aim", section = hvhLeft, icon = ICON.anti,
	mode = "Toggle",
	apply = function(on)
		if aaBodyGyro then pcall(function() aaBodyGyro:Destroy() end) aaBodyGyro = nil end
		local hum = getHumanoid()
		if hum then pcall(function() hum.AutoRotate = not (on and OPTS.aaShowLocal) end) end
		if not on then return end
		local root = getRoot()
		if not root then return end
		aaBodyGyro = Instance.new("BodyGyro")
		aaBodyGyro.Name = "SoyHubAntiAim"
		aaBodyGyro.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
		aaBodyGyro.P = 3000
		aaBodyGyro.D = 220
		aaBodyGyro.Parent = root
		table.insert(STATE.featureDrawings, aaBodyGyro)
	end,
	tick = function(dt, f)
		local root = getRoot()
		if not root then return end
		if not aaBodyGyro or aaBodyGyro.Parent ~= root then f.cfg.apply(true, f) end
		local hum = getHumanoid()
		if hum then pcall(function() hum.AutoRotate = not OPTS.aaShowLocal end) end
		antiAimPhase += dt * (OPTS.antiAimSpeed or 1) * 4
		local mode = OPTS.antiAimMode
		local yawAngle
		local c = getCamera()
		local look = c and c.CFrame.LookVector or Vector3.new(0, 0, -1)
		local baseYaw = math.atan2(-look.X, -look.Z)
		if mode == "Jitter" then
			yawAngle = baseYaw + math.sin(antiAimPhase * 2.5) * 1.6 + (math.random(-1, 1) * 0.08)
		elseif mode == "Spin" or mode == "Spinbot" then
			yawAngle = antiAimPhase
		elseif mode == "Spinbot (Slow)" then
			yawAngle = antiAimPhase * 0.35
		elseif mode == "Spinbot (Fast)" then
			yawAngle = antiAimPhase * 1.8
		elseif mode == "Reverse" or mode == "Backwards" then
			yawAngle = baseYaw + math.pi
		elseif mode == "Snap" then
			yawAngle = baseYaw + ((math.floor(antiAimPhase * 1.5) % 2 == 0) and math.pi * 0.5 or -math.pi * 0.5)
		elseif mode == "Left" then
			yawAngle = baseYaw + math.rad(90)
		elseif mode == "Right" then
			yawAngle = baseYaw - math.rad(90)
		elseif mode == "Static" then
			yawAngle = baseYaw + math.rad(OPTS.aaYawOffset or 0)
		elseif mode == "Randomised" then
			-- Constantly spam fresh random pitch + yaw. Insanity slider controls both
			-- how wide the angles swing and how fast they snap.
			local now = os.clock()
			local insanity = math.clamp(tonumber(OPTS.aaInsanity) or 6, 1, 10)
			local rate = math.max(2, (OPTS.antiAimSpeed or 1) * insanity * 4)
			if now >= aaRandNext then
				aaRandNext = now + 1 / rate
				local spread = insanity / 10
				aaRandYaw = baseYaw + (math.random() * 2 - 1) * math.pi * (0.25 + 0.75 * spread)
				aaRandPitch = math.rad((math.random() * 2 - 1) * (15 + 74 * spread))
			end
			yawAngle = aaRandYaw
		else
			yawAngle = baseYaw + math.pi * 0.5
		end
		local pitch = (mode == "Randomised") and aaRandPitch or aaPitchAngle()
		if aaBodyGyro then
			pcall(function() aaBodyGyro.CFrame = CFrame.new(root.Position) * CFrame.Angles(pitch, yawAngle, 0) end)
		end
	end,
})

hvhLeft:Dropdown({
	Name = "AA Mode", Search = false, Multi = false, Required = true,
	Options = { "Jitter", "Spin", "Spinbot (Slow)", "Spinbot (Fast)", "Reverse", "Snap", "Left", "Right", "Static", "Randomised" }, Default = 4,
	Callback = function(v) OPTS.antiAimMode = v end,
}, "AntiAimMode")
hvhLeft:Dropdown({
	Name = "Pitch", Search = false, Multi = false, Required = true,
	Options = { "None", "Down", "Up", "Jitter", "Random", "Forward" }, Default = 1,
	Callback = function(v) OPTS.aaPitch = v end,
}, "AAPitch")
hvhLeft:Slider({
	Name = "Yaw Offset", Default = 0, Minimum = -180, Maximum = 180,
	DisplayMethod = "Round", Precision = 0, Suffix = " deg",
	Callback = function(v) OPTS.aaYawOffset = v end,
}, "AAYawOffset")
hvhLeft:Slider({
	Name = "AA Speed / Spin Speed", Default = 1, Minimum = 0.2, Maximum = 8,
	DisplayMethod = "Value", Precision = 1, Suffix = "x",
	Callback = function(v) OPTS.antiAimSpeed = v end,
}, "AntiAimSpeed")
hvhLeft:Slider({
	Name = "AA Randomised Insanity", Default = OPTS.aaInsanity or 6, Minimum = 1, Maximum = 10,
	DisplayMethod = "Round", Precision = 0, Suffix = "/10",
	Callback = function(v) OPTS.aaInsanity = v end,
}, "AAInsanity")
hvhLeft:Toggle({ Name = "Show Anti-Aim (Local)", Default = true, Callback = function(v)
	OPTS.aaShowLocal = v
	local hum = getHumanoid()
	local on = FEATURES["Anti-Aim"] and FEATURES["Anti-Aim"].active
	if hum then pcall(function() hum.AutoRotate = not (on and v) end) end
end }, "AAShowLocal")

registerFeature("Anti-Hit / Anti-Backtrack", {
	name = "Anti-Hit", section = hvhLeft, icon = ICON.shieldOff,
	mode = "Toggle",
	tick = function(dt, f)
		local c, h = getChar(), getHumanoid()
		if c then pcall(function() c:SetAttribute("Ragdoll", false) end) end
		if h and h.PlatformStand then pcall(function() h.PlatformStand = false end) end
	end,
})

-- Unkillable / God Mode: combines local damage/downed/ragdoll lockdown with the
-- confirmed server-side escape endpoints (Player.Respawn + Team.ToHQ) so other
-- scripts (or the game) cannot keep you downed, jailed or dead.
registerFeature("Unkillable / God Mode", {
	name = "Unkillable / God Mode", section = hvhLeft, icon = ICON.admin,
	mode = "Toggle",
	tick = function(dt, f)
		local now = os.clock()
		if now - (OPTS.lastGodTick or 0) < 0.05 then return end
		OPTS.lastGodTick = now
		local c, h, root = getChar(), getHumanoid(), getRoot()
		if c then
			pcall(function()
				if c:GetAttribute("Downed") == true then c:SetAttribute("Downed", false) end
				if c:GetAttribute("Ragdoll") == true then c:SetAttribute("Ragdoll", false) end
				if c:GetAttribute("Dead") == true then c:SetAttribute("Dead", false) end
			end)
		end
		if h then
			pcall(function()
				if h.PlatformStand then h.PlatformStand = false end
				if h.Health < h.MaxHealth then h.Health = h.MaxHealth end
			end)
		end
		if root and root.Velocity.Magnitude > 120 then
			pcall(function() root.Velocity = Vector3.zero end)
		end
		pcall(function()
			if LocalPlayer:GetAttribute("Selected") ~= false then LocalPlayer:SetAttribute("Selected", false) end
		end)
		local jailed = LocalPlayer:GetAttribute("Jailed") == true
			or (tonumber(LocalPlayer:GetAttribute("JailUntil")) or 0) > os.time()
		local downed = c and c:GetAttribute("Downed") == true or false
		if (jailed or downed or (h and h.Health <= 0)) and now - (OPTS.lastGodEsc or 0) > 1.2 then
			OPTS.lastGodEsc = now
			if jailed or downed then pcall(function() GAME_HOOKS.netInvoke("Player.Respawn") end) end
			pcall(function() GAME_HOOKS.netInvoke("Team.ToHQ") end)
		end
	end,
})

registerFeature("Anti-Selection", {
	name = "Anti-Select", section = hvhLeft, icon = ICON.novis,
	mode = "Toggle",
	apply = function(on)
		if LocalPlayer then
			pcall(function() LocalPlayer:SetAttribute("Selected", not on) end)
		end
	end,
})

registerFeature("Fake Lag / Desync", {
	name = "Fake Lag", section = hvhLeft, icon = ICON.ghost,
	mode = "Toggle",
	tick = function(dt, f)
		local root = getRoot()
		if not root then return end
		OPTS.desyncOffset = OPTS.desyncOffset or 0
		OPTS.desyncOffset = OPTS.desyncOffset + dt * 8
		if math.floor(OPTS.desyncOffset) % 2 == 0 then
			local dir = Vector3.new(math.sin(OPTS.desyncOffset), 0, math.cos(OPTS.desyncOffset)) * 0.4
			pcall(function() root.CFrame = root.CFrame + dir end)
		end
	end,
})

registerFeature("Anti-Fling / No Velocity", {
	name = "Anti-Fling", section = hvhLeft, icon = ICON.norecoil,
	mode = "Toggle",
	tick = function(dt, f)
		local root = getRoot()
		if not root then return end
		if root.Velocity.Magnitude > 60 then
			pcall(function() root.Velocity = Vector3.zero end)
		end
	end,
})

makeHeader(hvhRight, "bullet manipulation")

registerFeature("Magic Bullet", {
	name = "Magic Bullet", section = hvhRight, icon = ICON.magic,
	mode = "Toggle",
	apply = function(on) OPTS.magicBullet = on end,
})

registerFeature("Bullet Manipulator", {
	name = "Bullet Manip", section = hvhRight, icon = ICON.silent,
	mode = "Toggle",
	apply = function(on) OPTS.bulletManipulator = on end,
})

hvhRight:Dropdown({
	Name = "Magic Hitpart", Search = false, Multi = false, Required = true,
	Options = { "Head", "HumanoidRootPart", "UpperTorso", "Closest Part" }, Default = 1,
	Callback = function(v) OPTS.magicPart = v end,
}, "MagicPart")

registerFeature("Backtrack", {
	name = "Backtrack", section = hvhRight, icon = ICON.wall,
	mode = "Toggle",
	apply = function(on) OPTS.backtrack = on; if not on then table.clear(backtrackHistory) end end,
	tick = function(dt, f)
		if not OPTS.backtrack then return end
		for _, t in ipairs(getTargetChars(false)) do
			local list = backtrackHistory[t.player.UserId] or {}
			table.insert(list, { pos = t.root.Position, part = t.head or t.root, t = os.clock() })
			while #list > 0 and os.clock() - list[1].t > 0.35 do table.remove(list, 1) end
			backtrackHistory[t.player.UserId] = list
		end
	end,
})

registerFeature("Self Hitbox Minimize", {
	name = "Self Hitbox", section = hvhRight, icon = ICON.hbe,
	mode = "Toggle",
	apply = function(on)
		local c = getChar()
		if not c then return end
		if on then
			for _, name in ipairs({ "Head", "HumanoidRootPart" }) do
				local p = c:FindFirstChild(name)
				if p and p:IsA("BasePart") then
					saveOriginal(p, "Size")
					pcall(function() p.Size = STATE.featureSaved[tostring(p:GetFullName()) .. "|Size"] * 0.45 end)
				end
			end
		else
			for _, name in ipairs({ "Head", "HumanoidRootPart" }) do
				local p = c:FindFirstChild(name)
				if p and p:IsA("BasePart") then
					local key = tostring(p:GetFullName()) .. "|Size"
					if STATE.featureSaved[key] then pcall(function() p.Size = STATE.featureSaved[key] end) end
				end
			end
		end
	end,
})

registerFeature("Anti-Aim Angle Visual", {
	name = "AA Visual", section = hvhRight, icon = ICON.fov,
	mode = "Toggle",
	apply = function(on) if not on then hideDrawGroup("AA") end end,
	tick = function(dt, f)
		local root, c = getRoot(), getCamera()
		if not root or not c then return end
		local k = "yaw"
		local pos = c:WorldToViewportPoint(root.Position)
		local dir = Vector2.new(math.sin(antiAimPhase), -math.cos(antiAimPhase)) * 45
		setDraw(getDraw("AA", k, "Line"), {
			From = Vector2.new(pos.X, pos.Y), To = Vector2.new(pos.X + dir.X, pos.Y + dir.Y),
			Color = appearance.accent, Thickness = 1, Transparency = 0.3,
		})
	end,
})

end

do
-- =========================
-- MISC TAB
-- =========================
local miscLeft = makeSection("Misc", "Left")
local miscRight = makeSection("Misc", "Right")

makeHeader(miscLeft, "automation")
makeHint(miscLeft, "utility", "Universal automation + game-specific ROB RUNNER remotes. Right-click toggles for mode / bind.")

registerFeature("Instant Interact", {
	name = "Fast Interact", section = miscLeft, icon = ICON.interact,
	mode = "Toggle",
	apply = function(on)
		if on then
			for _, p in ipairs(Workspace:GetDescendants()) do
				if p:IsA("ProximityPrompt") then
					saveOriginal(p, "HoldDuration")
					pcall(function() p.HoldDuration = 0 end)
				end
			end
		else
			for _, p in ipairs(Workspace:GetDescendants()) do
				if p:IsA("ProximityPrompt") then
					local key = tostring(p:GetFullName()) .. "|HoldDuration"
					if STATE.featureSaved[key] ~= nil then pcall(function() p.HoldDuration = STATE.featureSaved[key] end) end
				end
			end
		end
	end,
	tick = function(dt, f)
		-- Throttled: scanning all of Workspace every frame caused huge frame drops.
		local now = os.clock()
		if now - (STATE.lastPromptScan or 0) < 0.5 then return end
		STATE.lastPromptScan = now
		for _, p in ipairs(Workspace:GetDescendants()) do
			if p:IsA("ProximityPrompt") and p.HoldDuration > 0 then
				saveOriginal(p, "HoldDuration")
				pcall(function() p.HoldDuration = 0 end)
			end
		end
	end,
})

local ROB_ACTION_WORDS = {
	"drill", "rob", "loot", "steal", "grab", "bag", "crack", "smash", "cut", "hack",
	"pick", "pull", "scoop", "empty", "take", "plant", "blow", "breach", "search", "shake", "open",
}
local function isRobPrompt(obj)
	if not obj or not obj.Enabled then return false end
	local txt = string.lower((obj.ActionText or "") .. " " .. (obj.ObjectText or "") .. " " .. (obj.Name or ""))
	local p = obj.Parent
	local lootAttr = p and p:GetAttribute("Loot")
	if lootAttr or obj:GetAttribute("Kind") == "Robbery" then return true end
	for _, w in ipairs(ROB_ACTION_WORDS) do if txt:find(w, 1, true) then return true end end
	return false
end
registerFeature("Auto-Rob / Auto-Drill", {
	name = "Auto-Rob", section = miscLeft, icon = ICON.auto,
	mode = "Toggle",
	tick = function(dt, f)
		local now = os.clock()
		if now - (OPTS.lastAutoRob or 0) < 0.25 then return end
		OPTS.lastAutoRob = now
		local root = getRoot()
		if not root then return end
		local CS = game:GetService("CollectionService")
		local prompts = {}
		for _, inst in ipairs(CS:GetTagged("LootPoint")) do
			local pr = inst:FindFirstChildOfClass("ProximityPrompt") or inst:FindFirstChildWhichIsA("ProximityPrompt", true)
			if pr then table.insert(prompts, pr) end
		end
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj:IsA("ProximityPrompt") then table.insert(prompts, obj) end
		end
		local seen = {}
		for _, obj in ipairs(prompts) do
			if not seen[obj] and isRobPrompt(obj) then
				seen[obj] = true
				local p = obj.Parent
				local d = (p and p:IsA("BasePart") and root) and (p.Position - root.Position).Magnitude or 999
				if d <= (obj.MaxActivationDistance + 8) then
					pcall(function() fireproximityprompt(obj, 0) end)
				end
			end
		end
	end,
})

registerFeature("Remote Loot / Vacuum", {
	name = "Loot Vacuum", section = miscLeft, icon = ICON.loot,
	mode = "Toggle",
	tick = function(dt, f)
		local now = os.clock()
		if now - (OPTS.lastVacuum or 0) < 0.5 then return end
		OPTS.lastVacuum = now
		local root = getRoot()
		if not root then return end
		-- Server exposes ground bags (including divided fence cash stacks) via Inv.Ground
		for _, b in ipairs(STATE.getGroundBags()) do
			local id = b.Id or b.BagId or b.Uid
			local pos = STATE.bagPos(b)
			local nearPlayer = pos and (pos - root.Position).Magnitude <= 35
			local nearCar = pos and select(1, STATE.getVehicleNear(pos, 35)) or false
			if id and (nearPlayer or nearCar) then
				pcall(function() GAME_HOOKS.netInvoke("Inv.TakeAll", id) end)
			end
		end
		local CS = game:GetService("CollectionService")
		local prompts = {}
		for _, tag in ipairs({ "DroppedBag", "LootPoint" }) do
			for _, inst in ipairs(CS:GetTagged(tag)) do
				local pr = inst:FindFirstChildOfClass("ProximityPrompt") or inst:FindFirstChildWhichIsA("ProximityPrompt", true)
				if pr then table.insert(prompts, pr) end
			end
		end
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj:IsA("ProximityPrompt") then table.insert(prompts, obj) end
		end
		local seen = {}
		for _, obj in ipairs(prompts) do
			if not seen[obj] and obj.Enabled then
				seen[obj] = true
				local kind = string.lower(tostring(obj:GetAttribute("Kind") or ""))
				local task = string.lower(tostring(obj:GetAttribute("Task") or ""))
				local txt = string.lower((obj.ActionText or "") .. " " .. (obj.ObjectText or ""))
				if kind == "loot" or kind == "cargo" or task == "grab" or txt:find("pick up") or txt:find("take") then
					local p = obj.Parent
					if p and p:IsA("BasePart") and (p.Position - root.Position).Magnitude < 32 then
						pcall(function() fireproximityprompt(obj, 0) end)
					end
				end
			end
		end
	end,
})

local function grabFenceTableCash()
	local fpos = STATE.getFenceLocation()
	local root = getRoot()
	for _, b in ipairs(STATE.getGroundBags()) do
		local id = b.Id or b.BagId or b.Uid
		local pos = STATE.bagPos(b)
		if id and (not fpos or not pos or (pos - fpos).Magnitude <= 45) then
			pcall(function() GAME_HOOKS.netInvoke("Inv.TakeAll", id) end)
		end
	end
	local CS = game:GetService("CollectionService")
	for _, inst in ipairs(CS:GetTagged("DroppedBag")) do
		local pr = inst:FindFirstChildWhichIsA("ProximityPrompt", true)
		local p = pr and pr.Parent
		if pr and pr.Enabled and p and p:IsA("BasePart") and root
			and (p.Position - root.Position).Magnitude <= 32 then
			pcall(function() fireproximityprompt(pr, 0) end)
		end
	end
end
STATE.grabFenceTableCash = grabFenceTableCash

registerFeature("Auto-Sell / Remote Fence", {
	name = "Auto-Sell", section = miscLeft, icon = ICON.money,
	mode = "Toggle",
	tick = function(dt, f)
		local now = os.clock()
		if now - (OPTS.lastSell or 0) < 1.5 then return end
		OPTS.lastSell = now
		local info = STATE.getFenceInfo()
		local bag = tonumber(info.bag) or 0
		local offer = tonumber(info.offer) or 0
		local near = STATE.isNearFence(45)
		if near then
			local tableCash = STATE.getFenceTableCash()
			if tableCash > 0 then grabFenceTableCash() end
			if (bag > 0 or offer > 0) and now - (OPTS.lastFenceSell or 0) >= 2.0 then
				OPTS.lastFenceSell = now
				local res = GAME_HOOKS.netInvoke("Fence.Sell")
				if type(res) == "table" and res.ok then
					STATE.invalidateFenceCache()
					if res.table then task.delay(1.0, grabFenceTableCash) end
				end
			end
		end
		local root = getRoot()
		if not root then return end
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj:IsA("ProximityPrompt") and obj.Enabled then
				local txt = string.lower((obj.ActionText or "") .. " " .. (obj.ObjectText or "") .. " " .. (obj.Name or ""))
				if string.find(txt, "sell") or string.find(txt, "fence") then
					local p = obj.Parent
					local d = (p and p:IsA("BasePart") and root) and (p.Position - root.Position).Magnitude or 999
					if d <= (obj.MaxActivationDistance + 10) then
						pcall(function() fireproximityprompt(obj, 0) end)
					end
				end
			end
		end
	end,
})

-- ROB RUNNERS sets Client.AFK = true after 150s without UserInputService.InputBegan.
-- Stay awake from injection even with the menu open: direct Client.AFK=false plus
-- harmless synthetic Alt taps, running independently of the Anti-AFK switch.
STATE.keepAwake = function()
	pcall(function()
		if GAME_HOOKS.actionRemote then GAME_HOOKS.netInvoke("Client.AFK", false) end
		if type(keypress) == "function" and type(keyrelease) == "function" then
			keypress(0x12)
			task.wait(0.03)
			keyrelease(0x12)
		end
	end)
end
STATE.keepAwake()
STATE.antiAfkLoop = game:GetService("RunService").Heartbeat:Connect(function()
	local now = os.clock()
	if now - (STATE.lastKeepAwake or 0) < 12 then return end
	STATE.lastKeepAwake = now
	if LocalPlayer:GetAttribute("AFK") == true then
		pcall(function() GAME_HOOKS.netInvoke("Client.AFK", false) end)
	end
	STATE.keepAwake()
end)

registerFeature("Anti-AFK", {
	name = "Anti-AFK", section = miscLeft, icon = ICON.afk,
	mode = "Toggle", default = true,
	tick = function(dt, f)
		local now = os.clock()
		if now - afkLast < 12 then return end
		afkLast = now
		STATE.keepAwake()
	end,
})

makeHeader(miscRight, "tools & servers")

miscRight:Button({
	Name = "HQ Warp (Instant)",
	Callback = function()
		pcall(function() GAME_HOOKS.netInvoke("Team.ToHQ") end)
	end,
}, "HQWarp")

miscRight:Button({
	Name = "Server Hop",
	Callback = function()
		task.spawn(function()
			local ok, result = pcall(function()
				local url = "https://games.roblox.com/v1/games/" .. tostring(game.PlaceId) .. "/servers/Public?sortOrder=Asc&limit=100"
				local data = HttpService:JSONDecode(HttpService:GetAsync(url))
				local best, bestCount = nil, math.huge
				for _, s in ipairs(data.data or {}) do
					if s.playing < bestCount and s.id ~= game.JobId then
						best, bestCount = s.id, s.playing
					end
				end
				return best
			end)
			if ok and result then
				pcall(function() game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, result, LocalPlayer) end)
			else
				Window:Notify({ Title = "SOYHUB", Description = "server hop failed: " .. tostring(result), Lifetime = 4 })
			end
		end)
	end,
}, "ServerHop")

miscRight:Button({
	Name = "Load IY",
	Callback = function()
		pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/EdgeIY/infiniteyield/master/source"))() end)
	end,
}, "LoadIY")

miscRight:Button({
	Name = "Open Dex",
	Callback = function()
		pcall(function() loadstring(game:HttpGet("https://raw.githubusercontent.com/InfiniteYield/Dex/main/dex.lua"))() end)
	end,
}, "OpenDex")

local function updateSpectators()
	local c = getCamera()
	if not c or not OPTS.spectatorList then hideDrawGroup("SPEC"); return end
	local used = {}
	local idx = 0
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer and p.Character then
			local head = p.Character:FindFirstChild("Head")
			if head then
				local vp, ok = c:WorldToViewportPoint(head.Position + Vector3.new(0, 1.4, 0))
				if ok and vp.Z > 0 then
					idx += 1
					local k = "spec" .. idx
					setDraw(getDraw("SPEC", k, "Text"), {
						Text = "o " .. p.Name, Position = Vector2.new(vp.X, vp.Y),
						Color = Color3.fromRGB(190, 210, 230), Size = 9,
						Font = getVisualFont(appearance.espFont), Outline = true, Center = true, Transparency = 0.35,
					})
					used[k] = true
				end
			end
		end
	end
	for k, d in pairs(drawPool()["SPEC"] or {}) do
		if not used[k] then pcall(function() d.Visible = false end) end
	end
end
registerFeature("Spectator / Overhead Tags", {
	name = "Overhead Tags", section = miscRight, icon = ICON.player,
	mode = "Toggle",
	apply = function(on) if not on then hideDrawGroup("SPEC") end end,
	tick = updateSpectators,
})

end

do
-- =========================
-- SETTINGS FEATURES (watermark / panic / privacy)
-- =========================
wmGui = Instance.new("ScreenGui")
wmGui.Name = "SoyHubWatermark"
wmGui.ResetOnSpawn = false
wmGui.IgnoreGuiInset = true
wmGui.DisplayOrder = 900
wmGui.Enabled = false
wmGui.Parent = gethui() or game:GetService("CoreGui")
STATE.watermarkGui = wmGui

wmLabel = Instance.new("TextLabel")
pcall(function() wmLabel.BackgroundColor3 = Color3.fromRGB(8, 10, 12) end)
wmLabel.BackgroundTransparency = 0.3
wmLabel.BorderSizePixel = 0
wmLabel.Font = getUIFont(appearance.uiFont)
wmLabel.TextSize = 12
wmLabel.TextXAlignment = Enum.TextXAlignment.Left
wmLabel.TextYAlignment = Enum.TextYAlignment.Center
wmLabel.TextColor3 = appearance.accent or Color3.fromRGB(92,255,138)
wmLabel.Position = UDim2.fromOffset(12, 8)
wmLabel.AutomaticSize = Enum.AutomaticSize.XY
wmLabel.Size = UDim2.new(0, 0, 0, 22)
wmLabel.ZIndex = 10
wmLabel.Parent = wmGui

wmStroke = Instance.new("UIStroke")
wmStroke.Color = appearance.accent or Color3.fromRGB(92,255,138)
wmStroke.Thickness = 1
wmStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
wmStroke.Parent = wmLabel

local fpsFrames, fpsLast, fpsValue = 0, os.clock(), 60
registerCleanup(RunService.Heartbeat:Connect(function()
	fpsFrames += 1
	local now = os.clock()
	if now - fpsLast >= 0.5 then
		fpsValue = math.floor(fpsFrames / (now - fpsLast))
		fpsFrames, fpsLast = 0, now
	end
	if wmGui.Enabled and now - (OPTS.lastWm or 0) > 0.3 then
		OPTS.lastWm = now
		local names = {}
		for _, f in ipairs(featureOrder) do
			if f.active then table.insert(names, f.name) end
		end
		wmLabel.Text = "SOYHUB | " .. (#names > 0 and table.concat(names, ", ") or "idle") .. " | " .. fpsValue .. " fps | " .. os.date("%H:%M:%S")
	end
end))

registerFeature("Watermark & FPS Counter", {
	name = "Watermark", section = settingsLeft, icon = ICON.settings,
	mode = "Toggle",
	apply = function(on) pcall(function() wmGui.Enabled = on end) end,
})

OPTS.panicKey = Enum.KeyCode.RightAlt
settingsLeft:Keybind({
	Name = "Panic Key",
	Default = OPTS.panicKey,
	Callback = function() end,
	onBinded = function(bind)
		if bind and bind.EnumType == Enum.KeyCode then OPTS.panicKey = bind end
	end,
}, "PanicKeybind")

registerCleanup(UserInputService.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == OPTS.panicKey then
		restoreAllFeatures()
		pcall(function() Window:SetState(false) end)
		Window:Notify({ Title = "SOYHUB", Description = "panic: all features disabled", Lifetime = 3 })
	end
end))

registerFeature("Streamer Mode / Hide Names", {
	name = "Streamer Mode", section = settingsLeft, icon = ICON.eyeOff,
	mode = "Toggle",
	apply = function(on)
		OPTS.streamerMode = on
		if on then
			if wmGui then wmGui.Enabled = false end
			if LocalPlayer then
				pcall(function()
					LocalPlayer.DisplayName = "Player"
					LocalPlayer.Name = "Player"
				end)
			end
			hideDrawGroup("ESP")
			hideDrawGroup("LOOT")
		end
	end,
})

do
antiKickHook = nil
registerFeature("Spoof / Anti-Kick Hook", {
	name = "Anti-Kick", section = settingsLeft, icon = ICON.shieldOff,
	mode = "Toggle",
	apply = function(on)
		if on and not antiKickHook then
			local orig, hookFn
			hookFn = function(self, method, ...)
				if self == LocalPlayer and typeof(method) == "string" and string.lower(method) == "kick" then
					if FEATURES["Spoof / Anti-Kick Hook"] and FEATURES["Spoof / Anti-Kick Hook"].active and not checkcaller() then
						return true
					end
				end
				return orig(self, method, ...)
			end
			local ok, res = pcall(function() return hookmetamethod(LocalPlayer, "__namecall", hookFn) end)
			if ok then
				antiKickHook = res
				registerCleanup(function()
					if antiKickHook then
						pcall(function() hookmetamethod(LocalPlayer, "__namecall", antiKickHook) end)
						antiKickHook = nil
					end
				end)
			end
		end
	end,
})
end

end

do
-- =========================
-- ROB RUNNER GAME WIRING
-- =========================
function wrapFeature(id, newApply, newTick)
	local f = FEATURES[id]
	if not f then return end
	local oldApply, oldTick = f.cfg.apply, f.cfg.tick
	if newApply then
		f.cfg.apply = function(on, feat)
			newApply(on, feat)
			if oldApply then pcall(oldApply, on, feat) end
		end
	end
	if newTick then
		f.cfg.tick = function(dt, feat)
			newTick(dt, feat)
			if oldTick then pcall(oldTick, dt, feat) end
		end
	end
end

local MV = GAME_HOOKS.gameConfig and GAME_HOOKS.gameConfig.Movement
local speedKeys = { "WalkSpeed", "SprintSpeed", "AimSpeed", "CrouchSpeed", "AirSpeedCap", "SlideStartSpeed", "SlideMinSpeed", "DiveSpeed" }
local savedMove = nil
wrapFeature("Speed Hack", function(on)
	if not MV then return end
	if on then
		if not savedMove then
			savedMove = {}
			for _, k in ipairs(speedKeys) do savedMove[k] = MV[k] end
		end
		for _, k in ipairs(speedKeys) do MV[k] = OPTS.speedValue end
	elseif savedMove then
		for k, v in pairs(savedMove) do MV[k] = v end
		savedMove = nil
	end
end, function()
	if not MV or not savedMove then return end
	for _, k in ipairs(speedKeys) do
		if MV[k] ~= OPTS.speedValue then MV[k] = OPTS.speedValue end
	end
	local h = getHumanoid()
	if h and h.WalkSpeed ~= OPTS.speedValue then pcall(function() h.WalkSpeed = OPTS.speedValue end) end
end)

local savedJumpPower = nil
wrapFeature("High Jump", function(on)
	if not MV then return end
	if on then
		if savedJumpPower == nil then savedJumpPower = MV.JumpPower end
		MV.JumpPower = OPTS.jumpPower
		local h = getHumanoid()
		if h then pcall(function() h.UseJumpPower = true; h.JumpPower = OPTS.jumpPower end) end
	elseif savedJumpPower ~= nil then
		MV.JumpPower = savedJumpPower
		savedJumpPower = nil
	end
end, function()
	if MV and savedJumpPower ~= nil then MV.JumpPower = OPTS.jumpPower end
end)

wrapFeature("Infinite Stamina", nil, function()
	local api = GAME_HOOKS.getMovementApi()
	if api and type(api.Refill) == "function" then pcall(function() api.Refill() end) end
end)

local savedRagdollAttr = nil
wrapFeature("Anti-Ragdoll / No Fall Damage", function(on)
	local c = getChar()
	if not c then return end
	if on then
		if savedRagdollAttr == nil then savedRagdollAttr = c:GetAttribute("Ragdoll") end
		pcall(function() c:SetAttribute("Ragdoll", false) end)
	else
		pcall(function() c:SetAttribute("Ragdoll", savedRagdollAttr) end)
		savedRagdollAttr = nil
	end
end, function()
	local c = getChar()
	if c and c:GetAttribute("Ragdoll") then pcall(function() c:SetAttribute("Ragdoll", false) end) end
	local h = getHumanoid()
	if h and h.PlatformStand then pcall(function() h.PlatformStand = false end) end
end)

local savedActionSpeed = nil
wrapFeature("Instant Interact", function(on)
	if on then
		if savedActionSpeed == nil then savedActionSpeed = LocalPlayer:GetAttribute("ActionSpeed") end
		pcall(function() LocalPlayer:SetAttribute("ActionSpeed", 0.8) end)
	else
		pcall(function() LocalPlayer:SetAttribute("ActionSpeed", savedActionSpeed) end)
		savedActionSpeed = nil
	end
end)

local savedRecoil = {}
wrapFeature("No Recoil", function(on)
	local cfgs = GAME_HOOKS.weaponConfigs and GAME_HOOKS.weaponConfigs.List
	if not cfgs then return end
	if on then
		for id, w in pairs(cfgs) do
			local rec = type(w) == "table" and type(w.Recoil) == "table" and w.Recoil or nil
			if rec and savedRecoil[id] == nil then
				savedRecoil[id] = { Vertical = rec.Vertical, Horizontal = rec.Horizontal }
				pcall(function() rec.Vertical = 0; rec.Horizontal = 0 end)
			end
		end
	else
		for id, saved in pairs(savedRecoil) do
			local rec = type(cfgs[id]) == "table" and cfgs[id].Recoil or nil
			if rec then pcall(function() rec.Vertical = saved.Vertical; rec.Horizontal = saved.Horizontal end) end
		end
		table.clear(savedRecoil)
	end
end)

local savedSpread = {}
wrapFeature("No Spread", function(on)
	local cfgs = GAME_HOOKS.weaponConfigs and GAME_HOOKS.weaponConfigs.List
	if not cfgs then return end
	if on then
		for id, w in pairs(cfgs) do
			if type(w) == "table" and savedSpread[id] == nil then
				savedSpread[id] = {
					HipSpread = w.HipSpread, AimSpread = w.AimSpread,
					SpreadPerShot = w.SpreadPerShot, MaxSpread = w.MaxSpread,
				}
				pcall(function() w.HipSpread = 0; w.AimSpread = 0; w.SpreadPerShot = 0; w.MaxSpread = 0 end)
			end
		end
	else
		for id, saved in pairs(savedSpread) do
			local w = cfgs[id]
			if w then
				pcall(function()
					w.HipSpread = saved.HipSpread; w.AimSpread = saved.AimSpread
					w.SpreadPerShot = saved.SpreadPerShot; w.MaxSpread = saved.MaxSpread
				end)
			end
		end
		table.clear(savedSpread)
	end
end)

-- Smart extended-hitbox acquisition (no camera snap): project the HBE box of each
-- target and instantly prefer the closest VISIBLE box intersecting the FOV ring.
-- Visibility is checked against the near surface of the expanded box so a wall
-- just short of the real part center doesn't hide a visible extended hitbox.
STATE.smartSilentTarget = function(mp)
	local now = os.clock()
	if STATE.smartCacheUntil and now < STATE.smartCacheUntil and STATE.smartCacheMp == mp then
		return STATE.smartCacheVal
	end
	local cam = getCamera()
	if not cam then return nil end
	local fov = tonumber(OPTS.fovRadius) or 120
	local studs = tonumber(OPTS.hitboxExpand) or 0
	local hbeOn = FEATURES["Hitbox Expander (HBE)"] and FEATURES["Hitbox Expander (HBE)"].active
	local effStuds = hbeOn and studs or 0
	local maxDist = math.min(tonumber(OPTS.aimMaxDist) or 20000, (equippedWeaponRange() or 700) + 25)
	local vpSize = cam.ViewportSize
	local pxPerDeg = vpSize.X / math.max(30, cam.FieldOfView)
	local pxScale = (vpSize.Y * 0.5) / math.tan(math.rad(math.clamp(cam.FieldOfView, 20, 120) * 0.5))
	local look = cam.CFrame.LookVector
	local camPos = cam.CFrame.Position
	-- Bullets do not start at the third-person camera: on foot they start at the
	-- character's head, and inside a vehicle at the seated head (the game's own
	-- bullet raycast skips the vehicle model, and our raycastVisible skips it
	-- too). A target only counts as hittable if the shot from there can reach it,
	-- otherwise Triggerbot / Auto Fire would keep firing while every shot is
	-- blocked at the muzzle (the in-car magazine dump).
	local shotOrigin = getShotOrigin()
	local function canSeeFrom(origin, part, t)
		local vis = raycastVisible(origin, part.Position, t.char)
		if not vis and effStuds > 0 then
			local nearPos = part.Position + (origin - part.Position).Unit * (effStuds * 0.5)
			vis = raycastVisible(origin, nearPos, t.char)
		end
		return vis
	end
	local best, bestScore, hidden, hiddenScore = nil, math.huge, nil, math.huge
	for _, t in ipairs(getTargetChars(false, true)) do
		-- Chosen aim bone + every HBE-expanded bone (deduped: Head was projected twice).
		local seen, candidates = {}, {}
		local aimPart = getAimPart(t, OPTS.aimBone)
		if aimPart then candidates[1] = aimPart; seen[aimPart] = true end
		if effStuds > 0 then
			for _, entry in ipairs(hbePartsFor(t)) do
				local p = entry.part
				if p and not seen[p] then seen[p] = true; candidates[#candidates + 1] = p end
			end
		end
		for _, part in ipairs(candidates) do
			if part and part.Parent then
				local toPart = part.Position - camPos
				local dist = toPart.Magnitude
				if dist > 0.01 and dist <= maxDist then
					local vp, inFront = cam:WorldToViewportPoint(part.Position)
					local centerScore
					if inFront then
						local dx, dy = vp.X - mp.X, vp.Y - mp.Y
						centerScore = math.sqrt(dx * dx + dy * dy)
					else
						centerScore = math.deg(math.acos(math.clamp(look:Dot(toPart.Unit), -1, 1))) * pxPerDeg
					end
					local score = centerScore
					-- Approximate the projected size of the expanded box: a big HBE
					-- centered just outside the ring still counts as inside it.
					if effStuds > 0 and inFront then
						local base = getHbeBaseSize(part)
						local radPx = (math.max(base.X, base.Y, base.Z) * 0.5 + effStuds * 0.5) / math.max(1, dist) * pxScale
						if centerScore <= fov + radPx then
							score = math.max(0, centerScore - radPx)
						end
					end
					if score <= fov then
						local vis = canSeeFrom(camPos, part, t)
						if vis and shotOrigin and (shotOrigin - camPos).Magnitude > 1.5 then
							vis = canSeeFrom(shotOrigin, part, t)
						end
						if vis then
							-- Knocked / downed players are low-priority finishers:
							-- shooting a live threat still wins unless the downed
							-- player is much closer to the crosshair.
							local weighted = score + dist * 0.0005 + (t.knocked and 45 or 0)
							if weighted < bestScore then
								bestScore = weighted
								best = { target = t, part = part, screenDist = score, worldPos = part.Position, visible = true }
							end
						elseif not OPTS.visibilityCheck and score < hiddenScore then
							hiddenScore = score
							hidden = { target = t, part = part, screenDist = score, worldPos = part.Position, visible = false }
						end
					end
				end
			end
		end
	end
	STATE.smartCacheUntil = now + 0.03
	STATE.smartCacheMp = mp
	STATE.smartCacheVal = best or hidden
	return STATE.smartCacheVal
end
do
	local fr = GAME_HOOKS.fireRemote
	STATE.fireRemoteAtHook = fr
	if fr then
		local orig
		local hookOk, hookErr = pcall(function()
			orig = hookmetamethod(fr, "__namecall", function(self, ...)
				local method = getnamecallmethod()
				if self == fr and method == "FireServer" then
					local args = { ... }
					local silent = FEATURES["Silent Aim"] and FEATURES["Silent Aim"].active
					-- Built-in instant/fast hit with Silent Aim: every pellet converges
					-- immediately on the server-valid part center of the acquired target.
					local insta = OPTS.instaHit == true or silent == true
					local wall = FEATURES["Wallbang / Penetration"] and FEATURES["Wallbang / Penetration"].active
					local magic = FEATURES["Magic Bullet"] and FEATURES["Magic Bullet"].active
					local manip = FEATURES["Bullet Manipulator"] and FEATURES["Bullet Manipulator"].active
					local hitsArray = type(args[3]) == "table" and args[3] or nil
					if hitsArray and typeof(args[2]) == "Vector3" then
						STATE.fireHookCalls = (STATE.fireHookCalls or 0) + 1
						STATE.fireDiag = STATE.fireDiag or {}
						local h0 = hitsArray[1]
						table.insert(STATE.fireDiag, {
							t = os.clock(), weapon = tostring(args[1]), caller = checkcaller(),
							originType = typeof(args[2]), nHits = #hitsArray,
							silent = silent, insta = insta, vis = OPTS.visibilityCheck,
							origHit = h0 and tostring(h0.Hit and h0.Hit.Name or "nil"),
							origPos = h0 and h0.Position and {h0.Position.X, h0.Position.Y, h0.Position.Z},
							origin = {args[2].X, args[2].Y, args[2].Z},
						})
						if #STATE.fireDiag > 12 then table.remove(STATE.fireDiag, 1) end
					end
					if STATE.internalFire then
						return orig(self, table.unpack(args, 1, #args))
					end
					-- Damage Defense overrides acquisition while it is returning fire
					-- (attacker outside the FOV circle still gets aimed at).
					local defenseBest = STATE.getDefenseActiveTarget and STATE.getDefenseActiveTarget() or nil
					if (silent or insta or wall or magic or manip or defenseBest) and typeof(args[2]) == "Vector3" and hitsArray then
						local origin = args[2]
						local mp = UserInputService:GetMouseLocation()
						local best = defenseBest or STATE.smartSilentTarget(mp)
						if not best and currentAim and currentAim.part and currentAim.part.Parent then
							best = currentAim
						end
						-- Never redirect a shot onto a target the bullet cannot reach.
						if best and not best.visible and not wall and not magic then best = nil end
						if not best and (wall or magic) then best = nearestTarget(mp, OPTS.fovRadius) end
						local target = best and best.part
						if magic and OPTS.backtrack and FEATURES["Backtrack"] and FEATURES["Backtrack"].active then
							for _, list in pairs(backtrackHistory) do
								local rec = list[#list]
								if rec and rec.t > os.clock() - 0.3 then target = rec.part break end
							end
						end
						if target and target.Parent then
							-- Aim at the REAL server-valid part centre. HBE only resizes parts
							-- on this client, so the server validates against the original
							-- Size: send the exact ray entry point on the unexpanded box,
							-- not the expanded box surface or the interior centre point.
							local aimPoint = target.Position
							local delta = aimPoint - origin
							if delta.Magnitude > 0.01 then
								local dir = delta.Unit
								local surf = serverHitPoint(target, origin, dir) or aimPoint
								-- Never rewrite onto a part the bullet cannot actually reach
								-- from the firing origin unless Wallbang/Magic is enabled.
								if wall or magic or raycastVisible(origin, surf, target.Parent) then
									-- Every pellet converges on the same authoritative surface point.
									for i = 1, #hitsArray do
										local entry = type(hitsArray[i]) == "table" and hitsArray[i] or {}
										entry.Direction = dir
										entry.Hit = target
										entry.Position = surf
										hitsArray[i] = entry
									end
									if #hitsArray == 0 then
										hitsArray[1] = { Direction = dir, Hit = target, Position = surf }
									end
									STATE.fireHookRewrites = (STATE.fireHookRewrites or 0) + 1
									if STATE.fireDiag and #STATE.fireDiag > 0 then
										local d = STATE.fireDiag[#STATE.fireDiag]
										local camNow = workspace.CurrentCamera
										local look = camNow and camNow.CFrame.LookVector
										local dot = look and (dir.X * look.X + dir.Y * look.Y + dir.Z * look.Z) or 0
										pcall(function()
											d.rewritten = {
												target = target.Name, pos = {surf.X, surf.Y, surf.Z},
												dir = {dir.X, dir.Y, dir.Z},
												angleDeg = look and math.deg(math.acos(math.clamp(dot, -1, 1))) or nil,
												bestVis = best and best.visible, bestTarget = best and best.target and best.target.Name,
												player = best and best.target and best.target.player and best.target.player.Name or nil,
												knocked = best and best.target and best.target.knocked == true or false,
											}
										end)
									end
									if manip then
										local best2 = nearestTarget(mp, OPTS.fovRadius)
										if best2 and best2.target then
											local extra = getAimPart(best2.target, OPTS.magicPart or "Head")
											local d2 = extra.Position - origin
											if d2.Magnitude > 0.01 then
												local surf2 = serverHitPoint(extra, origin, d2.Unit) or extra.Position
												table.insert(hitsArray, { Direction = d2.Unit, Hit = extra, Position = surf2 })
											end
										end
									end
									args[3] = hitsArray
								end
							end
						end
					end
					return orig(self, table.unpack(args, 1, #args))
				end
				return orig(self, ...)
			end)
		end)
		STATE.fireHookOk = hookOk
		STATE.fireHookErr = hookErr
		STATE.fireHookType = orig and debug.getinfo(orig).what or "none"
		if orig then
			registerCleanup(function()
				pcall(function() hookmetamethod(fr, "__namecall", orig) end)
			end)
		end
	end
end
registerCleanup(UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 and OPTS.customCrosshair and currentAim then
		hitMarkerUntil = os.clock() + 0.12
	end
end))

wrapFeature("Kill Aura / Reach", nil, function()
	local now = os.clock()
	if now - lastAura < 0.2 then return end
	local root = getRoot()
	if not root or not fireRemote then return end
	local weaponId = GAME_HOOKS.getEquippedWeaponId()
	if not weaponId then return end
	for _, t in ipairs(getTargetChars(false)) do
		if (t.root.Position - root.Position).Magnitude <= OPTS.killAuraRadius then
			lastAura = now
			local origin = getCamera() and getCamera().CFrame.Position or root.Position
			local part = getAimPart(t, "Head")
			local dir = part.Position - origin
			if dir.Magnitude > 0.01 then
				STATE.internalFire = true
				pcall(function()
					fireRemote:FireServer(weaponId, origin, { { Direction = dir.Unit, Hit = part, Position = part.Position } }, { Sliding = false, Airborne = false })
				end)
				STATE.internalFire = false
			end
			break
		end
	end
end)

wrapFeature("Auto-Sell / Remote Fence", nil, function()
	local now = os.clock()
	if now - (OPTS.lastSell or 0) < 2 then return end
	OPTS.lastSell = now
	if not STATE.isNearFence(45) then return end
	local info = STATE.getFenceInfo()
	if (tonumber(info.bag) or 0) <= 0 and (tonumber(info.offer) or 0) <= 0 then
		if STATE.getFenceTableCash() > 0 then grabFenceTableCash() end
		return
	end
	local res = GAME_HOOKS.netInvoke("Fence.Sell")
	if type(res) == "table" and res.ok then
		STATE.invalidateFenceCache()
		if res.table then task.delay(1.0, grabFenceTableCash) end
	end
end)

wrapFeature("Remote Loot / Vacuum", nil, function()
	local now = os.clock()
	if now - (OPTS.lastVacuum or 0) < 0.8 then return end
	OPTS.lastVacuum = now
	local root = getRoot()
	if not root then return end
	local CS = game:GetService("CollectionService")
	for _, tag in ipairs({ "DroppedBag", "LootPoint" }) do
		for _, inst in ipairs(CS:GetTagged(tag)) do
			local pr = inst:FindFirstChildOfClass("ProximityPrompt") or inst:FindFirstChildWhichIsA("ProximityPrompt", true)
			local p = pr and pr.Parent
			if pr and pr.Enabled and p and p:IsA("BasePart") and (p.Position - root.Position).Magnitude < 32 then
				pcall(function() fireproximityprompt(pr, 0) end)
			end
		end
	end
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("ProximityPrompt") and obj.Enabled then
			local kind = string.lower(tostring(obj:GetAttribute("Kind") or ""))
			local task = string.lower(tostring(obj:GetAttribute("Task") or ""))
			if (kind == "loot" or kind == "cargo" or task == "grab") and obj.Parent and obj.Parent:IsA("BasePart") then
				if (obj.Parent.Position - root.Position).Magnitude < 30 then
					pcall(function() fireproximityprompt(obj, 0) end)
				end
			end
		end
	end
end)


end

do
-- Tab signal tracking (for active highlight)
local function bindTabSignals()
	local base = getBase()
	if not base then return end
	local switchers = base:FindFirstChild("Sidebar")
		and base.Sidebar:FindFirstChild("SidebarGroup")
		and base.Sidebar.SidebarGroup:FindFirstChild("TabSwitchers")
		and base.Sidebar.SidebarGroup.TabSwitchers:FindFirstChild("TabSwitchersScrollingFrame")
		and base.Sidebar.SidebarGroup.TabSwitchers.TabSwitchersScrollingFrame:FindFirstChild("Section")
		and base.Sidebar.SidebarGroup.TabSwitchers.TabSwitchersScrollingFrame.Section:FindFirstChild("SectionTabSwitchers")
	if not switchers then return end

	STATE.tabConns = {}
	STATE.tabClickByName = {}
	local content = base:FindFirstChild("Content")
	-- Grab Maclib's internal tabs table (from SelectCurrentTab's upvalues) so we can swap
	-- tab content instantly WITHOUT its 0.15s transparency tweens (the source of flicker).
	local macTabs = nil
	local firstTab = nil
	for _, tab in ipairs(switchers:GetChildren()) do
		if tab:IsA("TextButton") and tab:FindFirstChild("TabSwitcherName") then firstTab = tab break end
	end
	if firstTab then
		pcall(function()
			for _, c in ipairs(getconnections(firstTab.MouseButton1Click)) do
				local fn = c.Function
				if fn then
					local sel = debug.getupvalue(fn, 1)
					if type(sel) == "function" then
						local candidate = debug.getupvalue(sel, 2)
						if type(candidate) == "table" and candidate[firstTab] and candidate[firstTab].tabContent then
							macTabs = candidate
						end
					end
				end
			end
		end)
	end
	local function switchTab(name)
		if activeTabName == name then return end
		STATE.closeModeMenu()
		activeTabName = name
		STATE.activeTabName = name
		if macTabs and content then
			for _, info in pairs(macTabs) do
				if info.tabContent then pcall(function() info.tabContent.Parent = nil end) end
			end
			for _, tab in ipairs(switchers:GetChildren()) do
				if tab:IsA("TextButton") then
					local n = tab:FindFirstChild("TabSwitcherName")
					if n and n.Text == name then
						local info = macTabs[tab]
						if info and info.tabContent then info.tabContent.Parent = content end
					end
				end
			end
		end
		refreshTabHighlight(true)
		if name == "Settings" and STATE.refreshConfigList then pcall(STATE.refreshConfigList) end
	end
	STATE.selectTab = switchTab
	STATE.macTabs = macTabs
	for _, tab in ipairs(switchers:GetChildren()) do
		if tab:IsA("TextButton") then
			local n = tab:FindFirstChild("TabSwitcherName")
			if n and n:IsA("TextLabel") then
				-- keep labels readable (no cutoffs / no squished wrap)
				n.TextWrapped = false
				pcall(function() n.TextTruncate = Enum.TextTruncate.None end)
				n.TextXAlignment = Enum.TextXAlignment.Left
				n.AutomaticSize = Enum.AutomaticSize.None
				tab.AutomaticSize = Enum.AutomaticSize.None
				tab.Size = UDim2.new(1, 0, 0, 32)

				-- rounded image icon, cleanly spaced from tab name
				setupTabIcon(tab, n.Text)

				local stroke = tab:FindFirstChildOfClass("UIStroke")
				if stroke then
					pcall(function() stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border end)
				end
				local handler = function() switchTab(n.Text) end
				STATE.tabClickByName[n.Text] = handler
				-- Disable Maclib's tweening SelectCurrentTab connection on this button
				pcall(function()
					for _, c in ipairs(getconnections(tab.MouseButton1Click)) do
						if c.Function and c.Function ~= handler then c:Disable() end
					end
				end)
				table.insert(STATE.tabConns, tab.MouseButton1Click:Connect(handler))
				local enterConn = tab.MouseEnter:Connect(function()
					tab:SetAttribute("SoyHubTabHover", true)
					if STATE.tabKit then pcall(STATE.tabKit.hover, tab) end
				end)
				local leaveConn = tab.MouseLeave:Connect(function()
					tab:SetAttribute("SoyHubTabHover", false)
					if STATE.tabKit then pcall(STATE.tabKit.hover, tab) end
				end)
				table.insert(STATE.tabConns, enterConn)
				table.insert(STATE.tabConns, leaveConn)
			end
		end
	end
	refreshTabHighlight()
end

-- Custom simple controls: minimize + close (sharp, small) at TOP RIGHT of the whole menu
local function ensureCustomControls()
	local base = getBase()
	if not base then return end

	local oldMin = base:FindFirstChild("SoyHubMinBtn")
	local oldClose = base:FindFirstChild("SoyHubCloseBtn")
	if oldMin then oldMin:Destroy() end
	if oldClose then oldClose:Destroy() end

	local function makeBtn(name, text, xOffset)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.AnchorPoint = Vector2.new(1, 0)
		btn.Position = UDim2.new(1, xOffset, 0, 12)
		btn.Size = UDim2.fromOffset(28, 18)
		pcall(function() btn.BackgroundColor3 = appearance.input or Color3.fromRGB(16,30,22) end)
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = text
		btn.Font = Enum.Font.Code
		btn.TextSize = 14
		btn.TextColor3 = appearance.text or Color3.fromRGB(220,255,228)
		btn.ZIndex = 50
		btn.Parent = base

		local stroke = Instance.new("UIStroke")
		stroke.Color = accentMix(0.55)
		stroke.Thickness = 1
		stroke.Parent = btn

		btn.MouseEnter:Connect(function()
			pcall(function() btn.BackgroundColor3 = accentMix(0.55) or (appearance.input or Color3.fromRGB(16,30,22)) end)
			btn.TextColor3 = appearance.accent or Color3.fromRGB(92,255,138)
		end)
		btn.MouseLeave:Connect(function()
			pcall(function() btn.BackgroundColor3 = appearance.input or Color3.fromRGB(16,30,22) end)
			btn.TextColor3 = appearance.text or Color3.fromRGB(220,255,228)
		end)
		return btn
	end

	local closeBtn = makeBtn("SoyHubCloseBtn", "X", -8)
	local minBtn = makeBtn("SoyHubMinBtn", "_", -40)

	closeBtn.MouseButton1Click:Connect(function()
		pcall(function() Window:Unload() end)
	end)
	minBtn.MouseButton1Click:Connect(function()
		local newState = not Window:GetState()
		Window:SetState(newState)
		if not newState then
			pcall(closeModeMenu)
			pcall(function()
				local b = getBase()
				if b then
					for _, d in ipairs(b:GetDescendants()) do
						if d:IsA("ScrollingFrame") and d.Name == "DropdownOptions" then d.Visible = false end
						if d:IsA("Frame") and d.Name == "Dropdown" then
							local opts = d:FindFirstChild("DropdownOptions")
							if opts then opts.Visible = false end
						end
					end
				end
			end)
		end
		applyAppearance()
	end)

	STATE.customControls = { closeBtn, minBtn }
end

-- close bind popup and dropdown option lists when menu is hidden (minimize/keybind)
task.spawn(function()
	local lastState = nil
	while task.wait(0.15) do
		local ok, st = pcall(function() return Window:GetState() end)
		if ok then
			if lastState ~= nil and lastState == true and st == false then
				pcall(closeModeMenu)
				pcall(function()
					local b = getBase()
					if b then
						for _, d in ipairs(b:GetDescendants()) do
							if d:IsA("ScrollingFrame") and d.Name == "DropdownOptions" then d.Visible = false end
							if d:IsA("Frame") and d.Name == "Dropdown" then
								local opts = d:FindFirstChild("DropdownOptions")
								if opts then opts.Visible = false end
							end
						end
					end
				end)
			end
			lastState = st
		end
	end
end)

refreshCustomControls = function()
	local base = getBase()
	if not base then return end
	local closeBtn = base:FindFirstChild("SoyHubCloseBtn")
	local minBtn = base:FindFirstChild("SoyHubMinBtn")
	if closeBtn and closeBtn:IsA("TextButton") then
		closeBtn.Position = UDim2.new(1, -8, 0, 8)
		closeBtn.ZIndex = 60
	end
	if minBtn and minBtn:IsA("TextButton") then
		minBtn.Position = UDim2.new(1, -40, 0, 8)
		minBtn.ZIndex = 60
	end
end

-- Style new Maclib elements synchronously on creation (no unstyled/font-flash frames),
-- then run one debounced full layout pass after the tab build settles.
local function fontFor(obj)
	if obj.Name == "CurrentTab" or obj.Name == "Title" or obj.Name == "HeaderText" then
		return getUIFont(appearance.headerFont)
	end
	return getUIFont(appearance.uiFont)
end
-- Weak-keyed per-object font guard map. Previously each new text object
-- registered a cleanup closure in STATE.featureConns and never released it
-- (transient notifications grew featureConns from ~285 to 1200+ over a session).
STATE.fontGuards = STATE.fontGuards or setmetatable({}, { __mode = "k" })
local function guardFont(obj)
	if not (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")) then return end
	if STATE.fontGuards[obj] then return end
	local conn = obj:GetPropertyChangedSignal("Font"):Connect(function()
		if STATE.styleBusy then return end
		local want = fontFor(obj)
		if obj.Font ~= want then
			STATE.styleBusy = true
			pcall(function() obj.Font = want end)
			STATE.styleBusy = false
		end
	end)
	STATE.fontGuards[obj] = conn
end
local baseNow = getBase()
if baseNow then
	STATE.styleConn = baseNow.DescendantAdded:Connect(function(obj)
		if STATE.styleBusy then return end
		local b = getBase()
		if not b then return end
		STATE.styleBusy = true
		pcall(function()
			styleObject(obj, b)
			if obj:IsA("GuiObject") and obj.Name == "Elements" and obj.Parent and obj.Parent.Name == "Content" then
				setIfChanged(obj, "Position", UDim2.new(0, 0, 0, 52))
				setIfChanged(obj, "Size", UDim2.new(1, 0, 1, -52))
			elseif obj:IsA("ScrollingFrame") and obj.Name == "ElementsScrolling" then
				normalizeSpacing(obj)
			elseif obj:IsA("GuiObject") and (obj.Name == "Section" or obj.Name == "Dropdown" or obj.Name == "Toggle") then
				normalizeElementLayout(obj)
			elseif obj:IsA("TextButton") and obj.Name == "Option" then
				WidgetKit.dressDropdownOption(obj)
			elseif obj:IsA("TextLabel") and (obj.Name == "OptionName" or obj.Name == "Checkmark") and obj.Parent and obj.Parent.Name == "Option" then
				WidgetKit.dressDropdownOption(obj.Parent)
			end
			if obj.Name == "DropdownName" or obj.Name == "DropdownImage" or obj.Name == "Interact" then
				local cur = obj.Parent
				while cur and cur.Name ~= "Dropdown" do cur = cur.Parent end
				if cur then pcall(WidgetKit.dressDropdownWidget, cur) end
			end
			if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
				guardFont(obj)
			end
		end)
		STATE.styleBusy = false
	end)
end

STATE.styleLoop = RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if (STATE.lastStyle or 0) + 5.0 > now then return end
	STATE.lastStyle = now
	if STATE.applyAppearance then STATE.applyAppearance() end
	if STATE.styleConfigUI then pcall(STATE.styleConfigUI) end
end)

MacLib:SetFolder("SoyHub")
STATE.appearance = appearance
STATE.themes = themes
STATE.applyAppearance = applyAppearance
STATE.closeModeMenu = closeModeMenu
tabs.Menu:Select()
activeTabName = "Menu"
STATE.activeTabName = "Menu"
bindTabSignals()
if STATE.buildNamedConfigUI then
	local okCfg, errCfg = pcall(STATE.buildNamedConfigUI)
	if not okCfg then warn("[SoyHub] config UI error:", tostring(errCfg)) end
end
ensureCustomControls()
buildBackground(appearance.background)
buildAmbient()
applyAppearance()
-- MacLib:LoadAutoLoadConfig() intentionally not called: async UpdateState calls from
-- saved Maclib configs can flip toggles on/off on load. SoyHub loads slots explicitly.
appearance.width = math.clamp(tonumber(appearance.width) or DEFAULT_W, 640, 1200)
appearance.height = math.clamp(tonumber(appearance.height) or DEFAULT_H, 480, 950)
appearance.scale = math.clamp(tonumber(appearance.scale) or 100, 85, 130)
applyAppearance()
buildBackground(appearance.background or "Grid")
buildAmbient()
if STATE.autoLoadConfig then pcall(STATE.autoLoadConfig) end
-- MacLib's initial `tabs.Menu:Select()` starts 0.15s transparency tweens that reset the
-- sidebar rows to its built-in 0.98/1 values. Re-apply our clean tab paint once it settles,
-- then let the glowing outline animate in at the opened tab (gliding from the previous tab
-- when the script was re-run while another tab was open).
task.delay(0.22, function()
	if STATE.tabKit and STATE.tabKit.playIntro then
		pcall(STATE.tabKit.playIntro)
	else
		pcall(refreshTabHighlight)
	end
end)


-- Drag anywhere on menu except interactive controls
local function isInteractiveControl(obj)
	if not (obj:IsA("GuiObject")) then return false end
	-- our own top-right controls should count as interactive (not draggable)
	if obj.Name == "SoyHubMinBtn" or obj.Name == "SoyHubCloseBtn" then return true end
	-- plain title/header/sidebar background areas should NOT block dragging
	if obj.Name == "Title" or obj.Name == "Subtitle" or obj.Name == "TitleFrame" or obj.Name == "InformationHolder"
		or obj.Name == "Information" or obj.Name == "Topbar" or obj.Name == "Sidebar" or obj.Name == "SidebarGroup"
		or obj.Name == "Changelog" or obj.Name == "Section" or obj.Name == "Elements" or obj.Name == "Content" then
		-- only block if it's actually an interactive control type/name (handled above/below)
		if obj:IsA("TextButton") or obj:IsA("ImageButton") or obj:IsA("TextBox") then return true end
		-- allow dragging from container/background frames
		if obj:IsA("Frame") or obj:IsA("ScrollingFrame") then return false end
	end
	if obj.Name == "SoyHubMinBtn" or obj.Name == "SoyHubCloseBtn" then return true end
	if obj:IsA("TextBox") then return true end
	if obj:IsA("TextButton") or obj:IsA("ImageButton") then return true end
	if obj:IsA("TextLabel") then
		local n = string.lower(obj.Name)
		-- labels inside controls are fine to block only when they are part of interactive widgets
		local p = obj.Parent
		if p and p ~= obj and (p:IsA("TextButton") or p:IsA("ImageButton") or p:IsA("TextBox")) then return true end
		if string.find(n, "slider") or string.find(n, "toggle") or string.find(n, "dropdown") or string.find(n, "keybind") then return true end
		return false
	end
	local n = string.lower(obj.Name)
	if string.find(n, "slider") or string.find(n, "toggle") or string.find(n, "dropdown")
		or string.find(n, "keybind") or string.find(n, "colorpicker") or string.find(n, "input")
		or string.find(n, "button") or string.find(n, "windowcontrols") or string.find(n, "tabswitcher")
		or string.find(n, "config") or string.find(n, "interact") or string.find(n, "moveicon")
		or string.find(n, "search") or string.find(n, "prompt") or string.find(n, "scrollbar") then
		return true
	end
	return false
end

task.spawn(function()
	local base = getBase()
	for _ = 1, 20 do
		if base then break end
		task.wait(0.1)
		base = getBase()
	end
	if not base then return end

	local function isPointerOnControl(pos)
		for _, d in ipairs(base:GetDescendants()) do
			if d:IsA("GuiObject") and isInteractiveControl(d) then
				local ap, as = d.AbsolutePosition, d.AbsoluteSize
				if pos.X >= ap.X and pos.X <= ap.X + as.X and pos.Y >= ap.Y and pos.Y <= ap.Y + as.Y then
					local visible, cur = true, d
					while cur and cur ~= base do
						if cur:IsA("GuiObject") and not cur.Visible then visible = false break end
						cur = cur.Parent
					end
					if visible then return true end
				end
			end
		end
		return false
	end

	local dragging = false
	local dragStart, startPos
	local function beginDrag(pos) dragging = true dragStart = pos startPos = base.Position end
	local function updateDrag(pos)
		if not dragging then return end
		local delta = pos - dragStart
		base.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end

	local dragConn = base.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
		if isPointerOnControl(input.Position) then return end
		beginDrag(input.Position)
	end)
	local dragChangedConn = base.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			updateDrag(input.Position)
		end
	end)
	local uisDragConn = UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			updateDrag(input.Position)
		end
	end)
	local uisEndConn = UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	STATE.dragConns = { dragConn, dragChangedConn, uisDragConn, uisEndConn }
end)

end

-- No intro splash: opening the MacLib menu right after the game picker is instant (no black flash).

Window:Notify({
	Title = "SOYHUB",
	Description = "> loaded. rightctrl to toggle. menu tab = customization.",
	Lifetime = 5
})

Window.onUnloaded(function()
	if STATE.intro and STATE.intro.Parent then pcall(function() STATE.intro:Destroy() end) end
	cleanupOld()
end)

print("[SoyHub] UI loaded")