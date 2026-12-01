--[[ Banana Client — Blink (BedWars) ]]

return {
	name = 'Blink',
	category = 'Movement',
	onLoad = function(_slinky, api)
		local bw = api.state.bedwars
		if not bw then
			api.log('blink: bedwars lib missing')
			return
		end

		local Players = game:GetService('Players')

		local panel = api.uiModule('Movement', 'Blink', {
			info = 'Move',
			tab = 'Move',
			about = 'Short horizontal teleport in move direction.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local distance = 12

		local function humanoid()
			local char = Players.LocalPlayer.Character
			return char and char:FindFirstChildOfClass('Humanoid')
		end

		local function rootPart()
			local char = Players.LocalPlayer.Character
			return char and char:FindFirstChild('HumanoidRootPart')
		end

		local function blink()
			local root = rootPart()
			local hum = humanoid()
			if not root or not hum then
				api.notify(api.brand, 'No character', 2, 'alert')
				return
			end
			local dir = hum.MoveDirection.Magnitude > 0.1 and hum.MoveDirection or root.CFrame.LookVector
			dir = Vector3.new(dir.X, 0, dir.Z)
			if dir.Magnitude < 0.05 then
				dir = root.CFrame.LookVector
			end
			dir = dir.Unit
			local target = root.CFrame + dir * distance
			local ok, err = pcall(function()
				root.CFrame = target
			end)
			if not ok then
				bw.failEnable(api, 'Blink', err)
			end
		end

		if type(panel.slider) == 'function' then
			panel:slider('Distance', {
				label = 'Studs',
				min = 4,
				max = 32,
				default = distance,
				changed = function(val)
					distance = val
				end,
			})
		end

		if type(panel.button) == 'function' then
			panel:button('Blink now', {
				clicked = blink,
			})
		end

		local keybinds = api.state.keybinds
		if keybinds and type(keybinds.register) == 'function' then
			keybinds.register('movement.blink', {
				label = 'Blink',
				onPress = blink,
			})
		end
	end,
}