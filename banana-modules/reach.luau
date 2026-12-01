--[[ Banana Client — Reach assist (BedWars) ]]

return {
	name = 'Reach',
	category = 'Combat',
	onLoad = function(_slinky, api)
		local bw = api.state.bedwars
		if not bw then
			api.log('reach: bedwars lib missing')
			return
		end

		local Players = game:GetService('Players')
		local RunService = game:GetService('RunService')
		local constants = bw.combatConstants()
		local refReach = constants.RAYCAST_SWORD_CHARACTER_DISTANCE or (4.8 * bw.BLOCK_SIZE)
		bw.settings.reachStuds = refReach

		local panel = api.uiModule('Combat', 'Reach', {
			info = 'Combat',
			tab = 'Combat',
			about = 'Extends Kill Aura target scan + optional range marker.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local markerOn = false
		local markerPart = nil
		local markerConn = nil

		local function destroyMarker()
			if markerConn then
				markerConn:Disconnect()
				markerConn = nil
			end
			if markerPart then
				pcall(function()
					markerPart:Destroy()
				end)
				markerPart = nil
			end
		end

		local function ensureMarker()
			if markerPart and markerPart.Parent then
				return markerPart
			end
			local p = Instance.new('Part')
			p.Name = 'BananaReachRef'
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Material = Enum.Material.Neon
			p.Color = Color3.fromRGB(255, 96, 96)
			p.Transparency = 0.6
			p.Parent = workspace
			markerPart = p
			return p
		end

		local function updateMarker()
			local char = Players.LocalPlayer.Character
			local root = char and char:FindFirstChild('HumanoidRootPart')
			if not root then
				return
			end
			local look = root.CFrame.LookVector
			local part = ensureMarker()
			local dist = bw.settings.reachStuds
			part.Size = Vector3.new(0.12, 0.12, math.max(dist, 0.5))
			part.CFrame = CFrame.lookAt(root.Position + look * (dist * 0.5), root.Position + look * dist)
		end

		if type(panel.slider) == 'function' then
			panel:slider('Range', {
				label = 'Studs',
				min = 6,
				max = 28,
				default = math.floor(refReach + 0.5),
				changed = function(val)
					bw.settings.reachStuds = val
				end,
			})
		end

		if type(panel.toggle) == 'function' then
			panel:toggle('Reach boost', {
				about = 'Kill Aura uses max(kill range, reach range) when on.',
				toggled = function(on)
					bw.settings.reachBoost = on
				end,
			})
			panel:toggle('Range marker', {
				toggled = function(on)
					markerOn = on
					if not on then
						destroyMarker()
						return
					end
					markerConn = RunService.RenderStepped:Connect(updateMarker)
					updateMarker()
				end,
			})
		end
	end,
}