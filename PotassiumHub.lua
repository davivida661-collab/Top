-- Check for table that is shared between executions.
if not shared then
	return warn("No shared, no script.")
end

-- Initialize Luraph globals if they do not exist.
loadstring("getfenv().LPH_NO_VIRTUALIZE = function(...) return ... end")()
getfenv().PP_SCRAMBLE_NUM = function(...) return ... end
getfenv().PP_SCRAMBLE_STR = function(...) return ... end
getfenv().PP_SCRAMBLE_RE_NUM = function(...) return ... end

-- Services.
local playersService = game:GetService("Players")
local runService = game:GetService("RunService")
local userInputService = game:GetService("UserInputService")
local tweenService = game:GetService("TweenService")

-- Constants.
local localPlayer = playersService.LocalPlayer
local currentCamera = workspace.CurrentCamera
local WALK_SPEED = 50
local FLY_SPEED = 80
local FOV_RADIUS = 120

-- Palette.
local COLOR_BG = Color3.fromRGB(10, 10, 18)
local COLOR_PANEL = Color3.fromRGB(16, 16, 28)
local COLOR_HEADER = Color3.fromRGB(20, 20, 36)
local COLOR_ACCENT = Color3.fromRGB(120, 80, 255)
local COLOR_ACCENT2 = Color3.fromRGB(200, 100, 255)
local COLOR_ON = Color3.fromRGB(120, 80, 255)
local COLOR_OFF = Color3.fromRGB(50, 50, 70)
local COLOR_TEXT = Color3.fromRGB(220, 220, 240)
local COLOR_SUBTEXT = Color3.fromRGB(130, 130, 160)
local COLOR_BORDER = Color3.fromRGB(40, 40, 65)
local COLOR_HOVER = Color3.fromRGB(30, 30, 50)

-- State.
local Hub = {
	speedEnabled = false,
	flyEnabled = false,
	espEnabled = false,
	aimbotEnabled = false,
	infiniteJumpEnabled = false,
	noclipEnabled = false,
	fullbrightEnabled = false,
	antiKickEnabled = false,
	chamEnabled = false,
	silentAimEnabled = false,
	godmodeEnabled = false,
	open = true,
}

local flyBodyVelocity, flyBodyGyro, flyConnection = nil, nil, nil
local espObjects = {}
local chamObjects = {}
local infiniteJumpConn, noclipConn, aimbotConn, espUpdateConn = nil, nil, nil, nil
local namecallHook, silentAimHook = nil, nil
local originalLighting = {}
local drawingObjects = {}
local toggleButtons = {}
local dragging = false
local dragOffset = Vector2.new(0, 0)
local windowPos = Vector2.new(80, 80)
local WIN_W, WIN_H = 340, 480
local HEADER_H = 48
local TOGGLE_H = 38
local PADDING = 10
local COL_W = (WIN_W - PADDING * 3) / 2

-- Notification queue.
local notifications = {}

--------------------------------------------------------------------------------
-- HELPERS
--------------------------------------------------------------------------------

local function getLocalHRP()
	local char = localPlayer.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function getLocalHumanoid()
	local char = localPlayer.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function getClosestPlayer()
	local closest, closestDist = nil, math.huge
	local mousePos = userInputService:GetMouseLocation()
	for _, player in ipairs(playersService:GetPlayers()) do
		if player == localPlayer then continue end
		local char = player.Character
		if not char then continue end
		local hrp = char:FindFirstChild("HumanoidRootPart")
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not (hrp and hum and hum.Health > 0) then continue end
		local sp, onScreen = currentCamera:WorldToViewportPoint(hrp.Position)
		if not onScreen then continue end
		local dist = (Vector2.new(sp.X, sp.Y) - Vector2.new(mousePos.X, mousePos.Y)).Magnitude
		if dist <= FOV_RADIUS and dist < closestDist then
			closest = player
			closestDist = dist
		end
	end
	return closest, closestDist
end

--------------------------------------------------------------------------------
-- DRAWING HELPERS
--------------------------------------------------------------------------------

local function newDraw(type_, props)
	local obj = Drawing.new(type_)
	for k, v in pairs(props) do obj[k] = v end
	table.insert(drawingObjects, obj)
	return obj
end

