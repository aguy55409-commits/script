--[[ Banana Client starter module — custom toggle example ]]

return {
	name = 'Hello Example',
	category = 'Utility',
	onLoad = function(slinky, api)
		local utility = slinky.categories and slinky.categories.Utility
		if not utility or type(utility.module) ~= 'function' then
			api.log('example_hello: Utility category unavailable')
			return
		end
		local panel = utility:module('Banana Examples', {
			info = 'Custom modules',
			tab = 'Utility',
			about = 'Drop .luau files into banana/modules/ and reinject.',
			toggled = function() end,
		})
		if not panel or type(panel.toggle) ~= 'function' then
			api.log('example_hello: panel failed')
			return
		end
		panel:toggle('Say hello', {
			about = 'Fires a Banana notify when enabled',
			toggled = function(enabled)
				if enabled then
					api.notify(api.brand, 'Hello from example_hello — your module loaded.', 5, 'success')
				end
			end,
		})
	end,
}