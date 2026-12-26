local cnano = require("cnano")

local IRKINDS = cnano.IRkinds

local color8 = cnano.color8

local KINDS = cnano.ASTkinds

local __header = "$nano$"

local __type_to_name = {
    [KINDS.TYPE_INT] = "int",
    [KINDS.TYPE_FLOAT] = "float",
    [KINDS.TYPE_BOOL] = "bool",
    [KINDS.TYPE_STRING] = "string",
    [KINDS.TYPE_OPAQUE] = "opaque"
}

local __binary = {
    ["+"] = "add",
    ["-"] = "sub",
    ["*"] = "mul",
    ["/"] = "div",
    ["%"] = "mod",
    ["=="] = "eq",
    ["!="] = "ne",
    ["<"] = "lt",
    ["<="] = "le",
    [">"] = "gt",
    [">="] = "ge"
}

local _M = {}

local writer = {}
writer.__index = writer

function _M.newWriter()
    local self = setmetatable({}, writer)

    self.buffer = {}
    self.file_path = "?"
    self.errors = {}

    return self
end

local function buildMessage(self, msg, level)
    local prevError = color8.error
    color8.error = true

    local blue = color8.sfcolor(50, 150, 255)
    local red = color8.sfcolor(255, 0, 0)
    local reset = color8.sreset()

    color8.error = prevError

    return string.format("%s%s%s ['%s'] %sline:%s column:%s%s\n%s\n\n", red, level, reset, self.file_path, blue,
        #self.buffer + 1, -1, reset, msg)
end

local function buildContext(text)
    local prevError = color8.error
    color8.error = true

    local teal = color8.sfcolor(0, 128, 128)
    local red = color8.sfcolor(255, 0, 0)
    local reset = color8.sreset()

    color8.error = prevError

    local textParts, markParts = {}, {}

    for word in text:gmatch("%S+") do
        local isError = word:find("?", 1, true) ~= nil
        textParts[#textParts + 1] = word
        markParts[#markParts + 1] = (isError and red or teal) .. string.rep(isError and "^" or "-", #word)
    end

    return reset .. table.concat(textParts, " ") .. "\n" .. table.concat(markParts, teal .. "-") .. reset
end

function writer:error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg, "ERROR")
end

function writer:fieldText(value, field)
    if value == nil then
        self:error("Expected " .. field)
        return "<error>"
    end

    return tostring(value)
end

function writer:offsetText(offset)
    if type(offset) ~= "number" then
        self:error("Expected a number offset but received " .. tostring(offset))
        return "<error>"
    end

    return string.format("%+d", offset)
end

function writer:pushBack(content)
    local buffer = self.buffer
    buffer[#buffer + 1] = content
end

function writer:typeText(type)
    if not type then
        self:error("Expected type")
        return "<error>"
    end

    if type.type == KINDS.TYPE_LIST then
        local size = type.maxSize

        if not size or size < 0 then
            size = -1
        end

        return "List<" .. self:typeText(type.node) .. ", " .. size .. ">"
    end

	if type.type == KINDS.TYPE_DYNAMIC then
        return "Dynamic<" .. self:typeText(type.node) .. ">"
    end

    if type.type == KINDS.TYPE_STRUCT then
        return "Struct<" .. self:fieldText(type.name, "struct name") .. ">"
    end

    local name = __type_to_name[type.type]

    if not name then
        self:error("Unknown type " .. tostring(type.type))
        return "<error>"
    end

    return name
end

function writer:operandText(operand)
    if not operand then
        self:error("Expected operand")
        return "<error>"
    end

    local kind = operand.kind

    if kind == IRKINDS.REGISTER then
        return (operand.global and "%g" or "%r") .. self:fieldText(operand.id, "register id")

    elseif kind == KINDS.LITERAL_INT or kind == KINDS.LITERAL_FLOAT or kind == KINDS.LITERAL_BOOL then
        return self:fieldText(operand.value, "literal value")

    elseif kind == KINDS.LITERAL_STRING then
        return '"' .. self:fieldText(operand.value, "string value") .. '"'

    elseif kind == KINDS.LITERAL_OPAQUE then
        return "%opaque%"

    elseif kind == KINDS.LITERAL_NULL then
        return "%null%"

    elseif kind == KINDS.LITERAL_LIST then
        local items = {}

        for i, v in ipairs(operand.values or {}) do
            items[i] = self:operandText(v)
        end

        return "[" .. table.concat(items, ", ") .. "]"
    elseif kind == KINDS.LITERAL_DYNAMIC then
        local items = {}

        for i, v in ipairs(operand.values or {}) do
            items[i] = self:operandText(v)
        end

        return "{" .. table.concat(items, ", ") .. "}"
    end

    self:error("Unknown operand " .. tostring(kind))
    return "<error>"
end

function writer:destText(instruction)
    return self:operandText(instruction.dest) .. " " .. self:typeText((instruction.dest or {}).type)
end

function writer:mnemonicText(instruction, mnemonic, ...)
    local operands = {}

    for i, v in ipairs({...}) do
        operands[i] = self:operandText(v)
    end

    local text = table.concat(operands, " ")

    if instruction.declare then
        return self:destText(instruction) .. " " .. mnemonic .. " " .. text
    end

    return mnemonic .. " " .. self:operandText(instruction.dest) .. " " .. text
end

function writer:binaryText(instruction)
    if instruction.declare then
        return self:destText(instruction) .. " " .. self:operandText(instruction.left) .. " " ..
                   self:fieldText(instruction.op, "operator") .. " " .. self:operandText(instruction.right)
    end

    local mnemonic = __binary[instruction.op]

    if not mnemonic then
        self:error("Unknown operator " .. tostring(instruction.op))
        return "<error>"
    end

    return self:mnemonicText(instruction, mnemonic, instruction.left, instruction.right)
end

function writer:instructionText(instruction)
    local kind = instruction.kind

    if kind == IRKINDS.DECLARE then
        return self:destText(instruction) .. " " .. self:operandText(instruction.init)

    elseif kind == IRKINDS.MOVE then
        return "mov " .. self:operandText(instruction.dest) .. " " .. self:operandText(instruction.src)

    elseif kind == IRKINDS.BINARY then
        return self:binaryText(instruction)

    elseif kind == IRKINDS.UNARY then
        return self:mnemonicText(instruction, self:fieldText(instruction.op, "operator"), instruction.operand)

    elseif kind == IRKINDS.CAST then
        return self:mnemonicText(instruction, "cast", instruction.operand)

    elseif kind == IRKINDS.INDEX then
        return self:mnemonicText(instruction, "index", instruction.list, instruction.index)

    elseif kind == IRKINDS.STORE then
        return "store " .. self:operandText(instruction.list) .. " " .. self:operandText(instruction.index) .. " " ..
                   self:operandText(instruction.value)

    elseif kind == IRKINDS.NEW then
        return self:destText(instruction) .. " new"

    elseif kind == IRKINDS.SETFIELD then
        return "setfield " .. self:operandText(instruction.object) .. " " ..
                   self:fieldText(instruction.field, "field name") .. " " .. self:operandText(instruction.value)

    elseif kind == IRKINDS.GETFIELD then
        local mnemonic = instruction.checked and "getfieldchk" or "getfield"
        local text = self:operandText(instruction.object) .. " " .. self:fieldText(instruction.field, "field name")

        if instruction.declare then
            return self:destText(instruction) .. " " .. mnemonic .. " " .. text
        end

        return mnemonic .. " " .. self:operandText(instruction.dest) .. " " .. text

    elseif kind == IRKINDS.PUSH then
        return "push " .. self:operandText(instruction.value)

    elseif kind == IRKINDS.POP then
        return "pop " .. (instruction.dest and self:operandText(instruction.dest) or "void")

    elseif kind == IRKINDS.CALL then
        return "call " .. self:fieldText(instruction.name, "function name")

    elseif kind == IRKINDS.EXCALL then
        return "excall " .. self:fieldText(instruction.module, "module name") .. " " ..
                   self:fieldText(instruction.name, "function name")

    elseif kind == IRKINDS.RETURN then
        return "return"

    elseif kind == IRKINDS.JMP then
        return "jmp " .. self:offsetText(instruction.offset)

    elseif kind == IRKINDS.JIF then
        return "jif " .. self:operandText(instruction.cond) .. " " .. self:offsetText(instruction.offset)
    end

    self:error("Unknown instruction " .. tostring(kind))
    return "<error>"
end

function writer:writeLine(text)
    self:pushBack(text)
end

function writer:writeInstruction(instruction)
    self:writeLine(self:instructionText(instruction) .. ";")
end

function writer:writeFunction(fn)
    self:writeLine("fn " .. self:fieldText(fn.name, "function name") .. " " ..
        self:fieldText(fn.params, "function params") .. ";")

    for _, instruction in ipairs(fn.body or {}) do
        if self:getFailed() then
            return
        end
        self:writeInstruction(instruction)
    end
end

function writer:writeProgram(program, file_path)
    self.file_path = file_path or self.file_path

    if not program then
        self:error("no program (writer:writeProgram)")
        return self
    end

    self:pushBack(__header)

    for _, name in ipairs(program.imports or {}) do
        if self:getFailed() then
            return self
        end
        self:writeLine("import " .. self:fieldText(name, "module name") .. ";")
    end

    for _, instruction in ipairs(program.globals or {}) do
        if self:getFailed() then
            return self
        end
        self:writeInstruction(instruction)
    end

    for _, fn in ipairs(program.body or {}) do
        if self:getFailed() then
            return self
        end
        self:writeFunction(fn)
    end

    return self
end

function writer:getFailed()
    return #self.errors ~= 0
end

function writer:getErrors()
    return self.errors
end

function writer:getText()
    return table.concat(self.buffer, "\n") .. "\n"
end

return _M
