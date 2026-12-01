--[[ Banana Client — Kill Aura (BedWars) ]]

return {
	name = 'Kill Aura',
	category = 'Combat',
	onLoad = function(_slinky, api)
		local bw = api.state.bedwars
		if not bw then
			api.log('killaura: bedwars lib missing')
			return
		end

		local Players = game:GetService('Players')
		local RunService = game:GetService('RunService')

		local constants = bw.combatConstants()
		local refReach = constants.RAYCAST_SWORD_CHARACTER_DISTANCE or (4.8 * bw.BLOCK_SIZE)

		local panel = api.uiModule('Combat', 'Kill Aura', {
			info = 'Combat',
			tab = 'Combat',
			about = 'Auto-attack nearest valid enemy in range.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local enabled = false
		local range = refReach
		local cps = 12
		local conn = nil
		local lastSwing = 0

		local function stop()
			if conn then
				conn:Disconnect()
				conn = nil
			end
		end

		local function effectiveRange()
			local r = range
			if bw.settings.reachBoost then
				r = math.max(r, bw.settings.reachStuds)
			end
			return r
		end

		local function sync()
			stop()
			if not enabled then
				return
			end
			local ok, err = bw.ensureKnit('Kill Aura')
			if not ok then
				enabled = false
				bw.failEnable(api, 'Kill Aura', err)
				return
			end
			local sword = bw.swordController()
			if not sword then
				enabled = false
				bw.failEnable(api, 'Kill Aura', 'SwordController missing')
				return
			end
			local interval = 1 / math.max(cps, 1)
			conn = RunService.Heartbeat:Connect(function()
				local now = os.clock()
				if now - lastSwing < interval then
					return
				end
				local target = bw.nearestHostile(Players, Players.LocalPlayer, effectiveRange())
				if not target then
					return
				end
				lastSwing = now
				task.spawn(bw.swingAt, target)
			end)
		end

		if type(panel.slider) == 'function' then
			panel:slider('Range', {
				label = 'Studs',
				min = 6,
				max = 28,
				default = math.floor(range + 0.5),
				changed = function(val)
					range = val
				end,
			})
			panel:slider('CPS', {
				label = 'Swings/s',
				min = 4,
				max = 20,
				default = cps,
				changed = function(val)
					cps = val
					sync()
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
			panel:button('Test swing', {
				clicked = function()
					local ok, err = bw.ensureKnit('Kill Aura')
					if not ok then
						bw.failEnable(api, 'Kill Aura', err)
						return
					end
					local target = bw.nearestHostile(Players, Players.LocalPlayer, effectiveRange())
					bw.swingAt(target)
					api.notify(api.brand, target and ('Swing at ' .. target.Name) or 'Swing (no target)', 2, 'info')
				end,
			})
		end

		local keybinds = api.state.keybinds
		if keybinds and type(keybinds.register) == 'function' then
			keybinds.register('combat.killaura', {
				label = 'Kill aura hold',
				hold = true,
				onDown = function()
					enabled = true
					sync()
				end,
				onUp = function()
					enabled = false
					stop()
				end,
			})
		end
	end,
}