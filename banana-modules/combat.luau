--[[ Banana Client — BedWars combat (kill aura, backtrack, hit delay, reach)
Uses Knit SwordController + EntityUtil when live; falls back to swing press / VIM. ]]

local BLOCK_SIZE = 3

local function tryCombatConstants()
	local ok, mod = pcall(function()
		local rs = game:GetService('ReplicatedStorage')
		local ts = rs:FindFirstChild('TS')
		if not ts then
			return nil
		end
		local scriptInst = ts:FindFirstChild('combat') and ts.combat:FindFirstChild('combat-constant')
		if not scriptInst or not scriptInst:IsA('ModuleScript') then
			return nil
		end
		return require(scriptInst)
	end)
	if ok and type(mod) == 'table' and type(mod.CombatConstant) == 'table' then
		return mod.CombatConstant
	end
	return {
		RAYCAST_SWORD_CHARACTER_DISTANCE = 4.8 * BLOCK_SIZE,
		REGION_SWORD_CHARACTER_DISTANCE = 4.2 * BLOCK_SIZE,
	}
end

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

local function getEntityUtil()
	local ok, util = pcall(function()
		local rs = game:GetService('ReplicatedStorage')
		local mod = rs:FindFirstChild('TS')
		mod = mod and mod:FindFirstChild('entity')
		mod = mod and mod:FindFirstChild('entity-util')
		if not mod then
			return nil
		end
		local pack = isolatedRequire(mod)
		return pack and pack.EntityUtil
	end)
	return ok and util or nil
end

local function getSwordController()
	local knit = getKnitClient()
	if not knit or not knit.Controllers then
		return nil
	end
	return knit.Controllers.SwordController
end

local function vimClick()
	pcall(function()
		local vim = game:GetService('VirtualInputManager')
		vim:SendMouseButtonEvent(0, 0, 0, true, game, 0)
		task.wait()
		vim:SendMouseButtonEvent(0, 0, 0, false, game, 0)
	end)
end

local function swingFallback(sword)
	if sword and type(sword.mobileSwingPressed) == 'function' then
		pcall(function()
			sword:mobileSwingPressed(false)
		end)
		return true
	end
	vimClick()
	return true
end

local function nearestHostile(players, localPlayer, range, entityUtil)
	local best, bestDist = nil, range
	local myTeam = localPlayer:GetAttribute('Team')
	for _, plr in players:GetPlayers() do
		if plr ~= localPlayer then
			local char = plr.Character
			local root = char and char:FindFirstChild('HumanoidRootPart')
			local hum = char and char:FindFirstChildOfClass('Humanoid')
			if root and hum and hum.Health > 0 then
				local team = plr:GetAttribute('Team')
				if myTeam == nil or team == nil or team ~= myTeam then
					local dist = (localPlayer.Character and localPlayer.Character:FindFirstChild('HumanoidRootPart'))
					if dist then
						dist = (dist.Position - root.Position).Magnitude
						if dist <= range and dist < bestDist then
							local hostile = true
							if entityUtil and type(entityUtil.getEntity) == 'function' then
								local ent = entityUtil:getEntity(char)
								if ent and type(ent.canAttack) == 'function' and not ent:canAttack(ent) then
									hostile = false
								end
							end
							if hostile then
								best, bestDist = plr, dist
							end
						end
					end
				end
			end
		end
	end
	return best, bestDist
end

