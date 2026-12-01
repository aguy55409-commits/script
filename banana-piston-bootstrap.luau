--[[ Banana Client — Pistonware UI shell + game script dumper (Potassium / readfile + writefile)
Inject (main — GitHub CDN may lag a few minutes):
  loadstring(game:HttpGet('https://raw.githubusercontent.com/aguy55409-commits/script/main/banana-piston-bootstrap.luau', true))()
Inject (pinned commit — use after pushes to bypass main CDN lag; replace <commit> with latest hash):
  loadstring(game:HttpGet('https://raw.githubusercontent.com/aguy55409-commits/script/<commit>/banana-piston-bootstrap.luau', true))()

Potassium: execute banana-piston-bootstrap.luau from workspace script folder.

Requires pistonware/guilibrary.lua + pistonware/assets/ in executor workspace.
Dump output: pistonware/dumps/<PlaceId>/run_<utc>/...
]]

local GUI_PATH = 'pistonware/guilibrary.lua'
local DUMP_ROOT = 'pistonware/dumps'
local BRAND_TAG = 'BANANA'
local BRAND_NOTIFY = 'Banana Client'
local BANANA_BOOTSTRAP_VERSION = '8189ce1-fix2'

local function log(msg)
	warn('[banana-piston] ' .. tostring(msg))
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

local function relPathFor(inst, rootLabel)
	local full = ''
	pcall(function() full = inst:GetFullName() end)
	if full == '' then return rootLabel .. '/unnamed' end
	full = full:gsub('^Game%.', ''):gsub('%.', '/')
	return badName(full)
end

local function recordScript(inst, base, stats, seen, decompile, getbc, bucket)
	local kind = classify(inst)
	if not kind then return end
	local key = ''
	pcall(function() key = inst:GetFullName() end)
	key = key ~= '' and key or tostring(inst)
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
end

local function dumpDescendants(root, rootName, base, stats, seen, decompile, getbc)
	if not root then return 0 end
	local count = 0
	local ok, err = pcall(function()
		for _, child in root:GetDescendants() do
			if classify(child) then
				count += 1
				recordScript(child, base, stats, seen, decompile, getbc, rootName)
			end
		end
	end)
	if not ok then
		log('GetDescendants failed for ' .. tostring(rootName) .. ': ' .. tostring(err))
	end
	return count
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

local function applyBranding(slinky)
	if type(slinky) ~= 'table' or type(slinky.notify) ~= 'function' then return end
	local rawNotify = slinky.notify
	function slinky:notify(title, text, duration, ntype)
		local plain = tostring(title or '')
		if plain == 'Pistonware' or plain:lower() == 'slinky' then
			title = BRAND_NOTIFY
		end
		return rawNotify(self, title, text, duration, ntype)
	end

	local function patchWatermark(root)
		if not root then return false end
		local touched = false
		for _, node in root:GetDescendants() do
			if node.Name == 'Watermark' and node:IsA('GuiObject') then
				for _, d in node:GetDescendants() do
					if d:IsA('TextLabel') and d.Text == 'PISTONWARE' then
						d.Text = BRAND_TAG
						touched = true
					end
					if d.Name == 'Logo' and d:IsA('ImageLabel') then
						d.Visible = false
						touched = true
					end
				end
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

local function dumpGameScripts(notify)
	if notify then
		notify(BRAND_NOTIFY, 'Dump starting... (v' .. BANANA_BOOTSTRAP_VERSION .. ')', 4, 'info')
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

	for _, entry in serviceRoots() do
		local n = dumpDescendants(entry.inst, entry.label, base .. '/' .. badName(entry.label), stats, seen, decompile, getbc)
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
					recordScript(inst, base .. '/getscripts', stats, seen, decompile, getbc, 'getscripts')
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
					recordScript(inst, base .. '/nilinstances', stats, seen, decompile, getbc, 'nilinstances')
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
		about = 'Dumps client-visible scripts into pistonware/dumps/<PlaceId>/',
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
				local ok, err = pcall(function()
					dumpGameScripts(function(title, text, duration, ntype)
						slinkyNotify(slinky, title, text, duration, ntype)
					end)
				end)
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
	local isfileFn = envFn('isfile')
	local readfileFn = envFn('readfile')
	if type(isfileFn) ~= 'function' or type(readfileFn) ~= 'function' then
		local missing = {}
		if not isfileFn then table.insert(missing, 'isfile') end
		if not readfileFn then table.insert(missing, 'readfile') end
		error('Executor missing: ' .. table.concat(missing, ', '), 0)
	end
	if not isfileFn(GUI_PATH) then
		error('missing ' .. GUI_PATH .. ' — sync Potassium workspace/pistonware', 0)
	end
	rawset(shared, 'PistonwareDeveloper', true)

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

	pcall(function() slinky:load(true, 'default') end)
	pcall(function() slinky:ensureMenuButton() end)

	slinkyNotify(
		slinky,
		BRAND_NOTIFY,
		'Banana shell v' .. BANANA_BOOTSTRAP_VERSION .. ' — Utility → Banana Tools → Dump',
		8,
		'success'
	)
	return slinky
end

return bootUi()