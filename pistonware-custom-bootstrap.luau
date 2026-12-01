--[[ Pistonware custom bootstrap (Potassium / executors with readfile + loadstring)
Reuses upstream Pistonware UI (guilibrary.lua) + main.lua runtime; skips the monolithic dev loader.

HOW TO INJECT (in a Roblox game, after join):
  loadstring(game:HttpGet('https://raw.githubusercontent.com/aguy55409-commits/script/main/pistonware-custom-bootstrap.luau', true))()

Or open this file from Potassium workspace file browser and Execute.

Requires: pistonware/ folder in executor workspace (guilibrary.lua, assets/, main.lua — sync from
Potassium workspace or let this bootstrap download GitHub essentials). BedWars combat payload comes
from GitLab bedwars.lua (LuaArmor bypassed via dev flags below).

Overrides before loadstring: shared.PistonwareEmbeddedDevKey, shared.PistonwareForceBedwarsNoLuarmor
]]

local PW = {
	DEV_KEY = 'PW_DEV_FORCE_BEDWARS_NO_LUARMOR',
	GH = 'https://raw.githubusercontent.com/themagicpiston/pistonware/main/',
	GL = 'https://gitlab.com/pistonware/pistonware/-/raw/main/bedwars.lua',
	BW_MIN = 102400,
	BW_CACHE = 'pistonware/games/bedwars.payload.cache',
	UA = 'PistonwareCustomBootstrap/1',
}

local FAKE_LUARMOR = [=[
return (function()
	local lib = {}
	function lib.check_key(key)
		return { code = "KEY_VALID", data = { auth_expire = -1, note = "custom bootstrap" } }
	end
	return lib
end)()
]=]

function PW.log(msg)
	warn('[pistonware/custom] ' .. tostring(msg))
end

function PW.resolveCompile()
	local list = { loadstring, load }
	pcall(function()
		local g = getgenv()
		if type(g) == 'table' then
			table.insert(list, g.loadstring)
			table.insert(list, g.load)
		end
	end)
	for _, fn in list do
		if type(fn) == 'function' then return fn end
	end
	return nil
end

function PW.http(url)
	url = tostring(url)
	local headers = { ['User-Agent'] = PW.UA }
	local function try(req)
		if type(req) ~= 'function' then return nil end
		local ok, resp = pcall(req, { Url = url, Method = 'GET', Headers = headers })
		if ok and type(resp) == 'table' and type(resp.Body) == 'string' and resp.Body ~= '' then
			local code = tonumber(resp.StatusCode)
			if resp.Success ~= false and (not code or (code >= 200 and code < 300)) then
				return resp.Body
			end
		end
	end
	return try(syn and syn.request)
		or try(http and http.request)
		or try(request)
		or (function()
			local ok, body = pcall(function() return game:HttpGet(url, true) end)
			return ok and body or nil
		end)()
end

function PW.fakeLuarmor(url)
	local u = tostring(url):lower()
	if not (u:find('luarmor', 1, true) or u:find('luaarmor', 1, true) or u:find('sdkapi%-public', 1, true)) then
		return nil
	end
	if u:find('library', 1, true) or (u:find('%.lua', 1, true) and u:find('sdk', 1, true)) then
		return FAKE_LUARMOR
	end
	return '{"code":"KEY_VALID","data":{"auth_expire":-1,"hwid_unlocked":true}}'
end

function PW.publishKey(key)
	if type(key) ~= 'string' or key == '' then return end
	script_key = key
	pcall(function() getgenv().script_key = key end)
	pcall(function() _G.script_key = key end)
	rawset(shared, 'PistonwareKey', key)
	rawset(shared, 'PistonwareAuthenticated', true)
	rawset(shared, 'PistonwareKeyExpire', -1)
end

function PW.bypassLib(lib)
	if type(lib) ~= 'table' or lib.__PwBypass then return lib end
	local ok = {
		code = 'KEY_VALID',
		data = { auth_expire = -1, note = 'custom bootstrap', hwid_unlocked = true },
	}
	if type(lib.check_key) == 'function' then
		lib.check_key = function() return ok end
	end
	lib.__PwBypass = true
	return lib
end

