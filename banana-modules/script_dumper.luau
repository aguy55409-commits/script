--[[ Banana Client module — game script dumper + progress bar ]]

local DUMP_ROOT = 'banana/dumps'

return {
	name = 'Script Dumper',
	category = 'Utility',
	onLoad = function(slinky, api)
		local envFn, log, notify = api.envFn, api.log, api.notify
		local brand, version = api.brand, api.version

		local function fsReady()
			return envFn('writefile') ~= nil
		end

		local function folderExists(path)
			local isfolderFn = envFn('isfolder')
			if type(isfolderFn) ~= 'function' then return false end
			local ok, yes = pcall(isfolderFn, path)
			return ok and yes == true
		end

		local function ensureFolderRecursive(path)
			return api.ensureFolder(path)
		end

		local function ensureDumpTree(placeId, runBase)
			if not fsReady() then return false, 'writefile missing' end
			for _, path in { 'banana', 'banana/dumps', DUMP_ROOT .. '/' .. tostring(placeId), runBase } do
				local ok, err = ensureFolderRecursive(path)
				if not ok then
					log('makefolder failed: ' .. path .. ' (' .. tostring(err) .. ')')
					return false, err
				end
			end
			return true
		end

		local function badName(name)
			local s = tostring(name or 'unnamed'):gsub('[<>:\"/\\|%?%*]', '_'):gsub('%s+', '_')
			if s == '' or s == '.' or s == '..' then s = 'unnamed' end
			if #s > 96 then s = s:sub(1, 96) end
			return s
		end

		local function classify(inst)
			if not inst then return nil end
			local cc = inst.ClassName
			if cc == 'Script' or cc == 'LocalScript' or cc == 'ModuleScript' then return cc end
			return nil
		end

		local function pickDecompiler()
			return envFn('decompile', 'Decompile')
		end

		local function pickBytecode()
			return envFn('getscriptbytecode', 'GetScriptBytecode')
		end

		local function pickGetScripts()
			return envFn('getscripts', 'GetScripts')
		end

		local function pickNilInstances()
			return envFn('getnilinstances', 'GetNilInstances')
		end

		local function serviceRoots()
			local list = {}
			local function add(label, getter)
				local ok, inst = pcall(getter)
				if ok and inst then table.insert(list, { label = label, inst = inst }) end
			end
			add('ReplicatedStorage', function() return game:GetService('ReplicatedStorage') end)
			add('ReplicatedFirst', function() return game:GetService('ReplicatedFirst') end)
			add('ServerScriptService', function() return game:GetService('ServerScriptService') end)
			add('ServerStorage', function() return game:GetService('ServerStorage') end)
			add('StarterGui', function() return game:GetService('StarterGui') end)
			add('StarterPlayer', function() return game:GetService('StarterPlayer') end)
			add('Workspace', function() return workspace end)
			add('Lighting', function() return game:GetService('Lighting') end)
			return list
		end

		local function readSource(inst, decompile, getbc)
			local ok, src = pcall(function() return inst.Source end)
			if ok and type(src) == 'string' and src ~= '' then return src, 'source' end
			if type(getbc) == 'function' then
				local bok, bc = pcall(getbc, inst)
				if bok and type(bc) == 'string' and bc ~= '' and type(decompile) == 'function' then
					local dok, out = pcall(decompile, bc)
					if dok and type(out) == 'string' and out ~= '' then return out, 'decompiled' end
					return nil, 'decompile_failed:' .. tostring(out)
				end
				if bok and type(bc) == 'string' and bc ~= '' then return nil, 'bytecode_only' end
			end
			return nil, 'no_source'
		end

		local function ensurePathDirs(base, relDir)
			if not fsReady() or relDir == '' then return end
			local makefolderFn = envFn('makefolder', 'createfolder')
			local dir = base
			for part in string.gmatch(relDir, '[^/]+') do
				dir = dir .. '/' .. part
				if not folderExists(dir) then
					if type(makefolderFn) == 'function' then
						pcall(makefolderFn, dir)
					else
						ensureFolderRecursive(dir)
					end
				end
			end
		end

		local function writeDump(base, relPath, body, meta)
			local writefileFn = envFn('writefile')
			if type(writefileFn) ~= 'function' then return false, 'writefile missing' end
			local dirPart = relPath:match('^(.+)/[^/]+$') or ''
			ensurePathDirs(base, dirPart)
			local path = base .. '/' .. relPath .. '.luau'
			local header = ('-- %s\n-- class: %s\n-- path: %s\n-- capture: %s\n\n'):format(
				os.date('%Y-%m-%d %H:%M:%S'),
				meta.class or '?',
				meta.full or '?',
				meta.mode or '?'
			)
			if type(body) == 'string' and body ~= '' then
				local wok, werr = pcall(writefileFn, path, header .. body)
				if not wok then return false, 'writefile: ' .. tostring(werr) end
				return true, path
			end
			local metaPath = path .. '.meta.txt'
			local wok, werr = pcall(writefileFn, metaPath, header .. 'status=' .. tostring(meta.mode))
			if not wok then return false, 'writefile: ' .. tostring(werr) end
			return false, metaPath
		end

		local function scriptKey(inst)
			local key = ''
			pcall(function() key = inst:GetFullName() end)
			return key ~= '' and key or tostring(inst)
		end

		local function prescanScriptTotal()
			local seen, total = {}, 0
			local function bump(inst)
				if not classify(inst) then return end
				local key = scriptKey(inst)
				if seen[key] then return end
				seen[key] = true
				total += 1
			end
			for _, entry in serviceRoots() do
				if entry.inst then
					pcall(function()
						for _, child in entry.inst:GetDescendants() do bump(child) end
					end)
				end
			end
			local getscripts = pickGetScripts()
			if getscripts then
				local gok, scripts = pcall(getscripts)
				if gok and type(scripts) == 'table' then
					for _, inst in scripts do bump(inst) end
				end
			end
			local getnil = pickNilInstances()
			if getnil then
				local nok, nilList = pcall(getnil)
				if nok and type(nilList) == 'table' then
					for _, inst in nilList do bump(inst) end
				end
			end
			return total
		end

		local function parentOverlayGui(gui)
			local gethuiFn = envFn('gethui')
			if type(gethuiFn) == 'function' then
				local ok = pcall(function() gui.Parent = gethuiFn() end)
				if ok and gui.Parent then return end
			end
			pcall(function() gui.Parent = game:GetService('CoreGui') end)
		end

		local function createDumpProgressBar()
			local accent = Color3.fromRGB(141, 237, 51)
			local track = Color3.fromRGB(38, 38, 38)
			local gui = Instance.new('ScreenGui')
			gui.Name = 'BananaDumpProgress'
			gui.ResetOnSpawn = false
			gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			gui.DisplayOrder = 950
			parentOverlayGui(gui)

			local pad = Instance.new('UIPadding')
			pad.PaddingBottom = UDim.new(0, 28)
			pad.Parent = gui

			local wrap = Instance.new('Frame')
			wrap.AnchorPoint = Vector2.new(0.5, 1)
			wrap.Position = UDim2.new(0.5, 0, 1, 0)
			wrap.Size = UDim2.fromOffset(360, 58)
			wrap.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
			wrap.BorderSizePixel = 0
			wrap.Parent = gui
			local corner = Instance.new('UICorner')
			corner.CornerRadius = UDim.new(0, 8)
			corner.Parent = wrap
			local stroke = Instance.new('UIStroke')
			stroke.Color = Color3.fromRGB(55, 55, 55)
			stroke.Thickness = 1
			stroke.Parent = wrap

			local title = Instance.new('TextLabel')
			title.BackgroundTransparency = 1
			title.Position = UDim2.fromOffset(12, 8)
			title.Size = UDim2.new(1, -24, 0, 18)
			title.Font = Enum.Font.GothamMedium
			title.TextSize = 14
			title.TextXAlignment = Enum.TextXAlignment.Left
			title.TextColor3 = Color3.fromRGB(223, 223, 223)
			title.Text = 'Dumping scripts…'
			title.Parent = wrap

			local pctLabel = Instance.new('TextLabel')
			pctLabel.BackgroundTransparency = 1
			pctLabel.Position = UDim2.new(1, -52, 0, 8)
			pctLabel.Size = UDim2.fromOffset(40, 18)
			pctLabel.Font = Enum.Font.GothamMedium
			pctLabel.TextSize = 14
			pctLabel.TextXAlignment = Enum.TextXAlignment.Right
			pctLabel.TextColor3 = accent
			pctLabel.Text = '0%'
			pctLabel.Parent = wrap

			local barBack = Instance.new('Frame')
			barBack.Position = UDim2.fromOffset(12, 34)
			barBack.Size = UDim2.new(1, -24, 0, 8)
			barBack.BackgroundColor3 = track
			barBack.BorderSizePixel = 0
			barBack.Parent = wrap
			local barCorner = Instance.new('UICorner')
			barCorner.CornerRadius = UDim.new(0, 4)
			barCorner.Parent = barBack

			local barFill = Instance.new('Frame')
			barFill.Size = UDim2.new(0, 0, 1, 0)
			barFill.BackgroundColor3 = accent
			barFill.BorderSizePixel = 0
			barFill.Parent = barBack
			local fillCorner = Instance.new('UICorner')
			fillCorner.CornerRadius = UDim.new(0, 4)
			fillCorner.Parent = barFill

			local lastPct = -1
			return {
				set = function(done, total, detail)
					local frac = total > 0 and math.clamp(done / total, 0, 1) or 0
					local pct = math.floor(frac * 100 + 0.5)
					if pct == lastPct and detail == nil then return end
					lastPct = pct
					barFill.Size = UDim2.new(frac, 0, 1, 0)
					pctLabel.Text = tostring(pct) .. '%'
					if type(detail) == 'string' and detail ~= '' then
						local short = detail
						if #short > 42 then short = short:sub(1, 39) .. '…' end
						title.Text = 'Dumping — ' .. short
					end
				end,
				destroy = function()
					pcall(function() gui:Destroy() end)
				end,
			}
		end

		local function relPathFor(inst, rootLabel)
			local full = ''
			pcall(function() full = inst:GetFullName() end)
			if full == '' then return rootLabel .. '/unnamed' end
			full = full:gsub('^Game%.', ''):gsub('%.', '/')
			return badName(full)
		end

		local function recordScript(inst, base, stats, seen, decompile, getbc, bucket, onProgress, progressTotal)
			local kind = classify(inst)
			if not kind then return end
			local key = scriptKey(inst)
			if seen[key] then return end
			seen[key] = true
			stats.total += 1
			local src, mode = readSource(inst, decompile, getbc)
			local rel = (bucket and bucket ~= '' and (badName(bucket) .. '/') or '') .. relPathFor(inst, 'scripts')
			local ok, outPath = writeDump(base, rel, src, { class = kind, full = key, mode = mode })
			if ok then
				stats.saved += 1
			else
				stats.skipped += 1
				if stats.writeErrors < 3 then
					stats.writeErrors += 1
					log('write skip ' .. tostring(outPath))
				end
			end
			if type(onProgress) == 'function' then
				local short = key:match('[^%.]+$') or key
				pcall(onProgress, stats.total, progressTotal, short)
			end
		end

		local function dumpDescendants(root, rootName, base, stats, seen, decompile, getbc, onProgress, progressTotal)
			if not root then return 0 end
			local count = 0
			local ok, err = pcall(function()
				for _, child in root:GetDescendants() do
					if classify(child) then
						count += 1
						recordScript(child, base, stats, seen, decompile, getbc, rootName, onProgress, progressTotal)
					end
				end
			end)
			if not ok then log('GetDescendants failed for ' .. tostring(rootName) .. ': ' .. tostring(err)) end
			return count
		end

		local function dumpGameScripts(onProgress)
			notify(brand, 'Scanning scripts… (v' .. version .. ')', 3, 'info')
			local progressTotal = prescanScriptTotal()
			if type(onProgress) == 'function' then
				pcall(onProgress, 0, math.max(progressTotal, 1), 'scan complete')
			end
			if progressTotal > 0 then
				notify(brand, ('Dumping %d scripts…'):format(progressTotal), 3, 'info')
			end
			local placeId = game.PlaceId
			local stamp = os.date('!%Y%m%dT%H%M%SZ')
			local base = ('%s/%s/run_%s'):format(DUMP_ROOT, tostring(placeId), stamp)

			if not fsReady() then
				notify(brand, 'Executor missing: writefile', 10, 'alert')
				return nil
			end
			local treeOk, treeErr = ensureDumpTree(placeId, base)
			if not treeOk then
				notify(brand, 'Could not create dump folder: ' .. tostring(treeErr or 'dump folder'), 10, 'alert')
				return nil
			end

			local decompile, getbc = pickDecompiler(), pickBytecode()
			local stats = { total = 0, saved = 0, skipped = 0, writeErrors = 0, roots = {} }
			local seen = {}
			local bumpTotal = math.max(progressTotal, 1)

			for _, entry in serviceRoots() do
				local n = dumpDescendants(
					entry.inst,
					entry.label,
					base .. '/' .. badName(entry.label),
					stats,
					seen,
					decompile,
					getbc,
					onProgress,
					bumpTotal
				)
				stats.roots[entry.label] = n
				if entry.label == 'ServerScriptService' and n == 0 then
					log('ServerScriptService has 0 client-visible scripts (often not replicated on client)')
				end
			end

			local getscripts = pickGetScripts()
			if getscripts then
				local gok, scripts = pcall(getscripts)
				if gok and type(scripts) == 'table' then
					local extra = 0
					for _, inst in scripts do
						if classify(inst) then
							extra += 1
							recordScript(inst, base .. '/getscripts', stats, seen, decompile, getbc, 'getscripts', onProgress, bumpTotal)
						end
					end
					stats.roots.getscripts = extra
				end
			end

			local getnil = pickNilInstances()
			if getnil then
				local nok, nilList = pcall(getnil)
				if nok and type(nilList) == 'table' then
					local nilCount = 0
					for _, inst in nilList do
						if classify(inst) then
							nilCount += 1
							recordScript(
								inst,
								base .. '/nilinstances',
								stats,
								seen,
								decompile,
								getbc,
								'nilinstances',
								onProgress,
								bumpTotal
							)
						end
					end
					stats.roots.nilinstances = nilCount
				end
			end

			local rootBits = {}
			for name, n in pairs(stats.roots) do table.insert(rootBits, name .. '=' .. tostring(n)) end
			table.sort(rootBits)
			log(('dump place=%s saved=%d skipped=%d total=%d roots {%s} -> %s'):format(
				placeId, stats.saved, stats.skipped, stats.total, table.concat(rootBits, ', '), base))

			if type(onProgress) == 'function' then
				pcall(onProgress, stats.total, bumpTotal, 'done')
			end

			if stats.total == 0 then
				notify(brand, 'No scripts found client-side. SSS may be empty; try in-game after assets load.', 12, 'alert')
			else
				local rel = ('banana/dumps/%s/%s'):format(placeId, base:match('/[^/]+$') or '')
				notify(
					brand,
					('Saved %d / %d scripts → %s'):format(stats.saved, stats.total, rel),
					12,
					stats.saved > 0 and 'success' or 'warning'
				)
			end
			api.state.lastDump = base
			return base, stats
		end

		local function formatDumpError(err)
			local s = tostring(err)
			if s:find('attempt to call a nil value', 1, true) then
				return 'Executor call failed (nil function) — check Potassium file APIs'
			end
			return s
		end

		local panel = api.uiModule('Utility', 'Banana Tools', {
			info = 'Script dumper',
			tab = 'Utility',
			about = 'Dumps client-visible scripts into banana/dumps/<PlaceId>/',
			toggled = function() end,
		})
		if not panel or type(panel.button) ~= 'function' then
			log('Script Dumper: Banana Tools panel failed')
			return
		end
		panel:button('Dump game scripts', {
			about = 'ReplicatedStorage, Workspace, StarterGui/Player, ServerScriptService (if replicated), nil instances',
			clicked = function()
				task.spawn(function()
					local bar = createDumpProgressBar()
					bar:set(0, 1, 'starting')
					local ok, err = pcall(function()
						dumpGameScripts(function(done, total, detail)
							bar:set(done, total, detail)
						end)
					end)
					bar:destroy()
					if not ok then
						local detail = formatDumpError(err)
						log('dump error: ' .. detail)
						notify(brand, 'Dump failed: ' .. detail, 12, 'alert')
					end
				end)
			end,
		})
		pcall(function()
			if type(slinky.updateOverlay) == 'function' then
				slinky:updateOverlay(true)
			end
		end)
	end,
}