local function removeDrawing(obj)
	if obj and obj.__OBJECT_EXISTS then obj:Destroy() end
end

--------------------------------------------------------------------------------
-- NOTIFICATION SYSTEM
--------------------------------------------------------------------------------

local notifY = 20
local activeNotifs = {}

local function showNotif(text, color)
	color = color or COLOR_ACCENT
	local nW, nH = 220, 34
	local vp = currentCamera.ViewportSize
	local x = vp.X - nW - 16

	local bg = Drawing.new("Square")
	bg.Size = Vector2.new(nW, nH)
	bg.Position = Vector2.new(x, notifY + #activeNotifs * (nH + 6))
	bg.Color = COLOR_PANEL
	bg.Filled = true
	bg.Transparency = 0.08
	bg.Visible = true
	bg.ZIndex = 100

	local border = Drawing.new("Square")
	border.Size = Vector2.new(nW, nH)
	border.Position = bg.Position
	border.Color = color
	border.Filled = false
	border.Thickness = 1.5
	border.Transparency = 0
	border.Visible = true
	border.ZIndex = 101

	local accent = Drawing.new("Square")
	accent.Size = Vector2.new(3, nH)
	accent.Position = bg.Position
	accent.Color = color
	accent.Filled = true
	accent.Transparency = 0
	accent.Visible = true
	accent.ZIndex = 102

	local label = Drawing.new("Text")
	label.Text = text
	label.Position = Vector2.new(bg.Position.X + 12, bg.Position.Y + nH / 2 - 7)
	label.Color = COLOR_TEXT
	label.Size = 13
	label.Outline = true
	label.OutlineColor = Color3.fromRGB(0, 0, 0)
	label.Visible = true
	label.ZIndex = 103

	local notif = { bg = bg, border = border, accent = accent, label = label }
	table.insert(activeNotifs, notif)

	task.delay(2.5, function()
		for _, obj in pairs(notif) do
			if obj and obj.__OBJECT_EXISTS then obj:Destroy() end
		end
		for i, n in ipairs(activeNotifs) do
			if n == notif then table.remove(activeNotifs, i) break end
		end
		-- shift remaining notifs up
		for i, n in ipairs(activeNotifs) do
			n.bg.Position = Vector2.new(x, notifY + (i - 1) * (nH + 6))
			n.border.Position = n.bg.Position
			n.accent.Position = n.bg.Position
			n.label.Position = Vector2.new(n.bg.Position.X + 12, n.bg.Position.Y + nH / 2 - 7)
		end
	end)
end

--------------------------------------------------------------------------------
-- GUI CORE
--------------------------------------------------------------------------------

-- Window background.
local winBg = Drawing.new("Square")
winBg.Size = Vector2.new(WIN_W, WIN_H)
winBg.Position = windowPos
winBg.Color = COLOR_BG
winBg.Filled = true
winBg.Transparency = 0.06
winBg.Visible = true
winBg.ZIndex = 1

-- Outer border.
local winBorder = Drawing.new("Square")
winBorder.Size = Vector2.new(WIN_W, WIN_H)
winBorder.Position = windowPos
winBorder.Color = COLOR_BORDER
winBorder.Filled = false
winBorder.Thickness = 1.5
winBorder.Transparency = 0
winBorder.Visible = true
winBorder.ZIndex = 2

-- Accent top line.
local accentLine = Drawing.new("Square")
accentLine.Size = Vector2.new(WIN_W, 2)
accentLine.Position = windowPos
accentLine.Color = COLOR_ACCENT
accentLine.Filled = true
accentLine.Transparency = 0
accentLine.Visible = true
accentLine.ZIndex = 3

-- Header background.
local headerBg = Drawing.new("Square")
headerBg.Size = Vector2.new(WIN_W, HEADER_H)
headerBg.Position = windowPos
headerBg.Color = COLOR_HEADER
headerBg.Filled = true
headerBg.Transparency = 0
headerBg.Visible = true
headerBg.ZIndex = 2

-- Header title.
local titleText = Drawing.new("Text")
titleText.Text = "⚡ POTASSIUM"
titleText.Position = Vector2.new(windowPos.X + 14, windowPos.Y + 14)
titleText.Color = COLOR_ACCENT
titleText.Size = 16
titleText.Outline = true
titleText.OutlineColor = Color3.fromRGB(0, 0, 0)
titleText.Visible = true
titleText.ZIndex = 5

-- Subtitle.
local subtitleText = Drawing.new("Text")
subtitleText.Text = "Universal Hub"
subtitleText.Position = Vector2.new(windowPos.X + 14, windowPos.Y + 30)
subtitleText.Color = COLOR_SUBTEXT
subtitleText.Size = 11
subtitleText.Outline = false
subtitleText.Visible = true
subtitleText.ZIndex = 5

-- Close button.
local closeBtn = Drawing.new("Text")
closeBtn.Text = "✕"
closeBtn.Position = Vector2.new(windowPos.X + WIN_W - 22, windowPos.Y + 15)
closeBtn.Color = COLOR_SUBTEXT
closeBtn.Size = 14
closeBtn.Outline = false
closeBtn.Visible = true
closeBtn.ZIndex = 5

-- Minimise keybind hint.
local hintText = Drawing.new("Text")
hintText.Text = "Insert = toggle"
hintText.Position = Vector2.new(windowPos.X + WIN_W - 80, windowPos.Y + WIN_H + 4)
hintText.Color = COLOR_SUBTEXT
hintText.Size = 10
hintText.Visible = true
hintText.ZIndex = 2

-- Separator under header.
local sep = Drawing.new("Square")
sep.Size = Vector2.new(WIN_W, 1)
sep.Position = Vector2.new(windowPos.X, windowPos.Y + HEADER_H)
sep.Color = COLOR_BORDER
sep.Filled = true
sep.Transparency = 0
sep.Visible = true
sep.ZIndex = 3

-- Footer.
local footerText = Drawing.new("Text")
footerText.Text = "potassium executor  •  v1.0"
footerText.Position = Vector2.new(windowPos.X + WIN_W / 2 - 68, windowPos.Y + WIN_H - 16)
footerText.Color = COLOR_SUBTEXT
footerText.Size = 10
footerText.Visible = true
footerText.ZIndex = 3

-- Footer sep.
local footerSep = Drawing.new("Square")
footerSep.Size = Vector2.new(WIN_W, 1)
footerSep.Position = Vector2.new(windowPos.X, windowPos.Y + WIN_H - 22)
footerSep.Color = COLOR_BORDER
footerSep.Filled = true
footerSep.Transparency = 0
footerSep.Visible = true
footerSep.ZIndex = 3

-- Collect all static window drawings.
local windowDrawings = {
	winBg, winBorder, accentLine, headerBg,
	titleText, subtitleText, closeBtn, hintText,
	sep, footerText, footerSep,
}

--------------------------------------------------------------------------------
-- REPOSITION ALL WINDOW ELEMENTS
--------------------------------------------------------------------------------

local function repositionWindow(pos)
	windowPos = pos
	winBg.Position = pos
	winBorder.Position = pos
	accentLine.Position = pos
	headerBg.Position = pos
	titleText.Position = Vector2.new(pos.X + 14, pos.Y + 14)
	subtitleText.Position = Vector2.new(pos.X + 14, pos.Y + 30)
	closeBtn.Position = Vector2.new(pos.X + WIN_W - 22, pos.Y + 15)
	hintText.Position = Vector2.new(pos.X + WIN_W - 80, pos.Y + WIN_H + 4)
	sep.Position = Vector2.new(pos.X, pos.Y + HEADER_H)
	footerText.Position = Vector2.new(pos.X + WIN_W / 2 - 68, pos.Y + WIN_H - 16)
	footerSep.Position = Vector2.new(pos.X, pos.Y + WIN_H - 22)

	for _, btn in ipairs(toggleButtons) do
		local bx = pos.X + btn._offX
		local by = pos.Y + btn._offY
		btn.bg.Position = Vector2.new(bx, by)
		btn.border.Position = Vector2.new(bx, by)
		btn.icon.Position = Vector2.new(bx + 10, by + TOGGLE_H / 2 - 7)
		btn.label.Position = Vector2.new(bx + 26, by + TOGGLE_H / 2 - 7)
		btn.pill.Position = Vector2.new(bx + COL_W - 38, by + TOGGLE_H / 2 - 6)
		btn.pillDot.Position = Vector2.new(bx + COL_W - 24, by + TOGGLE_H / 2 - 4)
	end
end

--------------------------------------------------------------------------------
-- TOGGLE BUTTON FACTORY
--------------------------------------------------------------------------------

local function createToggle(index, icon, label, col, row)
	local col0 = col == 0
	local offX = PADDING + (col0 and 0 or COL_W + PADDING)
	local offY = HEADER_H + PADDING + row * (TOGGLE_H + 6)
	local bx = windowPos.X + offX
	local by = windowPos.Y + offY

	-- Background.
	local bg = Drawing.new("Square")
	bg.Size = Vector2.new(COL_W, TOGGLE_H)
	bg.Position = Vector2.new(bx, by)
	bg.Color = COLOR_PANEL
	bg.Filled = true
	bg.Transparency = 0
	bg.Visible = true
	bg.ZIndex = 4

	-- Border.
	local border = Drawing.new("Square")
	border.Size = Vector2.new(COL_W, TOGGLE_H)
	border.Position = Vector2.new(bx, by)
	border.Color = COLOR_BORDER
	border.Filled = false
	border.Thickness = 1
	border.Transparency = 0
	border.Visible = true
	border.ZIndex = 5

	-- Icon.
	local iconDraw = Drawing.new("Text")
	iconDraw.Text = icon
	iconDraw.Position = Vector2.new(bx + 10, by + TOGGLE_H / 2 - 7)
	iconDraw.Color = COLOR_SUBTEXT
	iconDraw.Size = 13
	iconDraw.Visible = true
	iconDraw.ZIndex = 6

	-- Label.
	local labelDraw = Drawing.new("Text")
	labelDraw.Text = label
	labelDraw.Position = Vector2.new(bx + 26, by + TOGGLE_H / 2 - 7)
	labelDraw.Color = COLOR_TEXT
	labelDraw.Size = 12
	labelDraw.Outline = false
	labelDraw.Visible = true
	labelDraw.ZIndex = 6

	-- Pill background.
	local pill = Drawing.new("Square")
	pill.Size = Vector2.new(28, 13)
	pill.Position = Vector2.new(bx + COL_W - 38, by + TOGGLE_H / 2 - 6)
	pill.Color = COLOR_OFF
	pill.Filled = true
	pill.Transparency = 0
	pill.Visible = true
	pill.ZIndex = 6

	-- Pill dot.
	local pillDot = Drawing.new("Circle")
	pillDot.Radius = 5
	pillDot.Position = Vector2.new(bx + COL_W - 24, by + TOGGLE_H / 2 - 4) -- off pos
	pillDot.Color = Color3.fromRGB(180, 180, 200)
	pillDot.Filled = true
	pillDot.Thickness = 1
	pillDot.Visible = true
	pillDot.ZIndex = 7

	local btn = {
		bg = bg, border = border, icon = iconDraw,
		label = labelDraw, pill = pill, pillDot = pillDot,
		_offX = offX, _offY = offY,
		_state = false,
	}
	table.insert(toggleButtons, btn)

	local function updateVisual(state)
		btn._state = state
		if state then
			border.Color = COLOR_ACCENT
			border.Thickness = 1.5
			iconDraw.Color = COLOR_ACCENT2
			pill.Color = COLOR_ON
			pillDot.Color = Color3.fromRGB(255, 255, 255)
			pillDot.Position = Vector2.new(btn.bg.Position.X + COL_W - 14, btn.bg.Position.Y + TOGGLE_H / 2 - 4)
		else
			border.Color = COLOR_BORDER
			border.Thickness = 1
			iconDraw.Color = COLOR_SUBTEXT
			pill.Color = COLOR_OFF
			pillDot.Color = Color3.fromRGB(180, 180, 200)
			pillDot.Position = Vector2.new(btn.bg.Position.X + COL_W - 24, btn.bg.Position.Y + TOGGLE_H / 2 - 4)
		end
	end

	btn.updateVisual = updateVisual
	return btn
end

--------------------------------------------------------------------------------
-- TOGGLE DEFINITIONS  (icon, label, col, row)
--------------------------------------------------------------------------------

local TOGGLES = {
	{ icon = "⚡", label = "Speed",        col = 0, row = 0, key = "speedEnabled" },
	{ icon = "✈", label = "Fly",           col = 1, row = 0, key = "flyEnabled" },
	{ icon = "👁", label = "ESP",           col = 0, row = 1, key = "espEnabled" },
	{ icon = "🎯", label = "Aimbot",        col = 1, row = 1, key = "aimbotEnabled" },
	{ icon = "🌀", label = "Silent Aim",    col = 0, row = 2, key = "silentAimEnabled" },
	{ icon = "💨", label = "Noclip",        col = 1, row = 2, key = "noclipEnabled" },
	{ icon = "🔁", label = "Inf. Jump",     col = 0, row = 3, key = "infiniteJumpEnabled" },
	{ icon = "☀", label = "Fullbright",    col = 1, row = 3, key = "fullbrightEnabled" },
	{ icon = "🛡", label = "Anti-Kick",     col = 0, row = 4, key = "antiKickEnabled" },
	{ icon = "🎨", label = "Chams",         col = 1, row = 4, key = "chamEnabled" },
	{ icon = "❤", label = "Godmode",       col = 0, row = 5, key = "godmodeEnabled" },
	{ icon = "⬡",  label = "TP Closest",   col = 1, row = 5, key = nil },
}

local toggleBtnMap = {}

for i, def in ipairs(TOGGLES) do
	toggleBtnMap[i] = createToggle(i, def.icon, def.label, def.col, def.row)
end

--------------------------------------------------------------------------------
-- FEATURE IMPLEMENTATIONS
--------------------------------------------------------------------------------

local function setSpeed(enabled)
	Hub.speedEnabled = enabled
	local hum = getLocalHumanoid()
	if hum then hum.WalkSpeed = enabled and WALK_SPEED or 16 end
end

local function setInfiniteJump(enabled)
	Hub.infiniteJumpEnabled = enabled
	if infiniteJumpConn then infiniteJumpConn:Disconnect() infiniteJumpConn = nil end
	if not enabled then return end
	infiniteJumpConn = userInputService.JumpRequest:Connect(function()
		local hum = getLocalHumanoid()
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end)
end

local function setFly(enabled)
	Hub.flyEnabled = enabled
	if not enabled then
		if flyBodyVelocity then flyBodyVelocity:Destroy() end
		if flyBodyGyro then flyBodyGyro:Destroy() end
		if flyConnection then flyConnection:Disconnect() end
		flyBodyVelocity, flyBodyGyro, flyConnection = nil, nil, nil
		return
	end
	local hrp = getLocalHRP()
	if not hrp then return end
	flyBodyVelocity = Instance.new("BodyVelocity")
	flyBodyVelocity.Velocity = Vector3.zero
	flyBodyVelocity.MaxForce = Vector3.new(1e9, 1e9, 1e9)
	flyBodyVelocity.Parent = hrp
	flyBodyGyro = Instance.new("BodyGyro")
	flyBodyGyro.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
	flyBodyGyro.D = 100
	flyBodyGyro.Parent = hrp
	flyConnection = runService.RenderStepped:Connect(function()
		if not Hub.flyEnabled then return end
		local hrp2 = getLocalHRP()
		if not hrp2 then return end
		local camCF = currentCamera.CFrame
		local dir = Vector3.zero
		if userInputService:IsKeyDown(Enum.KeyCode.W) then dir += camCF.LookVector end
		if userInputService:IsKeyDown(Enum.KeyCode.S) then dir -= camCF.LookVector end
		if userInputService:IsKeyDown(Enum.KeyCode.A) then dir -= camCF.RightVector end
		if userInputService:IsKeyDown(Enum.KeyCode.D) then dir += camCF.RightVector end
		if userInputService:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.new(0,1,0) end
		if userInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir -= Vector3.new(0,1,0) end
		flyBodyVelocity.Velocity = dir.Magnitude > 0 and dir.Unit * FLY_SPEED or Vector3.zero
		flyBodyGyro.CFrame = camCF
	end)
end

local function setNoclip(enabled)
	Hub.noclipEnabled = enabled
	if noclipConn then noclipConn:Disconnect() noclipConn = nil end
	if not enabled then return end
	noclipConn = runService.Stepped:Connect(function()
		local char = localPlayer.Character
		if not char then return end
		for _, p in ipairs(char:GetDescendants()) do
			if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
		end
	end)
end

local function setFullbright(enabled)
	Hub.fullbrightEnabled = enabled
	local lighting = game:GetService("Lighting")
	if enabled then
		originalLighting = {
			Brightness = lighting.Brightness,
			Ambient = lighting.Ambient,
			OutdoorAmbient = lighting.OutdoorAmbient,
			ClockTime = lighting.ClockTime,
			FogEnd = lighting.FogEnd,
		}
		lighting.Brightness = 2
		lighting.Ambient = Color3.fromRGB(178,178,178)
		lighting.OutdoorAmbient = Color3.fromRGB(178,178,178)
		lighting.ClockTime = 14
		lighting.FogEnd = 1e9
	else
		for k, v in pairs(originalLighting) do lighting[k] = v end
	end
end

local function setAntiKick(enabled)
	Hub.antiKickEnabled = enabled
	if namecallHook then return end
	if not enabled then return end
	local oldNamecall
	oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
		local method = getnamecallmethod()
		if Hub.antiKickEnabled and self == localPlayer and (method == "Kick" or method == "Destroy") then
			return
		end
		return oldNamecall(self, ...)
	end))
	namecallHook = oldNamecall
