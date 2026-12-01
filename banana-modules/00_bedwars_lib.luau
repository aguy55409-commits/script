--[[ Banana Client — shared BedWars / Knit bridge for feature modules ]]

local BLOCK_SIZE = 3
local WALK_DEFAULT = 14
local RUN_DEFAULT = 20
local ATTACK_RANGE_BUFFER = 2

local CollectionService = game:GetService('CollectionService')
local Players = game:GetService('Players')
local Workspace = game:GetService('Workspace')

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

local KNIT_PATHS = {
	function()
		local rs = game:GetService('ReplicatedStorage')
		local node = rs:FindFirstChild('rbxts_include')
		node = node and node:FindFirstChild('node_modules')
		node = node and node:FindFirstChild('@easy-games')
		node = node and node:FindFirstChild('knit')
		node = node and node:FindFirstChild('src')
		node = node and node:FindFirstChild('Knit')
		return node and node:FindFirstChild('KnitClient')
	end,
	function()
		local rs = game:GetService('ReplicatedStorage')
		local knit = rs:FindFirstChild('Knit') or rs:FindFirstChild('KnitClient', true)
		return knit and knit:IsA('ModuleScript') and knit or nil
	end,
	function()
		return game:GetService('StarterPlayer'):FindFirstChild('StarterPlayerScripts', true)
			and game:GetService('StarterPlayer').StarterPlayerScripts:FindFirstChild('TS', true)
	end
}

local function knitClientScript()
	for _, resolver in KNIT_PATHS do
		local ok, mod = pcall(resolver)
		if ok and mod and mod:IsA('ModuleScript') then
			return mod
		end
	end
	return nil
end

local function waitKnitClient(api, deadlineSec)
	deadlineSec = deadlineSec or 35
	local clientScript = knitClientScript()
	if not clientScript then
		api.log('KnitClient module missing (all resolve paths)')
		return nil, 'KnitClient script not found'
	end

	local observing, started, lastErr = false, false, nil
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
		task.wait(0.1)
	end

	local msg = lastErr or 'Knit Controllers empty after wait'
	api.log('Knit not ready: ' .. msg)
	return nil, msg
end

local ENTITY_UTIL_PATHS = {
	function()
		local rs = game:GetService('ReplicatedStorage')
		local mod = rs:FindFirstChild('TS')
		mod = mod and mod:FindFirstChild('entity')
		mod = mod and mod:FindFirstChild('entity-util')
		return mod
	end,
	function()
		return game:GetService('ReplicatedStorage'):FindFirstChild('entity-util', true)
	end,
}

