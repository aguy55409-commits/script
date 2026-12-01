--[[ Banana Client — shared BedWars / Knit bridge for feature modules ]]

local BLOCK_SIZE = 3
local WALK_DEFAULT = 14
local RUN_DEFAULT = 20

local function isolatedRequire(moduleScript)
	if not moduleScript or not moduleScript:IsA('ModuleScript') then
		return false, nil
	end
	local finished, ok, result = false, false, nil
	task.spawn(function()
		ok, result = pcall(require, moduleScript)
		finished = true
	end)
	local deadline = os.clock() + 12
	while not finished and os.clock() < deadline do
		task.wait()
	end
	if not finished then
		return false, 'require timed out'
	end
	return ok, result
end

local function knitClientScript()
	local rs = game:GetService('ReplicatedStorage')
	local node = rs:FindFirstChild('rbxts_include')
	node = node and node:FindFirstChild('node_modules')
	node = node and node:FindFirstChild('@easy-games')
	node = node and node:FindFirstChild('knit')
	node = node and node:FindFirstChild('src')
	node = node and node:FindFirstChild('Knit')
	return node and node:FindFirstChild('KnitClient')
end

local function waitKnitClient(api, deadlineSec)
	deadlineSec = deadlineSec or 35
	local clientScript = knitClientScript()
	if not clientScript then
		api.log('KnitClient module missing (rbxts_include path)')
		return nil, 'KnitClient script not found'
	end
	local knitFolder = clientScript.Parent
	if not (knitFolder and knitFolder:FindFirstChild('Services')) then
		api.log('Knit Services folder missing — Knit may not be initialized')
	end

	local observing = false
	local started = false
	local lastErr
	local deadline = os.clock() + deadlineSec

	while os.clock() < deadline do
		local ok, client = isolatedRequire(clientScript)
		if not ok then
			lastErr = tostring(client)
		elseif type(client) == 'table' and type(client.Controllers) == 'table' then
			if not observing then
				observing = true
				pcall(function()
					if type(client.OnStart) == 'function' then
						client.OnStart():andThen(function()
							started = true
						end)
					else
						started = true
					end
				end)
			end
			if next(client.Controllers) ~= nil then
				return client
			end
		end
		task.wait(0.12)
	end

	local msg = lastErr or 'Knit Controllers empty after wait'
	api.log('Knit not ready: ' .. msg)
	return nil, msg
end

local function getEntityUtilModule()
	local rs = game:GetService('ReplicatedStorage')
	local mod = rs:FindFirstChild('TS')
	mod = mod and mod:FindFirstChild('entity')
	mod = mod and mod:FindFirstChild('entity-util')
	if not mod then
		return nil
	end
	local ok, pack = isolatedRequire(mod)
	if ok and type(pack) == 'table' then
		return pack.EntityUtil
	end
	return nil
