--[[ Banana Client — guilibrary UI shell + script dumper (Potassium / readfile + writefile)
No upstream main.lua, Luarmor, or key gate — local guilibrary.lua + assets/ only.

Inject:
  loadstring(game:HttpGet('https://raw.githubusercontent.com/aguy55409-commits/script/main/banana-piston-bootstrap.luau', true))()

Alias file: banana-bootstrap.luau (loads this script from workspace).

Potassium: execute from workspace/script/ or workspace root.

Requires: pistonware/guilibrary.lua + pistonware/assets/ (folder name is legacy path only).
Dumps: pistonware/dumps/<PlaceId>/run_<utc>/...
]]

local GUI_PATH = 'pistonware/guilibrary.lua'
local DUMP_ROOT = 'pistonware/dumps'
local BRAND_TAG = 'BANANA'
local BRAND_NOTIFY = 'Banana Client'
local PROFILE_NAME = 'banana'
local BANANA_BOOTSTRAP_VERSION = 'banana-2.0.0'

local BLOCKED_URL_FRAGMENTS = {
	'luarmor',
	'luaarmor',
	'sdkapi-public',
	'themagicpiston/pistonware',
	'gitlab.com/pistonware',
	'ads.luarmor.net',
	'api.github.com/repos/themagicpiston',
	'pistonwarekey',
	'pistonware_release',
}

local function log(msg)
	warn('[banana] ' .. tostring(msg))
end

local function isBlockedUpstreamUrl(url)
	local u = tostring(url or ''):lower()
	for _, frag in BLOCKED_URL_FRAGMENTS do
		if u:find(frag, 1, true) then
			return true
		end
	end
	return false
end

local function installBananaSharedFlags()
	rawset(shared, 'BananaClient', true)
	rawset(shared, 'PistonwareDeveloper', true)
	rawset(shared, 'PistonwareDevSkipKey', true)
	rawset(shared, 'PistonwareBootFailed', true)
	for _, key in ipairs({
		'PistonwareAuthenticated',
		'PistonwareKey',
		'PistonwareKeyExpire',
		'PistonwareKeyPrompt',
		'PistonwareLoaderBoot',
		'PistonwareRelease',
		'PistonwareSyncResult',
	}) do
		rawset(shared, key, nil)
	end
end

local function installNetworkGuards()
	local function httpGet(url, nocache)
		if isBlockedUpstreamUrl(url) then
			log('blocked HttpGet: ' .. tostring(url):sub(1, 96))
			return ''
		end
		return game:HttpGet(url, nocache == true)
	end

	shared.PistonwareDevHttpGet = function(url, nocache)
		return httpGet(url, nocache)
	end
	shared.PistonwareDevProtectedHttpGet = shared.PistonwareDevHttpGet

	shared.PistonwareDevRequest = function(options)
		local url = type(options) == 'table' and options.Url or ''
		if isBlockedUpstreamUrl(url) then
			log('blocked request: ' .. tostring(url):sub(1, 96))
			return { StatusCode = 403, Body = '{"message":"blocked by Banana Client"}', Success = false }
		end
		local req = envFn('request') or envFn('http_request')
		if type(req) ~= 'function' then
			local gok, g = pcall(getgenv)
			if gok and type(g) == 'table' and type(g.request) == 'function' then
				req = g.request
			end
		end
		if type(req) == 'function' then
			local ok, res = pcall(req, options)
			if ok then return res end
		end
		return { StatusCode = 0, Body = '', Success = false }
	end

	shared.PistonwareDevLoadSource = function(relPath)
		local path = tostring(relPath or ''):gsub('^pistonware/', 'pistonware/')
		if path:sub(1, 11) ~= 'pistonware/' then
			path = 'pistonware/' .. path
		end
		local isfileFn, readfileFn = envFn('isfile'), envFn('readfile')
		if type(isfileFn) == 'function' and type(readfileFn) == 'function' and isfileFn(path) then
			return readfileFn(path)
		end
		return nil
	end
end

