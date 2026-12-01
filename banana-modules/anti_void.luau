--[[ Banana Client — Anti Void (BedWars) ]]

return {
	name = 'Anti Void',
	category = 'Movement',
	onLoad = function(_slinky, api)
		local Players = game:GetService('Players')
		local RunService = game:GetService('RunService')

		local panel = api.uiModule('Movement', 'Anti Void', {
			info = 'Move',
			tab = 'Move',
			about = 'Saves last safe position; rescues when you fall into void.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local enabled = true
		local voidY = -40
		local cushion = 12
		local lastSafeCf = nil
		local conn = nil
		local lastRescue = 0

		local function root()
			local char = Players.LocalPlayer.Character
			return char and char:FindFirstChild('HumanoidRootPart')
		end

		local function rayGround(pos)
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { Players.LocalPlayer.Character }
			local origin = pos + Vector3.new(0, 2, 0)
			local result = workspace:Raycast(origin, Vector3.new(0, -64, 0), params)
			return result
		end

		local function tick()
			local rootPart = root()
			if not rootPart then
				return
			end
			local hit = rayGround(rootPart.Position)
			if hit and rootPart.Position.Y > voidY + cushion then
				lastSafeCf = rootPart.CFrame
			end
			if not enabled then
				return
			end
			if rootPart.Position.Y < voidY and os.clock() - lastRescue > 1 then
				lastRescue = os.clock()
				if lastSafeCf then
					pcall(function()
						rootPart.CFrame = lastSafeCf + Vector3.new(0, 3, 0)
					end)
					api.safeNotify(api.brand, 'Anti void: restored last safe spot', 2, 'success')
				else
					pcall(function()
						rootPart.CFrame = CFrame.new(rootPart.Position.X, 50, rootPart.Position.Z)
					end)
					api.safeNotify(api.brand, 'Anti void: lifted up', 2, 'alert')
				end
			end
		end

		local function sync()
			if conn then
				conn:Disconnect()
			end
			conn = RunService.Heartbeat:Connect(tick)
		end

		if type(panel.slider) == 'function' then
			panel:slider('Void Y', {
				label = 'Threshold',
				min = -200,
				max = 0,
				default = voidY,
				changed = function(v)
					voidY = v
				end,
			})
		end

		if type(panel.toggle) == 'function' then
			panel:toggle('Enabled', {
				default = true,
				toggled = function(on)
					enabled = on
				end,
			})
		end

		sync()

		Players.LocalPlayer.CharacterAdded:Connect(function()
			lastSafeCf = nil
			task.defer(tick)
		end)
	end,
}