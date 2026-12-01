--[[ Banana Client — Miner Aura (BedWars) ]]

return {
	name = 'Miner Aura',
	category = 'Combat',
	onLoad = function(_slinky, api)
		local bw = api.state.bedwars
		if not bw then
			api.log('miner_aura: bedwars lib missing')
			return
		end

		local RunService = game:GetService('RunService')
		local CollectionService = game:GetService('CollectionService')

		local panel = api.uiModule('Combat', 'Miner Aura', {
			info = 'Combat',
			tab = 'Combat',
			about = 'Auto-mine blocks you aim at + swing petrified statues nearby.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local enabled = false
		local blockRange = 22
		local statueRange = 18
		local rate = 8
		local conn = nil
		local lastAction = 0
		local notifyCooldown = 0

		local function stop()
			if conn then
				conn:Disconnect()
				conn = nil
			end
		end

		local function nearestStatue(range)
			local targets = bw.getTargets(range)
			for _, t in targets do
				local inst = t.instance
				if inst then
					if inst:GetAttribute('PetrifyId') ~= nil then
						return t
					end
					for _, tag in CollectionService:GetTags(inst) do
						if string.find(tag, 'petrified', 1, true) then
							return t
						end
					end
				end
			end
			return nil
		end

		local function tick()
			local now = os.clock()
			if now - lastAction < 1 / math.max(rate, 1) then
				return
			end
			local statue = nearestStatue(statueRange)
			if statue then
				if bw.swingAt(statue) then
					lastAction = now
					return
				end
			end
			local ok = bw.breakNearestBlock(blockRange)
			if ok then
				lastAction = now
			elseif now > notifyCooldown then
				notifyCooldown = now + 8
				api.safeNotify(api.brand, 'Equip pickaxe & face a block', 3, 'info')
			end
		end

		local function sync()
			stop()
			if not enabled then
				return
			end
			local ok, err = bw.ensureKnit('Miner Aura')
			if not ok then
				enabled = false
				bw.failEnable(api, 'Miner Aura', err)
				return
			end
			conn = RunService.Heartbeat:Connect(tick)
		end

		if type(panel.slider) == 'function' then
			panel:slider('Block range', {
				label = 'Studs',
				min = 8,
				max = 32,
				default = blockRange,
				changed = function(v)
					blockRange = v
				end,
			})
			panel:slider('Statue range', {
				label = 'Studs',
				min = 6,
				max = 24,
				default = statueRange,
				changed = function(v)
					statueRange = v
				end,
			})
			panel:slider('Actions/s', {
				label = 'Rate',
				min = 2,
				max = 14,
				default = rate,
				changed = function(v)
					rate = v
				end,
			})
		end

		if type(panel.toggle) == 'function' then
			panel:toggle('Enabled', {
				toggled = function(on)
					enabled = on
					if on then
						sync()
					else
						stop()
					end
				end,
			})
		end

		if type(panel.button) == 'function' then
			panel:button('Mine once', {
				clicked = function()
					bw.breakNearestBlock(blockRange)
				end,
			})
		end
	end,
}