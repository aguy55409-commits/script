--[[ Banana Client — BedWars movement (client-only Humanoid tweaks)
Informed by dump:
  ReplicatedStorage.TS.sprint.sprint-constants (WALK_SPEED 14, RUN_SPEED 20)
  Players…sprint.sprint-controller (Humanoid.WalkSpeed via setSpeed / moveSpeedMultiplier)
Does not call Knit remotes or SprintController — reapplies WalkSpeed/JumpPower each frame while enabled.
]]

local WALK_DEFAULT = 14
local RUN_DEFAULT = 20

return {
	name = 'Movement',
	category = 'Movement',
	onLoad = function(_slinky, api)
		local Players = game:GetService('Players')
		local RunService = game:GetService('RunService')

		local panel = api.uiModule('Movement', 'Banana Movement', {
			info = 'BedWars movement',
			tab = 'Movement',
			about = 'Client Humanoid speed/jump. Game SprintController may fight custom walk speed — values reapply every frame.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local speedOn = false
		local walkSpeed = RUN_DEFAULT
		local jumpOn = false
		local jumpPower = 50
		local heartbeatConn = nil

		local function humanoid()
			local char = Players.LocalPlayer.Character
			return char and char:FindFirstChildOfClass('Humanoid')
		end

		local function stopLoop()
			if heartbeatConn then
				heartbeatConn:Disconnect()
				heartbeatConn = nil
			end
		end

		local function applyMovement()
			local hum = humanoid()
			if not hum then
				return
			end
			if speedOn then
				hum.WalkSpeed = walkSpeed
			end
			if jumpOn then
				hum.JumpPower = jumpPower
			end
		end

		local function syncLoop()
			stopLoop()
			if not speedOn and not jumpOn then
				return
			end
			heartbeatConn = RunService.Heartbeat:Connect(applyMovement)
		end

		if type(panel.slider) == 'function' then
			panel:slider('Walk speed', {
				label = 'Studs/s',
				min = WALK_DEFAULT,
				max = 48,
				default = RUN_DEFAULT,
				about = ('Game defaults: walk %d, sprint %d (sprint-constants.luau)'):format(WALK_DEFAULT, RUN_DEFAULT),
				changed = function(val)
					walkSpeed = val
					if speedOn then
						applyMovement()
					end
				end,
				suffix = function(val)
					return val == 1 and ' stud/s' or ' studs/s'
				end,
			})
			panel:slider('Jump power', {
				label = 'Power',
				min = 50,
				max = 120,
				default = 50,
				changed = function(val)
					jumpPower = val
					if jumpOn then
						applyMovement()
					end
				end,
			})
		end

		if type(panel.toggle) == 'function' then
			panel:toggle('Custom walk speed', {
				about = 'Overrides Humanoid.WalkSpeed locally each frame (does not fire Sprint remotes).',
				toggled = function(on)
					speedOn = on
					if not on then
						local hum = humanoid()
						if hum then
							hum.WalkSpeed = WALK_DEFAULT
						end
					end
					syncLoop()
				end,
			})
			panel:toggle('Jump boost', {
				about = 'Raises JumpPower while enabled.',
				toggled = function(on)
					jumpOn = on
					if not on then
						local hum = humanoid()
						if hum and hum.UseJumpPower then
							hum.JumpPower = 50
						end
					end
					syncLoop()
				end,
			})
		end

		Players.LocalPlayer.CharacterAdded:Connect(function()
			task.defer(function()
				if speedOn or jumpOn then
					syncLoop()
					applyMovement()
				end
			end)
		end)
	end,
}