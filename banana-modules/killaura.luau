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

		local RunService = game:GetService('RunService')

		local constants = bw.combatConstants()
		local refReach = constants.RAYCAST_SWORD_CHARACTER_DISTANCE or (4.8 * bw.BLOCK_SIZE)

		local panel = api.uiModule('Combat', 'Kill Aura', {
			info = 'Combat',
			tab = 'Combat',
			about = 'Auto-attack nearest valid enemy in range. Toggle alone — keybind is optional hold.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local toggleOn = false
		local holdActive = false
		local range = math.max(refReach, 18)
		local cps = 10
		local conn = nil
		local lastSwing = 0
		local missStreak = 0

		local function isActive()
			return toggleOn or holdActive
		end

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
			if not isActive() then
				return
			end
			local ok, err = bw.ensureKnit('Kill Aura')
			if not ok then
				toggleOn = false
				bw.failEnable(api, 'Kill Aura', err)
				return
			end
			local sword = bw.swordController()
			if not sword then
				toggleOn = false
				bw.failEnable(api, 'Kill Aura', 'SwordController missing — wait for match')
				return
			end
			local interval = 1 / math.max(cps, 1)
			conn = RunService.Heartbeat:Connect(function()
				if not isActive() then
					return
				end
				local now = os.clock()
				if now - lastSwing < interval then
					return
				end
				local target = bw.nearestTarget(effectiveRange())
				if not target then
					return
				end
				local hit = bw.swingAt(target)
				if hit then
					lastSwing = now
					missStreak = 0
				else
					missStreak += 1
					if missStreak >= 3 then
						lastSwing = now
						missStreak = 0
					end
				end
			end)
		end

		if type(panel.slider) == 'function' then
			panel:slider('Range', {
				label = 'Studs',
				min = 8,
				max = 32,
				default = math.floor(range + 0.5),
				changed = function(val)
					range = val
				end,
			})
			panel:slider('CPS', {
				label = 'Swings/s',
				min = 4,
				max = 16,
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
					toggleOn = on
					if on then
						sync()
					elseif not holdActive then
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
					local target = bw.nearestTarget(effectiveRange())
					local hit = bw.swingAt(target)
					local msg = target and ('Swing → ' .. target.name .. (hit and ' ✓' or ' (blocked)')) or 'Swing — no target in range'
					api.safeNotify(api.brand, msg, 3, hit and 'success' or 'info')
				end,
			})
			panel:button('Diagnose', {
				about = 'Knit, sword, entities, target count',
				clicked = function()
					api.safeNotify(api.brand, bw.diagnose(), 12, 'info')
				end,
			})
		end

		local keybinds = api.state.keybinds
		if keybinds and type(keybinds.register) == 'function' then
			keybinds.register('combat.killaura', {
				label = 'Kill aura (hold)',
				hold = true,
				onDown = function()
					holdActive = true
					sync()
				end,
				onUp = function()
					holdActive = false
					if not toggleOn then
						stop()
					end
				end,
			})
		end
	end,
}