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

		local Players = game:GetService('Players')

		local function modelRoot(model)
			if not model then
				return nil
			end
			return model.PrimaryPart or model:FindFirstChild('HumanoidRootPart')
		end

		local function sampleKeyForInstance(inst)
			local plr = Players:GetPlayerFromCharacter(inst)
			if plr then
				return plr.UserId
			end
			return inst
		end

		local function combatTargetFromEntity(util, ent, myRoot, rangeCap)
			if not ent or type(ent.getInstance) ~= 'function' then
				return nil
			end
			local inst = ent:getInstance()
			if not inst or not inst.Parent then
				return nil
			end
			local root = modelRoot(inst)
			if not root then
				return nil
			end
			if type(ent.isAlive) == 'function' and ent:isAlive() ~= true then
				return nil
			end
			local dist = (myRoot.Position - root.Position).Magnitude
			if rangeCap and dist > rangeCap then
				return nil
			end
			local plr
			if type(util.getPlayerFromEntity) == 'function' then
				plr = util:getPlayerFromEntity(ent)
			else
				plr = Players:GetPlayerFromCharacter(inst)
			end
			return {
				entity = ent,
				instance = inst,
				player = plr,
				id = sampleKeyForInstance(inst),
				name = plr and plr.Name or inst.Name,
				dist = dist,
				root = root,
			}
		end

		local function localAttackEntity(util)
			if not util then
				return nil
			end
			if type(util.getLocalPlayerEntity) == 'function' then
				return util:getLocalPlayerEntity()
			end
			return util:getEntity(Players.LocalPlayer)
		end

		local function enemyEntityInstances(util, localEnt)
			if util and localEnt and type(util.getAliveEnemyEntityInstances) == 'function' then
				return util:getAliveEnemyEntityInstances(localEnt)
			end
			if util and type(util.getAliveEntityInstances) == 'function' then
				return util:getAliveEntityInstances()
			end
			return {}
		end

		local function getTargets(range)
			range = range or math.huge
			local util = entityUtil()
			local localEnt = localAttackEntity(util)
			if not util or not localEnt then
				return {}
			end
			local myRoot = modelRoot(Players.LocalPlayer.Character)
			if not myRoot then
				return {}
			end

			local targets = {}
			local seen = {}
			for _, inst in ipairs(enemyEntityInstances(util, localEnt)) do
				if not seen[inst] then
					seen[inst] = true
					local ent = util:getEntity(inst)
					if ent and type(localEnt.canAttack) == 'function' and localEnt:canAttack(ent) == true then
						local t = combatTargetFromEntity(util, ent, myRoot, range)
						if t then
							table.insert(targets, t)
						end
					end
				end
			end

			table.sort(targets, function(a, b)
				return a.dist < b.dist
			end)
			return targets
		end

		local function nearestTarget(range)
			local targets = getTargets(range)
			local best = targets[1]
			if not best then
				return nil, math.huge
			end
			return best, best.dist
		end

		local function resolveSwingEntity(target, util)
			if type(target) == 'table' and target.entity then
				return target.entity, target
			end
			if typeof(target) == 'Instance' and target:IsA('Player') then
				local char = target.Character
				if char and util then
					return util:getEntity(char), nil
				end
			elseif typeof(target) == 'Instance' and target:IsA('Model') and util then
				return util:getEntity(target), nil
			end
			return nil, nil
		end

		local function nearestHostile(_players, _localPlayer, range)
			return nearestTarget(range)
		end

		local function swingAt(target)
			local sword = swordController()
			local util = entityUtil()
			local delayMs = settings.hitDelayMs
			if delayMs > 0 then
				task.wait(delayMs / 1000)
			end

			if type(backtrack.resolveTargetLook) == 'function' and backtrack.enabled and target then
				local lookCf = backtrack.resolveTargetLook(target)
				local root = modelRoot(Players.LocalPlayer.Character)
				if lookCf and root then
					pcall(function()
						root.CFrame = CFrame.lookAt(root.Position, lookCf.Position)
					end)
				end
			end

			local ent = resolveSwingEntity(target, util)
			if sword and ent and type(sword.attackEntity) == 'function' then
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
			if type(apiRef.safeNotify) == 'function' then
				apiRef.safeNotify(apiRef.brand, msg, 5, 'alert')
			else
				apiRef.log(msg)
			end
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
			getTargets = getTargets,
			nearestTarget = nearestTarget,
			nearestHostile = nearestHostile,
			sampleKeyForInstance = sampleKeyForInstance,
			swingAt = swingAt,
			swingFallback = swingFallback,
			failEnable = failEnable,
			invalidateKnit = function()
				knitCache = nil
			end,
		}
	end,
}