local function getEntityUtilModule()
	for _, resolver in ENTITY_UTIL_PATHS do
		local mod = resolver()
		if mod and mod:IsA('ModuleScript') then
			local ok, pack = isolatedRequire(mod)
			if ok and type(pack) == 'table' and type(pack.EntityUtil) == 'table' then
				return pack.EntityUtil
			end
		end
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

		local function blockBreakController()
			local k = knit()
			return k and k.Controllers and k.Controllers.BlockBreakController or nil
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

		local function localAttackEntity(util)
			if not util then
				return nil
			end
			if type(util.getLocalPlayerEntity) == 'function' then
				return util:getLocalPlayerEntity()
			end
			return util:getEntity(Players.LocalPlayer)
		end

		local function isTrainingOrDummy(inst)
			if not inst then
				return false
			end
			if CollectionService:HasTag(inst, 'trainingRoomDummy') then
				return true
			end
			if inst:GetAttribute('DummyPlayerEntity') == true then
				return true
			end
			if inst:GetAttribute('PetrifyId') ~= nil then
				return true
			end
			for _, tag in CollectionService:GetTags(inst) do
				if string.find(tag, 'petrified-player', 1, true) then
					return true
				end
			end
			return false
		end

		local function canTargetEntity(localEnt, util, ent, inst)
			if not ent or not inst then
				return false
			end
			if localEnt and type(localEnt.canAttack) == 'function' then
				local ok, can = pcall(function()
					return localEnt:canAttack(ent) == true
				end)
				if ok and can then
					return true
				end
			end
			if isTrainingOrDummy(inst) then
				return true
			end
			if inst ~= Players.LocalPlayer.Character and Players:GetPlayerFromCharacter(inst) then
				if localEnt and type(localEnt.canAttack) == 'function' then
					return false
				end
				return inst ~= Players.LocalPlayer.Character
			end
			return false
		end

		local function taggedEntityInstances()
			local list = {}
			local seen = {}
			for _, inst in CollectionService:GetTagged('entity') do
				if inst:IsA('Model') and inst.Parent and not seen[inst] then
					seen[inst] = true
					table.insert(list, inst)
				end
			end
			for _, inst in CollectionService:GetTagged('trainingRoomDummy') do
				if inst:IsA('Model') and inst.Parent and not seen[inst] then
					seen[inst] = true
					table.insert(list, inst)
				end
			end
			return list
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
			if type(ent.isAlive) == 'function' then
				local aliveOk, alive = pcall(function()
					return ent:isAlive() == true
				end)
				if aliveOk and not alive then
					return nil
				end
			end
			local dist = (myRoot.Position - root.Position).Magnitude
			if rangeCap and dist > rangeCap + ATTACK_RANGE_BUFFER then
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

		local function getTargets(range)
			range = range or math.huge
			local util = entityUtil()
			local localEnt = localAttackEntity(util)
			local myRoot = modelRoot(Players.LocalPlayer.Character)
			if not myRoot then
				return {}
			end

			local targets = {}
			local seen = {}
			local instances = {}

			if util and localEnt and type(util.getAliveEnemyEntityInstances) == 'function' then
				local ok, list = pcall(function()
					return util:getAliveEnemyEntityInstances(localEnt)
				end)
				if ok and type(list) == 'table' then
					instances = list
				end
			end
			if #instances == 0 and util and type(util.getAliveEntityInstances) == 'function' then
				local ok, list = pcall(function()
					return util:getAliveEntityInstances()
				end)
				if ok and type(list) == 'table' then
					instances = list
				end
			end
			if #instances == 0 then
				instances = taggedEntityInstances()
			else
				for _, inst in taggedEntityInstances() do
					table.insert(instances, inst)
				end
			end

			for _, inst in ipairs(instances) do
				if inst == Players.LocalPlayer.Character then
					continue
				end
				if seen[inst] then
					continue
				end
				seen[inst] = true
				local ent = util and util:getEntity(inst)
				if not ent and util and type(util.getEntityFromDescendant) == 'function' then
					ent = util:getEntityFromDescendant(inst)
				end
				if ent and canTargetEntity(localEnt, util, ent, inst) then
					local t = combatTargetFromEntity(util, ent, myRoot, range)
					if t then
						table.insert(targets, t)
					end
				elseif isTrainingOrDummy(inst) then
					local root = modelRoot(inst)
					if root then
						local dist = (myRoot.Position - root.Position).Magnitude
						if not range or dist <= range + ATTACK_RANGE_BUFFER then
							table.insert(targets, {
								entity = ent,
								instance = inst,
								player = Players:GetPlayerFromCharacter(inst),
								id = sampleKeyForInstance(inst),
								name = inst.Name,
								dist = dist,
								root = root,
							})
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
			if type(target) == 'table' and target.instance and util then
				return util:getEntity(target.instance), target
			end
			if typeof(target) == 'Instance' and target:IsA('Player') then
				local char = target.Character
				if char and util then
					return util:getEntity(char), nil
				end
			elseif typeof(target) == 'Instance' and target:IsA('Model') and util then
				return util:getEntity(target), nil
			end
			return nil, target
		end

		local function swingDirection(targetTbl)
			local char = Players.LocalPlayer.Character
			local myRoot = char and modelRoot(char)
			if not myRoot then
				return nil
			end
			local tgtRoot
			if type(targetTbl) == 'table' then
				tgtRoot = targetTbl.root or modelRoot(targetTbl.instance)
			elseif typeof(targetTbl) == 'Instance' then
				tgtRoot = modelRoot(targetTbl)
			end
			if not tgtRoot then
				return myRoot.CFrame.LookVector
			end
			local delta = tgtRoot.Position - myRoot.Position
			if delta.Magnitude < 0.05 then
				return myRoot.CFrame.LookVector
			end
			return delta.Unit
		end

		local function activateHandTool(sword)
			if sword and type(sword.getHandItem) == 'function' then
				local ok, hand = pcall(function()
					return sword:getHandItem()
				end)
				if ok and hand and hand.tool and type(hand.tool.Activate) == 'function' then
					pcall(function()
						hand.tool:Activate()
					end)
					return true
				end
			end
			return false
		end

		local function swingFallback(sword)
			if sword and type(sword.swingSwordInRegion) == 'function' then
				local ok = pcall(function()
					sword:swingSwordInRegion()
				end)
				if ok then
					return true
				end
			end
			if sword and type(sword.mobileSwingPressed) == 'function' then
				local ok = pcall(function()
					sword:mobileSwingPressed(false)
				end)
				if ok then
					return true
				end
			end
			if activateHandTool(sword) then
				return true
			end
			vimClick()
			return false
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

			local ent, targetTbl = resolveSwingEntity(target, util)
			local direction = swingDirection(targetTbl or target)

			if sword and ent and type(sword.attackEntity) == 'function' then
				local ok, hit = pcall(function()
					return sword:attackEntity(ent, direction, nil, nil)
				end)
				if ok and hit == true then
					return true
				end
				if not ok then
					api.log('attackEntity error: ' .. tostring(hit))
				end
				if ok and hit == false then
					ok, hit = pcall(function()
						return sword:attackEntity(ent, direction, nil, { playAnimation = false, playSound = false })
					end)
					if ok and hit == true then
						return true
					end
				end
			end

			if sword and not ent and type(sword.swingSwordInRegion) == 'function' then
				local ok, _ = pcall(function()
					return sword:swingSwordInRegion()
				end)
				if ok then
					return true
				end
			end

			return swingFallback(sword)
		end

		local function breakNearestBlock(range)
			local bbc = blockBreakController()
			if not bbc or type(bbc.getBlockBreaker) ~= 'function' then
				return false, 'BlockBreakController missing'
			end
			local ok, breaker = pcall(function()
				return bbc:getBlockBreaker()
			end)
			if not ok or not breaker or type(breaker.hitBlock) ~= 'function' then
				return false, 'BlockBreaker unavailable — equip pickaxe'
			end
			local char = Players.LocalPlayer.Character
			local root = char and modelRoot(char)
			local cam = Workspace.CurrentCamera
			if not root or not cam then
				return false, 'No character'
			end
			local rayOrigin = root.Position
			local rayDir = cam.CFrame.LookVector * (range or 24)
			local maid = { GiveTask = function(_, fn)
				if type(fn) == 'function' then
					fn()
				end
			end }
			local hitOk = pcall(function()
				breaker:hitBlock(maid, { Origin = rayOrigin, Direction = rayDir })
			end)
			return hitOk, hitOk and 'hit' or 'hitBlock failed'
		end

		local function diagnose()
			local lines = {}
			local k = knit()
			table.insert(lines, 'Knit: ' .. (k and 'ok' or tostring(knitErr or 'fail')))
			local sword = swordController()
			table.insert(lines, 'SwordController: ' .. (sword and 'ok' or 'missing'))
			local util = entityUtil()
			table.insert(lines, 'EntityUtil: ' .. (util and 'ok' or 'missing'))
			local localEnt = util and localAttackEntity(util)
			table.insert(lines, 'Local entity: ' .. (localEnt and 'ok' or 'missing'))
			local hand
			if sword and type(sword.getHandItem) == 'function' then
				local ok, item = pcall(function()
					return sword:getHandItem()
				end)
				if ok and item and item.tool then
					hand = item.tool.Name
				end
			end
			table.insert(lines, 'Hand item: ' .. (hand or 'none (equip sword)'))
			local targets = getTargets(64)
			table.insert(lines, 'Targets in 64 studs: ' .. tostring(#targets))
			if targets[1] then
				table.insert(lines, ('Nearest: %s @ %.1f'):format(targets[1].name, targets[1].dist))
			end
			local tagged = #CollectionService:GetTagged('entity')
			table.insert(lines, 'CS entity tags: ' .. tostring(tagged))
			return table.concat(lines, '\n')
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
			elseif type(apiRef.notify) == 'function' then
				apiRef.notify(apiRef.brand, msg, 5, 'alert')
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
			blockBreakController = blockBreakController,
			blockPlacer = blockPlacer,
			entityUtil = entityUtil,
			combatConstants = tryCombatConstants,
			sprintConstants = trySprintConstants,
			getTargets = getTargets,
			nearestTarget = nearestTarget,
			nearestHostile = nearestTarget,
			sampleKeyForInstance = sampleKeyForInstance,
			swingAt = swingAt,
			swingFallback = swingFallback,
			breakNearestBlock = breakNearestBlock,
			diagnose = diagnose,
			failEnable = failEnable,
			invalidateKnit = function()
				knitCache = nil
			end,
		}
	end,
}