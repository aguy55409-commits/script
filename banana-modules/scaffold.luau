--[[ Banana Client — Scaffold / auto-bridge (BedWars) ]]

return {
	name = 'Scaffold',
	category = 'Movement',
	onLoad = function(_slinky, api)
		local bw = api.state.bedwars
		if not bw then
			api.log('scaffold: bedwars lib missing')
			return
		end

		local RunService = game:GetService('RunService')

		local panel = api.uiModule('Movement', 'Scaffold', {
			info = 'Move',
			tab = 'Move',
			about = 'Auto-bridge via BlockPlacementController BlockPlacer:autoBridge().',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local enabled = false
		local conn = nil
		local warned = false

		local function stop()
			if conn then
				conn:Disconnect()
				conn = nil
			end
		end

		local function tickBridge()
			local placer, err = bw.blockPlacer()
			if placer and type(placer.autoBridge) == 'function' then
				warned = false
				pcall(function()
					placer:autoBridge()
				end)
				return
			end
			if enabled and not warned and err then
				warned = true
				api.notify(api.brand, tostring(err), 4, 'alert')
			end
		end

		local function sync()
			stop()
			if not enabled then
				return
			end
			local ok, err = bw.ensureKnit('Scaffold')
			if not ok then
				enabled = false
				bw.failEnable(api, 'Scaffold', err)
				return
			end
			conn = RunService.Heartbeat:Connect(tickBridge)
		end

		if type(panel.toggle) == 'function' then
			panel:toggle('Enabled', {
				toggled = function(on)
					enabled = on
					if on then
						sync()
					else
						stop()
						warned = false
					end
				end,
			})
		end

		if type(panel.button) == 'function' then
			panel:button('Bridge once', {
				clicked = function()
					local ok, err = bw.ensureKnit('Scaffold')
					if not ok then
						bw.failEnable(api, 'Scaffold', err)
						return
					end
					tickBridge()
				end,
			})
		end

		local keybinds = api.state.keybinds
		if keybinds and type(keybinds.register) == 'function' then
			keybinds.register('movement.scaffold', {
				label = 'Scaffold hold',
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