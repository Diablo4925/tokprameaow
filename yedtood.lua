local env = getgenv()

local function cleanupPrev(st)
	if not st then return end
	st.alive = false
	st.enabled = false
	if st.loopThread then
		pcall(task.cancel, st.loopThread)
		st.loopThread = nil
	end
	if st.sheenThread then
		pcall(task.cancel, st.sheenThread)
		st.sheenThread = nil
	end
	if type(st.restoreFx) == "function" then
		pcall(st.restoreFx)
		st.restoreFx = nil
	end
	if type(st.stopCast) == "function" then
		pcall(st.stopCast)
		st.stopCast = nil
	end
	if st.conns then
		for _, c in st.conns do
			pcall(function()
				c:Disconnect()
			end)
		end
		table.clear(st.conns)
	end
	if st.gui then
		pcall(function()
			st.gui:Destroy()
		end)
		st.gui = nil
	end
end

if env.CatCatFishState then
	cleanupPrev(env.CatCatFishState)
	env.CatCatFishState = nil
end

local Players = cloneref(game:GetService("Players"))
local rs = cloneref(game:GetService("ReplicatedStorage"))
local run = cloneref(game:GetService("RunService"))
local ts = cloneref(game:GetService("TweenService"))
local uis = cloneref(game:GetService("UserInputService"))
local ws = cloneref(game:GetService("Workspace"))
local vu = cloneref(game:GetService("VirtualUser"))
local sfxSvc = cloneref(game:GetService("SoundService"))

local lp = Players.LocalPlayer
local pgui = lp:WaitForChild("PlayerGui")
local GardenPlay = rs:WaitForChild("GardenPlay")
local LagoonFX = rs:WaitForChild("LagoonFX")
local LagoonSpecies = {}
pcall(function()
	local m = rs:FindFirstChild("LagoonSpecies")
	if m then
		local ok, res = pcall(require, m)
		if ok and type(res) == "table" then
			LagoonSpecies = res
		end
	end
	if type(setthreadidentity) == "function" then
		setthreadidentity(8)
	end
end)

local cfg = {
	fishIcon = "rbxassetid://72993449565996",
	fabIcon = "rbxthumb://type=Asset&id=135640158802059&w=150&h=150",
	clickRingImg = "rbxassetid://99851851",
	sfxClick = "",
	sfxClose = "",
	sfxOpen = "",
	sizeFish = UDim2.new(0, 310, 0, 496),
	sizePonds = UDim2.new(0, 310, 0, 412),
	sizeMini = UDim2.new(0, 310, 0, 44),
	goldSeq = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 218, 108)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(168, 114, 34)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 232, 148)),
	}),
	fishSeq = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(95, 255, 165)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 218, 108)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 225, 255)),
	}),
	activeTweens = setmetatable({}, { __mode = "k" }),
	sfxPool = {},
	sfxIdx = 0,
}

local conns = {}
local state = {
	alive = true,
	enabled = false,
	activeTab = "fish",
	mode = "hyper",
	noFx = true,
	antiAfk = true,
	autoRod = true,
	minimized = false,
	uiOpen = true,
	fitScale = 1,
	closing = false,
	dragging = false,
	targetPos = UDim2.new(0.5, 0, 0.5, 0),
	phase = "idle",
	casting = false,
	inWater = false,
	meter = nil,
	firedStep = 0,
	lastLandAt = 0,
	castStartAt = 0,
	cycleStartAt = 0,
	caught = 0,
	totalCycleSec = 0,
	bestKg = 0,
	bestName = "-",
	lastFishText = "Waiting first catch...",
	lastFishCol = Color3.fromRGB(190, 225, 215),
	prevStrokeMode = "",
	loopThread = nil,
	sheenThread = nil,
	restoreFx = nil,
	stopCast = nil,
	gui = nil,
	conns = conns,
	api = nil,
}
env.CatCatFishState = state

local ui = {}

local function tw(inst, dur, props, style, dir)
	if not inst then return nil end
	local map = cfg.activeTweens[inst]
	if not map then
		map = {}
		cfg.activeTweens[inst] = map
	end
	for k in props do
		local old = map[k]
		if old then
			pcall(function()
				old:Cancel()
			end)
		end
	end
	local tween = ts:Create(inst, TweenInfo.new(dur or 0.16, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	for k in props do
		map[k] = tween
	end
	tween:Play()
	return tween
end

local function playSfx(id, vol, pitch)
	if not id or id == "" then return end
	if #cfg.sfxPool < 4 then
		local s = Instance.new("Sound")
		s.Parent = sfxSvc
		table.insert(cfg.sfxPool, s)
	end
	cfg.sfxIdx = (cfg.sfxIdx % #cfg.sfxPool) + 1
	local s = cfg.sfxPool[cfg.sfxIdx]
	s.SoundId = id
	s.Volume = vol or 0.45
	s.PlaybackSpeed = pitch or 1
	pcall(function()
		s:Play()
	end)
end

local function addCorner(inst, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 8)
	c.Parent = inst
	return c
end

local function addStroke(inst, col, thick)
	local s = Instance.new("UIStroke")
	s.Color = col
	s.Thickness = thick or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function addGrad(inst, c1, c2, rot, c3)
	local g = Instance.new("UIGradient")
	if c3 then
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, c1),
			ColorSequenceKeypoint.new(0.5, c2),
			ColorSequenceKeypoint.new(1, c3),
		})
	else
		g.Color = ColorSequence.new(c1, c2)
	end
	g.Rotation = rot or 90
	g.Parent = inst
	return g
end