local function installWriteGuards()
	local writeFn = envFn('writefile')
	if type(writeFn) ~= 'function' then
		return
	end

	local function shouldBlockWrite(path)
		local p = tostring(path):gsub('\\', '/'):lower()
		if p:find('pistonwarekey', 1, true) or p:find('pistonware_release', 1, true) then
			return true
		end
		if p:find('pistonware/profiles/', 1, true) then
			return true
		end
		if p:find('pistonware/errors/', 1, true) then
			return true
		end
		if p:find('pistonware/exports/', 1, true) then
			return true
		end
		if p:find('pistonware_loader', 1, true) then
			return true
		end
		return false
	end

	local function guardedWrite(path, content)
		if shouldBlockWrite(path) then
			log('blocked writefile: ' .. tostring(path))
			return
		end
		return writeFn(path, content)
	end

	pcall(function()
		_G.writefile = guardedWrite
	end)
	pcall(function()
		local gok, g = pcall(getgenv)
		if gok and type(g) == 'table' then
			rawset(g, 'writefile', guardedWrite)
		end
	end)
end

local function compile()
	for _, fn in ipairs({ loadstring, load }) do
		if type(fn) == 'function' then return fn end
	end
	local genv = (pcall(getgenv) and getgenv()) or nil
	if type(genv) == 'table' and type(genv.loadstring) == 'function' then
		return genv.loadstring
	end
	return nil
end

local function envFn(...)
	for _, name in ipairs({ ... }) do
		local fn = rawget and rawget(_G, name) or _G[name]
		if type(fn) == 'function' then return fn, name end
		local gok, g = pcall(getgenv)
		if gok and type(g) == 'table' then
			fn = rawget(g, name)
			if type(fn) == 'function' then return fn, name end
		end
	end
	return nil
end

local function fsMissingList()
	local missing = {}
	if not envFn('writefile') then table.insert(missing, 'writefile') end
	if not envFn('isfolder') then table.insert(missing, 'isfolder') end
	if not envFn('makefolder', 'createfolder') then table.insert(missing, 'makefolder') end
	return missing
end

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
	local writeFn = envFn('writefile')
	if type(writeFn) ~= 'function' then return false, 'writefile missing' end
	path = tostring(path):gsub('\\', '/'):gsub('/+$', '')
	if path == '' then return false, 'empty path' end
	if folderExists(path) then return true end
	local parent = path:match('^(.*)/[^/]+$')
	if parent and parent ~= '' and not folderExists(parent) then
		local pok, perror = ensureFolderRecursive(parent)
		if not pok then return false, perror end
	end
	local makefolderFn = envFn('makefolder', 'createfolder')
	if type(makefolderFn) == 'function' then
		local ok, err = pcall(makefolderFn, path)
		if ok and (folderExists(path) or not envFn('isfolder')) then return true end
		if not ok then return false, 'makefolder: ' .. tostring(err) end
		return false, 'makefolder failed: ' .. path
	end
	-- Potassium / some executors create parents on first writefile
	local probe = path .. '/.banana_dir_probe'
	local pok, perr = pcall(writeFn, probe, '')
	if pok then return true end
	if not envFn('isfolder') then return true end
	return false, 'makefolder missing'
end

local function ensureDumpTree(placeId, runBase)
	if not fsReady() then return false, 'writefile missing' end
	for _, path in { 'pistonware', 'pistonware/dumps', DUMP_ROOT .. '/' .. tostring(placeId), runBase } do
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
		if ok and inst then
			table.insert(list, { label = label, inst = inst })
		end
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
	if ok and type(src) == 'string' and src ~= '' then
		return src, 'source'
	end
	if type(getbc) == 'function' then
		local bok, bc = pcall(getbc, inst)
		if bok and type(bc) == 'string' and bc ~= '' and type(decompile) == 'function' then
			local dok, out = pcall(decompile, bc)
			if dok and type(out) == 'string' and out ~= '' then
				return out, 'decompiled'
			end
			return nil, 'decompile_failed:' .. tostring(out)
		end
		if bok and type(bc) == 'string' and bc ~= '' then
			return nil, 'bytecode_only'
		end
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
	local seen = {}
	local total = 0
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
				for _, child in entry.inst:GetDescendants() do
					bump(child)
				end
			end)
		end
	end
	local getscripts = pickGetScripts()
	if getscripts then
		local gok, scripts = pcall(getscripts)
		if gok and type(scripts) == 'table' then
			for _, inst in scripts do
				bump(inst)
			end
		end
	end
	local getnil = pickNilInstances()
	if getnil then
		local nok, nilList = pcall(getnil)
		if nok and type(nilList) == 'table' then
			for _, inst in nilList do
				bump(inst)
			end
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
	local ok, outPath = writeDump(base, rel, src, {
		class = kind,
		full = key,
		mode = mode,
	})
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
	if not ok then
		log('GetDescendants failed for ' .. tostring(rootName) .. ': ' .. tostring(err))
	end
	return count