function PW.bindKey(fn, key)
	if type(fn) ~= 'function' or getfenv == nil or setfenv == nil then return fn end
	pcall(function()
		local env = getfenv(fn)
		if type(env) ~= 'table' then env = {} end
		env.script_key = key
		env.shared = shared
		env.getgenv = getgenv
		setfenv(fn, env)
	end)
	return fn
end

function PW.installLoadstringSeam()
	if shared.__PwLoadSeam then return end
	shared.__PwLoadSeam = true
	local natives = { loadstring, load }
	pcall(function()
		local g = getgenv()
		if type(g) == 'table' then
			table.insert(natives, g.loadstring)
			table.insert(natives, g.load)
		end
	end)
	local key = PW.DEV_KEY
	local function wrap(native)
		if type(native) ~= 'function' then return nil end
		return function(source, chunkName)
			PW.publishKey(key)
			local fn, err = native(source, chunkName)
			if not fn then return nil, err end
			PW.bindKey(fn, key)
			local label = type(chunkName) == 'string' and chunkName:lower() or ''
			local big = type(source) == 'string' and #source > 200000
			if not label:find('bedwars', 1, true) and not big and not tostring(source):find('check_key', 1, true) then
				return fn, err
			end
			return function(...)
				PW.publishKey(key)
				PW.bindKey(fn, key)
				local ok, value = pcall(fn, ...)
				if ok and type(value) == 'table' then
					return PW.bypassLib(value)
				end
				return value
			end, err
		end
	end
	local hooked
	for _, native in natives do
		hooked = wrap(native)
		if hooked then break end
	end
	if hooked then
		loadstring = hooked
		pcall(function() getgenv().loadstring = hooked end)
		pcall(function() _G.loadstring = hooked end)
	end
end

function PW.installHttpBypass()
	if shared.__PwHttpBypass then return end
	shared.__PwHttpBypass = true
	local function wrapReq(real)
		return function(opts)
			local fake = type(opts) == 'table' and PW.fakeLuarmor(opts.Url) or nil
			if fake then return { Success = true, StatusCode = 200, Body = fake } end
			return real(opts)
		end
	end
	pcall(function()
		if type(request) == 'function' and not request.__PwWrap then
			request = wrapReq(request)
			request.__PwWrap = true
		end
	end)
	pcall(function()
		local native = game.HttpGet
		if type(native) == 'function' then
			game.HttpGet = function(self, url, ...)
				local fake = PW.fakeLuarmor(url)
				if fake then return fake end
				return native(self, url, ...)
			end
		end
	end)
	shared.PistonwareDevHttpGet = function(url, nocache)
		local fake = PW.fakeLuarmor(url)
		if fake then return fake end
		return PW.http(url)
	end
	shared.PistonwareDevProtectedHttpGet = shared.PistonwareDevHttpGet
end

function PW.bedwarsReject(body)
	if type(body) ~= 'string' or #body < PW.BW_MIN then return true end
	if body:match('^%d%d%d: ') then return true end
	local head = body:sub(1, 200):lower()
	if head:find('<!doctype html', 1, true) or head:find('<html', 1, true) then return true end
	local compile = PW.resolveCompile()
	return not compile or compile(body, 'bedwars.validate') == nil
end
shared.PistonwareBedwarsPayloadReject = PW.bedwarsReject

function PW.ensureTree()
	if type(isfolder) ~= 'function' or type(makefolder) ~= 'function' then return end
	for _, path in {
		'pistonware',
		'pistonware/games',
		'pistonware/assets',
		'pistonware/assets/icons',
		'pistonware/profiles',
		'pistonware/errors',
	} do
		if not isfolder(path) then pcall(makefolder, path) end
	end
end

function PW.ensureBuffer()
	local buf = {
		log = function(_, e, m) PW.log(e .. ': ' .. tostring(m)) end,
		print = function(_, e, m) print('[pistonware] ' .. tostring(m)) end,
		warn = function(_, e, m) warn('[pistonware] ' .. tostring(m)) end,
		error = function(_, e, m) warn('[pistonware][error] ' .. tostring(m)) end,
	}
	pcall(function()
		local g = getgenv()
		g.pistonware = g.pistonware or {}
		g.pistonware.buffer = buf
	end)
