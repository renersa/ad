-- RV Reanim: R6 moves made in code. Own script, nothing remote is loaded.
-- Local mode poses your joints (only you see it).
-- Others see it (experimental): keeps a dead character and moves its loose limbs.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G
if env.__rvReanimClose then pcall(env.__rvReanimClose) end

local V3, CF, ANG, RAD = Vector3.new, CFrame.new, CFrame.Angles, math.rad
local sin, abs = math.sin, math.abs

-- ---------- moves ----------
-- angles are in body space, degrees: x forward/back, y turn, z sideways (+ lifts the right arm out)
-- names: root (whole body), head, ra, la (arms), rl, ll (legs)
local function r(x, y, z, move)
	local rot = ANG(RAD(x or 0), RAD(y or 0), RAD(z or 0))
	if move then return CF(move) * rot end
	return rot
end

local MOVES = {
	{ "Idle", function(t)
		local b = sin(t * 2)
		return { root = r(0, 0, 0, V3(0, b * 0.06, 0)), head = r(b * 3), ra = r(b * 3, 0, 6 + b * 3), la = r(b * 3, 0, -6 - b * 3) }
	end },
	{ "Wave", function(t)
		return { ra = r(0, 0, 155 + sin(t * 9) * 22), la = r(0, 0, -6), head = r(0, 0, sin(t * 4.5) * 6) }
	end },
	{ "Salute", function(t)
		return { ra = r(125, 0, -28), la = r(0, 0, -3), head = r(sin(t * 1.5) * 2) }
	end },
	{ "Clap", function(t)
		local open = abs(sin(t * 7)) * 30
		return { ra = r(85, 0, -30 + open), la = r(85, 0, 30 - open), head = r(-6 + abs(sin(t * 7)) * 8) }
	end },
	{ "Robot", function(t)
		local s = math.floor(t * 3) % 4
		return {
			root = r(0, s == 1 and 18 or s == 3 and -18 or 0),
			head = r(0, s == 0 and 35 or s == 2 and -35 or 0),
			ra = r(s < 2 and 90 or 0, 0, s == 2 and 90 or 0),
			la = r(s >= 2 and 90 or 0, 0, s == 0 and -90 or 0),
		}
	end },
	{ "Headbang", function(t)
		local b = abs(sin(t * 8))
		return { root = r(-b * 14), head = r(-b * 38), ra = r(115 + b * 25, 0, 14), la = r(115 + b * 25, 0, -14), rl = r(b * 8, 0, 6), ll = r(b * 8, 0, -6) }
	end },
	{ "Side swing", function(t)
		local s = sin(t * 6)
		return {
			root = r(0, 0, -s * 11, V3(s * 0.45, 0, 0)),
			ra = r(sin(t * 12) > 0 and 24 or -24, 0, s * 48),
			la = r(sin(t * 12) > 0 and 24 or -24, 0, s * 48),
			rl = r(0, 0, s * 11), ll = r(0, 0, s * 11),
		}
	end },
	{ "Spin", function(t)
		return { root = r(0, (t * 420) % 360, 0, V3(0, abs(sin(t * 5)) * 0.5, 0)), ra = r(0, 0, 95), la = r(0, 0, -95) }
	end },
	{ "Float", function(t)
		local s = sin(t * 1.8)
		return { root = r(-8, 0, 0, V3(0, 1.8 + s * 0.45, 0)), ra = r(-12, 0, 38 + s * 8), la = r(-12, 0, -38 - s * 8), rl = r(-10 + s * 5), ll = r(14 - s * 5), head = r(8) }
	end },
	{ "Sit", function(t)
		return { root = r(0, 0, 0, V3(0, -1.5, 0)), rl = r(90, 0, 6), ll = r(90, 0, -6), ra = r(28, 0, 6), la = r(28, 0, -6), head = r(sin(t) * 4, sin(t * 0.7) * 12) }
	end },
}

local function runCycle(t, speed)
	local s = sin(t * speed)
	return { root = r(-12, 0, 0, V3(0, abs(s) * 0.16, 0)), head = r(8), ra = r(-s * 65, 0, 6), la = r(s * 65, 0, -6), rl = r(s * 55), ll = r(-s * 55) }
