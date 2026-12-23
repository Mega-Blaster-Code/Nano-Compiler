local _M = {}

local filePath = ...

local defaultPath = filePath
local dest = {}
for f in defaultPath:gmatch("[^%.]+") do
	dest[#dest + 1] = f
end
dest[#dest] = nil
defaultPath = table.concat(dest, ".") .. "targets"

local emiter = {}
emiter.__index = emiter

function _M.loadEmiter(name, path)
	local self = setmetatable({}, emiter)

	self.name = name
	self.path = path

	self.raw = false

	return self
end

function emiter:setRaw(f)
	self.raw = f == true
end

return _M