end

-- ESP.
local function clearEsp()
	for _, objs in pairs(espObjects) do
		for _, obj in pairs(objs) do
			if typeof(obj) ~= "string" and obj and obj.__OBJECT_EXISTS then obj:Destroy() end
		end
	end
	espObjects = {}
end

local function createEspPlayer(player)
	local box = Drawing.new("Square")
	box.Visible = false box.Color = Color3.fromRGB(255,60,60) box.Thickness = 1.5 box.Filled = false
	local name_ = Drawing.new("Text")
	name_.Visible = false name_.Color = COLOR_TEXT name_.Size = 12 name_.Center = true name_.Outline = true name_.OutlineColor = Color3.fromRGB(0,0,0)
	local tracer = Drawing.new("Line")
	tracer.Visible = false tracer.Color = Color3.fromRGB(80,255,120) tracer.Thickness = 1
	local hpBg = Drawing.new("Square")
	hpBg.Visible = false hpBg.Color = Color3.fromRGB(30,30,30) hpBg.Filled = true hpBg.Thickness = 1
	local hp = Drawing.new("Square")
	hp.Visible = false hp.Color = Color3.fromRGB(60,220,60) hp.Filled = true hp.Thickness = 1
	espObjects[player] = { box=box, name=name_, tracer=tracer, hpBg=hpBg, hp=hp }
