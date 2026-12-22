local _M = {}

local filePath = ...

local defaultPath = filePath
local dest = {}
for f in defaultPath:gmatch("[^%.]+") do
	dest[#dest + 1] = f
end
dest[#dest] = nil
defaultPath = table.concat(dest, ".") .. "targets"

function _M.loadEmiter(name, path)
	
end

return _M