end

local function applyBranding(slinky)
	if type(slinky) ~= 'table' or type(slinky.notify) ~= 'function' then return end
	local rawNotify = slinky.notify
	function slinky:notify(title, text, duration, ntype)
		local plain = tostring(title or '')
		local body = tostring(text or '')
		if plain:find('Pistonware', 1, true) or plain:lower() == 'slinky' then
			plain = BRAND_NOTIFY
		end
		if plain:find('<', 1, true) or #plain > 18 then
			body = plain .. (body ~= '' and ('  ' .. body) or '')
		elseif plain ~= '' and plain ~= BRAND_TAG and plain ~= BRAND_NOTIFY then
			body = plain .. (body ~= '' and (' — ' .. body) or '')
		end
		return rawNotify(self, BRAND_TAG, body, duration, ntype)
	end

	local function patchWatermark(root)
		if not root then return false end
		local touched = false
		for _, d in root:GetDescendants() do
			if d:IsA('TextLabel') or d:IsA('TextButton') then
				local t = d.Text
				if t == 'PISTONWARE' or t == 'Pistonware' then
					d.Text = BRAND_TAG
					touched = true
				end
			end
			if (d.Name == 'Logo' or d.Name == 'pistonround' or d.Name == 'pistonsquare') and d:IsA('ImageLabel') then
				d.Visible = false
				touched = true
			end
		end
		return touched
	end

	task.spawn(function()
		for _ = 1, 160 do
			local gui = slinky.gui
			if gui and patchWatermark(gui) then break end
			if slinky.holder and patchWatermark(slinky.holder) then break end
			task.wait(0.25)
		end
	end)

	local rawUpdate = slinky.updateOverlay
	if type(rawUpdate) == 'function' then
		function slinky:updateOverlay(...)
			local ret = rawUpdate(self, ...)
			if self.gui then patchWatermark(self.gui) end
			return ret
		end
	end
end

local function slinkyNotify(slinky, title, text, duration, ntype)
	if type(slinky) ~= 'table' or type(slinky.notify) ~= 'function' then
		log((title or BRAND_NOTIFY) .. ': ' .. tostring(text))
		return
	end
	pcall(function()
		slinky:notify(title, text, duration, ntype)
	end)
end

local function dumpGameScripts(notify, onProgress)
	if notify then
		notify(BRAND_NOTIFY, 'Scanning scripts… (v' .. BANANA_BOOTSTRAP_VERSION .. ')', 3, 'info')
	end
	local progressTotal = prescanScriptTotal()
	if type(onProgress) == 'function' then
		pcall(onProgress, 0, math.max(progressTotal, 1), 'scan complete')
	end
	if notify and progressTotal > 0 then
		notify(BRAND_NOTIFY, ('Dumping %d scripts…'):format(progressTotal), 3, 'info')
	end
	local placeId = game.PlaceId
	local stamp = os.date('!%Y%m%dT%H%M%SZ')
	local base = ('%s/%s/run_%s'):format(DUMP_ROOT, tostring(placeId), stamp)

	if not fsReady() then
		if notify then notify(BRAND_NOTIFY, 'Executor missing: writefile', 10, 'alert') end
		return nil
	end
	local treeOk, treeErr = ensureDumpTree(placeId, base)
	if not treeOk then
		local msg = type(treeErr) == 'string' and treeErr or 'dump folder'
		if notify then
			notify(BRAND_NOTIFY, 'Could not create dump folder: ' .. tostring(msg), 10, 'alert')
		end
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
					recordScript(
						inst,
						base .. '/getscripts',
						stats,
						seen,
						decompile,
						getbc,
						'getscripts',
						onProgress,
						bumpTotal
					)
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
	for name, n in pairs(stats.roots) do
		table.insert(rootBits, name .. '=' .. tostring(n))
	end
	table.sort(rootBits)
	log(('dump place=%s saved=%d skipped=%d total=%d roots {%s} -> %s'):format(
		placeId, stats.saved, stats.skipped, stats.total, table.concat(rootBits, ', '), base))

	if type(onProgress) == 'function' then
		pcall(onProgress, stats.total, bumpTotal, 'done')
	end

	if stats.total == 0 then
		if notify then
			notify(
				BRAND_NOTIFY,
				'No scripts found client-side. SSS may be empty; try in-game after assets load.',
				12,
				'alert'
			)
		end
	else
		if notify then
			local rel = ('pistonware/dumps/%s/%s'):format(placeId, base:match('/[^/]+$') or '')
			notify(
				BRAND_NOTIFY,
				('Saved %d / %d scripts → %s'):format(stats.saved, stats.total, rel),
				12,
				stats.saved > 0 and 'success' or 'warning'
			)
		end
	end
	return base, stats