end

local JOINTS = { root = "RootJoint", head = "Neck", ra = "Right Shoulder", la = "Left Shoulder", rl = "Right Hip", ll = "Left Hip" }

-- body space pose -> Motor6D space
local function toJoint(c0, pose)
	local rot = c0 - c0.Position
	return rot:Inverse() * pose * rot
end

-- ---------- rig ----------
local state = { on = false, move = 1, speed = 1, replicate = false, run = true }
local conns, saved = {}, {}
local status

local function say(text) if status then status.Text = text end end

local function readRig()
	local ch = lp.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not hum then return nil, "No character" end
	if hum.RigType ~= Enum.HumanoidRigType.R6 then return nil, "This needs an R6 character" end
	if hum.Health <= 0 then return nil, "Wait until you respawn" end
	local rig = { ch = ch, hum = hum, root = ch:FindFirstChild("HumanoidRootPart"), motors = {} }
	for _, d in ch:GetDescendants() do
		if d:IsA("Motor6D") then
			for key, name in JOINTS do
				if d.Name == name then rig.motors[key] = { m = d, p0 = d.Part0, p1 = d.Part1, c0 = d.C0, c1 = d.C1 } end
			end
		end
	end
	for key in JOINTS do
		if not rig.motors[key] then return nil, "Missing joint: " .. JOINTS[key] end
	end
	if not rig.root then return nil, "No root part" end
	return rig
end

local function stop(quiet)
	if not state.on then return end
	state.on = false
	for _, c in conns do c:Disconnect() end
	table.clear(conns)
	local rig = saved.rig
	if rig then
		for _, j in rig.motors do
			if j.m.Parent then pcall(function() j.m.Transform = CFrame.identity end) end
		end
	end
	if saved.anchor then saved.anchor:Destroy() saved.anchor = nil end
	if saved.dead then
		saved.dead = false
		local ok = replicatesignal and pcall(replicatesignal, lp.Kill)
		if not quiet then say(ok and "Stopped, respawning" or "Stopped. Rejoin to get your character back") end
	elseif not quiet then
		say("Stopped")
	end
	saved.rig = nil
end

local function poseNow(t, moving)
	if moving and state.run then return runCycle(t, 11) end
	return MOVES[state.move][2](t)
end

local function startLocal(rig)
	local t = 0
	conns[#conns + 1] = RunService.PreSimulation:Connect(function(dt)
		if not rig.ch.Parent or rig.hum.Health <= 0 then stop() return end
		t += dt * state.speed
		local pose = poseNow(t, rig.hum.MoveDirection.Magnitude > 0.1)
		for key, j in rig.motors do
			if j.m.Parent then j.m.Transform = toJoint(j.c0, pose[key] or CFrame.identity) end
		end
	end)
end

