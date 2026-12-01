--[[ Banana Client — session utility (place, ping, loaded modules) ]]

return {
	name = 'Session Info',
	category = 'Utility',
	onLoad = function(_slinky, api)
		local Players = game:GetService('Players')
		local Stats = game:GetService('Stats')

		local panel = api.uiModule('Utility', 'Banana Info', {
			info = 'Session',
			tab = 'Utility',
			about = 'Place id, ping, and Banana module count.',
			toggled = function() end,
		})
		if not panel or type(panel.button) ~= 'function' then
			return
		end

		local function moduleCount()
			local n = 0
			local mods = api.state and api.state.modules
			if type(mods) == 'table' then
				for _ in mods do
					n += 1
				end
			end
			return n
		end

		local function pingMs()
			local ok, val = pcall(function()
				return Stats.Network.ServerStatsItem['Data Ping']:GetValue()
			end)
			if ok and type(val) == 'number' then
				return math.floor(val + 0.5)
			end
			return nil
		end

		local function buildSummary()
			local ping = pingMs()
			local pingStr = ping and (ping .. ' ms') or 'n/a'
			return ('Place %d · %s · %s · %d module(s)'):format(
				game.PlaceId,
				Players.LocalPlayer.Name,
				pingStr,
				moduleCount()
			)
		end

		panel:button('Refresh session info', {
			about = 'Shows place id, ping, and how many Banana modules loaded.',
			clicked = function()
				api.notify(api.brand, buildSummary(), 6, 'info')
			end,
		})

		panel:button('Copy place id', {
			clicked = function()
				local pid = tostring(game.PlaceId)
				local setcb = api.envFn('setclipboard', 'Setclipboard')
				if type(setcb) == 'function' then
					pcall(setcb, pid)
					api.notify(api.brand, 'Copied place id ' .. pid, 3, 'success')
				else
					api.notify(api.brand, 'Place id: ' .. pid, 5, 'info')
				end
			end,
		})
	end,
}