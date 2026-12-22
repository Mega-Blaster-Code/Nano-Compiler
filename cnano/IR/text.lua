-- Writes the IR tree as text, in the IR.inano format.
-- The text always starts with $nano$.
--
-- Every IR instruction is exactly one line, so a jump offset is a number of
-- lines, counted from the jump itself (jif +7 lands 7 lines below the jif).
local cnano = require("cnano")
local IRKINDS = cnano.IRkinds
local KINDS = cnano.ASTkinds

local _M = {}

_M.HEADER = "$nano$"

local typeNames = {
    [KINDS.TYPE_INT] = "int",
    [KINDS.TYPE_FLOAT] = "float",
    [KINDS.TYPE_BOOL] = "bool",
    [KINDS.TYPE_STRING] = "string"
}

local function typeText(t)
    if t.type == KINDS.VAR_LIST_TYPE then
        local size = t.maxSize
        if not size or size < 0 then
            size = -1 -- any size
        end
        return "List<" .. typeText(t.node) .. ", " .. size .. ">"
    end
    return typeNames[t.type] or error("IR text: unknown type " .. tostring(t.type))
end
_M.typeText = typeText

local function operandText(o)
    local kind = o.kind

    if kind == IRKINDS.REGISTER then
        return (o.global and "%g" or "%r") .. o.id
    elseif kind == KINDS.LITERAL_STRING then
        return '"' .. o.value .. '"'
    elseif kind == KINDS.LITERAL_LIST then
        local items = {}
        for i, v in ipairs(o.values) do
            items[i] = operandText(v)
        end
        return "[" .. table.concat(items, ", ") .. "]"
    elseif kind == KINDS.LITERAL_INT or kind == KINDS.LITERAL_FLOAT or kind == KINDS.LITERAL_BOOL then
        return o.value
    end

    error("IR text: unknown operand " .. tostring(kind))
end
_M.operandText = operandText

-- declaring form (infix) and in place form (mnemonic) of the binary operators
local binary = {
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
_M.binary = binary

local function offset(n)
    return string.format("%+d", n)
end

local line = {}

line[IRKINDS.DECLARE] = function(i)
    return operandText(i.dest) .. " " .. typeText(i.dest.type) .. " " .. operandText(i.init)
end

line[IRKINDS.MOVE] = function(i)
    return "mov " .. operandText(i.dest) .. " " .. operandText(i.src)
end

line[IRKINDS.BINARY] = function(i)
    local mnemonic = binary[i.op]
    if i.declare then
        return
            operandText(i.dest) .. " " .. typeText(i.dest.type) .. " " .. operandText(i.left) .. " " .. i.op .. " " ..
                operandText(i.right)
    end
    return mnemonic .. " " .. operandText(i.dest) .. " " .. operandText(i.left) .. " " .. operandText(i.right)
end

-- unary, cast and index share the same shape: <mnemonic> operands...
local function mnemonicLine(i, mnemonic, ...)
    local operands = {}
    for n, o in ipairs({...}) do
        operands[n] = operandText(o)
    end
    operands = table.concat(operands, " ")

    if i.declare then
        return operandText(i.dest) .. " " .. typeText(i.dest.type) .. " " .. mnemonic .. " " .. operands
    end
    return mnemonic .. " " .. operandText(i.dest) .. " " .. operands
end

line[IRKINDS.UNARY] = function(i)
    return mnemonicLine(i, i.op, i.operand)
end

line[IRKINDS.CAST] = function(i)
    return mnemonicLine(i, "cast", i.operand)
end

line[IRKINDS.INDEX] = function(i)
    return mnemonicLine(i, "index", i.list, i.index)
end

line[IRKINDS.STORE] = function(i)
    return "store " .. operandText(i.list) .. " " .. operandText(i.index) .. " " .. operandText(i.value)
end

line[IRKINDS.PUSH] = function(i)
    return "push " .. operandText(i.value)
end

line[IRKINDS.POP] = function(i)
    return "pop " .. (i.dest and operandText(i.dest) or "void")
end

line[IRKINDS.CALL] = function(i)
    return "call " .. i.name
end

line[IRKINDS.EXCALL] = function(i)
    return "excall " .. i.module .. " " .. i.name
end

line[IRKINDS.RETURN] = function()
    return "return"
end

line[IRKINDS.JMP] = function(i)
    return "jmp " .. offset(i.offset)
end

line[IRKINDS.JIF] = function(i)
    return "jif " .. operandText(i.cond) .. " " .. offset(i.offset)
end

function _M.instruction(i)
    local build = line[i.kind]
    if not build then
        error("IR text: unknown instruction " .. tostring(i.kind))
    end
    return build(i) .. ";"
end

function _M.generate(program)
    local out = {_M.HEADER}

    for _, name in ipairs(program.imports) do
        out[#out + 1] = "import " .. name .. ";"
    end

    for _, i in ipairs(program.globals) do
        out[#out + 1] = _M.instruction(i)
    end

    for _, fn in ipairs(program.body) do
        out[#out + 1] = "fn " .. fn.name .. " " .. fn.params .. ";"
        for _, i in ipairs(fn.body) do
            out[#out + 1] = _M.instruction(i)
        end
    end

    return table.concat(out, "\n") .. "\n"
end

return _M
