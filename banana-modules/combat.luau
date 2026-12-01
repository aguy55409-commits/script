--[[ Banana Client — BedWars combat insight (no remote spoofing)
Informed by dump:
  ReplicatedStorage.TS.combat.combat-constant (RAYCAST_SWORD_CHARACTER_DISTANCE, REGION_SWORD_CHARACTER_DISTANCE)
  ReplicatedStorage.TS.block.block-constants (BLOCK_SIZE = 3)
  …sword-controller (GameQueryUtil:raycast, weaponMeta.attackRange, ClientSyncEvents.SwordSwing)
  BlockEngineRemotes Client DamageBlock (block-engine remotes)
This module reads/constants + optional local range marker only — does not patch SwordController or fire swings.
]]

local BLOCK_SIZE = 3

local function tryCombatConstants()
	local ok, mod = pcall(function()
		local rs = game:GetService('ReplicatedStorage')
		local ts = rs:FindFirstChild('TS')
		if not ts then
			return nil
		end
		local cc = ts:FindFirstChild('combat')
		if not cc then
			return nil
		end
		local scriptInst = cc:FindFirstChild('combat-constant')
		if not scriptInst or not scriptInst:IsA('ModuleScript') then
			return nil
		end
		return require(scriptInst)
	end)
	if ok and type(mod) == 'table' and type(mod.CombatConstant) == 'table' then
		return mod.CombatConstant
	end
	return {
		RAYCAST_SWORD_CHARACTER_DISTANCE = 4.8 * BLOCK_SIZE,
		REGION_SWORD_CHARACTER_DISTANCE = 4.2 * BLOCK_SIZE,
	}
end

return {
	name = 'Combat',
	category = 'Combat',
	onLoad = function(_slinky, api)
		local Players = game:GetService('Players')
		local RunService = game:GetService('RunService')

		local panel = api.uiModule('Combat', 'Banana Combat', {
			info = 'BedWars combat',
			tab = 'Combat',
			about = 'Reach reference from game constants. No attack remotes wired yet.',
			toggled = function() end,
		})
		if not panel or type(panel.button) ~= 'function' then
			return
		end

		local markerOn = false
		local markerPart = nil
		local markerConn = nil
		local refReach = tryCombatConstants().RAYCAST_SWORD_CHARACTER_DISTANCE or (4.8 * BLOCK_SIZE)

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
			p.Color = Color3.fromRGB(255, 196, 64)
			p.Transparency = 0.65
			p.Size = Vector3.new(0.15, 0.15, 1)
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
			local dist = refReach
			part.Size = Vector3.new(0.12, 0.12, math.max(dist, 0.5))
			part.CFrame = CFrame.lookAt(root.Position + look * (dist * 0.5), root.Position + look * dist)
		end

		panel:button('Show game reach constants', {
			about = 'Reads ReplicatedStorage.TS.combat.combat-constant if replicated.',
			clicked = function()
				local c = tryCombatConstants()
				local ray = c.RAYCAST_SWORD_CHARACTER_DISTANCE or '?'
				local reg = c.REGION_SWORD_CHARACTER_DISTANCE or '?'
				refReach = type(ray) == 'number' and ray or refReach
				api.notify(
					api.brand,
					('Raycast reach: %.2f studs · Region: %.2f · SwordSwing via ClientSyncEvents (dump)'):format(
						tonumber(ray) or 0,
						tonumber(reg) or 0
					),
					8,
					'info'
				)
			end,
		})

		if type(panel.slider) == 'function' then
			panel:slider('Reference reach', {
				label = 'Studs',
				min = 6,
				max = 24,
				default = math.floor(refReach + 0.5),
				about = 'Visual guide only — does not change hit detection.',
				changed = function(val)
					refReach = val
				end,
				suffix = function(val)
					return val == 1 and ' stud' or ' studs'
				end,
			})
		end

		if type(panel.toggle) == 'function' then
			panel:toggle('Reach marker', {
				about = 'Neon bar along look vector for the reference distance.',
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