local function startReplicated(rig)
	if not replicatesignal then return false, "Your executor cannot do this (no replicatesignal)" end
	local ok = pcall(replicatesignal, lp.ConnectDiedSignalBackend)
	if not ok then return false, "The game or executor refused it" end
	local ready = os.clock() + Players.RespawnTime + 0.6
	while os.clock() < ready do
		if not state.on or not rig.ch.Parent then return false, "Cancelled" end
		say(string.format("Preparing, %.0f s", ready - os.clock()))
		task.wait(0.2)
	end
	local base = rig.root.CFrame
	local height = rig.hum.HipHeight + 3
	rig.hum:ChangeState(Enum.HumanoidStateType.Dead)
	saved.dead = true
	task.wait(0.15)
	if not state.on then return false, "Cancelled" end

	local parts = {}
	for _, d in rig.ch:GetDescendants() do
		if d:IsA("BasePart") then d.CanCollide = false end
	end
	for _, j in rig.motors do
		if j.m.Parent then j.m:Destroy() end
		parts[#parts + 1] = j.p1
	end

	local anchor = Instance.new("Part")
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.Transparency, anchor.Size = true, false, false, 1, V3(1, 1, 1)
	anchor.CFrame = base
	anchor.Parent = workspace
	saved.anchor = anchor
	workspace.CurrentCamera.CameraSubject = anchor

	local controls
	pcall(function() controls = require(lp.PlayerScripts:WaitForChild("PlayerModule", 3)):GetControls() end)
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = { rig.ch, anchor }

	local t, moving = 0, false
	conns[#conns + 1] = RunService.PreSimulation:Connect(function(dt)
		if not rig.ch.Parent then stop() return end
		t += dt * state.speed
		local move = controls and controls:GetMoveVector() or V3()
		local look = workspace.CurrentCamera.CFrame.LookVector * V3(1, 0, 1)
		look = look.Magnitude > 0.01 and look.Unit or V3(0, 0, -1)
		local dir = look * -move.Z + look:Cross(V3(0, 1, 0)) * move.X
		moving = dir.Magnitude > 0.1
		local pos = base.Position
		if moving then pos += dir.Unit * 16 * dt end
		local hit = workspace:Raycast(pos + V3(0, 2, 0), V3(0, -60, 0), ray)
		if hit then pos = V3(pos.X, pos.Y + (hit.Position.Y + height - pos.Y) * math.min(dt * 12, 1), pos.Z) end
		base = moving and CFrame.lookAt(pos, pos + dir.Unit) or (base - base.Position) + pos
		anchor.CFrame = base + V3(0, 1.5, 0)
	end)
	conns[#conns + 1] = RunService.Heartbeat:Connect(function()
		if not rig.ch.Parent then return end
		local pose = poseNow(t, moving)
		local made = { [rig.root] = base }
		-- torso first, the other joints hang from it
		for _, key in { "root", "head", "ra", "la", "rl", "ll" } do
			local j = rig.motors[key]
			local parent = made[j.p0]
			if parent and j.p1.Parent then
				made[j.p1] = parent * j.c0 * toJoint(j.c0, pose[key] or CFrame.identity) * j.c1:Inverse()
			end
		end
		if rig.root.Parent then made[rig.root] = base end
		for part, cf in made do
			part.CFrame = cf
			-- a little velocity keeps network ownership of loose parts
			part.AssemblyLinearVelocity = V3(0, 25.1, 0)
			part.AssemblyAngularVelocity = V3()
		end
	end)
	return true
end

local function start()
	if state.on then return end
	local rig, problem = readRig()
	if not rig then say(problem) return end
	state.on, saved.rig = true, rig
	if state.replicate then
		task.spawn(function()
			local ran, ok, why = pcall(startReplicated, rig)
			if not ran then ok, why = false, tostring(ok):sub(1, 70) end
			if not ok then stop(true) say(why) else say("Running. Check with a friend that they see it") end
		end)
	else
		startLocal(rig)
		say("Running (only you can see it)")
	end
end

-- ---------- UI ----------
local parent
pcall(function() parent = gethui() end)
if typeof(parent) ~= "Instance" then parent = game:GetService("CoreGui") end

local function new(class, props, owner)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = owner
	return o
end
local function round(o, px) new("UICorner", { CornerRadius = UDim.new(0, px) }, o) end
local function shade(o, a, b, rot) new("UIGradient", { Color = ColorSequence.new(a, b), Rotation = rot or 90 }, o) end
local WHITE, BLACK, GREY = Color3.new(1, 1, 1), Color3.new(0, 0, 0), Color3.fromRGB(150, 150, 156)

local gui = new("ScreenGui", { Name = "RVReanim", ResetOnSpawn = false, DisplayOrder = 80, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, parent)
local panel = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(300, 318), BackgroundColor3 = WHITE, Active = true }, gui)
round(panel, 14)
shade(panel, Color3.fromRGB(38, 38, 42), Color3.fromRGB(7, 7, 8), 100)
new("UIStroke", { Color = WHITE, Transparency = 0.82 }, panel)
local scale = new("UIScale", {}, panel)
local cam = workspace.CurrentCamera
if cam then scale.Scale = math.clamp((cam.ViewportSize.Y - 40) / 318, 0.6, 1) end