end

local function setEsp(enabled)
	Hub.espEnabled = enabled
	if not enabled then
		clearEsp()
		if espUpdateConn then espUpdateConn:Disconnect() espUpdateConn = nil end
		return
	end
	for _, p in ipairs(playersService:GetPlayers()) do
		if p ~= localPlayer then createEspPlayer(p) end
	end
	playersService.PlayerAdded:Connect(function(p)
		if Hub.espEnabled then createEspPlayer(p) end
	end)
	playersService.PlayerRemoving:Connect(function(p)
		if espObjects[p] then
			for _, o in pairs(espObjects[p]) do
				if o and o.__OBJECT_EXISTS then o:Destroy() end
			end
			espObjects[p] = nil
		end
	end)
	espUpdateConn = runService.RenderStepped:Connect(function()
		for player, objs in pairs(espObjects) do
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local visible = false
			if hrp and hum and hum.Health > 0 then
				local top, tOn = currentCamera:WorldToViewportPoint(hrp.Position + Vector3.new(0,3,0))
				local bot, bOn = currentCamera:WorldToViewportPoint(hrp.Position - Vector3.new(0,3,0))
				if tOn and bOn and top.Z > 0 then
					visible = true
					local h = math.abs(top.Y - bot.Y)
					local w = h * 0.5
					local cx = top.X
					-- Box.
					objs.box.Size = Vector2.new(w, h)
					objs.box.Position = Vector2.new(cx - w/2, top.Y)
					objs.box.Visible = true
					-- Name + dist.
					local myHrp = getLocalHRP()
					local dist = myHrp and math.floor((hrp.Position - myHrp.Position).Magnitude) or 0
					objs.name.Text = player.Name .. "  " .. dist .. "m"
					objs.name.Position = Vector2.new(cx, top.Y - 15)
					objs.name.Visible = true
					-- Tracer.
					local vp = currentCamera.ViewportSize
					objs.tracer.From = Vector2.new(vp.X/2, vp.Y)
					objs.tracer.To = Vector2.new(bot.X, bot.Y)
					objs.tracer.Visible = true
					-- HP bar.
					local ratio = hum.Health / hum.MaxHealth
					local barH = h * ratio
					objs.hpBg.Size = Vector2.new(4, h)
					objs.hpBg.Position = Vector2.new(cx - w/2 - 7, top.Y)
					objs.hpBg.Visible = true
					objs.hp.Size = Vector2.new(4, barH)
					objs.hp.Position = Vector2.new(cx - w/2 - 7, top.Y + (h - barH))
					objs.hp.Color = Color3.fromRGB(255 - ratio*255, ratio*255, 0)
					objs.hp.Visible = true
				end
			end
			if not visible then
				objs.box.Visible = false objs.name.Visible = false
				objs.tracer.Visible = false objs.hpBg.Visible = false objs.hp.Visible = false
			end
		end
	end)