return {
	name = 'Combat',
	category = 'Combat',
	onLoad = function(_slinky, api)
		local Players = game:GetService('Players')
		local RunService = game:GetService('RunService')

		local panel = api.uiModule('Combat', 'Banana Combat', {
			info = 'BedWars combat',
			tab = 'Combat',
			about = 'Kill aura, backtrack, perfect hit delay, reach assist.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local constants = tryCombatConstants()
		local refReach = constants.RAYCAST_SWORD_CHARACTER_DISTANCE or (4.8 * BLOCK_SIZE)
		local killAuraOn = false
		local killRange = refReach
		local killCps = 12
		local hitDelayMs = 0
		local reachBoostOn = false
		local reachStuds = refReach
		local backtrackOn = false
		local backtrackMs = 200
		local backtrackVis = false
		local backtrackSamples = {}
		local backtrackParts = {}
		local auraConn = nil
		local backtrackConn = nil
		local markerOn = false
		local markerPart = nil
		local markerConn = nil
		local lastSwing = 0

		local keybinds = api.state.keybinds

		local function destroyMarker()
			if markerConn then
				markerConn:Disconnect()
				markerConn = nil
			end
			if markerPart then
				pcall(function()
					markerPart:Destroy()
				end)
				markerPart = nil
			end
		end

		local function ensureMarker()
			if markerPart and markerPart.Parent then
				return markerPart
			end
			local p = Instance.new('Part')
			p.Name = 'BananaReachRef'
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Material = Enum.Material.Neon
			p.Color = Color3.fromRGB(255, 96, 96)
			p.Transparency = 0.6
			p.Parent = workspace
			markerPart = p
			return p
		end

		local function updateMarker()
			local char = Players.LocalPlayer.Character
			local root = char and char:FindFirstChild('HumanoidRootPart')
			if not root then
				return
			end
			local look = root.CFrame.LookVector
			local part = ensureMarker()
			local dist = reachStuds
			part.Size = Vector3.new(0.12, 0.12, math.max(dist, 0.5))
			part.CFrame = CFrame.lookAt(root.Position + look * (dist * 0.5), root.Position + look * dist)
		end

		local function clearBacktrackVis()
			for _, p in backtrackParts do
				pcall(function()
					p:Destroy()
				end)
			end
			table.clear(backtrackParts)
		end

		local function recordBacktrack()
			local now = os.clock()
			for _, plr in Players:GetPlayers() do
				if plr ~= Players.LocalPlayer then
					local root = plr.Character and plr.Character:FindFirstChild('HumanoidRootPart')
					if root then
						local id = plr.UserId
						backtrackSamples[id] = backtrackSamples[id] or {}
						table.insert(backtrackSamples[id], { t = now, cf = root.CFrame })
						while #backtrackSamples[id] > 0 and (now - backtrackSamples[id][1].t) * 1000 > backtrackMs do
							table.remove(backtrackSamples[id], 1)
						end
					end
				end
			end
		end

		local function paintBacktrack()
			clearBacktrackVis()
			if not backtrackVis then
				return
			end
			for _, samples in backtrackSamples do
				for _, sample in samples do
					local dot = Instance.new('Part')
					dot.Size = Vector3.new(0.35, 0.35, 0.35)
					dot.Shape = Enum.PartType.Ball
					dot.Material = Enum.Material.Neon
					dot.Color = Color3.fromRGB(120, 180, 255)
					dot.Anchored = true
					dot.CanCollide = false
					dot.CanQuery = false
					dot.CFrame = sample.cf
					dot.Parent = workspace
					table.insert(backtrackParts, dot)
				end
			end
		end

		local function resolveBacktrackTarget(plr)
			local samples = backtrackSamples[plr.UserId]
			if not samples or #samples == 0 then
				return nil
			end
			local oldest = samples[1]
			return oldest.cf
		end

		local function doSwing(targetPlayer)
			local sword = getSwordController()
			local entityUtil = getEntityUtil()
			if hitDelayMs > 0 then
				task.wait(hitDelayMs / 1000)
			end
			if sword and targetPlayer and targetPlayer.Character and type(sword.attackEntity) == 'function' then
				local ent = entityUtil and entityUtil:getEntity(targetPlayer.Character)
				if ent then
					local bt = resolveBacktrackTarget(targetPlayer)
					if bt and backtrackOn then
						local root = Players.LocalPlayer.Character
							and Players.LocalPlayer.Character:FindFirstChild('HumanoidRootPart')
						if root then
							pcall(function()
								root.CFrame = CFrame.lookAt(root.Position, bt.Position)
							end)
						end
					end
					local ok = pcall(function()
						return sword:attackEntity(ent, nil, nil, nil)
					end)
					if ok then
						return
					end
				end
			end
			swingFallback(sword)
		end

		local function stopAura()
			if auraConn then
				auraConn:Disconnect()
				auraConn = nil
			end
		end

		local function stopBacktrack()
			if backtrackConn then
				backtrackConn:Disconnect()
				backtrackConn = nil
			end
			clearBacktrackVis()
		end

		local function syncAura()
			stopAura()
			if not killAuraOn then
				return
			end
			local interval = 1 / math.max(killCps, 1)
			auraConn = RunService.Heartbeat:Connect(function()
				local now = os.clock()
				if now - lastSwing < interval then
					return
				end
				local range = killRange
				if reachBoostOn then
					range = math.max(range, reachStuds)
				end
				local target = nearestHostile(Players, Players.LocalPlayer, range, getEntityUtil())
				if not target then
					return
				end
				lastSwing = now
				task.spawn(doSwing, target)
			end)
		end

		local function syncBacktrack()
			stopBacktrack()
			if not backtrackOn and not backtrackVis then
				return
			end
			backtrackConn = RunService.Heartbeat:Connect(function()
				if backtrackOn or backtrackVis then
					recordBacktrack()
				end
				if backtrackVis then
					paintBacktrack()
				end
			end)
		end

		if type(panel.slider) == 'function' then
			panel:slider('Kill aura range', {
				label = 'Studs',
				min = 6,
				max = 24,
				default = math.floor(killRange + 0.5),
				changed = function(val)
					killRange = val
				end,
			})
			panel:slider('Kill aura CPS', {
				label = 'Swings/s',
				min = 4,
				max = 20,
				default = killCps,
				changed = function(val)
					killCps = val
					syncAura()
				end,
			})
			panel:slider('Perfect hit delay', {
				label = 'ms',
				min = 0,
				max = 120,
				default = 0,
				about = 'Wait before each swing (timing offset).',
				changed = function(val)
					hitDelayMs = val
				end,
			})
			panel:slider('Reach boost', {
				label = 'Studs',
				min = 6,
				max = 28,
				default = math.floor(refReach + 0.5),
				about = 'Target selection range when reach boost is on.',
				changed = function(val)
					reachStuds = val
				end,
			})
			panel:slider('Backtrack window', {
				label = 'ms',
				min = 50,
				max = 500,
				default = backtrackMs,
				changed = function(val)
					backtrackMs = val
				end,
			})
		end

		if type(panel.toggle) == 'function' then
			panel:toggle('Kill aura', {
				about = 'Auto-attack nearest enemy in range (SwordController when available).',
				toggled = function(on)
					killAuraOn = on
					syncAura()
				end,
			})
			panel:toggle('Reach boost', {
				about = 'Extends kill aura target scan range.',
				toggled = function(on)
					reachBoostOn = on
				end,
			})
			panel:toggle('Backtrack', {
				about = 'Uses oldest sampled position when swinging (lag compensation).',
				toggled = function(on)
					backtrackOn = on
					syncBacktrack()
				end,
			})
			panel:toggle('Backtrack ghosts', {
				about = 'Show stored player positions.',
				toggled = function(on)
					backtrackVis = on
					if not on then
						clearBacktrackVis()
					end
					syncBacktrack()
				end,
			})
			panel:toggle('Reach marker', {
				toggled = function(on)
					markerOn = on
					if not on then
						destroyMarker()
						return
					end
					markerConn = RunService.RenderStepped:Connect(updateMarker)
					updateMarker()
				end,
			})
		end

		if type(panel.button) == 'function' then
			panel:button('Test swing', {
				about = 'Single attack via SwordController or mouse fallback.',
				clicked = function()
					doSwing(nil)
					api.notify(api.brand, 'Swing sent', 2, 'info')
				end,
			})
		end

		if keybinds and type(keybinds.register) == 'function' then
			keybinds.register('combat.killaura', {
				label = 'Kill aura hold',
				hold = true,
				onDown = function()
					killAuraOn = true
					syncAura()
				end,
				onUp = function()
					killAuraOn = false
					syncAura()
				end,
			})
		end
	end,
}