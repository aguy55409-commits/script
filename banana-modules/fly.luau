--[[ Banana Client — Fly (BedWars) ]]

return {
	name = 'Fly',
	category = 'Movement',
	onLoad = function(_slinky, api)
		local Players = game:GetService('Players')
		local RunService = game:GetService('RunService')
		local UserInputService = game:GetService('UserInputService')

		local panel = api.uiModule('Movement', 'Fly', {
			info = 'Move',
			tab = 'Move',
			about = 'Smooth fly — CFrame nudge on RenderStepped with delta.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local enabled = false
		local speed = 48
		local conn = nil

		local function root()
			local char = Players.LocalPlayer.Character
			return char and char:FindFirstChild('HumanoidRootPart')
		end

		local function humanoid()
			local char = Players.LocalPlayer.Character
			return char and char:FindFirstChildOfClass('Humanoid')
		end

		local function stop()
			if conn then
				conn:Disconnect()
				conn = nil
			end
			local hum = humanoid()
			if hum then
				hum.PlatformStand = false
			end
		end

		local function flyStep(dt)
			local rootPart = root()
			local hum = humanoid()
			if not rootPart or not hum then
				return
			end
			hum.PlatformStand = true
			local cam = workspace.CurrentCamera
			local look = cam and cam.CFrame.LookVector or rootPart.CFrame.LookVector
			local right = cam and cam.CFrame.RightVector or rootPart.CFrame.RightVector
			local move = Vector3.zero
			if UserInputService:IsKeyDown(Enum.KeyCode.W) then
				move += look
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.S) then
				move -= look
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.A) then
				move -= right
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.D) then
				move += right
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
				move += Vector3.yAxis
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.C) then
				move -= Vector3.yAxis
			end
			if move.Magnitude > 0.01 then
				move = move.Unit * speed * dt
				rootPart.CFrame = rootPart.CFrame + move
			end
		end

		local function sync()
			stop()
			if not enabled then
				return
			end
			conn = RunService.RenderStepped:Connect(flyStep)
		end

		if type(panel.slider) == 'function' then
			panel:slider('Speed', {
				label = 'Studs/s',
				min = 16,
				max = 120,
				default = speed,
				changed = function(v)
					speed = v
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

		Players.LocalPlayer.CharacterAdded:Connect(function()
			task.defer(function()
				if enabled then
					sync()
				end
			end)
		end)
	end,
}