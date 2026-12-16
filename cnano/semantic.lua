local inspect = require("C_inspect")

local cnano = require("cnano")

local color8 = cnano.color8

local KINDS = cnano.ASTkinds

local __name_to_type = {
    ["bool"] = KINDS.TYPE_BOOL,
    ["int"] = KINDS.TYPE_INT,
    ["float"] = KINDS.TYPE_FLOAT,
    ["string"] = KINDS.TYPE_STRING
}

local _M = {}

local semantic = {}
semantic.__index = semantic

function _M.newParser()
    local self = setmetatable({}, semantic)

    self.AST = {}
    self.file_path = "?"

    self.line = 0
    self.column = 0

    self.errors = {}
    self.warns = {}
    self.operations = 0

    return self
end

function semantic:set(AST, file_path)
	self.AST = AST
    self.file_path = file_path or self.file_path

    return self
end

local function getContext(self)
    local center = math.min(self.pointer, self.size)
    local centerToken = self.tokens[center]
    if not centerToken then
        return {}
    end

    local line = centerToken.line
    local window = {}

    for i = 0, 11 do
        local t = self.tokens[center - i]
        if not t or t.line ~= line then
            break
        end
        window[#window + 1] = {
            index = -i,
            token = t
        }
    end
    for i = 1, 10 do
        local t = self.tokens[center + i]
        if not t or t.line ~= line then
            break
        end
        window[#window + 1] = {
            index = i,
            token = t
        }
    end

    table.sort(window, function(a, b)
        return a.index < b.index
    end)
    return window
end

local function buildMessage(self, msg, level, line, column)
    local window = getContext(self)

    local prevError = color8.error
    color8.error = true

    local blue = color8.sfcolor(50, 150, 255)
    local teal = color8.sfcolor(0, 128, 128)
    local red = color8.sfcolor(255, 0, 0)
    local reset = color8.sreset()

    local textParts, markParts = {}, {}
    local errToken

    for _, item in ipairs(window) do
        local buf = item.token:getString()
        if #buf > 0 then
            local isError = item.index == 0
            if isError then
                errToken = item.token
            end

            if #textParts > 0 then
                textParts[#textParts + 1] = " "
                markParts[#markParts + 1] = teal .. "-"
            end

            local text = buf:gsub("%c", " ")
            textParts[#textParts + 1] = reset .. text
            markParts[#markParts + 1] = (isError and red or teal) .. string.rep(isError and "^" or "-", #buf)
        end
    end

    color8.error = prevError

    local line = line or errToken and errToken.line or -1
    local column = column or errToken and errToken.column or -1

    local color = color8.sfcolor(255, 0, 0)
    if level == "WARNING" then
        color = color8.sfcolor(255, 128, 0)
    elseif level == "ERROR" then
        color = color8.sfcolor(255, 0, 0)
    else
        color = color8.sfcolor(128, 128, 128)
    end

    local header = string.format("%s%s%s ['%s'] %sline:%s column:%s%s\n%s\n\n", color, level, reset, self.file_path,
        blue, line, column, reset, msg)

    return header .. table.concat(textParts) .. "\n" .. table.concat(markParts) .. reset
end

function semantic:error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg, "ERROR")
end

function semantic:warn(msg, line, column)
    self.warns[#self.warns + 1] = buildMessage(self, msg, "WARNING", line, column)
end

function semantic:analyze(branch)
	
end

function semantic:clean()
end

function semantic:getFailed()
    return #self.errors ~= 0
end

function semantic:getWarned()
    return #self.warns ~= 0
end

function semantic:getErrors()
    return self.errors
end

function semantic:getWarns()
    return self.warns
end

return _M