local head = new("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, Active = true }, panel)
new("TextLabel", { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -60, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Left, Text = "R6 Reanim" }, head)

local function button(text, x, y, w, h, owner)
	local b = new("TextButton", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = WHITE, AutoButtonColor = false, Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = WHITE, Text = text }, owner or panel)
	round(b, 9)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Parent = b
	local function paint(lit)
		b.TextColor3 = lit and BLACK or WHITE
		g.Color = lit and ColorSequence.new(WHITE, Color3.fromRGB(196, 196, 202)) or ColorSequence.new(Color3.fromRGB(48, 48, 53), Color3.fromRGB(26, 26, 29))
	end
	paint(false)
	return b, paint
end

local close = button("X", 262, 7, 28, 26, head)
local moveBtns = {}
for i, mv in MOVES do
	local col, row = (i - 1) % 2, (i - 1) // 2
	local b, paint = button(mv[1], 12 + col * 140, 44 + row * 32, 136, 28)
	moveBtns[i] = paint
	b.Activated:Connect(function()
		state.move = i
		for k, p in moveBtns do p(k == i) end
	end)
end
moveBtns[1](true)

local repB, repPaint = button("Others see it: off", 12, 208, 136, 28)
local runB, runPaint = button("Run pose: on", 152, 208, 136, 28)
runPaint(true)
local slowB = button("-", 12, 240, 40, 28)
local speedL = button("Speed 1.0x", 56, 240, 188, 28)
local fastB = button("+", 248, 240, 40, 28)
local goB, goPaint = button("Run", 12, 272, 136, 32)
local stopB = button("Stop", 152, 272, 136, 32)
goPaint(true)
status = new("TextLabel", { Position = UDim2.new(0, 12, 1, 6), Size = UDim2.new(1, -24, 0, 18), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = GREY, TextStrokeTransparency = 0.5, TextWrapped = true, Text = "Pick a move, then press Run" }, panel)

local function speed(d)
	state.speed = math.clamp(math.floor((state.speed + d) * 4 + 0.5) / 4, 0.25, 3)
	speedL.Text = string.format("Speed %.2gx", state.speed)
end
slowB.Activated:Connect(function() speed(-0.25) end)
fastB.Activated:Connect(function() speed(0.25) end)
repB.Activated:Connect(function()
	if state.on then say("Press Stop first") return end
	state.replicate = not state.replicate
	repB.Text = "Others see it: " .. (state.replicate and "on" or "off")
	repPaint(state.replicate)
	say(state.replicate and "Experimental: your character stays dead while it runs" or "Only you will see the moves")
end)
runB.Activated:Connect(function()
	state.run = not state.run
	runB.Text = "Run pose: " .. (state.run and "on" or "off")
	runPaint(state.run)
end)
goB.Activated:Connect(start)
stopB.Activated:Connect(function() stop() end)

local ui = {}
local drag, from, at
ui[#ui + 1] = head.InputBegan:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
		drag, from, at = i, i.Position, panel.Position
	end
end)
ui[#ui + 1] = UIS.InputChanged:Connect(function(i)
	if drag and (i == drag or (drag.UserInputType == Enum.UserInputType.MouseButton1 and i.UserInputType == Enum.UserInputType.MouseMovement)) then
		local d = i.Position - from
		panel.Position = UDim2.new(at.X.Scale, at.X.Offset + d.X, at.Y.Scale, at.Y.Offset + d.Y)
	end
end)
ui[#ui + 1] = UIS.InputEnded:Connect(function(i)
	if i == drag or i.UserInputType == Enum.UserInputType.MouseButton1 then drag = nil end
end)
ui[#ui + 1] = lp.CharacterAdded:Connect(function() saved.dead = false stop(true) say("Respawned. Press Run again") end)

local function shut()
	stop(true)
	for _, c in ui do c:Disconnect() end
	gui:Destroy()
	env.__rvReanimClose = nil
end
close.Activated:Connect(shut)
env.__rvReanimClose = shut
