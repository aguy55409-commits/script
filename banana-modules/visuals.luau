--[[ Banana Client — Visual Pack + ESP (BedWars) ]]

return {
	name = 'Visual Pack',
	category = 'Render',
	onLoad = function(_slinky, api)
		local bw = api.state.bedwars
		local Players = game:GetService('Players')
		local Lighting = game:GetService('Lighting')
		local RunService = game:GetService('RunService')

		local panel = api.uiModule('Render', 'Visual Pack', {
			info = 'Visuals',
			tab = 'Visual',
			about = 'Lighting polish + optional entity ESP boxes.',
			toggled = function() end,
		})
		if not panel then
			return
		end

		local packOn = false
		local espOn = false
		local espConn = nil
		local highlights = {}
		local savedLighting = {
			Brightness = Lighting.Brightness,
			Ambient = Lighting.Ambient,
			OutdoorAmbient = Lighting.OutdoorAmbient,
			ClockTime = Lighting.ClockTime,
			EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
			EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
		}

		local function clearEsp()
			for _, h in highlights do
				pcall(function()
					h:Destroy()
				end)
			end
			table.clear(highlights)
		end

		local function applyPack(on)
			if on then
				Lighting.Brightness = 2.2
				Lighting.Ambient = Color3.fromRGB(140, 145, 165)
				Lighting.OutdoorAmbient = Color3.fromRGB(128, 128, 140)
				Lighting.ClockTime = 14
				Lighting.EnvironmentDiffuseScale = 0.6
				Lighting.EnvironmentSpecularScale = 0.8
			else
				for k, v in savedLighting do
					Lighting[k] = v
				end
			end
		end

		local function refreshEsp()
			clearEsp()
			if not espOn or not bw then
				return
			end
			local targets = bw.getTargets(128)
			for _, t in ipairs(targets) do
				local inst = t.instance
				if inst and inst.Parent then
					local hl = Instance.new('Highlight')
					hl.Name = 'BananaESP'
					hl.Adornee = inst
					hl.FillColor = Color3.fromRGB(255, 72, 72)
					hl.FillTransparency = 0.65
					hl.OutlineColor = Color3.fromRGB(255, 200, 80)
					hl.OutlineTransparency = 0.2
					hl.Parent = inst
					table.insert(highlights, hl)
				end
			end
		end

		local function syncEsp()
			if espConn then
				espConn:Disconnect()
				espConn = nil
			end
			if not espOn then
				clearEsp()
				return
			end
			espConn = RunService.Heartbeat:Connect(function()
				refreshEsp()
			end)
			refreshEsp()
		end

		if type(panel.toggle) == 'function' then
			panel:toggle('Visual pack', {
				about = 'Brighter ambient & midday lighting.',
				toggled = function(on)
					packOn = on
					applyPack(on)
				end,
			})
			panel:toggle('Entity ESP', {
				about = 'Highlight attackable entities (Combat tab lib).',
				toggled = function(on)
					espOn = on
					syncEsp()
				end,
			})
		end

		if type(panel.button) == 'function' then
			panel:button('Reset lighting', {
				clicked = function()
					packOn = false
					applyPack(false)
					api.safeNotify(api.brand, 'Lighting reset', 2, 'info')
				end,
			})
		end

		Players.LocalPlayer.CharacterAdded:Connect(function()
			task.defer(function()
				if espOn then
					refreshEsp()
				end
			end)
		end)
	end,
}