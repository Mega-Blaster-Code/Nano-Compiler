local cnano = require("cnano")

local IRKINDS = cnano.IRkinds
local color8 = cnano.color8
local KINDS = cnano.ASTkinds

local __magic = "$nano$"

local __version = 1

local __opcodes = {
    declare = 0x01,
    mov = 0x02,

    add = 0x10,
    sub = 0x11,
    mul = 0x12,
    div = 0x13,
    mod = 0x14,
    eq = 0x15,
    ne = 0x16,
    lt = 0x17,
    le = 0x18,
    gt = 0x19,
    ge = 0x1A,

    neg = 0x20,
    ["not"] = 0x21,
    cast = 0x22,

    index = 0x30,
    store = 0x31,
    push = 0x32,
    pop = 0x33,

    call = 0x40,
    excall = 0x41,
    ["return"] = 0x42,
    jmp = 0x43,
    jif = 0x44
}

local __type_to_code = {
    [KINDS.TYPE_INT] = 0x01,
    [KINDS.TYPE_FLOAT] = 0x02,
    [KINDS.TYPE_BOOL] = 0x03,
    [KINDS.TYPE_STRING] = 0x04,
    [KINDS.TYPE_OPAQUE] = 0x05
}

local __list_type_code = 0x06

local __operand_tags = {
    none = 0x00,
    register = 0x01,
    global = 0x02,
    constant = 0x03,
    opaque = 0x04,
    list = 0x05
}

local __constant_tags = {
    int = 0x01,
    float = 0x02,
    bool = 0x03,
    string = 0x04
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

local __unary = {
    ["-"] = "neg",
    ["!"] = "not",
    ["neg"] = "neg",
    ["not"] = "not"
}

local function packU8(n)
    return string.char(n)
end

local function packU32(n)
    n = n % 4294967296

    return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216))
end

local function packDouble(v)
    if string.pack then
        return string.pack("<d", v)
    end

    if v ~= v then
        return string.char(0, 0, 0, 0, 0, 0, 248, 127)
    end

    local sign = 0

    if v < 0 or (v == 0 and 1 / v < 0) then
        sign = 1
        v = -v
    end

    local mantissa, exponent = 0, 0

    if v == math.huge then
        exponent = 2047
    elseif v ~= 0 then
        local m, e = math.frexp(v)
        exponent = e + 1022

        if exponent <= 0 then
            mantissa = m * 2 ^ (52 + exponent)
            exponent = 0
        else
            mantissa = (m * 2 - 1) * 2 ^ 52
        end
    end

    local bytes = {}

    for i = 1, 6 do
        bytes[i] = mantissa % 256
        mantissa = math.floor(mantissa / 256)
    end

    bytes[7] = (exponent % 16) * 16 + mantissa
    bytes[8] = sign * 128 + math.floor(exponent / 16)

    return string.char((table.unpack or unpack)(bytes))
end

local function isInteger(n, min, max)
    return type(n) == "number" and n % 1 == 0 and n >= min and n <= max
end

local _M = {}

local writer = {}
writer.__index = writer

function _M.newWriter()
    local self = setmetatable({}, writer)

    self.file_path = "?"
    self:reset()

    return self
end

function writer:reset()
    self.buffer = {}
    self.errors = {}
    self.constants = {}
    self.constantIds = {}
    self.functionIds = {}
    self.trace = {}
    self.line = 1
end

local function buildMessage(self, msg, level)
    local prevError = color8.error
    color8.error = true

    local blue = color8.sfcolor(50, 150, 255)
    local red = color8.sfcolor(255, 0, 0)
    local reset = color8.sreset()

    color8.error = prevError

    return string.format("%s%s%s ['%s'] %sline:%s column:%s%s\n%s\n\n", red, level, reset, self.file_path, blue,
        self.line, -1, reset, msg)
end

local function buildContext(words)
    local prevError = color8.error
    color8.error = true

    local teal = color8.sfcolor(0, 128, 128)
    local red = color8.sfcolor(255, 0, 0)
    local reset = color8.sreset()

    color8.error = prevError

    local textParts, markParts = {}, {}

    for i, word in ipairs(words) do
        local isError = word:find("?", 1, true) == 1
        textParts[i] = word
        markParts[i] = (isError and red or teal) .. string.rep(isError and "^" or "-", #word)
    end

    return reset .. table.concat(textParts, " ") .. "\n" .. table.concat(markParts, teal .. "-") .. reset
end

function writer:error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg, "ERROR")
end

function writer:fail(msg, what)
    self:note("?" .. what)
    self:error(msg)
end