end

-- Chams.
local function clearChams()
	for _, h in pairs(chamObjects) do
		if typeof(h) == "Instance" then pcall(function() h:Destroy() end) end
	end
	chamObjects = {}
end

local function setChams(enabled)
	Hub.chamEnabled = enabled
	if not enabled then clearChams() return end
	for _, p in ipairs(playersService:GetPlayers()) do
		if p == localPlayer then continue end
		local hl = Instance.new("Highlight")
		hl.FillColor = Color3.fromRGB(120,80,255)
		hl.OutlineColor = Color3.fromRGB(255,255,255)
		hl.FillTransparency = 0.4
		hl.OutlineTransparency = 0
		if p.Character then hl.Adornee = p.Character end
		p.CharacterAdded:Connect(function(c) if Hub.chamEnabled then hl.Adornee = c end end)
		hl.Parent = gethui()
		chamObjects[p] = hl
	end
end

-- Aimbot.
local function setAimbot(enabled)
	Hub.aimbotEnabled = enabled
	if aimbotConn then aimbotConn:Disconnect() aimbotConn = nil end
	if not enabled then return end
	aimbotConn = runService.RenderStepped:Connect(function()
		if not userInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then return end
		local target = getClosestPlayer()
		if not target then return end
		local hrp = target.Character and target.Character:FindFirstChild("HumanoidRootPart")
		if hrp then currentCamera.CFrame = CFrame.lookAt(currentCamera.CFrame.Position, hrp.Position) end
	end)