local function spawnSparksAt(x, y, col, count, minD, maxD)
	if not ui.fxLayer or state.closing then return end
	for i = 1, (count or 6) do
		local sp = Instance.new("Frame")
		sp.AnchorPoint = Vector2.new(0.5, 0.5)
		sp.Position = UDim2.fromOffset(x, y)
		local sz = math.random(3, 5)
		sp.Size = UDim2.fromOffset(sz, sz)
		sp.BackgroundColor3 = col or Color3.fromRGB(255, 222, 115)
		sp.BorderSizePixel = 0
		sp.ZIndex = 42
		sp.Parent = ui.fxLayer
		addCorner(sp, 6)
		local ang = math.rad((360 / (count or 6)) * i + math.random(-15, 15))
		local dist = math.random(minD or 18, maxD or 34)
		tw(sp, 0.34, {
			Position = UDim2.fromOffset(x + math.cos(ang) * dist, y + math.sin(ang) * dist),
			Size = UDim2.fromOffset(1, 1),
			BackgroundTransparency = 1,
		}, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		task.delay(0.36, function()
			if sp and sp.Parent then
				sp:Destroy()
			end
		end)
	end
end

local function spawnClickFx(col)
	if not ui.fxLayer or state.closing then return end
	local mpos = uis:GetMouseLocation()
	local ring = Instance.new("ImageLabel")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromOffset(mpos.X, mpos.Y)
	ring.Size = UDim2.fromOffset(8, 8)
	ring.BackgroundTransparency = 1
	ring.Image = cfg.clickRingImg
	ring.ImageColor3 = col or Color3.fromRGB(255, 222, 115)
	ring.ImageTransparency = 0.12
	ring.ZIndex = 41
	ring.Parent = ui.fxLayer
	tw(ring, 0.32, {
		Size = UDim2.fromOffset(72, 72),
		ImageTransparency = 1,
	}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	task.delay(0.34, function()
		if ring and ring.Parent then
			ring:Destroy()
		end
	end)
	spawnSparksAt(mpos.X, mpos.Y, col, 6, 20, 36)
end

local function spawnFloatText(targetInst, text, color)
	if not targetInst or not targetInst.Parent or not ui.fxLayer or state.closing then return end
	local ap = targetInst.AbsolutePosition
	local as = targetInst.AbsoluteSize
	local cx = ap.X + as.X * 0.5
	local cy = ap.Y + as.Y * 0.5
	local lbl = Instance.new("TextLabel")
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = UDim2.fromOffset(cx, cy)
	lbl.Size = UDim2.fromOffset(140, 22)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = color or Color3.fromRGB(255, 225, 115)
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextSize = 14
	lbl.ZIndex = 43
	lbl.Parent = ui.fxLayer
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(16, 10, 8)
	st.Thickness = 1.5
	st.Parent = lbl
	tw(lbl, 0.85, {
		Position = UDim2.fromOffset(cx, cy - 26),
		TextTransparency = 1,
	}, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	tw(st, 0.85, { Transparency = 1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	task.delay(0.87, function()
		if lbl and lbl.Parent then
			lbl:Destroy()
		end
	end)
end

local function bounceIcon(img)
	if not img or not img.Parent then return end
	local sc = img:FindFirstChildOfClass("UIScale")
	if not sc then
		sc = Instance.new("UIScale")
		sc.Parent = img
	end
	sc.Scale = 1.22
	tw(sc, 0.24, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

local function attachJuice(btn, hoverScale, pressScale, clickColor, skipClickFx)
	local sc = btn:FindFirstChildOfClass("UIScale")
	if not sc then
		sc = Instance.new("UIScale")
		sc.Parent = btn
	end
	local hSc = hoverScale or 1.04
	local pSc = pressScale or 0.93
	table.insert(conns, btn.MouseEnter:Connect(function()
		tw(sc, 0.18, { Scale = hSc }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		playSfx(cfg.sfxClick, 0.1, 1.45)
	end))
	table.insert(conns, btn.MouseLeave:Connect(function()
		tw(sc, 0.18, { Scale = 1 }, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
	end))
	table.insert(conns, btn.MouseButton1Down:Connect(function()
		tw(sc, 0.06, { Scale = pSc }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end))
	table.insert(conns, btn.MouseButton1Up:Connect(function()
		tw(sc, 0.18, { Scale = hSc }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	end))
	if not skipClickFx then
		table.insert(conns, btn.MouseButton1Click:Connect(function()
			spawnClickFx(clickColor)
		end))
	end
end

local function getRod()
	local chr = lp.Character
	if chr then
		for _, ch in chr:GetChildren() do
			if ch:IsA("Tool") and (ch:GetAttribute("Garden") == 1 or ch.Name == "เบ็ดตกปลา") then
				return ch, true
			end
		end
	end
	local bp = lp:FindFirstChild("Backpack")
	if bp then
		for _, ch in bp:GetChildren() do
			if ch:IsA("Tool") and (ch:GetAttribute("Garden") == 1 or ch.Name == "เบ็ดตกปลา") then
				return ch, false
			end
		end
	end
	return nil, false
end

local function ensureRod()
	local rod, equipped = getRod()
	if not rod then return false end
	if equipped then return true end
	local chr = lp.Character
	local hum = chr and chr:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		hum:EquipTool(rod)
		return true
	end
	return false
end

local function warpPond(pondName)
	local chr = lp.Character
	local hrp = chr and chr:FindFirstChild("HumanoidRootPart")
	local mv = ws:FindFirstChild("Meowjung Vale")
	local pond = mv and mv:FindFirstChild(pondName)
	if not hrp or not pond or not pond:IsA("BasePart") then return false end

	local pPos = pond.Position
	local rx = pond.Size.Y * 0.5 + 5
	local rz = pond.Size.Z * 0.5 + 5
	local offsets = {
		Vector3.new(rx, 0, 0),
		Vector3.new(-rx, 0, 0),
		Vector3.new(0, 0, rz),
		Vector3.new(0, 0, -rz),
	}

	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { chr, pond }

	local bestSpot = nil
	local bestDist = math.huge
	for _, off in offsets do
		local cand = Vector3.new(pPos.X + off.X, pPos.Y + 25, pPos.Z + off.Z)
		local hit = ws:Raycast(cand, Vector3.new(0, -40, 0), rp)
		if hit and hit.Instance and hit.Instance.CanCollide and hit.Position.Y >= pPos.Y - 1 then
			local d = (hit.Position - hrp.Position).Magnitude
			if d < bestDist then
				bestDist = d
				bestSpot = hit.Position + Vector3.new(0, 3.5, 0)
			end
		end
	end

	if not bestSpot then
		bestSpot = Vector3.new(pPos.X + rx, pPos.Y + 4, pPos.Z)
	end

	local lookTarget = Vector3.new(pPos.X, bestSpot.Y, pPos.Z)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.CFrame = CFrame.lookAt(bestSpot, lookTarget)
	return true
end

local pausedFxConns = {}
local function applyNoFx(active)
	if active then
		if type(getconnections) == "function" then
			local okList, list = pcall(getconnections, LagoonFX.OnClientEvent)
			if okList and type(list) == "table" then
				for _, c in list do
					local okEn, en = pcall(function() return c.Enabled end)
					local okFn, fn = pcall(function() return c.Function end)
					if okEn and en and okFn and type(fn) == "function" then
						local isExec = type(isexecutorclosure) == "function" and select(2, pcall(isexecutorclosure, fn)) == true
						if not isExec then
							local info = debug.getinfo(fn)
							local src = tostring(info and info.source or "")
							local ln = tonumber(info and info.currentline) or 0
							if src:find("CatchMoment", 1, true) or (src:find("Lagoon", 1, true) and ln > 0 and ln < 200) then
								if pcall(function() c:Disable() end) then
									table.insert(pausedFxConns, c)
								end
							end
						end
					end
				end
			end
		end
		pcall(function()
			run:UnbindFromRenderStep("ReelPulse")
		end)
		local cm = pgui:FindFirstChild("CatchMoment")
		if cm then
			for _, d in cm:GetChildren() do
				if d:IsA("GuiObject") then
					d.Visible = false
				end
			end
		end
	else
		for _, c in pausedFxConns do
			pcall(function()
				c:Enable()
			end)
		end
		table.clear(pausedFxConns)
	end
end

state.restoreFx = function()
	applyNoFx(false)
end

state.stopCast = function()
	pcall(function()
		GardenPlay:FireServer(true)
	end)
end

local function getTargetSize()
	if state.minimized then
		return cfg.sizeMini
	end
	if state.activeTab == "ponds" then
		return cfg.sizePonds
	end
	return cfg.sizeFish
end

local function computeFitScale()
	local abs = ui.gui and ui.gui.AbsoluteSize or Vector2.new(1280, 720)
	if abs.X <= 0 or abs.Y <= 0 then
		return 1
	end
	local tSz = getTargetSize()
	local sx = (abs.X - 24) / math.max(1, tSz.X.Offset)
	local sy = (abs.Y - 24) / math.max(1, tSz.Y.Offset)
	return math.clamp(math.min(1, sx, sy), 0.45, 1)
end

local function clampMainTargetPos()
	if not ui.gui then return end
	local absGui = ui.gui.AbsoluteSize
	if absGui.X <= 0 or absGui.Y <= 0 then return end
	local tSz = getTargetSize()
	local halfW = (tSz.X.Offset * state.fitScale) * 0.5
	local halfH = (tSz.Y.Offset * state.fitScale) * 0.5
	local p = state.targetPos
	local cx = absGui.X * p.X.Scale + p.X.Offset
	local cy = absGui.Y * p.Y.Scale + p.Y.Offset
	local minX = math.min(halfW + 6, absGui.X * 0.5)
	local maxX = math.max(absGui.X - halfW - 6, absGui.X * 0.5)
	local minY = math.min(halfH + 6, absGui.Y * 0.5)
	local maxY = math.max(absGui.Y - halfH - 6, absGui.Y * 0.5)
	cx = math.clamp(cx, minX, maxX)
	cy = math.clamp(cy, minY, maxY)
	state.targetPos = UDim2.new(0.5, math.round(cx - absGui.X * 0.5), 0.5, math.round(cy - absGui.Y * 0.5))
end

local function applyFitScale(animate)
	state.fitScale = computeFitScale()
	clampMainTargetPos()
	if ui.fabScale then
		local abs = ui.gui and ui.gui.AbsoluteSize or Vector2.new(1280, 720)
		ui.fabScale.Scale = (abs.Y > 0 and abs.Y < 460) and 0.88 or 1
	end
	if state.uiOpen and not state.closing and ui.mainScale then
		if animate then
			tw(ui.mainScale, 0.2, { Scale = state.fitScale }, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
		else
			ui.mainScale.Scale = state.fitScale
		end
	end
end

local function runSheen()
	if not state.gui or state.closing or not ui.sheen then return end
	ui.sheen.Position = UDim2.new(-0.35, 0, -0.4, 0)
	tw(ui.sheen, 0.75, { Position = UDim2.new(1.3, 0, -0.4, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
end

do
	local parentGui = (type(gethui) == "function" and gethui()) or pgui
	for _, root in { pgui, parentGui } do
		for _, oldName in { "CatCatFishGUI", "KingGayFishGUI" } do
			local old = root:FindFirstChild(oldName)
			if old then
				old:Destroy()
			end
		end
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "KingGayFishGUI"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 2147483647
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
	gui.IgnoreGuiInset = false
	gui.Parent = parentGui
	state.gui = gui
	ui.gui = gui

	local fxLayer = Instance.new("Frame")
	fxLayer.Size = UDim2.fromScale(1, 1)
	fxLayer.BackgroundTransparency = 1
	fxLayer.ZIndex = 40
	fxLayer.Parent = gui
	ui.fxLayer = fxLayer

	local fab = Instance.new("TextButton")
	fab.Name = "FloatingToggle"
	fab.AnchorPoint = Vector2.new(0, 0.5)
	fab.Size = UDim2.fromOffset(56, 56)
	fab.Position = UDim2.new(0, 12, 0.28, 0)
	fab.BackgroundTransparency = 1
	fab.BorderSizePixel = 0
	fab.Text = ""
	fab.AutoButtonColor = false
	fab.Active = true
	fab.ZIndex = 35
	fab.Parent = gui
	local fabScale = Instance.new("UIScale")
	fabScale.Scale = 1
	fabScale.Parent = fab
	ui.fabScale = fabScale
	local fabImg = Instance.new("ImageLabel")
	fabImg.AnchorPoint = Vector2.new(0.5, 0.5)
	fabImg.Position = UDim2.fromScale(0.5, 0.5)
	fabImg.Size = UDim2.fromScale(1, 1)
	fabImg.BackgroundTransparency = 1
	fabImg.Image = cfg.fabIcon
	fabImg.ScaleType = Enum.ScaleType.Fit
	fabImg.ZIndex = 36
	fabImg.Parent = fab
	local fabDot = Instance.new("Frame")
	fabDot.AnchorPoint = Vector2.new(1, 1)
	fabDot.Position = UDim2.new(1, -2, 1, -2)
	fabDot.Size = UDim2.fromOffset(10, 10)
	fabDot.BackgroundColor3 = Color3.fromRGB(233, 198, 129)
	fabDot.BorderSizePixel = 0
	fabDot.ZIndex = 37
	fabDot.Parent = fab
	addCorner(fabDot, 10)
	addStroke(fabDot, Color3.fromRGB(18, 12, 10), 1.4)
	ui.fab = fab
	ui.fabImg = fabImg
	ui.fabDot = fabDot

	local main = Instance.new("Frame")
	main.Name = "Main"
	main.AnchorPoint = Vector2.new(0.5, 0.5)
	main.Size = cfg.sizeFish
	main.Position = state.targetPos
	main.BackgroundColor3 = Color3.fromRGB(30, 23, 19)
	main.BorderSizePixel = 0
	main.Active = true
	main.ClipsDescendants = true
	main.ZIndex = 10
	main.Parent = gui
	addCorner(main, 12)
	addGrad(main, Color3.fromRGB(36, 27, 22), Color3.fromRGB(17, 13, 12), 90)
	ui.main = main

	local mainScale = Instance.new("UIScale")
	mainScale.Scale = 0.78
	mainScale.Parent = main
	ui.mainScale = mainScale

	local mainStroke = addStroke(main, Color3.fromRGB(255, 255, 255), 2)
	ui.mainStrokeGrad = addGrad(mainStroke, Color3.fromRGB(255, 218, 108), Color3.fromRGB(168, 114, 34), 45, Color3.fromRGB(255, 232, 148))

	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 44)
	header.BackgroundColor3 = Color3.fromRGB(56, 40, 28)
	header.BorderSizePixel = 0
	header.ClipsDescendants = true
	header.ZIndex = 11
	header.Parent = main
	addCorner(header, 12)
	addGrad(header, Color3.fromRGB(56, 40, 28), Color3.fromRGB(34, 24, 18), 90)
	ui.header = header

	local sheen = Instance.new("Frame")
	sheen.Position = UDim2.new(-0.35, 0, -0.4, 0)
	sheen.Size = UDim2.new(0, 46, 1.8, 0)
	sheen.Rotation = 25
	sheen.BackgroundColor3 = Color3.fromRGB(255, 238, 185)
	sheen.BackgroundTransparency = 0.82
	sheen.BorderSizePixel = 0
	sheen.ZIndex = 11
	sheen.Parent = header
	local sheenGrad = Instance.new("UIGradient")
	sheenGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	sheenGrad.Parent = sheen
	ui.sheen = sheen

	local headerLine = Instance.new("Frame")
	headerLine.Position = UDim2.new(0, 0, 1, -1)
	headerLine.Size = UDim2.new(1, 0, 0, 1)
	headerLine.BackgroundColor3 = Color3.fromRGB(214, 164, 66)
	headerLine.BorderSizePixel = 0
	headerLine.ZIndex = 12
	headerLine.Parent = header

	local iconBadge = Instance.new("Frame")
	iconBadge.Position = UDim2.new(0, 9, 0, 8)
	iconBadge.Size = UDim2.new(0, 28, 0, 28)
	iconBadge.BackgroundColor3 = Color3.fromRGB(24, 18, 15)
	iconBadge.BorderSizePixel = 0
	iconBadge.ZIndex = 12
	iconBadge.Parent = header
	addCorner(iconBadge, 7)
	addStroke(iconBadge, Color3.fromRGB(214, 164, 66), 1.2)

	local headerImg = Instance.new("ImageLabel")
	headerImg.Position = UDim2.new(0, 3, 0, 3)
	headerImg.Size = UDim2.new(1, -6, 1, -6)
	headerImg.BackgroundTransparency = 1
	headerImg.Image = cfg.fishIcon
	headerImg.ScaleType = Enum.ScaleType.Fit
	headerImg.ZIndex = 13
	headerImg.Parent = iconBadge
	ui.headerImg = headerImg

	local title = Instance.new("TextLabel")
	title.Position = UDim2.new(0, 42, 0, 5)
	title.Size = UDim2.new(0, 118, 0, 22)
	title.BackgroundTransparency = 1
	title.Text = "AUTO FISH"
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Font = Enum.Font.FredokaOne
	title.TextSize = 13
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 12
	title.Parent = header
	addGrad(title, Color3.fromRGB(255, 242, 200), Color3.fromRGB(240, 185, 72), 90)
	local titleStroke = Instance.new("UIStroke")
	titleStroke.Color = Color3.fromRGB(16, 11, 8)
	titleStroke.Thickness = 1.5
	titleStroke.Parent = title
	ui.title = title

	local subTitle = Instance.new("TextLabel")
	subTitle.Position = UDim2.new(0, 42, 0, 26)
	subTitle.Size = UDim2.new(0, 118, 0, 13)
	subTitle.BackgroundTransparency = 1
	subTitle.Text = "KING GAY • CAT CAT"
	subTitle.TextColor3 = Color3.fromRGB(185, 155, 115)
	subTitle.Font = Enum.Font.GothamBold
	subTitle.TextSize = 9
	subTitle.TextTruncate = Enum.TextTruncate.AtEnd
	subTitle.TextXAlignment = Enum.TextXAlignment.Left
	subTitle.ZIndex = 12
	subTitle.Parent = header

	local afkBtn = Instance.new("TextButton")
	afkBtn.Position = UDim2.new(1, -138, 0, 9)
	afkBtn.Size = UDim2.new(0, 34, 0, 26)
	afkBtn.BackgroundColor3 = Color3.fromRGB(26, 76, 62)
	afkBtn.BorderSizePixel = 0
	afkBtn.Text = "AFK"
	afkBtn.TextColor3 = Color3.fromRGB(140, 255, 205)
	afkBtn.Font = Enum.Font.GothamBold
	afkBtn.TextSize = 8
	afkBtn.AutoButtonColor = false
	afkBtn.ZIndex = 13
	afkBtn.Parent = header
	addCorner(afkBtn, 6)
	ui.afkStroke = addStroke(afkBtn, Color3.fromRGB(68, 210, 155), 1)
	attachJuice(afkBtn, 1.07, 0.92, Color3.fromRGB(90, 240, 185))
	ui.afkBtn = afkBtn

	local noFxBtn = Instance.new("TextButton")
	noFxBtn.Position = UDim2.new(1, -100, 0, 9)
	noFxBtn.Size = UDim2.new(0, 38, 0, 26)
	noFxBtn.BackgroundColor3 = Color3.fromRGB(20, 66, 86)
	noFxBtn.BorderSizePixel = 0
	noFxBtn.Text = "NO FX"
	noFxBtn.TextColor3 = Color3.fromRGB(125, 235, 255)
	noFxBtn.Font = Enum.Font.GothamBold
	noFxBtn.TextSize = 8
	noFxBtn.AutoButtonColor = false
	noFxBtn.ZIndex = 13
	noFxBtn.Parent = header
	addCorner(noFxBtn, 6)
	ui.noFxStroke = addStroke(noFxBtn, Color3.fromRGB(56, 188, 240), 1)
	attachJuice(noFxBtn, 1.07, 0.92, Color3.fromRGB(95, 225, 255))
	ui.noFxBtn = noFxBtn

	local minBtn = Instance.new("TextButton")
	minBtn.Position = UDim2.new(1, -58, 0, 9)
	minBtn.Size = UDim2.new(0, 24, 0, 26)
	minBtn.BackgroundColor3 = Color3.fromRGB(54, 42, 34)
	minBtn.BorderSizePixel = 0
	minBtn.Text = "-"
	minBtn.TextColor3 = Color3.fromRGB(245, 225, 185)
	minBtn.Font = Enum.Font.FredokaOne
	minBtn.TextSize = 16
	minBtn.AutoButtonColor = false
	minBtn.ZIndex = 13
	minBtn.Parent = header
	addCorner(minBtn, 6)
	addStroke(minBtn, Color3.fromRGB(110, 84, 52), 1)
	attachJuice(minBtn, 1.08, 0.9, Color3.fromRGB(245, 195, 75))
	ui.minBtn = minBtn

	local closeBtn = Instance.new("TextButton")
	closeBtn.Position = UDim2.new(1, -31, 0, 9)
	closeBtn.Size = UDim2.new(0, 24, 0, 26)
	closeBtn.BackgroundColor3 = Color3.fromRGB(204, 39, 39)
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.Font = Enum.Font.FredokaOne
	closeBtn.TextSize = 14
	closeBtn.AutoButtonColor = false
	closeBtn.ZIndex = 13
	closeBtn.Parent = header
	addCorner(closeBtn, 6)
	addStroke(closeBtn, Color3.fromRGB(95, 20, 20), 1)
	attachJuice(closeBtn, 1.08, 0.9, Color3.fromRGB(255, 95, 95), true)
	ui.closeBtn = closeBtn

	local modeBar = Instance.new("Frame")
	modeBar.Position = UDim2.new(0, 10, 0, 50)
	modeBar.Size = UDim2.new(0, 290, 0, 30)
	modeBar.BackgroundColor3 = Color3.fromRGB(18, 13, 12)
	modeBar.BorderSizePixel = 0
	modeBar.ZIndex = 11
	modeBar.Parent = main
	addCorner(modeBar, 8)
	addStroke(modeBar, Color3.fromRGB(95, 72, 44), 1)

	local modePill = Instance.new("Frame")
	modePill.Position = UDim2.new(0, 3, 0, 3)
	modePill.Size = UDim2.new(0, 140, 0, 24)
	modePill.BackgroundColor3 = Color3.fromRGB(142, 98, 42)
	modePill.BorderSizePixel = 0
	modePill.ZIndex = 12
	modePill.Parent = modeBar
	addCorner(modePill, 6)
	addGrad(modePill, Color3.fromRGB(168, 122, 52), Color3.fromRGB(102, 68, 28), 90)
	addStroke(modePill, Color3.fromRGB(245, 202, 92), 1)
	ui.modePill = modePill

	local function makeTabBtn(label, x)
		local btn = Instance.new("TextButton")
		btn.Position = UDim2.new(0, x, 0, 3)
		btn.Size = UDim2.new(0, 140, 0, 24)
		btn.BackgroundTransparency = 1
		btn.Text = label
		btn.TextColor3 = Color3.fromRGB(255, 240, 190)
		btn.Font = Enum.Font.FredokaOne
		btn.TextSize = 10
		btn.AutoButtonColor = false
		btn.ZIndex = 13
		btn.Parent = modeBar
		attachJuice(btn, 1.03, 0.95, Color3.fromRGB(255, 218, 108))
		return btn
	end

	ui.fishTabBtn = makeTabBtn("AUTO FISHING", 3)
	ui.pondsTabBtn = makeTabBtn("POND WARP & MAP", 147)
	ui.pondsTabBtn.TextColor3 = Color3.fromRGB(160, 140, 120)

	local fishDotTab = Instance.new("Frame")
	fishDotTab.AnchorPoint = Vector2.new(0.5, 0.5)
	fishDotTab.Position = UDim2.new(1, -10, 0.5, 0)
	fishDotTab.Size = UDim2.new(0, 6, 0, 6)
	fishDotTab.BackgroundColor3 = Color3.fromRGB(95, 255, 165)
	fishDotTab.BorderSizePixel = 0
	fishDotTab.Visible = false
	fishDotTab.ZIndex = 14
	fishDotTab.Parent = ui.fishTabBtn
	addCorner(fishDotTab, 10)
	ui.fishDotTab = fishDotTab

	local fishPage = Instance.new("Frame")
	fishPage.Position = UDim2.new(0, 0, 0, 88)
	fishPage.Size = UDim2.new(1, 0, 1, -88)
	fishPage.BackgroundTransparency = 1
	fishPage.ZIndex = 11
	fishPage.Parent = main
	ui.fishPage = fishPage

	local pondsPage = Instance.new("Frame")
	pondsPage.Position = UDim2.new(0, 0, 0, 88)
	pondsPage.Size = UDim2.new(1, 0, 1, -88)
	pondsPage.BackgroundTransparency = 1
	pondsPage.Visible = false
	pondsPage.ZIndex = 11
	pondsPage.Parent = main
	ui.pondsPage = pondsPage
end

do
	local fishPage = ui.fishPage

	local ctrlCard = Instance.new("Frame")
	ctrlCard.Position = UDim2.new(0, 10, 0, 0)
	ctrlCard.Size = UDim2.new(0, 290, 0, 76)
	ctrlCard.BackgroundColor3 = Color3.fromRGB(26, 20, 17)
	ctrlCard.BorderSizePixel = 0
	ctrlCard.ZIndex = 12
	ctrlCard.Parent = fishPage
	addCorner(ctrlCard, 9)
	addStroke(ctrlCard, Color3.fromRGB(78, 58, 38), 1)

	local fishToggleBtn = Instance.new("TextButton")
	fishToggleBtn.Position = UDim2.new(0, 6, 0, 6)
	fishToggleBtn.Size = UDim2.new(0, 278, 0, 30)
	fishToggleBtn.BackgroundColor3 = Color3.fromRGB(34, 26, 22)
	fishToggleBtn.BorderSizePixel = 0
	fishToggleBtn.Text = ""
	fishToggleBtn.AutoButtonColor = false
	fishToggleBtn.ZIndex = 13
	fishToggleBtn.Parent = ctrlCard
	addCorner(fishToggleBtn, 7)
	ui.fishToggleStroke = addStroke(fishToggleBtn, Color3.fromRGB(82, 62, 42), 1)
	attachJuice(fishToggleBtn, 1.02, 0.96, Color3.fromRGB(95, 255, 165))
	ui.fishToggleBtn = fishToggleBtn

	local fishBadge = Instance.new("Frame")
	fishBadge.Position = UDim2.new(0, 7, 0, 4)
	fishBadge.Size = UDim2.new(0, 42, 0, 22)
	fishBadge.BackgroundColor3 = Color3.fromRGB(46, 36, 28)
	fishBadge.BorderSizePixel = 0
	fishBadge.ZIndex = 14
	fishBadge.Parent = fishToggleBtn
	addCorner(fishBadge, 5)
	ui.fishBadgeStroke = addStroke(fishBadge, Color3.fromRGB(214, 164, 66), 1.2)

	local fishBadgeTxt = Instance.new("TextLabel")
	fishBadgeTxt.Size = UDim2.new(1, 0, 1, 0)
	fishBadgeTxt.BackgroundTransparency = 1
	fishBadgeTxt.Text = "[ F ]"
	fishBadgeTxt.TextColor3 = Color3.fromRGB(255, 225, 130)
	fishBadgeTxt.Font = Enum.Font.FredokaOne
	fishBadgeTxt.TextSize = 10
	fishBadgeTxt.ZIndex = 14
	fishBadgeTxt.Parent = fishBadge

	local fishSwitchLbl = Instance.new("TextLabel")
	fishSwitchLbl.Position = UDim2.new(0, 56, 0, 0)
	fishSwitchLbl.Size = UDim2.new(1, -110, 1, 0)
	fishSwitchLbl.BackgroundTransparency = 1
	fishSwitchLbl.Text = "Auto Fishing"
	fishSwitchLbl.TextColor3 = Color3.fromRGB(235, 225, 210)
	fishSwitchLbl.Font = Enum.Font.GothamBold
	fishSwitchLbl.TextSize = 12
	fishSwitchLbl.TextXAlignment = Enum.TextXAlignment.Left
	fishSwitchLbl.ZIndex = 14
	fishSwitchLbl.Parent = fishToggleBtn

	local fishTrack = Instance.new("Frame")
	fishTrack.Position = UDim2.new(1, -50, 0, 5)
	fishTrack.Size = UDim2.new(0, 42, 0, 20)
	fishTrack.BackgroundColor3 = Color3.fromRGB(66, 54, 48)
	fishTrack.BorderSizePixel = 0
	fishTrack.ZIndex = 14
	fishTrack.Parent = fishToggleBtn
	addCorner(fishTrack, 12)
	addStroke(fishTrack, Color3.fromRGB(28, 20, 35), 1)
	ui.fishTrack = fishTrack

	local fishKnob = Instance.new("Frame")
	fishKnob.Position = UDim2.new(0, 3, 0, 2)
	fishKnob.Size = UDim2.new(0, 16, 0, 16)
	fishKnob.BackgroundColor3 = Color3.new(1, 1, 1)
	fishKnob.BorderSizePixel = 0
	fishKnob.ZIndex = 14
	fishKnob.Parent = fishTrack
	addCorner(fishKnob, 12)
	ui.fishKnob = fishKnob

	local function makeOptBtn(lbl, x, w)
		local b = Instance.new("TextButton")
		b.Position = UDim2.new(0, x, 0, 42)
		b.Size = UDim2.new(0, w, 0, 28)
		b.BackgroundColor3 = Color3.fromRGB(36, 28, 22)
		b.BorderSizePixel = 0
		b.Text = lbl
		b.TextColor3 = Color3.fromRGB(190, 170, 140)
		b.Font = Enum.Font.FredokaOne
		b.TextSize = 9
		b.AutoButtonColor = false
		b.ZIndex = 13
		b.Parent = ctrlCard
		addCorner(b, 6)
		local st = addStroke(b, Color3.fromRGB(82, 62, 42), 1)
		attachJuice(b, 1.03, 0.94, Color3.fromRGB(255, 218, 108))
		return b, st
	end

	ui.hyperBtn, ui.hyperStroke = makeOptBtn("HYPER EDGE", 6, 88)
	ui.goldBtn, ui.goldStroke = makeOptBtn("GOLD PERF", 98, 88)
	ui.autoRodBtn, ui.autoRodStroke = makeOptBtn("ROD: ON", 190, 94)

	local statCard = Instance.new("Frame")
	statCard.Position = UDim2.new(0, 10, 0, 82)
	statCard.Size = UDim2.new(0, 290, 0, 64)
	statCard.BackgroundColor3 = Color3.fromRGB(26, 20, 17)
	statCard.BorderSizePixel = 0
	statCard.ZIndex = 12
	statCard.Parent = fishPage
	addCorner(statCard, 9)
	addStroke(statCard, Color3.fromRGB(78, 58, 38), 1)

	local function makeStatLbl(txt, x, w, col)
		local l = Instance.new("TextLabel")
		l.Position = UDim2.new(0, x, 0, 6)
		l.Size = UDim2.new(0, w, 0, 24)
		l.BackgroundColor3 = Color3.fromRGB(18, 13, 12)
		l.BorderSizePixel = 0
		l.Text = txt
		l.TextColor3 = col
		l.Font = Enum.Font.GothamBold
		l.TextSize = 10
		l.ZIndex = 13
		l.Parent = statCard
		addCorner(l, 5)
		addStroke(l, Color3.fromRGB(64, 48, 34), 1)
		return l
	end

	ui.fishCountLbl = makeStatLbl("Caught: 0", 6, 88, Color3.fromRGB(95, 255, 135))
	ui.fishAvgLbl = makeStatLbl("Avg: -", 98, 94, Color3.fromRGB(255, 220, 120))
	ui.fishRateLbl = makeStatLbl("Rate: -/m", 196, 88, Color3.fromRGB(130, 225, 255))

	local fishDot = Instance.new("Frame")
	fishDot.AnchorPoint = Vector2.new(0.5, 0.5)
	fishDot.Position = UDim2.new(0, 12, 0, 47)
	fishDot.Size = UDim2.new(0, 8, 0, 8)
	fishDot.BackgroundColor3 = Color3.fromRGB(215, 165, 75)
	fishDot.BorderSizePixel = 0
	fishDot.ZIndex = 13
	fishDot.Parent = statCard
	addCorner(fishDot, 10)
	ui.fishDot = fishDot

	local fishStatus = Instance.new("TextLabel")
	fishStatus.Position = UDim2.new(0, 22, 0, 35)
	fishStatus.Size = UDim2.new(1, -92, 0, 24)
	fishStatus.BackgroundTransparency = 1
	fishStatus.Text = "Ready — Press Auto Fishing [F]"
	fishStatus.TextColor3 = Color3.fromRGB(220, 205, 175)
	fishStatus.Font = Enum.Font.GothamBold
	fishStatus.TextSize = 10
	fishStatus.TextXAlignment = Enum.TextXAlignment.Left
	fishStatus.TextTruncate = Enum.TextTruncate.AtEnd
	fishStatus.ZIndex = 13
	fishStatus.Parent = statCard
	ui.fishStatus = fishStatus

	local fishBestLbl = Instance.new("TextLabel")
	fishBestLbl.Position = UDim2.new(1, -68, 0, 38)
	fishBestLbl.Size = UDim2.new(0, 62, 0, 18)
	fishBestLbl.BackgroundColor3 = Color3.fromRGB(42, 32, 24)
	fishBestLbl.BorderSizePixel = 0
	fishBestLbl.Text = "0 kg"
	fishBestLbl.TextColor3 = Color3.fromRGB(255, 220, 120)
	fishBestLbl.Font = Enum.Font.GothamBold
	fishBestLbl.TextSize = 8
	fishBestLbl.TextTruncate = Enum.TextTruncate.AtEnd
	fishBestLbl.ZIndex = 13
	fishBestLbl.Parent = statCard
	addCorner(fishBestLbl, 5)
	addStroke(fishBestLbl, Color3.fromRGB(95, 72, 46), 1)
	ui.fishBestLbl = fishBestLbl

	local fishListCard = Instance.new("Frame")
	fishListCard.Position = UDim2.new(0, 10, 0, 152)
	fishListCard.Size = UDim2.new(0, 290, 0, 246)
	fishListCard.BackgroundColor3 = Color3.fromRGB(22, 17, 15)
	fishListCard.BorderSizePixel = 0
	fishListCard.ZIndex = 12
	fishListCard.Parent = fishPage
	addCorner(fishListCard, 9)
	addStroke(fishListCard, Color3.fromRGB(78, 58, 38), 1)

	local fishScroll = Instance.new("ScrollingFrame")
	fishScroll.Position = UDim2.fromOffset(5, 5)
	fishScroll.Size = UDim2.new(1, -10, 1, -10)
	fishScroll.BackgroundTransparency = 1
	fishScroll.BorderSizePixel = 0
	fishScroll.ScrollBarThickness = 3
	fishScroll.ScrollBarImageColor3 = Color3.fromRGB(214, 164, 66)
	fishScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	fishScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	fishScroll.ZIndex = 12
	fishScroll.Parent = fishListCard
	ui.fishScroll = fishScroll

	local fishPad = Instance.new("UIPadding")
	fishPad.PaddingTop = UDim.new(0, 2)
	fishPad.PaddingBottom = UDim.new(0, 6)
	fishPad.PaddingRight = UDim.new(0, 5)
	fishPad.Parent = fishScroll

	local fishLayout = Instance.new("UIListLayout")
	fishLayout.Padding = UDim.new(0, 5)
	fishLayout.SortOrder = Enum.SortOrder.LayoutOrder
	fishLayout.Parent = fishScroll

	local fishEmptyLbl = Instance.new("TextLabel")
	fishEmptyLbl.Size = UDim2.new(1, 0, 0, 32)
	fishEmptyLbl.BackgroundTransparency = 1
	fishEmptyLbl.Text = "Catch log empty — press [F] to fish!"
	fishEmptyLbl.TextColor3 = Color3.fromRGB(165, 145, 125)
	fishEmptyLbl.Font = Enum.Font.GothamBold
	fishEmptyLbl.TextSize = 11
	fishEmptyLbl.ZIndex = 13
	fishEmptyLbl.Parent = fishScroll
	ui.fishEmptyLbl = fishEmptyLbl
end

do
	local pondsPage = ui.pondsPage

	local pondInfoCard = Instance.new("Frame")
	pondInfoCard.Position = UDim2.new(0, 10, 0, 0)
	pondInfoCard.Size = UDim2.new(0, 290, 0, 74)
	pondInfoCard.BackgroundColor3 = Color3.fromRGB(26, 20, 17)
	pondInfoCard.BorderSizePixel = 0
	pondInfoCard.ZIndex = 12
	pondInfoCard.Parent = pondsPage
	addCorner(pondInfoCard, 9)
	addStroke(pondInfoCard, Color3.fromRGB(78, 58, 38), 1)

	local pHdr = Instance.new("TextLabel")
	pHdr.Position = UDim2.new(0, 10, 0, 6)
	pHdr.Size = UDim2.new(1, -20, 0, 16)
	pHdr.BackgroundTransparency = 1
	pHdr.Text = "MEOWJUNG VALE • POND SHORE TELEPORT"
	pHdr.TextColor3 = Color3.fromRGB(230, 192, 108)
	pHdr.Font = Enum.Font.GothamBold
	pHdr.TextSize = 10
	pHdr.TextXAlignment = Enum.TextXAlignment.Left
	pHdr.ZIndex = 13
	pHdr.Parent = pondInfoCard

	local pDesc = Instance.new("TextLabel")
	pDesc.Position = UDim2.new(0, 10, 0, 24)
	pDesc.Size = UDim2.new(1, -20, 0, 42)
	pDesc.BackgroundTransparency = 1
	pDesc.TextWrapped = true
	pDesc.Text = "วาร์ปไปขอบบ่อที่ปลอดภัยพร้อมหันหน้าเข้าหาน้ำอัตโนมัติ (ถือเบ็ดแล้วเริ่มตกต่อได้ทันที)"
	pDesc.TextColor3 = Color3.fromRGB(185, 170, 148)
	pDesc.Font = Enum.Font.Gotham
	pDesc.TextSize = 10
	pDesc.TextXAlignment = Enum.TextXAlignment.Left
	pDesc.ZIndex = 13
	pDesc.Parent = pondInfoCard

	ui.pondCards = {}
	local pondMeta = {
		{ id = "Pond1", title = "POND 1 • MAIN LAGOON", col = Color3.fromRGB(95, 255, 165) },
		{ id = "Pond2", title = "POND 2 • EAST COVE", col = Color3.fromRGB(130, 225, 255) },
		{ id = "Pond3", title = "POND 3 • WEST BASIN", col = Color3.fromRGB(255, 215, 105) },
	}
	for i, pm in pondMeta do
		local y = 82 + (i - 1) * 76
		local card = Instance.new("Frame")
		card.Position = UDim2.new(0, 10, 0, y)
		card.Size = UDim2.new(0, 290, 0, 68)
		card.BackgroundColor3 = Color3.fromRGB(26, 20, 17)
		card.BorderSizePixel = 0
		card.ZIndex = 12
		card.Parent = pondsPage
		addCorner(card, 9)
		addStroke(card, Color3.fromRGB(78, 58, 38), 1)

		local lbl = Instance.new("TextLabel")
		lbl.Position = UDim2.new(0, 10, 0, 7)
		lbl.Size = UDim2.new(1, -20, 0, 18)
		lbl.BackgroundTransparency = 1
		lbl.Text = pm.title
		lbl.TextColor3 = pm.col
		lbl.Font = Enum.Font.FredokaOne
		lbl.TextSize = 12
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.ZIndex = 13
		lbl.Parent = card

		local tpBtn = Instance.new("TextButton")
		tpBtn.Position = UDim2.new(0, 8, 0, 31)
		tpBtn.Size = UDim2.new(0.5, -12, 0, 28)
		tpBtn.BackgroundColor3 = Color3.fromRGB(46, 36, 26)
		tpBtn.BorderSizePixel = 0
		tpBtn.Text = "TP SHORE"
		tpBtn.TextColor3 = Color3.fromRGB(255, 228, 171)
		tpBtn.Font = Enum.Font.FredokaOne
		tpBtn.TextSize = 10
		tpBtn.AutoButtonColor = false
		tpBtn.ZIndex = 13
		tpBtn.Parent = card
		addCorner(tpBtn, 6)
		addStroke(tpBtn, Color3.fromRGB(214, 164, 66), 1)
		attachJuice(tpBtn, 1.03, 0.94, pm.col)

		local tpFishBtn = Instance.new("TextButton")
		tpFishBtn.Position = UDim2.new(0.5, 4, 0, 31)
		tpFishBtn.Size = UDim2.new(0.5, -12, 0, 28)
		tpFishBtn.BackgroundColor3 = Color3.fromRGB(26, 76, 52)
		tpFishBtn.BorderSizePixel = 0
		tpFishBtn.Text = "TP + FISH"
		tpFishBtn.TextColor3 = Color3.fromRGB(130, 255, 185)
		tpFishBtn.Font = Enum.Font.FredokaOne
		tpFishBtn.TextSize = 10
		tpFishBtn.AutoButtonColor = false
		tpFishBtn.ZIndex = 13
		tpFishBtn.Parent = card
		addCorner(tpFishBtn, 6)
		addStroke(tpFishBtn, Color3.fromRGB(72, 220, 138), 1)
		attachJuice(tpFishBtn, 1.03, 0.94, Color3.fromRGB(95, 255, 165))

		ui.pondCards[pm.id] = { tpBtn = tpBtn, tpFishBtn = tpFishBtn, col = pm.col }
	end
end

local function syncStrokeMode()
	local mode = state.enabled and "fish" or "idle"
	if mode == state.prevStrokeMode then return end
	state.prevStrokeMode = mode
	if mode == "fish" then
		ui.mainStrokeGrad.Color = cfg.fishSeq
		if ui.fabStrokeGrad then
			ui.fabStrokeGrad.Color = cfg.fishSeq
		end
	else
		ui.mainStrokeGrad.Color = cfg.goldSeq
		if ui.fabStrokeGrad then
			ui.fabStrokeGrad.Color = cfg.goldSeq
		end
		tw(ui.headerImg, 0.2, { Rotation = 0 })
		ui.fishDot.Size = UDim2.new(0, 8, 0, 8)
		ui.fishDot.BackgroundTransparency = 0
		if ui.fabDot then
			ui.fabDot.BackgroundColor3 = Color3.fromRGB(233, 198, 129)
			ui.fabDot.BackgroundTransparency = 0
		end
	end
end

local function refreshUI()
	if not state.gui then return end
	ui.fishDotTab.Visible = state.enabled

	if state.enabled then
		tw(ui.fishTrack, 0.18, { BackgroundColor3 = Color3.fromRGB(48, 178, 108) })
		tw(ui.fishKnob, 0.2, { Position = UDim2.new(0, 23, 0, 2) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		ui.fishToggleStroke.Color = Color3.fromRGB(85, 225, 145)
		ui.fishBadgeStroke.Color = Color3.fromRGB(95, 255, 165)
	else
		tw(ui.fishTrack, 0.18, { BackgroundColor3 = Color3.fromRGB(66, 54, 48) })
		tw(ui.fishKnob, 0.2, { Position = UDim2.new(0, 3, 0, 2) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		ui.fishToggleStroke.Color = Color3.fromRGB(82, 62, 42)
		ui.fishBadgeStroke.Color = Color3.fromRGB(214, 164, 66)
	end

	local isHyper = (state.mode == "hyper")
	tw(ui.hyperBtn, 0.14, {
		BackgroundColor3 = isHyper and Color3.fromRGB(26, 76, 52) or Color3.fromRGB(36, 28, 22),
		TextColor3 = isHyper and Color3.fromRGB(130, 255, 185) or Color3.fromRGB(165, 145, 120),
	})
	ui.hyperStroke.Color = isHyper and Color3.fromRGB(72, 220, 138) or Color3.fromRGB(82, 62, 42)

	tw(ui.goldBtn, 0.14, {
		BackgroundColor3 = (not isHyper) and Color3.fromRGB(74, 54, 22) or Color3.fromRGB(36, 28, 22),
		TextColor3 = (not isHyper) and Color3.fromRGB(255, 225, 125) or Color3.fromRGB(165, 145, 120),
	})
	ui.goldStroke.Color = (not isHyper) and Color3.fromRGB(245, 195, 72) or Color3.fromRGB(82, 62, 42)

	ui.autoRodBtn.Text = state.autoRod and "ROD: ON" or "ROD: OFF"
	tw(ui.autoRodBtn, 0.14, {
		BackgroundColor3 = state.autoRod and Color3.fromRGB(20, 66, 86) or Color3.fromRGB(36, 28, 22),
		TextColor3 = state.autoRod and Color3.fromRGB(125, 235, 255) or Color3.fromRGB(165, 145, 120),
	})
	ui.autoRodStroke.Color = state.autoRod and Color3.fromRGB(56, 188, 240) or Color3.fromRGB(82, 62, 42)

	tw(ui.afkBtn, 0.14, {
		BackgroundColor3 = state.antiAfk and Color3.fromRGB(26, 76, 62) or Color3.fromRGB(48, 34, 30),
		TextColor3 = state.antiAfk and Color3.fromRGB(140, 255, 205) or Color3.fromRGB(175, 145, 130),
	})
	ui.afkStroke.Color = state.antiAfk and Color3.fromRGB(68, 210, 155) or Color3.fromRGB(95, 68, 52)

	tw(ui.noFxBtn, 0.14, {
		BackgroundColor3 = state.noFx and Color3.fromRGB(20, 66, 86) or Color3.fromRGB(48, 34, 30),
		TextColor3 = state.noFx and Color3.fromRGB(125, 235, 255) or Color3.fromRGB(175, 145, 130),
	})
	ui.noFxStroke.Color = state.noFx and Color3.fromRGB(56, 188, 240) or Color3.fromRGB(95, 68, 52)

	ui.fishCountLbl.Text = "Caught: " .. tostring(state.caught)
	ui.fishAvgLbl.Text = state.caught > 0 and string.format("Avg: %.1fs", state.totalCycleSec / state.caught) or "Avg: -"
	ui.fishRateLbl.Text = (state.caught > 0 and state.totalCycleSec > 0) and string.format("Rate: %.1f/m", state.caught * 60 / state.totalCycleSec) or "Rate: -/m"
	ui.fishBestLbl.Text = state.bestKg > 0 and string.format("%.1f kg", state.bestKg) or "0 kg"

	syncStrokeMode()
end

local function setStatus(txt, col)
	if not state.gui then return end
	ui.fishStatus.Text = txt
	ui.fishStatus.TextColor3 = col or Color3.fromRGB(220, 205, 175)
	ui.fishDot.BackgroundColor3 = col or Color3.fromRGB(215, 165, 75)
end

local catchOrder = 0
local catchRowCount = 0
local function pushCatchRow(spName, kg, lengthM, isMyth)
	if not state.gui or not ui.fishScroll then return end
	if ui.fishEmptyLbl then
		ui.fishEmptyLbl.Visible = false
	end
	catchOrder -= 1
	catchRowCount += 1

	local row = Instance.new("Frame")
	row.LayoutOrder = catchOrder
	row.Size = UDim2.new(1, 0, 0, 34)
	row.BackgroundColor3 = isMyth and Color3.fromRGB(48, 26, 36) or Color3.fromRGB(30, 23, 19)
	row.BorderSizePixel = 0
	row.ZIndex = 13
	row.Parent = ui.fishScroll
	addCorner(row, 6)
	addStroke(row, isMyth and Color3.fromRGB(255, 195, 75) or Color3.fromRGB(68, 52, 38), isMyth and 1.3 or 1)

	local tag = Instance.new("TextLabel")
	tag.Position = UDim2.new(0, 6, 0, 6)
	tag.Size = UDim2.new(0, 26, 0, 22)
	tag.BackgroundColor3 = isMyth and Color3.fromRGB(92, 42, 58) or Color3.fromRGB(42, 32, 24)
	tag.BorderSizePixel = 0
	tag.Text = isMyth and "MYTH" or ("#" .. tostring(state.caught))
	tag.TextColor3 = isMyth and Color3.fromRGB(255, 215, 95) or Color3.fromRGB(165, 235, 195)
	tag.Font = Enum.Font.GothamBlack
	tag.TextSize = 8
	tag.ZIndex = 14
	tag.Parent = row
	addCorner(tag, 5)

	local nLbl = Instance.new("TextLabel")
	nLbl.Position = UDim2.new(0, 38, 0, 4)
	nLbl.Size = UDim2.new(1, -110, 0, 15)
	nLbl.BackgroundTransparency = 1
	nLbl.Text = spName
	nLbl.TextColor3 = isMyth and Color3.fromRGB(255, 220, 120) or Color3.fromRGB(245, 232, 205)
	nLbl.Font = Enum.Font.GothamBold
	nLbl.TextSize = 10
	nLbl.TextXAlignment = Enum.TextXAlignment.Left
	nLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nLbl.ZIndex = 14
	nLbl.Parent = row

	local dLbl = Instance.new("TextLabel")
	dLbl.Position = UDim2.new(0, 38, 0, 18)
	dLbl.Size = UDim2.new(1, -110, 0, 12)
	dLbl.BackgroundTransparency = 1
	dLbl.Text = lengthM > 0 and string.format("%.2f ม.  •  %s", lengthM, os.date("%H:%M:%S")) or os.date("%H:%M:%S")
	dLbl.TextColor3 = Color3.fromRGB(165, 145, 125)
	dLbl.Font = Enum.Font.Gotham
	dLbl.TextSize = 8
	dLbl.TextXAlignment = Enum.TextXAlignment.Left
	dLbl.ZIndex = 14
	dLbl.Parent = row

	local wLbl = Instance.new("TextLabel")
	wLbl.Position = UDim2.new(1, -70, 0, 6)
	wLbl.Size = UDim2.new(0, 64, 0, 22)
	wLbl.BackgroundColor3 = Color3.fromRGB(18, 13, 12)
	wLbl.BorderSizePixel = 0
	wLbl.Text = string.format("%.3f กก.", kg)
	wLbl.TextColor3 = Color3.fromRGB(95, 255, 165)
	wLbl.Font = Enum.Font.GothamBold
	wLbl.TextSize = 9
	wLbl.ZIndex = 14
	wLbl.Parent = row
	addCorner(wLbl, 5)
	addStroke(wLbl, Color3.fromRGB(58, 46, 32), 1)

	if catchRowCount > 45 then
		local oldestInst = nil
		local maxOrd = -math.huge
		for _, ch in ui.fishScroll:GetChildren() do
			if ch:IsA("Frame") and ch.LayoutOrder > maxOrd then
				maxOrd = ch.LayoutOrder
				oldestInst = ch
			end
		end
		if oldestInst then
			oldestInst:Destroy()
			catchRowCount -= 1
		end
	end
end

local function switchTab(tabName)
	if state.activeTab == tabName then return end
	local dir = tabName == "ponds" and 1 or -1
	state.activeTab = tabName
	playSfx(cfg.sfxClick, 0.45, tabName == "ponds" and 1.15 or 0.98)

	local pages = { fish = ui.fishPage, ponds = ui.pondsPage }
	for k, pg in pages do
		if k == tabName then
			pg.Position = UDim2.new(0, dir * 16, 0, 88)
			pg.Visible = true
			tw(pg, 0.22, { Position = UDim2.new(0, 0, 0, 88) }, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
		else
			pg.Visible = false
		end
	end

	tw(ui.modePill, 0.24, { Position = UDim2.new(0, tabName == "ponds" and 147 or 3, 0, 3) }, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
	ui.fishTabBtn.TextColor3 = tabName == "fish" and Color3.fromRGB(255, 240, 190) or Color3.fromRGB(160, 140, 120)
	ui.pondsTabBtn.TextColor3 = tabName == "ponds" and Color3.fromRGB(255, 240, 190) or Color3.fromRGB(160, 140, 120)
	bounceIcon(ui.headerImg)

	if not state.minimized then
		tw(ui.main, 0.26, { Size = getTargetSize() }, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
	end
	applyFitScale(true)
end

local function setUiOpen(open)
	local nextOpen = (open == true)
	if state.closing then return end
	state.uiOpen = nextOpen
	if nextOpen then
		state.fitScale = computeFitScale()
		clampMainTargetPos()
		ui.main.Position = state.targetPos
		ui.main.Visible = true
		ui.mainScale.Scale = state.fitScale * 0.82
		tw(ui.mainScale, 0.26, { Scale = state.fitScale }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		runSheen()
	else
		tw(ui.mainScale, 0.14, { Scale = state.fitScale * 0.82 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.15, function()
			if not state.uiOpen and ui.main and not state.closing then
				ui.main.Visible = false
			end
		end)
	end
	playSfx(cfg.sfxClick, 0.4, nextOpen and 1.15 or 0.9)
end

local function setEnabled(on)
	local nextVal = (on == true)
	if state.enabled == nextVal then return end
	state.enabled = nextVal
	if nextVal then
		if state.autoRod then
			ensureRod()
		end
		if state.noFx then
			applyNoFx(true)
		end
		state.cycleStartAt = os.clock()
		state.phase = "need_cast"
		setStatus("Starting cast...", Color3.fromRGB(95, 255, 165))
		runSheen()
		bounceIcon(ui.headerImg)
	else
		state.meter = nil
		state.firedStep = 0
		state.inWater = false
		state.casting = false
		state.phase = "idle"
		pcall(function()
			GardenPlay:FireServer(true)
		end)
		setStatus("Ready — Press Auto Fishing [F]", Color3.fromRGB(220, 205, 175))
	end
	refreshUI()
end

applyNoFx(state.noFx)
refreshUI()

table.insert(conns, LagoonFX.OnClientEvent:Connect(function(kind, a, b, c, d, e, f, g)
	if not state.alive then return end

	if kind == "cast" and a == lp then
		state.inWater = true
		state.casting = false
		state.firedStep = 0
		if state.cycleStartAt <= 0 then
			state.cycleStartAt = os.clock()
		end
		state.phase = "waiting"
		setStatus("Waiting bite...", Color3.fromRGB(130, 225, 255))
	elseif kind == "strike" then
		if state.enabled then
			state.phase = "strike"
			setStatus(a and "MYTHIC BITE!" or "Fish biting!", Color3.fromRGB(255, 215, 75))
		end
	elseif kind == "meter" then
		state.meter = {
			st = a,
			center = b,
			step = c,
			total = d,
			spd = e,
			w = f,
			tries = g,
		}
		state.firedStep = 0
		state.phase = "reeling"
		setStatus(string.format("Reeling %d/%d (%s)", tonumber(c) or 1, tonumber(d) or 1, state.mode == "hyper" and "HYPER" or "GOLD"), Color3.fromRGB(95, 255, 165))
	elseif kind == "missMeter" then
		state.firedStep = 0
		setStatus("Adjusting...", Color3.fromRGB(255, 165, 90))
	elseif kind == "stopMeter" then
		state.meter = nil
		state.firedStep = 0
		state.inWater = false
		if state.enabled and state.phase ~= "cooldown" then
			state.phase = "need_cast"
			setStatus("Recasting...", Color3.fromRGB(255, 145, 120))
		end
	elseif kind == "land" and a == lp then
		state.meter = nil
		state.firedStep = 0
		state.inWater = false
		local now = os.clock()
		state.lastLandAt = now
		state.caught += 1
		if state.cycleStartAt > 0 then
			state.totalCycleSec += math.max(0.5, now - state.cycleStartAt)
		end
		state.cycleStartAt = now

		local sp = LagoonSpecies[c]
		local spName = sp and sp[1] or ("Species #" .. tostring(c))
		local kg = tonumber(e) or 0
		local isMyth = (sp and sp[8]) == true
		local lengthM = (sp and sp[4] and sp[5]) and (sp[5] * (kg / sp[4]) ^ (1 / 3)) or 0
		state.lastFishText = string.format("%s • %.3f กก.", spName, kg)
		state.lastFishCol = isMyth and Color3.fromRGB(255, 215, 105) or Color3.fromRGB(165, 245, 215)
		if kg > state.bestKg then
			state.bestKg = kg
			state.bestName = spName
		end

		if state.enabled then
			state.phase = "cooldown"
		end
		refreshUI()
		pushCatchRow(spName, kg, lengthM, isMyth)
		spawnFloatText(ui.fishCountLbl, string.format("+1 (%.2f kg)", kg), isMyth and Color3.fromRGB(255, 215, 95) or Color3.fromRGB(95, 255, 165))
		bounceIcon(ui.headerImg)
	end
end))

do
	local elapsedRot = 0
	table.insert(conns, run.RenderStepped:Connect(function(dt)
		if not state.alive then return end
		elapsedRot += dt

		if state.enabled then
			local m = state.meter
			if m and state.firedStep ~= m.step then
				local ping = 0.03
				pcall(function()
					ping = lp:GetNetworkPing()
				end)
				local elapsed = ws:GetServerTimeNow() - m.st + ping * 0.5
				if elapsed >= 0 then
					local x = 1 - math.abs((elapsed / m.spd) % 2 - 1)
					local tol
					if state.mode == "hyper" then
						local safeBuf = math.max(0.024, 0.022 / math.max(0.35, m.spd))
						tol = math.max(0.012, m.w * 0.5 - safeBuf)
					else
						tol = math.min(0.025, m.w * 0.36)
					end
					if math.abs(x - m.center) <= tol then
						state.firedStep = m.step
						GardenPlay:FireServer()
					end
				end
			end
		end

		if not state.closing and ui.main then
			local curP = ui.main.Position
			local tgtP = state.targetPos
			local dx = tgtP.X.Offset - curP.X.Offset
			local dy = tgtP.Y.Offset - curP.Y.Offset
			if math.abs(dx) > 0.35 or math.abs(dy) > 0.35 then
				local alpha = 1 - math.exp(-26 * dt)
				ui.main.Position = UDim2.new(tgtP.X.Scale, curP.X.Offset + dx * alpha, tgtP.Y.Scale, curP.Y.Offset + dy * alpha)
			elseif curP ~= tgtP then
				ui.main.Position = tgtP
			end

			local rotSpeed = state.enabled and (state.meter and 210 or 120) or 40
			ui.mainStrokeGrad.Rotation = (ui.mainStrokeGrad.Rotation + rotSpeed * dt) % 360
			if ui.fabStrokeGrad then
				ui.fabStrokeGrad.Rotation = (ui.fabStrokeGrad.Rotation + rotSpeed * dt) % 360
			end

			if state.enabled then
				local pulse = 0.5 + 0.5 * math.sin(elapsedRot * 10)
				local dotSz = 7 + 3 * pulse
				ui.fishDot.Size = UDim2.fromOffset(dotSz, dotSz)
				ui.fishDot.BackgroundTransparency = 0.3 * (1 - pulse)
				if ui.fabDot then
					ui.fabDot.BackgroundColor3 = Color3.fromRGB(95, 255, 165)
					ui.fabDot.BackgroundTransparency = 0.35 * (1 - pulse)
				end
			end
		end
	end))
end

state.loopThread = task.spawn(function()
	while state.alive do
		if state.enabled then
			local now = os.clock()
			if state.autoRod then
				ensureRod()
			end

			if state.phase == "cooldown" then
				local waitLeft = 2.94 - (now - state.lastLandAt)
				if waitLeft > 0.08 then
					setStatus(string.format("Cooldown: %.1fs", math.max(0, 3.0 - (now - state.lastLandAt))), Color3.fromRGB(255, 220, 120))
					task.wait(math.min(0.08, waitLeft))
				else
					if ensureRod() then
						GardenPlay:FireServer()
						state.castStartAt = now
					end
					task.wait(0.04)
				end
			elseif state.phase == "need_cast" then
				if ensureRod() then
					setStatus("Casting...", Color3.fromRGB(95, 255, 165))
					GardenPlay:FireServer()
					state.castStartAt = now
					task.wait(0.14)
				else
					setStatus("Equip fishing rod!", Color3.fromRGB(255, 115, 115))
					task.wait(0.35)
				end
			elseif (state.phase == "waiting" or state.phase == "strike") and now - state.castStartAt > 14 then
				GardenPlay:FireServer(true)
				state.inWater = false
				state.phase = "need_cast"
				task.wait(0.15)
			else
				task.wait(0.05)
			end
		else
			task.wait(0.15)
		end
	end
end)

state.sheenThread = task.spawn(function()
	while state.alive and not state.closing do
		task.wait(4)
		runSheen()
	end
end)

table.insert(conns, lp.Idled:Connect(function()
	if state.alive and state.antiAfk then
		pcall(function()
			vu:CaptureController()
			vu:ClickButton2(Vector2.new())
		end)
	end
end))

table.insert(conns, ui.fishTabBtn.MouseButton1Click:Connect(function()
	switchTab("fish")
end))

table.insert(conns, ui.pondsTabBtn.MouseButton1Click:Connect(function()
	switchTab("ponds")
end))

table.insert(conns, ui.fishToggleBtn.MouseButton1Click:Connect(function()
	playSfx(cfg.sfxClick, 0.5, state.enabled and 0.92 or 1.25)
	setEnabled(not state.enabled)
end))

table.insert(conns, ui.hyperBtn.MouseButton1Click:Connect(function()
	state.mode = "hyper"
	playSfx(cfg.sfxClick, 0.45, 1.18)
	refreshUI()
end))

table.insert(conns, ui.goldBtn.MouseButton1Click:Connect(function()
	state.mode = "gold"
	playSfx(cfg.sfxClick, 0.45, 1.08)
	refreshUI()
end))

table.insert(conns, ui.autoRodBtn.MouseButton1Click:Connect(function()
	state.autoRod = not state.autoRod
	playSfx(cfg.sfxClick, 0.45, state.autoRod and 1.15 or 0.9)
	refreshUI()
end))

table.insert(conns, ui.afkBtn.MouseButton1Click:Connect(function()
	state.antiAfk = not state.antiAfk
	playSfx(cfg.sfxClick, 0.45, state.antiAfk and 1.15 or 0.9)
	refreshUI()
end))

table.insert(conns, ui.noFxBtn.MouseButton1Click:Connect(function()
	state.noFx = not state.noFx
	applyNoFx(state.noFx)
	playSfx(cfg.sfxClick, 0.45, state.noFx and 1.15 or 0.9)
	refreshUI()
end))

for pName, refs in ui.pondCards do
	table.insert(conns, refs.tpBtn.MouseButton1Click:Connect(function()
		local ok = warpPond(pName)
		playSfx(cfg.sfxClick, 0.5, ok and 1.2 or 0.85)
		setStatus(ok and ("Warped -> " .. pName) or ("Missing " .. pName), Color3.fromRGB(130, 225, 255))
	end))
	table.insert(conns, refs.tpFishBtn.MouseButton1Click:Connect(function()
		local ok = warpPond(pName)
		playSfx(cfg.sfxClick, 0.5, ok and 1.25 or 0.85)
		if ok then
			switchTab("fish")
			setEnabled(true)
		end
	end))
end

table.insert(conns, ui.minBtn.MouseButton1Click:Connect(function()
	state.minimized = not state.minimized
	ui.minBtn.Text = state.minimized and "+" or "-"
	playSfx(cfg.sfxClick, 0.45, state.minimized and 0.9 or 1.15)
	tw(ui.main, 0.24, { Size = getTargetSize() }, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
	applyFitScale(true)
end))

table.insert(conns, ui.closeBtn.MouseEnter:Connect(function()
	tw(ui.closeBtn, 0.16, { BackgroundColor3 = Color3.fromRGB(235, 58, 58), Rotation = 90 })
end))

table.insert(conns, ui.closeBtn.MouseLeave:Connect(function()
	tw(ui.closeBtn, 0.16, { BackgroundColor3 = Color3.fromRGB(204, 39, 39), Rotation = 0 })
end))

table.insert(conns, ui.closeBtn.MouseButton1Click:Connect(function()
	if state.closing then return end
	state.closing = true
	playSfx(cfg.sfxClose, 0.55, 1)
	spawnClickFx(Color3.fromRGB(255, 95, 95))
	tw(ui.mainScale, 0.18, { Scale = 0.75 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	task.delay(0.19, function()
		cleanupPrev(state)
		if env.CatCatFishState == state then
			env.CatCatFishState = nil
		end
	end)
end))

table.insert(conns, uis.InputBegan:Connect(function(inp, gp)
	if gp or uis:GetFocusedTextBox() then return end
	if inp.KeyCode == Enum.KeyCode.F then
		setEnabled(not state.enabled)
	end
end))

do
	local dragStart = nil
	local startPos = nil
	local dragInput = nil

	table.insert(conns, ui.header.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			state.dragging = true
			dragStart = inp.Position
			startPos = state.targetPos
			dragInput = inp
			inp.Changed:Connect(function()
				if inp.UserInputState == Enum.UserInputState.End then
					state.dragging = false
				end
			end)
		end
	end))

	table.insert(conns, ui.header.InputChanged:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
			dragInput = inp
		end
	end))

	table.insert(conns, uis.InputChanged:Connect(function(inp)
		if state.dragging and inp == dragInput then
			local delta = inp.Position - dragStart
			local absGui = ui.gui.AbsoluteSize
			local tSz = getTargetSize()
			local halfW = (tSz.X.Offset * state.fitScale) * 0.5
			local halfH = (tSz.Y.Offset * state.fitScale) * 0.5
			local rawX = startPos.X.Offset + delta.X
			local rawY = startPos.Y.Offset + delta.Y
			if absGui.X > 0 and absGui.Y > 0 then
				local cx = absGui.X * startPos.X.Scale + rawX
				local cy = absGui.Y * startPos.Y.Scale + rawY
				cx = math.clamp(cx, math.min(halfW + 6, absGui.X * 0.5), math.max(absGui.X - halfW - 6, absGui.X * 0.5))
				cy = math.clamp(cy, math.min(halfH + 6, absGui.Y * 0.5), math.max(absGui.Y - halfH - 6, absGui.Y * 0.5))
				rawX = math.round(cx - absGui.X * 0.5)
				rawY = math.round(cy - absGui.Y * 0.5)
			end
			state.targetPos = UDim2.new(0.5, rawX, 0.5, rawY)
		end
	end))
end

do
	local fabDragging = false
	local fabMoved = false
	local fabDragInput = nil
	local fabDragType = nil
	local fabDragStart = nil
	local fabStartPos = nil

	table.insert(conns, ui.fab.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			fabDragging = true
			fabMoved = false
			fabDragInput = inp
			fabDragType = inp.UserInputType
			fabDragStart = inp.Position
			fabStartPos = ui.fab.Position
		end
	end))

	table.insert(conns, uis.InputChanged:Connect(function(inp)
		if not fabDragging then return end
		local same = (inp == fabDragInput) or (fabDragType == Enum.UserInputType.MouseButton1 and inp.UserInputType == Enum.UserInputType.MouseMovement)
		if not same then return end
		local delta = inp.Position - fabDragStart
		if delta.Magnitude >= 8 then
			fabMoved = true
		end
		if fabMoved then
			local absGui = ui.gui.AbsoluteSize
			local sc = ui.fabScale and ui.fabScale.Scale or 1
			local fw = 52 * sc
			local fh = 52 * sc
			local x = absGui.X * fabStartPos.X.Scale + fabStartPos.X.Offset + delta.X
			local y = absGui.Y * fabStartPos.Y.Scale + fabStartPos.Y.Offset + delta.Y
			if absGui.X > 0 and absGui.Y > 0 then
				x = math.clamp(x, 4, math.max(4, absGui.X - fw - 4))
				y = math.clamp(y, fh * 0.5 + 4, math.max(fh * 0.5 + 4, absGui.Y - fh * 0.5 - 4))
			end
			ui.fab.Position = UDim2.new(0, math.round(x), 0, math.round(y))
		end
	end))

	table.insert(conns, uis.InputEnded:Connect(function(inp)
		if not fabDragging then return end
		local isEnd = (inp == fabDragInput) or (fabDragType == Enum.UserInputType.MouseButton1 and inp.UserInputType == Enum.UserInputType.MouseButton1)
		if not isEnd then return end
		local wasTap = not fabMoved
		fabDragging = false
		fabDragInput = nil
		if wasTap then
			setUiOpen(not state.uiOpen)
		end
	end))
end

table.insert(conns, ui.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	applyFitScale(false)
end))

state.fitScale = computeFitScale()
clampMainTargetPos()
ui.main.Position = state.targetPos
if ui.fabScale then
	local abs = ui.gui.AbsoluteSize
	ui.fabScale.Scale = (abs.Y > 0 and abs.Y < 460) and 0.88 or 1
end
ui.mainScale.Scale = state.fitScale * 0.78
tw(ui.mainScale, 0.34, { Scale = state.fitScale }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
playSfx(cfg.sfxOpen, 0.45, 1.05)
runSheen()

state.api = {
	setEnabled = setEnabled,
	setUiOpen = setUiOpen,
	getFitScale = function()
		return state.fitScale
	end,
	setMode = function(m)
		if m == "hyper" or m == "gold" then
			state.mode = m
			refreshUI()
		end
	end,
	switchTab = switchTab,
	warpPond = warpPond,
	getStats = function()
		return {
			enabled = state.enabled,
			mode = state.mode,
			phase = state.phase,
			caught = state.caught,
			avgSec = state.caught > 0 and (math.floor((state.totalCycleSec / state.caught) * 100) / 100) or 0,
			lastFish = state.lastFishText,
		}
	end,
}
