--[[ Banana Client — Custom walk speed (BedWars) ]]

local WALK_DEFAULT = 14
local RUN_DEFAULT = 20

return {
	name = 'Speed',
	category = 'Movement',
	onLoad = function(_slinky, api)
		local bw = api.state.bedwars
		if not bw then
			api.log('speed: bedwars lib missing')
			return
		end

		local Players = game:GetService('Players')
		local RunService = game:GetService('RunService')
		local UserInputService = game:GetService('UserInputService')
		local sprintConst = bw.sprintConstants()

		local panel = api.uiModule('Movement', 'Speed', {
			info = 'Move',
			tab = 'Move',
			about = 'Override Humanoid.WalkSpeed each frame.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local enabled = false
		local walkSpeed = RUN_DEFAULT
		local sprintMult = 1
		local useSprintMult = true
		local conn = nil

		local function humanoid()
			local char = Players.LocalPlayer.Character
			return char and char:FindFirstChildOfClass('Humanoid')
		end

		local function stop()
			if conn then
				conn:Disconnect()
				conn = nil
			end
		end

		local function apply()
			local hum = humanoid()
			if not hum or not enabled then
				return
			end
			local target = walkSpeed
			if useSprintMult then
				local sprinting = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
					or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
				if sprinting then
					target = (sprintConst.RUN_SPEED or RUN_DEFAULT) * sprintMult
				end
			end
			hum.WalkSpeed = target
		end

		local function sync()
			stop()
			if not enabled then
				return
			end
			conn = RunService.RenderStepped:Connect(function()
				apply()
			end)
		end

		if type(panel.slider) == 'function' then
			panel:slider('Walk speed', {
				label = 'Studs/s',
				min = WALK_DEFAULT,
				max = 48,
				default = RUN_DEFAULT,
				changed = function(val)
					walkSpeed = val
				end,
			})
			panel:slider('Sprint multiplier', {
				label = '×',
				min = 1,
				max = 2.5,
				default = 1,
				changed = function(val)
					sprintMult = val
				end,
			})
		end

		if type(panel.toggle) == 'function' then
			panel:toggle('Enabled', {
				toggled = function(on)
					enabled = on
					if not on then
						local hum = humanoid()
						if hum then
							hum.WalkSpeed = sprintConst.WALK_SPEED or WALK_DEFAULT
						end
						stop()
						return
					end
					sync()
				end,
			})
			panel:toggle('Sprint multiplier', {
				default = true,
				toggled = function(on)
					useSprintMult = on
				end,
			})
		end

		Players.LocalPlayer.CharacterAdded:Connect(function()
			task.defer(function()
				if enabled then
					sync()
					apply()
				end
			end)
		end)
	end,
}