end

-- Silent Aim.
local function setSilentAim(enabled)
	Hub.silentAimEnabled = enabled
	if silentAimHook then
		pcall(restorefunction, silentAimHook)
		silentAimHook = nil
	end
	if not enabled then return end
	local oldW2V
	oldW2V = hookfunction(currentCamera.WorldToViewportPoint, newcclosure(function(self, pos)
		if Hub.silentAimEnabled then
			local t = getClosestPlayer()
			if t then
				local hrp = t.Character and t.Character:FindFirstChild("HumanoidRootPart")
				if hrp then return oldW2V(self, hrp.Position) end
			end
		end
		return oldW2V(self, pos)
	end))
	silentAimHook = currentCamera.WorldToViewportPoint
end

-- Godmode.
local godmodeConn = nil
local function setGodmode(enabled)
	Hub.godmodeEnabled = enabled
	if godmodeConn then godmodeConn:Disconnect() godmodeConn = nil end
	if not enabled then return end
	godmodeConn = runService.Heartbeat:Connect(function()
		local hum = getLocalHumanoid()
		if hum then hum.Health = hum.MaxHealth end
	end)
end

-- TP to closest.
local function tpClosest()
	local hrp = getLocalHRP()
	local t = getClosestPlayer()
	if not (hrp and t) then showNotif("No target found", Color3.fromRGB(255,100,60)) return end
	local tHrp = t.Character and t.Character:FindFirstChild("HumanoidRootPart")
	if tHrp then
		hrp.CFrame = tHrp.CFrame + tHrp.CFrame.LookVector * 3
		showNotif("Teleported to " .. t.Name, COLOR_ACCENT)
	end
