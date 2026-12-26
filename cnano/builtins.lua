local cnano = require("cnano")
local KINDS = cnano.ASTkinds

local _M = {}

local modules = {}
local symbols = {}

local function scalar(kind)
    return {
        type = kind,
        node = {}
    }
end

local INT = scalar(KINDS.TYPE_INT)
local FLOAT = scalar(KINDS.TYPE_FLOAT)
local STRING = scalar(KINDS.TYPE_STRING)
local BOOL = scalar(KINDS.TYPE_BOOL)
local OPAQUE = scalar(KINDS.TYPE_OPAQUE)
local GENERIC = scalar(KINDS.TYPE_GENERIC)
local DYNAMIC = scalar(KINDS.TYPE_DYNAMIC)

local function list(element, maxSize)
    return {
        type = KINDS.TYPE_LIST,
        node = element,
        maxSize = maxSize
    }
end

local function dynamic(element)
    return {
        type = KINDS.TYPE_DYNAMIC,
        node = element,
    }
end

function _M.define(module, name, params, return_type)
    local mod = modules[module]
    if not mod then
        mod = {
            name = module,
            public = {}
        }
        modules[module] = mod
    end

    local args = {}
    for i, p in ipairs(params) do
        args[i] = {
            kind = KINDS.ARG_DEF,
            name = p[1],
            type = p[2]
        }
    end

    local fn = {
        module = module,
        name = name,
        mangle_name = "__nano_" .. module .. "_" .. name,
        args = args,
        type = return_type
    }

    mod.public[name] = fn
    symbols[fn.mangle_name] = fn
end

function _M.isBuiltin(module)
    return modules[module] ~= nil
end

function _M.getModule(module)
    return modules[module]
end

function _M.getSymbol(mangled_name)
    return symbols[mangled_name]
end

_M.define("math", "floor", {{"value", FLOAT}}, FLOAT)
_M.define("math", "ceil", {{"value", FLOAT}}, FLOAT)
_M.define("math", "sqrt", {{"value", FLOAT}}, FLOAT)

_M.define("math", "asin", {{"value", FLOAT}}, FLOAT)
_M.define("math", "sin", {{"value", FLOAT}}, FLOAT)
_M.define("math", "sinh", {{"value", FLOAT}}, FLOAT)

_M.define("math", "acos", {{"value", FLOAT}}, FLOAT)
_M.define("math", "cos", {{"value", FLOAT}}, FLOAT)
_M.define("math", "cosh", {{"value", FLOAT}}, FLOAT)

_M.define("math", "atan", {{"value", FLOAT}}, FLOAT)
_M.define("math", "atan2", {{"y", FLOAT}, {"x", FLOAT}}, FLOAT)
_M.define("math", "tan", {{"value", FLOAT}}, FLOAT)
_M.define("math", "tanh", {{"value", FLOAT}}, FLOAT)

_M.define("math", "rad", {{"degrees", FLOAT}}, FLOAT)
_M.define("math", "deg", {{"radians", FLOAT}}, FLOAT)

_M.define("math", "inf", {}, FLOAT)
_M.define("math", "maxInteger", {}, INT)
_M.define("math", "minInteger", {}, INT)

_M.define("math", "exp", {{"value", FLOAT}}, FLOAT)
_M.define("math", "log", {{"value", FLOAT}}, FLOAT)
_M.define("math", "log10", {{"value", FLOAT}}, FLOAT)
_M.define("math", "pow", {{"base", FLOAT}, {"exponent", FLOAT}}, FLOAT)

_M.define("math", "absFloat", {{"value", FLOAT}}, FLOAT)
_M.define("math", "absInt", {{"value", INT}}, INT)
_M.define("math", "minFloat", {{"a", FLOAT}, {"b", FLOAT}}, FLOAT)
_M.define("math", "minInt", {{"a", INT}, {"b", INT}}, INT)
_M.define("math", "maxFloat", {{"a", FLOAT}, {"b", FLOAT}}, FLOAT)
_M.define("math", "maxInt", {{"a", INT}, {"b", INT}}, INT)

_M.define("math", "PI", {}, FLOAT)
_M.define("math", "E", {}, FLOAT)

_M.define("io", "printNewLine", {}, INT)
_M.define("io", "printInt", {{"value", INT}}, INT)
_M.define("io", "printFloat", {{"value", FLOAT}}, INT)
_M.define("io", "printString", {{"value", STRING}}, INT)
_M.define("io", "printBool", {{"value", BOOL}}, INT)

_M.define("prog", "argc", {}, INT)
_M.define("prog", "argv", {}, list(STRING, -1))
_M.define("prog", "exit", {{"code", INT}})

_M.define("compiler", "language", {}, STRING)
_M.define("vm", "language", {}, STRING)

