--[[ Banana Client — BedWars movement (speed, scaffold, blink) ]]

local WALK_DEFAULT = 14
local RUN_DEFAULT = 20

local function isolatedRequire(moduleScript)
	if not moduleScript or not moduleScript:IsA('ModuleScript') then
		return nil
	end
	local finished, ok, result = false, false, nil
	task.spawn(function()
		ok, result = pcall(require, moduleScript)
		finished = true
	end)
	local deadline = os.clock() + 10
	while not finished and os.clock() < deadline do
		task.wait()
	end
	if not finished or not ok then
		return nil
	end
	return result
end

local function getKnitClient()
	local ok, knit = pcall(function()
		local rs = game:GetService('ReplicatedStorage')
		local node = rs:FindFirstChild('rbxts_include')
		node = node and node:FindFirstChild('node_modules')
		node = node and node:FindFirstChild('@easy-games')
		node = node and node:FindFirstChild('knit')
		node = node and node:FindFirstChild('src')
		node = node and node:FindFirstChild('KnitClient')
		if not node then
			return nil
		end
		local k = isolatedRequire(node)
		if type(k) == 'table' and type(k.Controllers) == 'table' and next(k.Controllers) ~= nil then
			return k
		end
		return nil
	end)
	return ok and knit or nil
end

local function trySprintConstants()
	local ok, pack = pcall(function()
		local rs = game:GetService('ReplicatedStorage')
		local mod = rs:FindFirstChild('TS')
		mod = mod and mod:FindFirstChild('sprint')
		mod = mod and mod:FindFirstChild('sprint-constants')
		if not mod then
			return nil
		end
		return require(mod)
	end)
	if ok and type(pack) == 'table' and type(pack.SprintConstants) == 'table' then
		return pack.SprintConstants
	end
	return { WALK_SPEED = WALK_DEFAULT, RUN_SPEED = RUN_DEFAULT }
end

return {
	name = 'Movement',
	category = 'Movement',
	onLoad = function(_slinky, api)
		local Players = game:GetService('Players')
		local RunService = game:GetService('RunService')
		local UserInputService = game:GetService('UserInputService')

		local sprintConst = trySprintConstants()
		local panel = api.uiModule('Movement', 'Banana Movement', {
			info = 'BedWars movement',
			tab = 'Move',
			about = 'Speed, scaffold (auto-bridge), blink teleport.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local speedOn = false
		local walkSpeed = RUN_DEFAULT
		local sprintMult = 1
		local useSprintMult = true
		local scaffoldOn = false
		local blinkDistance = 12
		local heartbeatConn = nil
		local keybinds = api.state.keybinds

		local function humanoid()
			local char = Players.LocalPlayer.Character
			return char and char:FindFirstChildOfClass('Humanoid')
		end

		local function rootPart()
			local char = Players.LocalPlayer.Character
			return char and char:FindFirstChild('HumanoidRootPart')
		end

		local function stopLoop()
			if heartbeatConn then
				heartbeatConn:Disconnect()
				heartbeatConn = nil
			end
		end

		local function blockPlacer()
			local knit = getKnitClient()
			if not knit or not knit.Controllers then
				return nil
			end
			local bpc = knit.Controllers.BlockPlacementController
			if not bpc or type(bpc.getBlockPlacer) ~= 'function' then
				return nil
			end
			return bpc:getBlockPlacer()
		end

		local function runScaffold()
			local placer = blockPlacer()
			if placer and type(placer.autoBridge) == 'function' then
				pcall(function()
					placer:autoBridge()
				end)
				return
			end
			local root = rootPart()
			if not root then
				return
			end
			api.notify(api.brand, 'Equip blocks for scaffold (BlockPlacementController)', 3, 'alert')
		end

		local function blink()
			local root = rootPart()
			local hum = humanoid()
			if not root or not hum then
				return
			end
			local dir = hum.MoveDirection.Magnitude > 0.1 and hum.MoveDirection or root.CFrame.LookVector
			dir = Vector3.new(dir.X, 0, dir.Z)
			if dir.Magnitude < 0.05 then
				dir = root.CFrame.LookVector
			end
			dir = dir.Unit
			local target = root.CFrame + dir * blinkDistance
			pcall(function()
				root.CFrame = target
			end)
		end

		local function applyMovement()
			local hum = humanoid()
			if not hum or not speedOn then
				return
			end
			local target = walkSpeed
			if useSprintMult then
				local sprinting = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
					or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
				if sprinting then
					target = (sprintConst.RUN_SPEED or RUN_DEFAULT) * sprintMult
				end
			end
			hum.WalkSpeed = target
		end

		local function syncLoop()
			stopLoop()
			if not speedOn and not scaffoldOn then
				return
			end
			heartbeatConn = RunService.Heartbeat:Connect(function()
				if speedOn then
					applyMovement()
				end
				if scaffoldOn then
					runScaffold()
				end
			end)
		end

		if type(panel.slider) == 'function' then
			panel:slider('Walk speed', {
				label = 'Studs/s',
				min = WALK_DEFAULT,
				max = 48,
				default = RUN_DEFAULT,
				changed = function(val)
					walkSpeed = val
					applyMovement()
				end,
			})
			panel:slider('Sprint multiplier', {
				label = '×',
				min = 1,
				max = 2.5,
				default = 1,
				about = 'Applied while holding Shift when sprint multiplier is enabled.',
				changed = function(val)
					sprintMult = val
				end,
			})
			panel:slider('Blink distance', {
				label = 'Studs',
				min = 4,
				max = 32,
				default = blinkDistance,
				changed = function(val)
					blinkDistance = val
				end,
			})
		end

		if type(panel.toggle) == 'function' then
			panel:toggle('Custom walk speed', {
				about = 'Overrides Humanoid.WalkSpeed each frame.',
				toggled = function(on)
					speedOn = on
					if not on then
						local hum = humanoid()
						if hum then
							hum.WalkSpeed = sprintConst.WALK_SPEED or WALK_DEFAULT
						end
					end
					syncLoop()
				end,
			})
			panel:toggle('Sprint multiplier', {
				default = true,
				about = 'Shift uses RUN_SPEED × multiplier from sprint-constants.',
				toggled = function(on)
					useSprintMult = on
				end,
			})
			panel:toggle('Scaffold', {
				about = 'Auto-bridge under you via BlockPlacer:autoBridge().',
				toggled = function(on)
					scaffoldOn = on
					syncLoop()
				end,
			})
		end

		if type(panel.button) == 'function' then
			panel:button('Blink now', {
				clicked = function()
					blink()
				end,
			})
		end

		if keybinds and type(keybinds.register) == 'function' then
			keybinds.register('movement.blink', {
				label = 'Blink',
				onPress = blink,
			})
			keybinds.register('movement.scaffold', {
				label = 'Scaffold hold',
				hold = true,
				onDown = function()
					scaffoldOn = true
					syncLoop()
				end,
				onUp = function()
					scaffoldOn = false
					syncLoop()
				end,
			})
		end

		Players.LocalPlayer.CharacterAdded:Connect(function()
			task.defer(function()
				syncLoop()
				if speedOn then
					applyMovement()
				end
			end)
		end)
	end,
}