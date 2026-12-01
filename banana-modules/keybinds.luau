--[[ Banana Client — central keybind registry + UI list ]]

local function keyLabel(keyCode)
	if typeof(keyCode) == 'EnumItem' then
		return keyCode.Name
	end
	return tostring(keyCode)
end

return {
	name = 'Keybinds',
	category = 'Render',
	onLoad = function(_slinky, api)
		local UserInputService = game:GetService('UserInputService')

		local panel = api.uiModule('Render', 'Banana Keybinds', {
			info = 'Keybinds',
			tab = 'Utility',
			about = 'Assign keys to Banana features (UserInputService).',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local keybinds = api.state.keybinds
		if not keybinds then
			api.log('keybinds: shared.Banana.keybinds missing')
			return
		end

		local listeningFor = nil
		local statusText = 'Ready — pick a feature, then press a key.'

		local function refreshSummary()
			local lines = {}
			for id, entry in keybinds.bindings do
				local bind = entry.bind
				local keyStr = bind and keyLabel(bind.key) or '—'
				local mode = (bind and bind.hold) and 'hold' or 'press'
				table.insert(lines, ('%s [%s] %s'):format(entry.label or id, keyStr, mode))
			end
			table.sort(lines)
			if #lines == 0 then
				return 'No features registered yet.'
			end
			return table.concat(lines, '\n')
		end

		if type(panel.button) == 'function' then
			panel:button('Show bindings', {
				clicked = function()
					api.notify(api.brand, refreshSummary(), 10, 'info')
				end,
			})
		end

		local assignTarget = nil
		for id, _ in keybinds.bindings do
			assignTarget = assignTarget or id
		end

		if type(panel.button) == 'function' then
			for id, entry in keybinds.bindings do
				panel:button('Bind: ' .. (entry.label or id), {
					about = 'Click then press a key (Esc clears).',
					clicked = function()
						listeningFor = id
						statusText = 'Listening for ' .. (entry.label or id) .. '…'
						api.notify(api.brand, statusText, 4, 'info')
					end,
				})
			end
		end

		if type(panel.button) == 'function' then
			panel:button('Clear all keys', {
				clicked = function()
					for id in keybinds.bindings do
						keybinds.unbind(id)
					end
					api.notify(api.brand, 'All Banana keybinds cleared', 3, 'info')
				end,
			})
		end

		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed and not listeningFor then
				return
			end
			if input.UserInputType ~= Enum.UserInputType.Keyboard then
				return
			end
			if listeningFor then
				if input.KeyCode == Enum.KeyCode.Escape then
					keybinds.unbind(listeningFor)
					api.notify(api.brand, 'Cleared ' .. listeningFor, 2, 'info')
				else
					keybinds.bind(listeningFor, input.KeyCode)
					api.notify(api.brand, listeningFor .. ' → ' .. input.KeyCode.Name, 3, 'success')
				end
				listeningFor = nil
				return
			end
			keybinds.handleInput(input.KeyCode, 'began')
		end)

		UserInputService.InputEnded:Connect(function(input, _gameProcessed)
			if input.UserInputType ~= Enum.UserInputType.Keyboard then
				return
			end
			keybinds.handleInput(input.KeyCode, 'ended')
		end)

		keybinds.onChange = function()
			statusText = refreshSummary()
		end
	end,
}