_M.define("str", "len", {{"str", STRING}}, INT)
_M.define("str", "find", {{"substr", STRING}, {"str", STRING}}, INT)
_M.define("str", "equal", {{"str1", STRING}, {"str2", STRING}}, BOOL)
_M.define("str", "empty", {{"str1", STRING}}, BOOL)
_M.define("str", "byte", {{"str", STRING}, {"index", INT}}, INT)
_M.define("str", "char", {{"str", INT}}, STRING)
_M.define("str", "sub", {{"str", STRING}, {"i", INT}, {"j", INT}}, STRING)
_M.define("str", "peek", {{"str", STRING}, {"index", INT}}, STRING)
_M.define("str", "poke", {{"str", STRING}, {"index", INT}, {"char", STRING}}, STRING)
_M.define("str", "insert", {{"str", STRING}, {"index", INT}, {"char", STRING}}, STRING)
_M.define("str", "trimLeft", {{"str", STRING}}, STRING)
_M.define("str", "trimRight", {{"str", STRING}}, STRING)
_M.define("str", "trim", {{"str", STRING}}, STRING)
_M.define("str", "upper", {{"str", STRING}}, STRING)
_M.define("str", "lower", {{"str", STRING}}, STRING)
_M.define("str", "replace", {{"str", STRING}, {"old", STRING}, {"new", STRING}}, STRING)
_M.define("str", "replaceFirst", {{"str", STRING}, {"old", STRING}, {"new", STRING}}, STRING)
_M.define("str", "repeat", {{"str", STRING}, {"amount", INT}}, STRING)
_M.define("str", "split", {{"str", STRING}, {"delim", STRING}}, dynamic(STRING))
_M.define("str", "cut", {{"str", STRING}, {"index", STRING}}, list(STRING, 2))
_M.define("str", "join", {{"str", list(STRING, -1)}, {"sep", STRING}, {"count", INT}}, STRING)
_M.define("str", "intToString", {{"value", INT}}, STRING)
_M.define("str", "floatToString", {{"value", FLOAT}}, STRING)
_M.define("str", "boolToString", {{"value", BOOL}}, STRING)

_M.define("dynamic", "poke", {{"ls", DYNAMIC}, {"index", INT}, {"value", GENERIC}}, INT)
_M.define("dynamic", "peek", {{"ls", DYNAMIC}, {"index", INT}}, GENERIC)
_M.define("dynamic", "empty", {{"ls", DYNAMIC}}, BOOL)
_M.define("dynamic", "insert", {{"ls", DYNAMIC}, {"index", INT}, {"value", GENERIC}}, INT)
_M.define("dynamic", "capacity", {{"ls", DYNAMIC}}, INT)
_M.define("dynamic", "lenght", {{"ls", DYNAMIC}}, INT)
_M.define("dynamic", "free", {{"ls", DYNAMIC}}, INT)

_M.define("stdlib", "alloc", {{"size", INT}}, OPAQUE)
_M.define("stdlib", "free", {{"pointer", OPAQUE}}, INT)
_M.define("stdlib", "sizeOfFloat", {}, INT) -- 8 bytes
_M.define("stdlib", "sizeOfInt", {}, INT) -- 8 bytes
_M.define("stdlib", "sizeOfString", {{"str", STRING}}, INT) -- size of string in bytes
_M.define("stdlib", "sizeOfBool", {}, INT) -- 1 byte
_M.define("stdlib", "writeFloat", {{"opaque", OPAQUE}, {"index", INT}, {"value", FLOAT}}, INT) -- 8 bytes
_M.define("stdlib", "writeInt", {{"opaque", OPAQUE}, {"index", INT}, {"value", INT}}, INT) -- 8 bytes
_M.define("stdlib", "writeString", {{"opaque", OPAQUE}, {"index", INT}, {"value", STRING}}, INT) -- 1 char = 1 byte
_M.define("stdlib", "writeBool", {{"opaque", OPAQUE}, {"index", INT}, {"value", BOOL}}, INT) -- 1 byte

_M.define("stdlib", "readFloat", {{"opaque", OPAQUE}, {"index", INT}}, FLOAT) -- 8 bytes
_M.define("stdlib", "readInt", {{"opaque", OPAQUE}, {"index", INT}}, INT) -- 8 bytes
_M.define("stdlib", "readString", {{"opaque", OPAQUE}, {"index", INT}, {"size", INT}}, STRING) -- 1 char = 1 byte
_M.define("stdlib", "readBool", {{"opaque", OPAQUE}, {"index", INT}}, BOOL) -- 1 byte
_M.define("stdlib", "getString", {{"opaque", OPAQUE}}, STRING)

--[[
core:filessytem
core:time
core:random
core:os
core:network
core:iport
]]

return _M
