--[[ Banana Client — guilibrary shell + banana/modules loader (Potassium / readfile + writefile)
No upstream main.lua, Luarmor, or key gate — local guilibrary.lua + assets/ only.

Inject:
  loadstring(game:HttpGet('https://raw.githubusercontent.com/aguy55409-commits/script/main/banana-piston-bootstrap.luau', true))()

Alias file: banana-bootstrap.luau (loads this script from workspace).

Potassium: execute from workspace/script/ or workspace root.

Requires: pistonware/guilibrary.lua + pistonware/assets/ (UI dependency only — no main.lua / key).
Workspace layout:
  banana/modules/*.luau   — loadable Banana modules
  banana/dumps/<PlaceId>/run_<utc>/ — script dumps
  pistonware/guilibrary.lua + assets/
]]

local GUI_PATH = 'pistonware/guilibrary.lua'
local BANANA_ROOT = 'banana'
local MODULE_DIR = BANANA_ROOT .. '/modules'
local MODULE_STAGING = 'script/banana-modules'
local MODULE_CDN = 'https://raw.githubusercontent.com/aguy55409-commits/script/main/banana-modules/'
local DUMP_ROOT = BANANA_ROOT .. '/dumps'
local BRAND_TAG = 'BANANA'
local BRAND_NOTIFY = 'Banana Client'
local PROFILE_NAME = 'banana'
local BANANA_BOOTSTRAP_VERSION = 'banana-2.4.0'

local LIB_MODULE = '00_bedwars_lib.luau'

local STARTER_MODULES = {
	LIB_MODULE,
	'script_dumper.luau',
	'keybinds.luau',
	'killaura.luau',
	'miner_aura.luau',
	'backtrack.luau',
	'hitdelay.luau',
	'reach.luau',
	'speed.luau',
	'fly.luau',
	'anti_void.luau',
	'scaffold.luau',
	'blink.luau',
	'visuals.luau',
	'info.luau',
}

local STALE_MODULE_FILES = {
	'combat.luau',
	'movement.luau',
}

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

local function envFn(...)
	for _, name in ipairs({ ... }) do
		local fn = rawget and rawget(_G, name) or _G[name]
		if type(fn) == 'function' then
			return fn, name
		end
		local gok, g = pcall(getgenv)
		if gok and type(g) == 'table' then
			fn = rawget(g, name)
			if type(fn) == 'function' then
				return fn, name
			end
		end
	end
	return nil
end

local function compile()
	for _, name in ipairs({ 'loadstring', 'load' }) do
		local fn = envFn(name)
		if type(fn) == 'function' then
			return fn
		end
	end
	return nil
end

local function installKeybindRegistry(bananaState)
	local bindings = {}
	local holds = {}

	local function notifyChange()
		if type(bananaState.keybinds.onChange) == 'function' then
			pcall(bananaState.keybinds.onChange)
		end
	end

	bananaState.keybinds = {
		bindings = bindings,
		register = function(id, opts)
			if type(id) ~= 'string' or type(opts) ~= 'table' then
				return
			end
			bindings[id] = {
				id = id,
				label = opts.label or id,
				hold = opts.hold == true,
				onPress = opts.onPress,
				onDown = opts.onDown,
				onUp = opts.onUp,
				bind = bindings[id] and bindings[id].bind or nil,
			}
			notifyChange()
		end,
		bind = function(id, keyCode)
			local entry = bindings[id]
			if not entry or typeof(keyCode) ~= 'EnumItem' then
				return
			end
			entry.bind = { key = keyCode, hold = entry.hold }
			notifyChange()
		end,
		unbind = function(id)
			local entry = bindings[id]
			if entry then
				entry.bind = nil
			end
			holds[id] = nil
			notifyChange()
		end,
		handleInput = function(keyCode, phase)
			for id, entry in bindings do
				local b = entry.bind
				if b and b.key == keyCode then
					if phase == 'began' then
						if entry.hold then
							holds[id] = true
							if type(entry.onDown) == 'function' then
								pcall(entry.onDown)
							end
						elseif type(entry.onPress) == 'function' then
							pcall(entry.onPress)
						end
					elseif phase == 'ended' and entry.hold and holds[id] then
						holds[id] = nil
						if type(entry.onUp) == 'function' then
							pcall(entry.onUp)
						end
					end
				end
			end
		end,
	}
end

local function installBananaSharedFlags()
	rawset(shared, 'BananaClient', true)
	local bananaSeed = {
		version = BANANA_BOOTSTRAP_VERSION,
		modules = {},
		dumpRoot = DUMP_ROOT,
	}
	installKeybindRegistry(bananaSeed)
	rawset(shared, 'Banana', bananaSeed)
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
	if type(envFn) ~= 'function' then
		log('installWriteGuards skipped (envFn missing)')
		return
	end
	local writeFn = envFn('writefile')
	if type(writeFn) ~= 'function' then
		log('writefile not available — profile write guard not installed')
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

local function fetchStarterSource(fileName)
	local isfileFn, readfileFn = envFn('isfile'), envFn('readfile')
	for _, path in ipairs({
		MODULE_STAGING .. '/' .. fileName,
		'banana-modules/' .. fileName,
	}) do
		if type(isfileFn) == 'function' and type(readfileFn) == 'function' and isfileFn(path) then
			return readfileFn(path)
		end
	end
	if not isBlockedUpstreamUrl(MODULE_CDN .. fileName) then
		local ok, body = pcall(function()
			return game:HttpGet(MODULE_CDN .. fileName, true)
		end)
		if ok and type(body) == 'string' and #body > 8 then
			return body
		end
	end
	return nil
end

local function syncStarterModules()
	if not fsReady() then
		return
	end
	ensureFolderRecursive(BANANA_ROOT)
	ensureFolderRecursive(MODULE_DIR)
	local isfileFn, writefileFn, readfileFn = envFn('isfile'), envFn('writefile'), envFn('readfile')
	if type(isfileFn) ~= 'function' or type(writefileFn) ~= 'function' then
		return
	end
	local delfileFn = envFn('delfile', 'deletefile')
	for _, fileName in STALE_MODULE_FILES do
		local dest = MODULE_DIR .. '/' .. fileName
		if type(delfileFn) == 'function' and type(isfileFn) == 'function' and isfileFn(dest) then
			pcall(delfileFn, dest)
			log('removed stale module: ' .. fileName)
		end
		for _, staged in ipairs({
			MODULE_STAGING .. '/' .. fileName,
			'banana-modules/' .. fileName,
			BANANA_ROOT .. '/' .. fileName,
		}) do
			if type(delfileFn) == 'function' and type(isfileFn) == 'function' and isfileFn(staged) then
				pcall(delfileFn, staged)
				log('removed stale module copy: ' .. staged)
			end
		end
	end

	for _, fileName in STARTER_MODULES do
		local dest = MODULE_DIR .. '/' .. fileName
		local body = fetchStarterSource(fileName)
		if type(body) ~= 'string' or body == '' then
			log('missing starter module source: ' .. fileName)
		else
			local writeIt = not isfileFn(dest)
			if not writeIt and type(readfileFn) == 'function' then
				local ok, existing = pcall(readfileFn, dest)
				writeIt = not ok or existing ~= body
			end
			if writeIt then
				local wok, werr = pcall(writefileFn, dest, body)
				if not wok then
					log('module write failed: ' .. fileName .. ' ' .. tostring(werr))
				end
			end
		end
	end
end

local function listModuleFiles()
	local staleSet = {}
	for _, name in STALE_MODULE_FILES do
		staleSet[name:lower()] = true
	end

	local function isStalePath(path)
		local base = tostring(path):gsub('\\', '/'):match('([^/]+)$') or ''
		return staleSet[base:lower()] == true
	end

	local listfilesFn = envFn('listfiles')
	local files = {}
	if type(listfilesFn) == 'function' then
		local ok, listed = pcall(listfilesFn, MODULE_DIR)
		if ok and type(listed) == 'table' then
			for _, path in listed do
				local norm = tostring(path):gsub('\\', '/')
				if (norm:match('%.luau$') or norm:match('%.lua$')) and not isStalePath(norm) then
					table.insert(files, norm)
				end
			end
		end
	end
	if #files == 0 then
		for _, fileName in STARTER_MODULES do
			table.insert(files, MODULE_DIR .. '/' .. fileName)
		end
	end
	table.sort(files, function(a, b)
		local function base(p)
			return tostring(p):gsub('\\', '/'):match('([^/]+)$') or p
		end
		local ab, bb = base(a), base(b)
		if ab == LIB_MODULE then
			return true
		end
		if bb == LIB_MODULE then
			return false
		end
		return a < b
	end)
	return files
end

local function deliverNotify(slinky, title, text, duration, ntype)
	title = title or BRAND_NOTIFY
	if type(slinky) == 'table' and type(slinky.notify) == 'function' then
		local ok = pcall(function()
			slinky:notify(title, text, duration, ntype)
		end)
		if ok then
			return
		end
	end
	log(title .. ': ' .. tostring(text))
end

local function createBananaApi(slinky)
	local bananaState = shared.Banana or {}
	shared.Banana = bananaState
	bananaState.version = BANANA_BOOTSTRAP_VERSION
	bananaState.modules = bananaState.modules or {}
	bananaState.dumpRoot = DUMP_ROOT
	if type(bananaState.keybinds) ~= 'table' or type(bananaState.keybinds.register) ~= 'function' then
		installKeybindRegistry(bananaState)
	end
	return {
		brand = BRAND_NOTIFY,
		tag = BRAND_TAG,
		version = BANANA_BOOTSTRAP_VERSION,
		dumpPath = DUMP_ROOT,
		state = bananaState,
		envFn = envFn,
		log = log,
		fsReady = fsReady,
		ensureFolder = ensureFolderRecursive,
		notify = function(title, text, duration, ntype)
			deliverNotify(slinky, title, text, duration, ntype)
		end,
		safeNotify = function(title, text, duration, ntype)
			deliverNotify(slinky, title, text, duration, ntype)
		end,
		category = function(name)
			local cats = slinky.categories
			return cats and cats[name]
		end,
		uiModule = function(category, panelName, opts)
			local cat = slinky.categories and slinky.categories[category]
			if not cat or type(cat.module) ~= 'function' then
				log('uiModule: category unavailable: ' .. tostring(category))
				return nil
			end
			return cat:module(panelName, opts)
		end,
	}
end

local function loadBananaModules(slinky)
	syncStarterModules()
	local loadFn = compile()
	local readfileFn, isfileFn = envFn('readfile'), envFn('isfile')
	if type(loadFn) ~= 'function' or type(readfileFn) ~= 'function' or type(isfileFn) ~= 'function' then
		log('cannot load modules — missing readfile/loadstring')
		return 0
	end
	local api = createBananaApi(slinky)
	local loaded = 0
	for _, path in listModuleFiles() do
		if isfileFn(path) then
			local body = readfileFn(path)
			local chunk, cerr = loadFn(body, '@' .. path)
			if not chunk then
				log('module compile failed: ' .. path .. ' — ' .. tostring(cerr))
			else
				local mok, mod = pcall(chunk)
				if not mok or type(mod) ~= 'table' or type(mod.onLoad) ~= 'function' then
					log('module invalid: ' .. path)
				else
					local lok, lerr = pcall(mod.onLoad, slinky, api)
					if lok then
						loaded += 1
						local label = mod.name or path:match('([^/]+)$') or path
						api.state.modules[label] = {
							name = label,
							category = mod.category,
							path = path,
						}
					else
						log('module onLoad failed: ' .. path .. ' — ' .. tostring(lerr))
					end
				end
			end
		end
	end
	return loaded
end

--[[ Hide Profiles tab GitHub sync row (SyncProfiles / Load Blatant|Legit) without breaking the list. ]]
local function hideProfileSyncUi(root)
	if not root then
		return false
	end
	local touched = false
	for _, d in root:GetDescendants() do
		if d.Name == 'SyncRow' or d.Name == 'SyncProfiles' then
			d.Visible = false
			if d:IsA('GuiObject') then
				d.Active = false
			end
			touched = true
		end
		if d:IsA('TextButton') then
			local t = d.Text
			if t == 'Sync profiles from GitHub'
				or t == 'Load Blatant'
				or t == 'Load Legit'
				or t:find('Syncing', 1, true)
				or t:find('Synced, choose', 1, true)
			then
				d.Visible = false
				d.Active = false
				touched = true
			end
		end
	end
	return touched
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
			if gui then
				patchWatermark(gui)
				hideProfileSyncUi(gui)
			end
			if slinky.holder then
				patchWatermark(slinky.holder)
				hideProfileSyncUi(slinky.holder)
			end
			task.wait(0.25)
		end
	end)

	local rawUpdate = slinky.updateOverlay
	if type(rawUpdate) == 'function' then
		function slinky:updateOverlay(...)
			local ret = rawUpdate(self, ...)
			if self.gui then
				patchWatermark(self.gui)
				hideProfileSyncUi(self.gui)
			end
			return ret
		end
	end
end

local function slinkyNotify(slinky, title, text, duration, ntype)
	deliverNotify(slinky, title, text, duration, ntype)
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
		local guiMsg = 'missing ' .. GUI_PATH .. ' — copy guilibrary.lua + assets/ into Potassium workspace/pistonware'
		log(guiMsg)
		error(guiMsg, 0)
	end

	local loadFn = compile()
	if type(loadFn) ~= 'function' then
		log('loadstring/load unavailable — cannot run guilibrary')
		error('loadstring unavailable', 0)
	end
	local ok, slinky = pcall(function()
		return loadFn(readfileFn(GUI_PATH), 'guilibrary')()
	end)
	if not ok or type(slinky) ~= 'table' then
		local libMsg = 'guilibrary failed or did not return slinky: ' .. tostring(slinky)
		log(libMsg)
		error(libMsg, 0)
	end

	applyBranding(slinky)

	if slinky.blockSaving then
		slinky:blockSaving()
	else
		slinky.saveBlocked = true
	end

	pcall(function() slinky:load(true, PROFILE_NAME) end)
	local moduleCount = loadBananaModules(slinky)
	pcall(function() slinky:ensureMenuButton() end)

	slinkyNotify(
		slinky,
		BRAND_NOTIFY,
		('Banana Client v%s — %d module(s) · Utility → Banana Tools'):format(
			BANANA_BOOTSTRAP_VERSION,
			moduleCount
		),
		8,
		'success'
	)
	return slinky
end

warn('[banana] boot ' .. BANANA_BOOTSTRAP_VERSION)

local bootOk, bootResult = pcall(bootUi)
if bootOk then
	return bootResult
end

local bootErr = tostring(bootResult)
warn('[banana] BOOT FAILED (' .. BANANA_BOOTSTRAP_VERSION .. '): ' .. bootErr)
error(bootErr, 0)