end

--------------------------------------------------------------------------------
-- FEATURE DISPATCHER
--------------------------------------------------------------------------------

local featureHandlers = {
	[1]  = function(s) setSpeed(s) end,
	[2]  = function(s) setFly(s) end,
	[3]  = function(s) setEsp(s) end,
	[4]  = function(s) setAimbot(s) end,
	[5]  = function(s) setSilentAim(s) end,
	[6]  = function(s) setNoclip(s) end,
	[7]  = function(s) setInfiniteJump(s) end,
	[8]  = function(s) setFullbright(s) end,
	[9]  = function(s) setAntiKick(s) end,
	[10] = function(s) setChams(s) end,
	[11] = function(s) setGodmode(s) end,
	[12] = function(_) tpClosest() end, -- one-shot
}

local function activateToggle(index)
	local def = TOGGLES[index]
	local btn = toggleBtnMap[index]
	if not def or not btn then return end

	-- One-shot buttons.
	if index == 12 then
		featureHandlers[index](true)
		return
	end

	local newState = not btn._state
	btn.updateVisual(newState)
	if def.key then Hub[def.key] = newState end
	if featureHandlers[index] then featureHandlers[index](newState) end
	showNotif((def.label) .. ": " .. (newState and "ON" or "OFF"), newState and COLOR_ON or COLOR_SUBTEXT)
