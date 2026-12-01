--[[ Banana Client — Backtrack (BedWars) ]]

return {
	name = 'Backtrack',
	category = 'Combat',
	onLoad = function(_slinky, api)
		local bw = api.state.bedwars
		if not bw then
			api.log('backtrack: bedwars lib missing')
			return
		end

		local Players = game:GetService('Players')
		local RunService = game:GetService('RunService')

		local panel = api.uiModule('Combat', 'Backtrack', {
			info = 'Combat',
			tab = 'Combat',
			about = 'Lag-compensation look toward oldest sampled enemy position.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local enabled = false
		local windowMs = 200
		local showGhosts = false
		local samples = {}
		local ghostParts = {}
		local conn = nil

		local function clearGhosts()
			for _, p in ghostParts do
				pcall(function()
					p:Destroy()
				end)
			end
			table.clear(ghostParts)
		end

		local function record()
			local util = bw.entityUtil()
			local localEnt = util and (type(util.getLocalPlayerEntity) == 'function' and util:getLocalPlayerEntity() or util:getEntity(Players.LocalPlayer))
			if not util or not localEnt then
				return
			end
			local instances
			if type(util.getAliveEnemyEntityInstances) == 'function' then
				instances = util:getAliveEnemyEntityInstances(localEnt)
			elseif type(util.getAliveEntityInstances) == 'function' then
				instances = util:getAliveEntityInstances()
			else
				instances = {}
			end

			local now = os.clock()
			for _, inst in ipairs(instances) do
				local root = inst.PrimaryPart or inst:FindFirstChild('HumanoidRootPart')
				if root then
					local ent = util:getEntity(inst)
					if ent and type(localEnt.canAttack) == 'function' and localEnt:canAttack(ent) == true then
						local id = bw.sampleKeyForInstance(inst)
						samples[id] = samples[id] or {}
						table.insert(samples[id], { t = now, cf = root.CFrame })
						while #samples[id] > 0 and (now - samples[id][1].t) * 1000 > windowMs do
							table.remove(samples[id], 1)
						end
					end
				end
			end
		end

		local function paintGhosts()
			clearGhosts()
			if not showGhosts then
				return
			end
			for _, list in samples do
				for _, sample in list do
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
					table.insert(ghostParts, dot)
				end
			end
		end

		bw.backtrack.resolveTargetLook = function(target)
			local id
			if type(target) == 'table' and target.id ~= nil then
				id = target.id
			elseif typeof(target) == 'Instance' and target:IsA('Player') then
				id = target.UserId
			elseif typeof(target) == 'Instance' and target:IsA('Model') then
				id = bw.sampleKeyForInstance(target)
			end
			if id == nil then
				return nil
			end
			local list = samples[id]
			if not list or #list == 0 then
				return nil
			end
			return list[1].cf
		end

		local function stop()
			if conn then
				conn:Disconnect()
				conn = nil
			end
			clearGhosts()
		end

		local function sync()
			stop()
			bw.backtrack.enabled = enabled
			if not enabled and not showGhosts then
				return
			end
			conn = RunService.Heartbeat:Connect(function()
				if enabled or showGhosts then
					record()
				end
				if showGhosts then
					paintGhosts()
				end
			end)
		end

		if type(panel.slider) == 'function' then
			panel:slider('Window', {
				label = 'ms',
				min = 50,
				max = 500,
				default = windowMs,
				changed = function(val)
					windowMs = val
				end,
			})
		end

		if type(panel.toggle) == 'function' then
			panel:toggle('Enabled', {
				toggled = function(on)
					enabled = on
					bw.backtrack.enabled = on
					sync()
				end,
			})
			panel:toggle('Show ghosts', {
				toggled = function(on)
					showGhosts = on
					if not on then
						clearGhosts()
					end
					sync()
				end,
			})
		end
	end,
}