--[[ Banana Client — Perfect Hit Delay (BedWars) ]]

return {
	name = 'Hit Delay',
	category = 'Combat',
	onLoad = function(_slinky, api)
		local bw = api.state.bedwars
		if not bw then
			api.log('hitdelay: bedwars lib missing')
			return
		end

		local panel = api.uiModule('Combat', 'Hit Delay', {
			info = 'Combat',
			tab = 'Combat',
			about = 'Milliseconds to wait before each Kill Aura / manual swing.',
			toggled = function() end,
		})
		if not panel or type(panel.slider) ~= 'function' then
			return
		end

		panel:slider('Delay', {
			label = 'ms',
			min = 0,
			max = 120,
			default = bw.settings.hitDelayMs,
			changed = function(val)
				bw.settings.hitDelayMs = val
			end,
		})
	end,
}