end

--------------------------------------------------------------------------------
-- MOUSE HIT DETECTION
--------------------------------------------------------------------------------

local function inRect(pos, rectPos, rectSize)
	return pos.X >= rectPos.X and pos.X <= rectPos.X + rectSize.X
		and pos.Y >= rectPos.Y and pos.Y <= rectPos.Y + rectSize.Y
end

local function getMousePos()
	return userInputService:GetMouseLocation()
end

-- Input handling.
userInputService.InputBegan:Connect(function(input, gpe)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		local mp = getMousePos()

		-- Close button.
		if inRect(mp, closeBtn.Position - Vector2.new(6, 4), Vector2.new(20, 20)) then
			Hub.open = false
			for _, d in pairs(windowDrawings) do d.Visible = false end
			for _, btn in ipairs(toggleButtons) do
				btn.bg.Visible = false btn.border.Visible = false
				btn.icon.Visible = false btn.label.Visible = false
				btn.pill.Visible = false btn.pillDot.Visible = false
			end
			return
		end

		-- Header drag.
		if Hub.open and inRect(mp, windowPos, Vector2.new(WIN_W, HEADER_H)) then
			dragging = true
			dragOffset = mp - windowPos
			return
		end

		-- Toggle buttons.
		if Hub.open then
			for i, btn in ipairs(toggleButtons) do
				if inRect(mp, btn.bg.Position, Vector2.new(COL_W, TOGGLE_H)) then
					activateToggle(i)
					break
				end
			end
		end
	end

	-- Insert key: toggle visibility.
	if input.KeyCode == Enum.KeyCode.Insert then
		Hub.open = not Hub.open
		for _, d in pairs(windowDrawings) do d.Visible = Hub.open end
		for _, btn in ipairs(toggleButtons) do
			btn.bg.Visible = Hub.open btn.border.Visible = Hub.open
			btn.icon.Visible = Hub.open btn.label.Visible = Hub.open
			btn.pill.Visible = Hub.open btn.pillDot.Visible = Hub.open
		end
	end
end)

userInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		dragging = false
	end
end)

-- Drag update.
runService.RenderStepped:Connect(function()
	if dragging and Hub.open then
		local mp = getMousePos()
		repositionWindow(mp - dragOffset)
	end
end)

--------------------------------------------------------------------------------
-- RESTORE ON RESPAWN
--------------------------------------------------------------------------------

localPlayer.CharacterAdded:Connect(function()
	task.wait(1)
	if Hub.speedEnabled then setSpeed(true) end
	if Hub.flyEnabled then setFly(true) end
	if Hub.noclipEnabled then setNoclip(true) end
	if Hub.infiniteJumpEnabled then setInfiniteJump(true) end
end)

--------------------------------------------------------------------------------
-- READY
--------------------------------------------------------------------------------

showNotif("Potassium Hub loaded!", COLOR_ACCENT)

if shared.Hub then
	pcall(function()
		if shared.Hub.detach then shared.Hub.detach() end
	end)
end

shared.Hub = Hub
