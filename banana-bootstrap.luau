--[[ Banana Client workspace alias → banana-piston-bootstrap.luau ]]

local function fn(name)
	local f = rawget(_G, name)
	if type(f) == 'function' then
		return f
	end
	local gok, g = pcall(getgenv)
	if gok and type(g) == 'table' and type(g[name]) == 'function' then
		return g[name]
	end
	if name == 'loadstring' and type(load) == 'function' then
		return load
	end
	return nil
end

local isfileFn = fn('isfile')
local readfileFn = fn('readfile')
local compile = fn('loadstring')
if type(isfileFn) ~= 'function' or type(readfileFn) ~= 'function' or type(compile) ~= 'function' then
	error('Banana alias needs isfile, readfile, and loadstring', 0)
end

for _, path in ipairs({
	'script/banana-piston-bootstrap.luau',
	'banana-piston-bootstrap.luau',
}) do
	if isfileFn(path) then
		local chunk, err = compile(readfileFn(path), '@' .. path)
		if not chunk then
			error('Banana compile failed: ' .. tostring(err), 0)
		end
		return chunk()
	end
end

error('banana-piston-bootstrap.luau not found in workspace', 0)