end

local function formatDumpError(err)
	local s = tostring(err)
	local missing = fsMissingList()
	for _, name in ipairs(missing) do
		if name == 'writefile' or name == 'isfolder' then
			return 'Executor missing: ' .. table.concat(missing, ', ')
		end
	end
	if s:find('attempt to call a nil value', 1, true) then
		return 'Executor call failed (nil function) — check Potassium file APIs'
	end
	return s
end

local function registerDumperUi(slinky)
	local utility = slinky.categories and slinky.categories.Utility
	if not (utility and type(utility.module) == 'function') then
		log('Utility category unavailable — dumper not registered')
		return false
	end
	local mod = utility:module('Banana Tools', {
		info = 'Script dumper',
		tab = 'Utility',
		about = 'Dumps client-visible scripts into workspace dumps folder (pistonware/dumps/<PlaceId>/)',
		toggled = function() end,
	})
	if not (mod and type(mod.button) == 'function') then
		log('Banana Tools module failed')
		return false
	end
	mod:button('Dump game scripts', {
		about = 'ReplicatedStorage, Workspace, StarterGui/Player, ServerScriptService (if replicated), nil instances',
		clicked = function()
			task.spawn(function()
				local bar = createDumpProgressBar()
				bar:set(0, 1, 'starting')
				local ok, err = pcall(function()
					dumpGameScripts(function(title, text, duration, ntype)
						slinkyNotify(slinky, title, text, duration, ntype)
					end, function(done, total, detail)
						bar:set(done, total, detail)
					end)
				end)
				bar:destroy()
				if not ok then
					local detail = formatDumpError(err)
					log('dump error: ' .. detail)
					slinkyNotify(slinky, BRAND_NOTIFY, 'Dump failed: ' .. detail, 12, 'alert')
				end
			end)
		end,
	})
	pcall(function()
		if type(slinky.updateOverlay) == 'function' then
			slinky:updateOverlay(true)
		end
	end)
	return true
end

local function bootUi()
	installBananaSharedFlags()
	installNetworkGuards()
	installWriteGuards()

	local isfileFn = envFn('isfile')
	local readfileFn = envFn('readfile')
	if type(isfileFn) ~= 'function' or type(readfileFn) ~= 'function' then
		local missing = {}
		if not isfileFn then table.insert(missing, 'isfile') end
		if not readfileFn then table.insert(missing, 'readfile') end
		error('Executor missing: ' .. table.concat(missing, ', '), 0)
	end
	if not isfileFn(GUI_PATH) then
		error('missing ' .. GUI_PATH .. ' — copy guilibrary.lua + assets/ into Potassium workspace/pistonware', 0)
	end

	local loadFn = compile()
	if not loadFn then error('loadstring unavailable', 0) end
	local ok, slinky = pcall(function()
		return loadFn(readfileFn(GUI_PATH), 'guilibrary')()
	end)
	if not ok or type(slinky) ~= 'table' then
		error('guilibrary failed: ' .. tostring(slinky), 0)
	end

	applyBranding(slinky)

	if slinky.blockSaving then
		slinky:blockSaving()
	else
		slinky.saveBlocked = true
	end

	registerDumperUi(slinky)

	pcall(function() slinky:load(true, PROFILE_NAME) end)
	pcall(function() slinky:ensureMenuButton() end)

	slinkyNotify(
		slinky,
		BRAND_NOTIFY,
		'Banana Client v' .. BANANA_BOOTSTRAP_VERSION .. ' — Utility → Banana Tools → Dump',
		8,
		'success'
	)
	return slinky
end

return bootUi()