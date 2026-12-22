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

local function list(element, maxSize)
    return {
        type = KINDS.VAR_LIST_TYPE,
        node = element,
        maxSize = maxSize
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

local inspect = require("C_inspect")
print(inspect(math))

--[[

floor
ceil
sqrt

asin
sin
sinh

acos
cos
cosh

atan
atan2
tan
tanh

rad
deg

inf
maxInt
minInt

exp
log
log10
pow


absFloat
absInt
minFloat
minInt
maxFloat
maxInt

PI
E

]]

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
_M.define("math", "maxInt", {}, INT)
_M.define("math", "minInt", {}, INT)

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




_M.define("io", "printInt", {{"value", INT}}, INT)
_M.define("io", "printFloat", {{"value", FLOAT}}, INT)
_M.define("io", "printString", {{"value", STRING}}, INT)
_M.define("io", "printBool", {{"value", BOOL}}, INT)

_M.define("prog", "argc", {}, INT)
_M.define("prog", "argv", {}, list(STRING, -1))

return _M
