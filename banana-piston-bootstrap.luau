--[[ Banana Piston — UI shell + game script dumper (Potassium / readfile + writefile)
Inject:
  loadstring(game:HttpGet('https://raw.githubusercontent.com/aguy55409-commits/script/main/banana-piston-bootstrap.luau', true))()
Potassium: execute banana-piston-bootstrap.luau from workspace script folder.

Requires pistonware/guilibrary.lua + pistonware/assets/ in executor workspace.
Dump output: pistonware/dumps/<PlaceId>/<hierarchy>/...
]]

local GUI_PATH = 'pistonware/guilibrary.lua'
local DUMP_ROOT = 'pistonware/dumps'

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

local function ensureDumpDir(placeId)
	if type(isfolder) ~= 'function' or type(makefolder) ~= 'function' then return false end
	for _, path in { 'pistonware', 'pistonware/dumps', DUMP_ROOT .. '/' .. tostring(placeId) } do
		if not isfolder(path) then
			local ok = pcall(makefolder, path)
			if not ok then return false end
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
	local cc = inst.ClassName
	if cc == 'Script' or cc == 'LocalScript' or cc == 'ModuleScript' then return cc end
	return nil
end

local function pickDecompiler()
	local g = (pcall(getgenv) and getgenv()) or {}
	for _, name in { 'decompile', 'Decompile' } do
		local fn = g[name] or (rawget and rawget(_G, name))
		if type(fn) == 'function' then return fn end
	end
	if type(decompile) == 'function' then return decompile end
	return nil
end

local function pickBytecode()
	if type(getscriptbytecode) == 'function' then return getscriptbytecode end
	local g = (pcall(getgenv) and getgenv()) or {}
	if type(g.getscriptbytecode) == 'function' then return g.getscriptbytecode end
	return nil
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

local function ensurePathDirs(base, relPath)
	if type(isfolder) ~= 'function' or type(makefolder) ~= 'function' then return end
	local dir = base
	for part in string.gmatch(relPath, '[^/]+') do
		dir = dir .. '/' .. part
		if not isfolder(dir) then pcall(makefolder, dir) end
	end
end

local function writeDump(base, relPath, body, meta)
	if type(writefile) ~= 'function' then return false, 'writefile missing' end
	ensurePathDirs(base, relPath:gsub('/[^/]+$', ''))
	local path = base .. '/' .. relPath .. '.luau'
	local header = ('-- %s\n-- class: %s\n-- path: %s\n-- capture: %s\n\n'):format(
		os.date('%Y-%m-%d %H:%M:%S'),
		meta.class or '?',
		meta.full or '?',
		meta.mode or '?'
	)
	if type(body) == 'string' and body ~= '' then
		pcall(writefile, path, header .. body)
		return true, path
	end
	local metaPath = path .. '.meta.txt'
	pcall(writefile, metaPath, header .. 'status=' .. tostring(meta.mode))
	return false, metaPath
end

local function walkDump(inst, rel, base, stats, decompile, getbc)
	local kind = classify(inst)
	if kind then
		stats.total += 1
		local src, mode = readSource(inst, decompile, getbc)
		local ok = writeDump(base, rel, src, {
			class = kind,
			full = inst:GetFullName(),
			mode = mode,
		})
		if ok then stats.saved += 1 else stats.skipped += 1 end
	end
	for _, child in inst:GetChildren() do
		walkDump(child, rel .. '/' .. badName(child.Name), base, stats, decompile, getbc)
	end
end

local function dumpTree(root, base, stats, decompile, getbc)
	local prefix = badName(root.Name)
	for _, child in root:GetChildren() do
		walkDump(child, prefix .. '/' .. badName(child.Name), base, stats, decompile, getbc)
	end
end

local function dumpGameScripts(notify)
	local placeId = game.PlaceId
	if not ensureDumpDir(placeId) then
		if notify then notify('Pistonware', 'Dump folder unavailable', 8, 'alert') end
		return nil
	end
	local decompile, getbc = pickDecompiler(), pickBytecode()
	local stamp = os.date('!%Y%m%dT%H%M%SZ')
	local base = ('%s/%s/run_%s'):format(DUMP_ROOT, tostring(placeId), stamp)
	local stats = { total = 0, saved = 0, skipped = 0 }
	local roots = {
		game:GetService('ServerScriptService'),
		game:GetService('ReplicatedStorage'),
	}
	for _, root in roots do
		dumpTree(root, base .. '/' .. badName(root.Name), stats, decompile, getbc)
	end
	log(('dump place=%s saved=%d skipped=%d total=%d -> %s'):format(
		placeId, stats.saved, stats.skipped, stats.total, base))
	if notify then
		notify(
			'Pistonware',
			('Dumped %d scripts (%d saved) to pistonware/dumps/%s/'):format(stats.total, stats.saved, placeId),
			10,
			'success'
		)
	end
	return base, stats
end

local function bootUi()
	if not isfile or not readfile or not isfile(GUI_PATH) then
		error('missing ' .. GUI_PATH .. ' — sync Potassium workspace/pistonware', 0)
	end
	local loadFn = compile()
	if not loadFn then error('loadstring unavailable', 0) end
	local ok, slinky = pcall(function()
		return loadFn(readfile(GUI_PATH), 'guilibrary')()
	end)
	if not ok or type(slinky) ~= 'table' then
		error('guilibrary failed: ' .. tostring(slinky), 0)
	end
	rawset(shared, 'PistonwareDeveloper', true)
	if slinky.blockSaving then
		slinky:blockSaving()
	else
		slinky.saveBlocked = true
	end
	pcall(function() slinky:load(true, 'default') end)
	pcall(function() slinky:ensureMenuButton() end)
	local utility = slinky.categories and slinky.categories.Utility
	if utility and utility.module then
		local mod = utility:module('Banana Tools', {
			info = 'Script dumper',
			toggled = function() end,
		})
		mod:button('Dump game scripts', {
			about = 'Saves ServerScriptService + ReplicatedStorage to pistonware/dumps/<PlaceId>/',
			clicked = function()
				task.spawn(function()
					dumpGameScripts(slinky.notify and function(...) slinky:notify(...) end or nil)
				end)
			end,
		})
	end
	if slinky.notify then
		slinky:notify('Pistonware', 'Banana shell ready — open Utility → Banana Tools', 6, 'success')
	end
	return slinky
end

return bootUi()