function writer:note(word)
    self.trace[#self.trace + 1] = tostring(word)
end

function writer:pushBack(content)
    local buffer = self.buffer
    buffer[#buffer + 1] = content
end

function writer:constantId(tag, payload)
    local entry = packU8(__constant_tags[tag]) .. payload
    local id = self.constantIds[entry]

    if not id then
        id = #self.constants
        self.constants[id + 1] = entry
        self.constantIds[entry] = id
    end

    return id
end

function writer:stringId(value)
    return self:constantId("string", packU32(#value) .. value)
end

function writer:writeName(value, field)
    if type(value) ~= "string" then
        self:fail("Expected " .. field, field)
        return
    end

    self:note(value)
    self:pushBack(packU32(self:stringId(value)))
end

function writer:writeOffset(offset)
    if not isInteger(offset, -2147483648, 2147483647) then
        self:fail("Expected a number offset but received " .. tostring(offset), "offset")
        return
    end

    self:note(string.format("%+d", offset))
    self:pushBack(packU32(offset))
end

function writer:writeType(type_)
    if not type_ then
        self:fail("Expected type", "type")
        return
    end

    if type_.type == KINDS.VAR_LIST_TYPE then
        local size = type_.maxSize

        if not size or size < 0 then
            size = -1
        end

        self:note("List")
        self:pushBack(packU8(__list_type_code))
        self:writeType(type_.node)
        self:pushBack(packU32(size))
        return
    end

    local code = __type_to_code[type_.type]

    if not code then
        self:fail("Unknown type " .. tostring(type_.type), "type")
        return
    end

    self:note("type:" .. code)
    self:pushBack(packU8(code))
end

function writer:writeConstant(tag, payload, shown)
    self:note(shown)
    self:pushBack(packU8(__operand_tags.constant) .. packU32(self:constantId(tag, payload)))
end

function writer:writeOperand(operand)
    if not operand then
        self:fail("Expected operand", "operand")
        return
    end

    local kind = operand.kind
    local value = operand.value

    if kind == IRKINDS.REGISTER then
        local id = tonumber(operand.id)

        if not isInteger(id, 0, 4294967295) then
            self:fail("Expected register id", "register")
            return
        end

        self:note((operand.global and "%g" or "%r") .. id)
        self:pushBack(packU8(operand.global and __operand_tags.global or __operand_tags.register) .. packU32(id))

    elseif kind == KINDS.LITERAL_INT then
        local n = tonumber(value)

        if not isInteger(n, -2147483648, 2147483647) then
            self:fail("Expected a 32-bit int but received " .. tostring(value), "int")
            return
        end

        self:writeConstant("int", packU32(n), value)

    elseif kind == KINDS.LITERAL_FLOAT then
        local n = tonumber(value)

        if not n then
            self:fail("Expected a float but received " .. tostring(value), "float")
            return
        end

        self:writeConstant("float", packDouble(n), value)

    elseif kind == KINDS.LITERAL_BOOL then
        local text = tostring(value)

        if text ~= "true" and text ~= "false" then
            self:fail("Expected a bool but received " .. text, "bool")
            return
        end

        self:writeConstant("bool", packU8(text == "true" and 1 or 0), text)

    elseif kind == KINDS.LITERAL_STRING then
        if type(value) ~= "string" then
            self:fail("Expected string value", "string")
            return
        end

        self:writeConstant("string", packU32(#value) .. value, '"' .. value .. '"')

    elseif kind == KINDS.LITERAL_OPAQUE then
        self:note("%opaque%")
        self:pushBack(packU8(__operand_tags.opaque))

    elseif kind == KINDS.LITERAL_LIST then
        local values = operand.values or {}

        self:note("[" .. #values .. "]")
        self:pushBack(packU8(__operand_tags.list) .. packU32(#values))

        for i = 1, #values do
            self:writeOperand(values[i])
        end

    else
        self:fail("Unknown operand " .. tostring(kind), "operand")
    end
end

function writer:writeOpcode(name)
    self:note(name)
    self:pushBack(packU8(__opcodes[name]))
end

function writer:writeDest(instruction, mnemonic, needsType)
    self:writeOpcode(mnemonic)
    self:pushBack(packU8(instruction.declare and 1 or 0))

    if instruction.declare or needsType then
        self:writeType((instruction.dest or {}).type)
    end

    self:writeOperand(instruction.dest)
end

function writer:writeBody(instruction)
    local kind = instruction.kind

    if kind == IRKINDS.DECLARE then
        self:writeOpcode("declare")
        self:writeType((instruction.dest or {}).type)
        self:writeOperand(instruction.dest)
        self:writeOperand(instruction.init)

    elseif kind == IRKINDS.MOVE then
        self:writeOpcode("mov")
        self:writeOperand(instruction.dest)
        self:writeOperand(instruction.src)

    elseif kind == IRKINDS.BINARY then
        local mnemonic = __binary[instruction.op]

        if not mnemonic then
            self:fail("Unknown operator " .. tostring(instruction.op), "operator")
            return
        end

        self:writeDest(instruction, mnemonic)
        self:writeOperand(instruction.left)
        self:writeOperand(instruction.right)

    elseif kind == IRKINDS.UNARY then
        local mnemonic = __unary[instruction.op]

        if not mnemonic then
            self:fail("Unknown operator " .. tostring(instruction.op), "operator")
            return
        end

        self:writeDest(instruction, mnemonic)
        self:writeOperand(instruction.operand)

    elseif kind == IRKINDS.CAST then
        self:writeDest(instruction, "cast", true)
        self:writeOperand(instruction.operand)

    elseif kind == IRKINDS.INDEX then
        self:writeDest(instruction, "index")
        self:writeOperand(instruction.list)
        self:writeOperand(instruction.index)

    elseif kind == IRKINDS.STORE then
        self:writeOpcode("store")
        self:writeOperand(instruction.list)
        self:writeOperand(instruction.index)
        self:writeOperand(instruction.value)

    elseif kind == IRKINDS.PUSH then
        self:writeOpcode("push")
        self:writeOperand(instruction.value)

    elseif kind == IRKINDS.POP then
        self:writeOpcode("pop")

        if instruction.dest then
            self:writeOperand(instruction.dest)
        else
            self:note("void")
            self:pushBack(packU8(__operand_tags.none))
        end

    elseif kind == IRKINDS.CALL then
        self:writeOpcode("call")

        local id = self.functionIds[instruction.name]

        if not id then
            self:fail("Unknown function " .. tostring(instruction.name), "function")
            return
        end

        self:note(instruction.name)
        self:pushBack(packU32(id))

    elseif kind == IRKINDS.EXCALL then
        self:writeOpcode("excall")
        self:writeName(instruction.module, "module name")
        self:writeName(instruction.name, "function name")

    elseif kind == IRKINDS.RETURN then
        self:writeOpcode("return")

    elseif kind == IRKINDS.JMP then
        self:writeOpcode("jmp")
        self:writeOffset(instruction.offset)

    elseif kind == IRKINDS.JIF then
        self:writeOpcode("jif")
        self:writeOperand(instruction.cond)
        self:writeOffset(instruction.offset)

    else
        self:fail("Unknown instruction " .. tostring(kind), "instruction")
    end
end

function writer:writeLine(emit)
    local first = #self.errors + 1
    self.trace = {}
    self.line = self.line + 1

    emit()

    for i = first, #self.errors do
        self.errors[i] = self.errors[i] .. buildContext(self.trace)
    end
end

function writer:writeInstruction(instruction)
    self:writeLine(function()
        self:writeBody(instruction)
    end)
end

function writer:writeFunction(fn)
    local body = fn.body or {}

    self:writeLine(function()
        self:note("fn")
        self:writeName(fn.name, "function name")

        local params = fn.params

        if type(params) == "table" then
            params = #params
        end

        if not isInteger(params, 0, 4294967295) then
            self:fail("Expected function params", "params")
            return
        end

        self:note(params)
        self:pushBack(packU32(params))
    end)

    self:pushBack(packU32(#body))

    for _, instruction in ipairs(body) do
        if self:getFailed() then
            return
        end
        self:writeInstruction(instruction)
    end
end

function writer:collectFunctions(functions)
    for i, fn in ipairs(functions) do
        if fn.name ~= nil then
            if self.functionIds[fn.name] then
                self:error("Duplicate function " .. tostring(fn.name))
            end

            self.functionIds[fn.name] = i - 1
        end
    end
end

function writer:writeProgram(program, file_path)
    self:reset()
    self.file_path = file_path or self.file_path

    if not program then
        self:error("no program (writer:writeProgram)")
        return self
    end

    local imports = program.imports or {}
    local globals = program.globals or {}
    local functions = program.body or {}

    self:collectFunctions(functions)

    self:pushBack(packU32(#imports))

    for _, name in ipairs(imports) do
        if self:getFailed() then
            return self
        end
        self:writeLine(function()
            self:note("import")
            self:writeName(name, "module name")
        end)
    end

    self:pushBack(packU32(#globals))

    for _, instruction in ipairs(globals) do
        if self:getFailed() then
            return self
        end
        self:writeInstruction(instruction)
    end

    self:pushBack(packU32(#functions))

    for _, fn in ipairs(functions) do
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

function writer:getBytes()
    if self:getFailed() then
        return nil
    end

    return __magic .. packU8(__version) .. packU32(#self.constants) .. table.concat(self.constants) ..
               table.concat(self.buffer)
end

return _M
