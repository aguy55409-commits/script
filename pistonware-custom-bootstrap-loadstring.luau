--[[ Potassium: join a game, then execute this file (or paste the one-liner below). ]]
pcall(function()
	local compile = loadstring or load
	if not compile and type(getgenv) == 'function' then
		local g = getgenv()
		compile = g and (g.loadstring or g.load)
	end
	if not compile then
		return warn('[Pistonware] loadstring unavailable')
	end
	local url = 'https://raw.githubusercontent.com/aguy55409-commits/script/main/pistonware-custom-bootstrap.luau'
	local body = game:HttpGet(url, true)
	local fn, err = compile(body, 'pw-custom-bootstrap')
	if fn then
		fn()
	else
		warn('[Pistonware] ' .. tostring(err))
	end
end)