end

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
	name = 'BedWars Lib',
	category = 'Utility',
	onLoad = function(_slinky, api)
		local knitCache
		local knitErr

		local settings = {
			hitDelayMs = 0,
			reachBoost = false,
			reachStuds = tryCombatConstants().RAYCAST_SWORD_CHARACTER_DISTANCE or (4.8 * BLOCK_SIZE),
		}

		local backtrack = {
			enabled = false,
			resolveTargetLook = nil,
		}

		local function vimClick()
			pcall(function()
				local vim = game:GetService('VirtualInputManager')
				vim:SendMouseButtonEvent(0, 0, 0, true, game, 0)
				task.wait()
				vim:SendMouseButtonEvent(0, 0, 0, false, game, 0)
			end)
		end

		local function knit()
			if knitCache then
				return knitCache
			end
			local k, err = waitKnitClient(api, 35)
			if k then
				knitCache = k
				knitErr = nil
				return k
			end
			knitErr = err
			return nil
		end

		local function swordController()
			local k = knit()
			return k and k.Controllers and k.Controllers.SwordController or nil
		end

		local function blockPlacer()
			local k = knit()
			if not k or not k.Controllers then
				return nil, knitErr or 'Knit missing'
			end
			local bpc = k.Controllers.BlockPlacementController
			if not bpc or type(bpc.getBlockPlacer) ~= 'function' then
				return nil, 'BlockPlacementController unavailable'
			end
			local placer = bpc:getBlockPlacer()
			if not placer then
				return nil, 'Equip a block — BlockPlacer not active'
			end
			return placer
		end

		local function entityUtil()
			return getEntityUtilModule()
		end

		local function swingFallback(sword)
			if sword and type(sword.mobileSwingPressed) == 'function' then
				local ok = pcall(function()
					sword:mobileSwingPressed(false)
				end)
				if ok then
					return true
				end
			end
			vimClick()
			return true
		end

		local function canAttackPlayer(localPlayer, targetPlayer, util)
			if not util or type(util.getEntity) ~= 'function' then
				return true
			end
			local myEnt = util:getEntity(localPlayer)
			local char = targetPlayer.Character
			if not char then
				return false
			end
			local theirEnt = util:getEntity(char)
			if myEnt and theirEnt and type(myEnt.canAttack) == 'function' then
				return myEnt:canAttack(theirEnt) == true
			end
			return true
		end

		local function nearestHostile(players, localPlayer, range)
			local util = entityUtil()
			local best, bestDist = nil, range
			local myTeam = localPlayer:GetAttribute('Team')
			local myRoot = localPlayer.Character and localPlayer.Character:FindFirstChild('HumanoidRootPart')
			if not myRoot then
				return nil, math.huge
			end

			for _, plr in players:GetPlayers() do
				if plr ~= localPlayer then
					local char = plr.Character
					local root = char and char:FindFirstChild('HumanoidRootPart')
					local hum = char and char:FindFirstChildOfClass('Humanoid')
					if root and hum and hum.Health > 0 then
						local team = plr:GetAttribute('Team')
						if myTeam == nil or team == nil or team ~= myTeam then
							if canAttackPlayer(localPlayer, plr, util) then
								local dist = (myRoot.Position - root.Position).Magnitude
								if dist <= range and dist < bestDist then
									best, bestDist = plr, dist
								end
							end
						end
					end
				end
			end
			return best, bestDist
		end

		local function swingAt(targetPlayer)
			local sword = swordController()
			local util = entityUtil()
			local delayMs = settings.hitDelayMs
			if delayMs > 0 then
				task.wait(delayMs / 1000)
			end

			if type(backtrack.resolveTargetLook) == 'function' and backtrack.enabled and targetPlayer then
				local lookCf = backtrack.resolveTargetLook(targetPlayer)
				local root = game:GetService('Players').LocalPlayer.Character
				root = root and root:FindFirstChild('HumanoidRootPart')
				if lookCf and root then
					pcall(function()
						root.CFrame = CFrame.lookAt(root.Position, lookCf.Position)
					end)
				end
			end

			if sword and targetPlayer and targetPlayer.Character and type(sword.attackEntity) == 'function' then
				local ent = util and util:getEntity(targetPlayer.Character)
				if ent then
					local ok, hit = pcall(function()
						return sword:attackEntity(ent, nil, nil, nil)
					end)
					if ok and hit then
						return true
					end
					if not ok then
						api.log('attackEntity error: ' .. tostring(hit))
					end
				end
			end
			return swingFallback(sword)
		end

		local function ensureKnit(featureLabel)
			local k = knit()
			if k then
				return true, k
			end
			return false, knitErr or 'Knit not ready'
		end

		local function failEnable(apiRef, feature, err)
			local msg = ('%s: %s'):format(feature, tostring(err or 'unknown error'))
			apiRef.log(msg)
			apiRef.notify(apiRef.brand, msg, 5, 'alert')
		end

		api.state.bedwars = {
			BLOCK_SIZE = BLOCK_SIZE,
			settings = settings,
			backtrack = backtrack,
			isolatedRequire = isolatedRequire,
			knit = knit,
			ensureKnit = ensureKnit,
			swordController = swordController,
			blockPlacer = blockPlacer,
			entityUtil = entityUtil,
			combatConstants = tryCombatConstants,
			sprintConstants = trySprintConstants,
			nearestHostile = nearestHostile,
			swingAt = swingAt,
			swingFallback = swingFallback,
			failEnable = failEnable,
			invalidateKnit = function()
				knitCache = nil
			end,
		}
	end,
}