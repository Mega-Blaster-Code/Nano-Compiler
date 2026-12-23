local _M = {}

local cnano = require("cnano")
local color8 = cnano.color8

local KINDS = cnano.ASTkinds

local filePath = ...

local defaultPath = filePath
local dest = {}
for f in defaultPath:gmatch("[^%.]+") do
    dest[#dest + 1] = f
end
dest[#dest] = nil
defaultPath = table.concat(dest, ".") .. ".targets"

local emiter = {}
emiter.__index = emiter

function _M.newEmiter(name, path)
    local self = setmetatable({}, emiter)

    self.name = name
    self.path = defaultPath .. "." .. path

    self.scopes = 0

    self.result = {}

    self.errors = {}

    local ok, module = pcall(require, self.path)

    if not ok or type(module) ~= "table" then
        io.stderr:write("Failed to load emiter " .. name .. "\n" .. module)
        return nil, "Failed to load emiter " .. name
    end

    self.module = module

    self.format = false

    return self, nil
end

local function buildMessage(self, text)
    local prevError = color8.error
    color8.error = true

    local teal = color8.sfcolor(0, 128, 128)
    local red = color8.sfcolor(255, 0, 0)
    local reset = color8.sreset()

    color8.error = prevError

    return reset .. "EMITER " .. self.name .. " [" .. self.path .. "]:\n" .. text .. reset
end

function emiter:error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg)
end

function emiter:getFailed()
    return #self.errors ~= 0
end

function emiter:getErrors()
    return self.errors
end

function emiter:openScope()
	self.scopes = self.scopes + 1
end

function emiter:closeScope()
	self.scopes = self.scopes - 1
end

function emiter:write(txt)
    self.result[#self.result + 1] = txt
end

function emiter:newLine(indent, pre, pos)
    pre = pre or ""
    pos = pos or ""
    if not self.format then
        self:write(pre .. " " .. pos)
        return
    end
    self:write(pre .. "\n" .. pos)
    if indent then
        for i = 1, self.scopes do
            self:newTab()
        end
    end
end

function emiter:newTab(pre, pos)
    pre = pre or ""
    pos = pos or ""
    if not self.format then
        self:write(pre .. " " .. pos)
        return
    end
    self:write(pre .. "\t" .. pos)
end

function emiter:setFormat(f)
    self.format = f
end

function emiter:run(ast, program)
	self.ast = ast
	self.program = program
    self.module.emit(self, ast, program)
end

function emiter:getResult()
    return table.concat(self.result)
end

return _M
