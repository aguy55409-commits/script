--[[ Potassium / executors: join a game first, then inject THIS file (not dev.luau directly).
Safe one-liner (checks compile errors instead of calling nil):
pcall(function()
	local c=loadstring or load
	if not c and type(getgenv)=='function' then local g=getgenv(); c=g and (g.loadstring or g.load) end
	if not c and type(getrenv)=='function' then local r=getrenv(); c=r and (r.loadstring or r.load) end
	if not c and type(_G)=='table' then c=_G.loadstring or _G.load end
	if not c then return warn('[Pistonware] loadstring unavailable') end
	local b=game:HttpGet('https://raw.githubusercontent.com/aguy55409-commits/script/main/pistonware-loader-loadstring.luau', true)
	local f,e=c(b,'pw-bootstrap'); if f then f() else warn('[Pistonware] '..tostring(e)) end
end)
]]
shared.PistonwareDevSkipKey = true
shared.PistonwareForceBedwarsNoLuarmor = true
shared.PistonwarePreferGitlabBedwars = true

local DEV_URL = 'https://raw.githubusercontent.com/aguy55409-commits/script/main/pistonware-loader-dev.luau'

local function resolveLoadstring()
	if type(loadstring) == 'function' then
		return loadstring
	end
	if type(load) == 'function' then
		return load
	end
	local ok, g = pcall(getgenv)
	if ok and type(g) == 'table' then
		if type(g.loadstring) == 'function' then
			return g.loadstring
		end
		if type(g.load) == 'function' then
			return g.load
		end
	end
	ok, g = pcall(getrenv)
	if ok and type(g) == 'table' then
		if type(g.loadstring) == 'function' then
			return g.loadstring
		end
		if type(g.load) == 'function' then
			return g.load
		end
	end
	if type(_G) == 'table' then
		if type(_G.loadstring) == 'function' then
			return _G.loadstring
		end
		if type(_G.load) == 'function' then
			return _G.load
		end
	end
	return nil
end

local function httpFetch(url)
	local headers = { ['User-Agent'] = 'PistonwareDevLoader' }
	local function tryRequest(req)
		if type(req) ~= 'function' then
			return nil
		end
		local ok, resp = pcall(req, { Url = url, Method = 'GET', Headers = headers })
		if ok and type(resp) == 'table' and type(resp.Body) == 'string' and resp.Body ~= '' then
			local status = tonumber(resp.StatusCode)
			if resp.Success ~= false and (not status or (status >= 200 and status < 300)) then
				return resp.Body
			end
		end
		return nil
	end
	local body = tryRequest(syn and syn.request or nil)
		or tryRequest(http and http.request or nil)
		or tryRequest(request)
	if body then
		return body
	end
	local ok, result = pcall(function()
		return game:HttpGet(url, true)
	end)
	if ok and type(result) == 'string' and result ~= '' then
		return result
	end
	ok, result = pcall(function()
		if type(game.HttpGetAsync) == 'function' then
			return game:HttpGetAsync(game, url, true)
		end
	end)
	if ok and type(result) == 'string' and result ~= '' then
		return result
	end
	return nil
end

local compile = resolveLoadstring()
if not compile then
	error('Pistonware loader: loadstring/load is not available in this executor', 0)
end

local ok, err = pcall(function()
	local body = httpFetch(DEV_URL)
	if not body or #body < 5000 then
		error('Pistonware loader: download failed or body too small — join a game first, then retry', 0)
	end
	local fn, cerr = compile(body, 'pistonware-loader-dev')
	if not fn then
		error('Pistonware loader: compile failed: ' .. tostring(cerr), 0)
	end
	fn()
end)

if not ok then
	warn('[Pistonware] ' .. tostring(err))
end