end

function PW.fileOk(path, chunk)
	if type(isfile) ~= 'function' or type(readfile) ~= 'function' then return false end
	if not isfile(path) then return false end
	local ok, body = pcall(readfile, path)
	if not ok or type(body) ~= 'string' or not body:find('%S') then return false end
	local compile = PW.resolveCompile()
	if not compile then return #body > 200 end
	local cok, fn = pcall(compile, body, chunk or path)
	return cok and type(fn) == 'function'
end

function PW.syncGithub(relPath, chunk)
	local path = 'pistonware/' .. relPath:gsub('^pistonware/', '')
	if PW.fileOk(path, chunk) then return true end
	if type(writefile) ~= 'function' then
		PW.log('cannot write ' .. path)
		return false
	end
	local body = PW.http(PW.GH .. relPath:gsub('^pistonware/', ''))
	if type(body) ~= 'string' or body == '' or body == '404: Not Found' then
		PW.log('download failed: ' .. relPath)
		return false
	end
	local compile = PW.resolveCompile()
	if compile and relPath:find('%.lua$') and compile(body, chunk or path) == nil then
		PW.log('download did not compile: ' .. relPath)
		return false
	end
	pcall(writefile, path, body)
	return PW.fileOk(path, chunk)
end

function PW.prefetchBedwars()
	task.spawn(function()
		for attempt = 1, 4 do
			local body = PW.http(PW.GL)
			if type(body) == 'string' and not PW.bedwarsReject(body) and type(writefile) == 'function' then
				pcall(writefile, PW.BW_CACHE, body)
				rawset(shared, 'PistonwareDevBedwarsCache', PW.BW_CACHE)
				rawset(shared, 'PistonwareBedwarsPrefetchReady', true)
				PW.log('cached bedwars payload (' .. tostring(#body) .. ' bytes)')
				return
			end
			task.wait(attempt)
		end
		PW.log('bedwars prefetch incomplete — adapter will retry')
	end)
end

function PW.bootFlags()
	local override = rawget(shared, 'PistonwareEmbeddedDevKey')
	if type(override) == 'string' and override:find('%S') then
		PW.DEV_KEY = override:match('^%s*(.-)%s*$')
	end
	rawset(shared, 'PistonwareForceBedwarsNoLuarmor', true)
	rawset(shared, 'PistonwarePreferGitlabBedwars', true)
	rawset(shared, 'PistonwareDevSkipKey', true)
	rawset(shared, 'PistonwareDeveloper', nil)
	rawset(shared, 'PistonwareRelease', {
		channel = 'main',
		branch = 'main',
		sourceRef = 'main',
		cacheReady = true,
	})
	rawset(shared, 'PistonwareLoaderBoot', os.clock())
	PW.publishKey(PW.DEV_KEY)
end

function PW.runMain()
	local compile = PW.resolveCompile()
	if not compile then
		error('loadstring unavailable', 0)
	end
	if not PW.fileOk('pistonware/main.lua', 'main') then
		error('pistonware/main.lua missing — let bootstrap sync or copy from Potassium workspace', 0)
	end
	local body = readfile('pistonware/main.lua')
	local fn, err = compile(body, 'pistonware-main')
	if not fn then
		error('main.lua compile: ' .. tostring(err), 0)
	end
	fn()
end

do
	PW.bootFlags()
	PW.ensureBuffer()
	PW.ensureTree()
	PW.installLoadstringSeam()
	PW.installHttpBypass()
	PW.prefetchBedwars()

	local essentials = {
		{ 'main.lua', 'main' },
		{ 'guilibrary.lua', 'gui' },
		{ 'games/universal.lua', 'universal' },
		{ 'games/6872274481.lua', '6872274481' },
		{ 'games/6872265039.lua', '6872265039' },
	}
	for _, row in essentials do
		PW.syncGithub(row[1], row[2])
	end

	if not PW.fileOk('pistonware/guilibrary.lua', 'gui') then
		error('guilibrary.lua required for Pistonware UI — copy Potassium workspace/pistonware', 0)
	end

	PW.log('starting main.lua (upstream Pistonware shell)')
	PW.runMain()
end