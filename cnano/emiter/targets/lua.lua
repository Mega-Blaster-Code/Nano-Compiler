local inspect = require("inspect")
local cnano = require("cnano")
local color8 = cnano.color8
local KINDS = cnano.ASTkinds
local _M = {}

local function buildFunction(self, name, args, body)
    self:write("local function " .. name .. "(" .. (args or "") .. ")")
    self:openScope()
    self:newLine(true)
    body(self)
    self:closeScope()
    self:newLine(true, ";")
    self:write("end")
    self:newLine(true, ";")
end

local function buildReturn(self, name, args, expression)
    buildFunction(self, name, args, function(self)
        self:write("return " .. expression)
    end)
end

local function buildCall(self, name, args, expression)
    buildFunction(self, name, args, function(self)
        self:write(expression)
        self:newLine(true, ";")
        self:write("return 0")
    end)
end

local function buildMath(self, name, args, expression)
    buildReturn(self, name, args, expression)
end

local modules = {
    __init = function(self)
        buildFunction(self, "__nano_precolor8_fgcolor", "r, g, b", function(self)
            self:write("return string.format(\"\\027[38;2;%d;%d;%dm\", r, g, b)")
        end)
        buildFunction(self, "__nano_precolor8_reset", "", function(self)
            self:write("return \"\\27[0m\"")
        end)
        buildFunction(self, "__nano_preruntime_error", "msg, code", function(self)
            self:write(
                "io.stderr:write(__nano_precolor8_fgcolor(255, 0, 0) .. \"runtime error\" .. __nano_precolor8_reset() .. \":\\n\" .. msg .. \"\\n\\n\")")
            self:newLine(true, ";")
            self:write("os.exit(code or -1)")
        end)
        buildFunction(self, "__nano_dynamic_new", "tbl", function(self)
            self:write("local t_to_t = {")
            self:openScope()
            self:newLine(true)
            self:write("[\"string\"] = \"" .. KINDS.TYPE_STRING .. "\",")
            self:newLine(true)
            self:write("[\"boolean\"] = \"" .. KINDS.TYPE_BOOL .. "\",")
            self:closeScope()
            self:newLine(true)
            self:write("}")
            self:newLine(true, ";")

            self:write("if type(tbl) ~= \"table\" then")
            self:openScope()
            self:newLine(true)
            self:write("return tbl")
            self:closeScope()
            self:newLine(true, ";")
            self:write("end")
            self:newLine(true, ";")

            self:write("local f = {")
            self:openScope()
            self:newLine(true)
            self:write("selfType = \"" .. KINDS.TYPE_DYNAMIC .. "\",")
            self:newLine(true)
            self:write("inerType = \"" .. KINDS.TYPE_INT .. "\"")
            self:closeScope()
            self:newLine(true)
            self:write("}")
            self:newLine(true, ";")

            self:write("if tbl.selfType then")
            self:openScope()
            self:newLine(true, ";")
            self:write("f[1] = tbl")
            self:newLine(true, ";")
            self:write("f.size = #tbl")
            self:newLine(true, ";")
            self:write("f.inerType = tbl.selfType")
            self:newLine(true, ";")
            self:write("return f")
            self:closeScope()
            self:newLine(true, ";")
            self:write("end")
            self:newLine(true, ";")

            self:write("local inType = \"null\"")
            self:newLine(true, ";")

            self:write("for i, item in ipairs(tbl) do")
            self:openScope()
            self:newLine(true, ";")
            self:write("f[i] = item")
            self:newLine(true, ";")
            self:write("local itemType = type(item)")
            self:newLine(true, ";")

            self:write("if itemType == \"number\" then")
            self:openScope()
            self:newLine(true, ";")

            self:write("if math.type then")
            self:openScope()
            self:newLine(true, ";")
            self:write("inType = math.type(item) == \"integer\" and \"" .. KINDS.TYPE_INT .. "\" or \"" ..
                           KINDS.TYPE_FLOAT .. "\"")
            self:closeScope()
            self:newLine(true, ";")
            self:write("else")
            self:openScope()
            self:newLine(true, ";")
            self:write("inType = item % 1 == 0 and \"" .. KINDS.TYPE_INT .. "\" or \"" .. KINDS.TYPE_FLOAT .. "\"")
            self:closeScope()
            self:newLine(true, ";")
            self:write("end")

            self:closeScope()
            self:newLine(true, ";")
            self:write("elseif itemType == \"table\" then")
            self:openScope()
            self:newLine(true, ";")
            self:write("inType = item.selfType or \"" .. KINDS.TYPE_LIST .. "\"")
            self:closeScope()
            self:newLine(true, ";")
            self:write("else")
            self:openScope()
            self:newLine(true, ";")
            self:write("inType = t_to_t[itemType] or \"" .. KINDS.TYPE_OPAQUE .. "\"")
            self:closeScope()
            self:newLine(true, ";")
            self:write("end")

            self:closeScope()
            self:newLine(true, ";")
            self:write("end")
            self:newLine(true, ";")

            self:write("f.inerType = inType")
            self:newLine(true, ";")
            self:write("f.size = #tbl")
            self:newLine(true, ";")
            self:write("return f")
        end)
        buildFunction(self, "__nano_read_field", "object, field, label", function(self)
            self:write("local value = object[field]")
            self:newLine(true, ";")
            self:write("if value == nil then")
            self:openScope()
            self:newLine(true, ";")
            self:write("__nano_preruntime_error(\"read of empty field \" .. label, 2)")
            self:closeScope()
            self:newLine(true, ";")
            self:write("end")
            self:newLine(true, ";")
            self:write("return value")
        end)
    end,
    io = {
        printString = function(self, name)
            buildCall(self, name, "value", "io.stdout:write(value)")
        end,
        printInt = function(self, name)
            buildCall(self, name, "value", "io.stdout:write(value)")
        end,
        printFloat = function(self, name)
            buildCall(self, name, "value", "io.stdout:write(value)")
        end,
        printBool = function(self, name)
            buildCall(self, name, "value", "io.stdout:write(tostring(value))")
        end,
        printNewLine = function(self, name)
            buildCall(self, name, "", "io.stdout:write(\"\\n\")")
        end
    },
    math = {
        floor = function(self, name)
            buildMath(self, name, "value", "math.floor(value)")
        end,
        ceil = function(self, name)
            buildMath(self, name, "value", "math.ceil(value)")
        end,
        sqrt = function(self, name)
            buildMath(self, name, "value", "math.sqrt(value)")
        end,

        asin = function(self, name)
            buildMath(self, name, "value", "math.asin(value)")
        end,
        sin = function(self, name)
            buildMath(self, name, "value", "math.sin(value)")
        end,
        sinh = function(self, name)
            buildMath(self, name, "value", "(math.exp(value) - math.exp(-value)) / 2")
        end,

        acos = function(self, name)
            buildMath(self, name, "value", "math.acos(value)")
        end,
        cos = function(self, name)
            buildMath(self, name, "value", "math.cos(value)")
        end,
        cosh = function(self, name)
            buildMath(self, name, "value", "(math.exp(value) + math.exp(-value)) / 2")
        end,

        atan = function(self, name)
            buildMath(self, name, "value", "math.atan(value)")
        end,
        atan2 = function(self, name)
            buildMath(self, name, "y, x", "(math.atan2 or math.atan)(y, x)")
        end,
        tan = function(self, name)
            buildMath(self, name, "value", "math.tan(value)")
        end,
        tanh = function(self, name)
            buildMath(self, name, "value",
                "(math.tanh or function(v) local e = math.exp(-2 * math.abs(v)) local r = (1 - e) / (1 + e) if v < 0 then return -r end return r end)(value)")
        end,

        rad = function(self, name)
            buildMath(self, name, "degrees", "math.rad(degrees)")
        end,
        deg = function(self, name)
            buildMath(self, name, "radians", "math.deg(radians)")
        end,

        inf = function(self, name)
            buildMath(self, name, "", "math.huge")
        end,
        maxInteger = function(self, name)
            buildMath(self, name, "", "math.maxinteger or 9223372036854775807")
        end,
        minInteger = function(self, name)
            buildMath(self, name, "", "math.mininteger or (-9223372036854775807 - 1)")
        end,

        exp = function(self, name)
            buildMath(self, name, "value", "math.exp(value)")
        end,
        log = function(self, name)
            buildMath(self, name, "value", "math.log(value)")
        end,
        log10 = function(self, name)
            buildMath(self, name, "value", "(math.log10 or function(v) return math.log(v, 10) end)(value)")
        end,
        pow = function(self, name)
            buildMath(self, name, "base, exponent", "base ^ exponent")
        end,

        absFloat = function(self, name)
            buildMath(self, name, "value", "math.abs(value)")
        end,
        absInt = function(self, name)
            buildMath(self, name, "value", "math.abs(value)")
        end,
        minFloat = function(self, name)
            buildMath(self, name, "a, b", "math.min(a, b)")
        end,
        minInt = function(self, name)
            buildMath(self, name, "a, b", "math.min(a, b)")
        end,
        maxFloat = function(self, name)
            buildMath(self, name, "a, b", "math.max(a, b)")
        end,
        maxInt = function(self, name)
            buildMath(self, name, "a, b", "math.max(a, b)")
        end,

        PI = function(self, name)
            buildMath(self, name, "", "math.pi")
        end,
        E = function(self, name)
            buildMath(self, name, "", "math.exp(1)")
        end
    },
    prog = {
        argc = function(self, name)
            buildReturn(self, name, "", "#arg")
        end,
        argv = function(self, name)
            buildReturn(self, name, "", "arg")
        end,
        exit = function(self, name)
            buildFunction(self, name, "code", function(self)
                self:write("os.exit(code)")
            end)
        end
    },
    compiler = {
        language = function(self, name)
            buildReturn(self, name, "", "\"lua\"")
        end
    },
    stdlib = {
        __init = function(self)

            self:write("local __nano_unpack = table.unpack or unpack")
            self:newLine(true, ";")

            buildFunction(self, "__nano_packFloat", "value", function(self)
                self:write("if string.pack then")
                self:openScope()
                self:newLine(true)
                self:write("return string.pack(\"<d\", value)")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("local sign = (value < 0 or (value == 0 and 1 / value < 0)) and 1 or 0")
                self:newLine(true)
                self:write("value = math.abs(value)")
                self:newLine(true)
                self:write("local exponent, fraction = 0, 0")
                self:newLine(true)
                self:write("if value ~= value then")
                self:openScope()
                self:newLine(true)
                self:write("exponent, fraction = 2047, 2251799813685248")
                self:closeScope()
                self:newLine(true, ";")
                self:write("elseif value == math.huge then")
                self:openScope()
                self:newLine(true)
                self:write("exponent = 2047")
                self:closeScope()
                self:newLine(true, ";")
                self:write("elseif value ~= 0 then")
                self:openScope()
                self:newLine(true)
                self:write("local m, e = math.frexp(value)")
                self:newLine(true)
                self:write("if e - 1 >= -1022 then")
                self:openScope()
                self:newLine(true)
                self:write("exponent = e + 1022")
                self:newLine(true)
                self:write("fraction = math.floor((m * 2 - 1) * 4503599627370496 + 0.5)")
                self:newLine(true)
                self:write("if fraction >= 4503599627370496 then")
                self:openScope()
                self:newLine(true)
                self:write("fraction = 0")
                self:newLine(true)
                self:write("exponent = exponent + 1")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:closeScope()
                self:newLine(true, ";")
                self:write("else")
                self:openScope()
                self:newLine(true)
                self:write("fraction = math.floor(value / (2 ^ -1074) + 0.5)")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("local low = fraction % 4294967296")
                self:newLine(true)
                self:write("local high = math.floor(fraction / 4294967296)")
                self:newLine(true)
                self:write("high = high + exponent * 1048576 + sign * 2147483648")
                self:newLine(true)
                self:write("local bytes = {}")
                self:newLine(true)
                self:write("for i = 1, 4 do")
                self:openScope()
                self:newLine(true)
                self:write("bytes[i] = low % 256")
                self:newLine(true)
                self:write("low = math.floor(low / 256)")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("for i = 5, 8 do")
                self:openScope()
                self:newLine(true)
                self:write("bytes[i] = high % 256")
                self:newLine(true)
                self:write("high = math.floor(high / 256)")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return string.char(__nano_unpack(bytes))")
            end)

            buildFunction(self, "__nano_packInt", "value", function(self)
                self:write("if string.pack then")
                self:openScope()
                self:newLine(true)
                self:write("return string.pack(\"<i8\", value)")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("local bytes = {}")
                self:newLine(true)
                self:write("for i = 1, 8 do")
                self:openScope()
                self:newLine(true)
                self:write("local byte = value % 256")
                self:newLine(true)
                self:write("bytes[i] = byte")
                self:newLine(true)
                self:write("value = (value - byte) / 256")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return string.char(__nano_unpack(bytes))")
            end)

            buildFunction(self, "__nano_writeBytes", "opaque, index, data", function(self)
                self:write("if opaque.freed then")
                self:openScope()
                self:newLine(true)
                self:write("return 1")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("if index < 0 or index + #data > opaque.size then")
                self:openScope()
                self:newLine(true)
                self:write("return 2")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("for i = 1, #data do")
                self:openScope()
                self:newLine(true)
                self:write("opaque[index + i] = data:byte(i)")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return 0")
            end)

            buildFunction(self, "__nano_readBytes", "opaque, index, size", function(self)
                self:write("if opaque.freed then")
                self:openScope()
                self:newLine(true)
                self:write("return nil")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("if size < 0 or index < 0 or index + size > opaque.size then")
                self:openScope()
                self:newLine(true)
                self:write("return nil")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("local bytes = {}")
                self:newLine(true)
                self:write("for i = 1, size do")
                self:openScope()
                self:newLine(true)
                self:write("bytes[i] = string.char(opaque[index + i])")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return table.concat(bytes)")
            end)

            buildFunction(self, "__nano_unpackFloat", "data", function(self)
                self:write("if string.unpack then")
                self:openScope()
                self:newLine(true)
                self:write("return (string.unpack(\"<d\", data))")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("local b1, b2, b3, b4, b5, b6, b7, b8 = data:byte(1, 8)")
                self:newLine(true)
                self:write("local sign = b8 >= 128 and -1 or 1")
                self:newLine(true)
                self:write("local exponent = (b8 % 128) * 16 + math.floor(b7 / 16)")
                self:newLine(true)
                self:write("local fraction = b7 % 16")
                self:newLine(true)
                self:write("for _, byte in ipairs({b6, b5, b4, b3, b2, b1}) do")
                self:openScope()
                self:newLine(true)
                self:write("fraction = fraction * 256 + byte")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("if exponent == 2047 then")
                self:openScope()
                self:newLine(true)
                self:write("if fraction == 0 then")
                self:openScope()
                self:newLine(true)
                self:write("return sign * math.huge")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return 0 / 0")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("if exponent == 0 then")
                self:openScope()
                self:newLine(true)
                self:write("return sign * math.ldexp(fraction, -1074)")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return sign * math.ldexp(fraction + 4503599627370496, exponent - 1075)")
            end)

            buildFunction(self, "__nano_unpackInt", "data", function(self)
                self:write("if string.unpack then")
                self:openScope()
                self:newLine(true)
                self:write("return (string.unpack(\"<i8\", data))")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("local negative = data:byte(8) >= 128")
                self:newLine(true)
                self:write("local value = 0")
                self:newLine(true)
                self:write("for i = 8, 1, -1 do")
                self:openScope()
                self:newLine(true)
                self:write("local byte = data:byte(i)")
                self:newLine(true)
                self:write("if negative then")
                self:openScope()
                self:newLine(true)
                self:write("byte = 255 - byte")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("value = value * 256 + byte")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("if negative then")
                self:openScope()
                self:newLine(true)
                self:write("return -value - 1")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return value")
            end)
        end,
        alloc = function(self, name)
            buildFunction(self, name, "size", function(self)
                self:write("local tbl = {freed = false, size = size}")
                self:newLine(true)
                self:write("for i = 1, size do")
                self:openScope()
                self:newLine(true)
                self:write("tbl[i] = 0")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return tbl")
            end)
        end,
        free = function(self, name)
            buildFunction(self, name, "pointer", function(self)
                self:write("if pointer.freed then")
                self:openScope()
                self:newLine(true)
                self:write("__nano_preruntime_error(\"attempt to free freed memory\", 10)")
                self:newLine(true, ";")
                self:write("return 1")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("pointer.freed = true")
                self:newLine(true)
                self:write("return 0")
            end)
        end,
        sizeOfFloat = function(self, name)
            buildReturn(self, name, "", "8")
        end,
        sizeOfInt = function(self, name)
            buildReturn(self, name, "", "8")
        end,
        sizeOfString = function(self, name)
            buildReturn(self, name, "str", "#str")
        end,
        sizeOfBool = function(self, name)
            buildReturn(self, name, "", "1")
        end,
        writeFloat = function(self, name)
            buildFunction(self, name, "opaque, index, value", function(self)
                self:write("local result = __nano_writeBytes(opaque, index, __nano_packFloat(value))")
                self:newLine(true)
                self:write("if result ~= 0 then")
                self:openScope()
                self:newLine(true)
                self:write("__nano_preruntime_error(\"failed to write float: \" .. result .. \"\", 11)")
                self:newLine(true, ";")
                self:write("return result")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return 0")
            end)
        end,
        writeInt = function(self, name)
            buildFunction(self, name, "opaque, index, value", function(self)
                self:write("local result = __nano_writeBytes(opaque, index, __nano_packInt(value))")
                self:newLine(true)
                self:write("if result ~= 0 then")
                self:openScope()
                self:newLine(true)
                self:write("__nano_preruntime_error(\"failed to write int: \" .. result .. \"\", 12)")
                self:newLine(true, ";")
                self:write("return result")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return 0")
            end)
        end,
        writeString = function(self, name)
            buildFunction(self, name, "opaque, index, value", function(self)
                self:write("local result = __nano_writeBytes(opaque, index, value)")
                self:newLine(true)
                self:write("if result ~= 0 then")
                self:openScope()
                self:newLine(true)
                self:write("__nano_preruntime_error(\"failed to write string: \" .. result .. \"\", 13)")
                self:newLine(true, ";")
                self:write("return result")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return 0")
            end)
        end,
        writeBool = function(self, name)
            buildFunction(self, name, "opaque, index, value", function(self)
                self:write("local result = __nano_writeBytes(opaque, index, string.char(value and 1 or 0))")
                self:newLine(true)
                self:write("if result ~= 0 then")
                self:openScope()
                self:newLine(true)
                self:write("__nano_preruntime_error(\"failed to write bool: \" .. result .. \"\", 14)")
                self:newLine(true, ";")
                self:write("return result")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return 0")
            end)
        end,
        readFloat = function(self, name)
            buildFunction(self, name, "opaque, index", function(self)
                self:write("local result = __nano_readBytes(opaque, index, 8)")
                self:newLine(true)
                self:write("if not result then")
                self:openScope()
                self:newLine(true)
                self:write("__nano_preruntime_error(\"failed to read float\", 16)")
                self:newLine(true, ";")
                self:write("return 0")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return __nano_unpackFloat(result)")
            end)
        end,
        readInt = function(self, name)
            buildFunction(self, name, "opaque, index", function(self)
                self:write("local result = __nano_readBytes(opaque, index, 8)")
                self:newLine(true)
                self:write("if not result then")
                self:openScope()
                self:newLine(true)
                self:write("__nano_preruntime_error(\"failed to read int\", 17)")
                self:newLine(true, ";")
                self:write("return 0")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return __nano_unpackInt(result)")
            end)
        end,
        readString = function(self, name)
            buildFunction(self, name, "opaque, index, size", function(self)
                self:write("local result = __nano_readBytes(opaque, index, size)")
                self:newLine(true)
                self:write("if not result then")
                self:openScope()
                self:newLine(true)
                self:write("__nano_preruntime_error(\"failed to read string\", 18)")
                self:newLine(true, ";")
                self:write("return \"\"")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return result")
            end)
        end,
        readBool = function(self, name)
            buildFunction(self, name, "opaque, index", function(self)
                self:write("local result = __nano_readBytes(opaque, index, 1)")
                self:newLine(true)
                self:write("if not result then")
                self:openScope()
                self:newLine(true)
                self:write("__nano_preruntime_error(\"failed to read bool\", 19)")
                self:newLine(true, ";")
                self:write("return false")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return string.byte(result) ~= 0")
            end)
        end,
        getString = function(self, name)
            buildFunction(self, name, "opaque, index, size", function(self)
                self:write("index = index or 0")
                self:newLine(true)
                self:write("size = size or (opaque.size - index)")
                self:newLine(true)
                self:write("local result = __nano_readBytes(opaque, index, size)")
                self:newLine(true)
                self:write("if not result then")
                self:openScope()
                self:newLine(true)
                self:write("__nano_preruntime_error(\"failed to read string\", 15)")
                self:newLine(true, ";")
                self:write("return \"\"")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return result")
            end)
        end
    },
    str = {
        __init = function(self)

        end,

        len = function(self, name)
            buildReturn(self, name, "str", "#str")
        end,

        find = function(self, name)
            buildFunction(self, name, "str, substr", function(self)
                self:write("local pos = string.find(str, substr, 1, true)")
                self:newLine(true, ";")
                self:write("return (pos or 1) - 1")
            end)
        end,

        equal = function(self, name)
            buildReturn(self, name, "str1, str2", "str1 == str2")
        end,

		floatToString = function(self, name)
            buildReturn(self, name, "value", "tostring(value)")
        end,
		intToString = function(self, name)
            buildReturn(self, name, "value", "tostring(value)")
        end,
		boolToString = function(self, name)
            buildReturn(self, name, "value", "tostring(value)")
        end,

        empty = function(self, name)
            buildReturn(self, name, "str", "#str == 0")
        end,

        byte = function(self, name)
            buildReturn(self, name, "str, index", "(string.byte(str, index + 1) or 0)")
        end,

        char = function(self, name)
            buildReturn(self, name, "str", "string.char(str)")
        end,

        sub = function(self, name)
            buildReturn(self, name, "str, i, j", "string.sub(str, i + 1, j + 1)")
        end,

        peek = function(self, name)
            buildReturn(self, name, "str, index", "string.sub(str, index + 1, index + 1)")
        end,

        poke = function(self, name)
            buildReturn(self, name, "str, index, char",
                "string.sub(str, 1, index) .. char .. string.sub(str, index + 2)")
        end,

        insert = function(self, name)
            buildReturn(self, name, "str, index, char",
                "string.sub(str, 1, index) .. char .. string.sub(str, index + 1)")
        end,

        trimLeft = function(self, name)
            buildReturn(self, name, "str", "(string.gsub(str, \"^%s+\", \"\"))")
        end,

        trimRight = function(self, name)
            buildReturn(self, name, "str", "(string.gsub(str, \"%s+$\", \"\"))")
        end,

        trim = function(self, name)
            buildReturn(self, name, "str", "(string.gsub(str, \"^%s*(.-)%s*$\", \"%1\"))")
        end,

        upper = function(self, name)
            buildReturn(self, name, "str", "string.upper(str)")
        end,

        lower = function(self, name)
            buildReturn(self, name, "str", "string.lower(str)")
        end,

        replace = function(self, name)
            buildReturn(self, name, "str, old, new", "(string.gsub(str, old, function() return new end))")
        end,

        replaceFirst = function(self, name)
            buildReturn(self, name, "str, old, new", "(string.gsub(str, old, function() return new end, 1))")
        end,

        ["repeat"] = function(self, name)
            buildReturn(self, name, "str, amount", "string.rep(str, math.max(0, amount))")
        end,

        split = function(self, name)
            buildFunction(self, name, "str, delim", function(self)
                self:write("local result = {}")
                self:newLine(true, ";")
                self:write("if delim == \"\" then")
                self:openScope()
                self:newLine(true, ";")
                self:write("for i = 1, #str do")
                self:openScope()
                self:newLine(true, ";")
                self:write("result[#result + 1] = string.sub(str, i, i)")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return result")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("local start = 1")
                self:newLine(true, ";")
                self:write("while true do")
                self:openScope()
                self:newLine(true, ";")
                self:write("local pos = string.find(str, delim, start, true)")
                self:newLine(true, ";")
                self:write("if not pos then")
                self:openScope()
                self:newLine(true, ";")
                self:write("result[#result + 1] = string.sub(str, start)")
                self:newLine(true, ";")
                self:write("break")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("result[#result + 1] = string.sub(str, start, pos - 1)")
                self:newLine(true, ";")
                self:write("start = pos + #delim")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("local f = __nano_dynamic_new(result)")
                self:newLine(true, ";")
                self:newLine(true, ";")
                self:write("return f")
            end)
        end,

        cut = function(self, name)
            buildReturn(self, name, "str, index", "{string.sub(str, 1, index - 1), string.sub(str, index + 1)}")
        end,

        join = function(self, name)
            buildReturn(self, name, "str, sep, count", "table.concat(str, sep, 1, count)")
        end
    },
    dynamic = {
        __init = function(self)

        end,
        poke = function(self, name)
            buildFunction(self, name, "dynamic, index, value", function(self)
                self:write("local size = dynamic.size")
                self:newLine(true, ";")
                self:write("index = index + 1")
                self:newLine(true, ";")
                self:write("if index > size then")
                self:openScope()
                self:newLine(true)
                self:write("for i = (size + 1), index do")
                self:openScope()
                self:newLine(true)
                self:write("dynamic[i] = dynamic[size]")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("dynamic.size = index")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("dynamic[index] = value")
            end)
        end,
        peek = function(self, name)
            buildFunction(self, name, "dynamic, index", function(self)
                self:write("local size = dynamic.size")
                self:newLine(true, ";")
                self:write("index = index + 1")
                self:newLine(true, ";")
                self:write("if index > size then")
                self:openScope()
                self:newLine(true)
                self:write("for i = (size + 1), index do")
                self:openScope()
                self:newLine(true)
                self:write("dynamic[i] = dynamic[size]")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("dynamic.size = index")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return dynamic[index]")
            end)
        end,
        capacity = function(self, name)
            buildFunction(self, name, "dynamic", function(self)
                self:write("local size = dynamic.size")
                self:newLine(true, ";")
                self:write("return size")
            end)
        end,
        lenght = function(self, name)
            buildFunction(self, name, "dynamic", function(self)
                self:write("local size = dynamic.size")
                self:newLine(true, ";")
                self:write("return size")
            end)
        end,
        empty = function(self, name)
            buildFunction(self, name, "dynamic", function(self)
                self:write("local size = dynamic.size")
                self:newLine(true, ";")
                self:write("return size == 0")
            end)
        end,
        insert = function(self, name)
            buildFunction(self, name, "dynamic, index, value", function(self)
                self:write("local size = dynamic.size")
                self:newLine(true, ";")
                self:write("index = index + 1")
                self:newLine(true, ";")
                self:write("if index < 1 then")
                self:openScope()
                self:newLine(true)
                self:write("__nano_preruntime_error(\"attempt to insert at negative index: \" .. (index - 1))")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("if index > size then")
                self:openScope()
                self:newLine(true)
                self:write("for i = (size + 1), (index - 1) do")
                self:openScope()
                self:newLine(true)
                self:write("dynamic[i] = dynamic[size]")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("dynamic[index] = value")
                self:newLine(true, ";")
                self:write("dynamic.size = index")
                self:closeScope()
                self:newLine(true, ";")
                self:write("else")
                self:openScope()
                self:newLine(true)
                self:write("table.insert(dynamic, index, value)")
                self:newLine(true, ";")
                self:write("dynamic.size = size + 1")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("return 0")
            end)
        end
    }
}

local cnano = require("cnano")
local KINDS = cnano.ASTkinds

function _M.program(self, branch)
    for i, b in ipairs(branch.body) do
        _M._emit(self, b)
    end
end

local __type_to_name = {
    [KINDS.TYPE_INT] = "int",
    [KINDS.TYPE_FLOAT] = "float",
    [KINDS.TYPE_BOOL] = "bool",
    [KINDS.TYPE_STRING] = "string",
    [KINDS.TYPE_OPAQUE] = "opaque"
}

function _M.typeText(self, type)
    if not type then
        self:error("Expected type")
        return "<error>"
    end

    if type.type == KINDS.TYPE_LIST then
        local size = type.maxSize

        if not size or size < 0 then
            size = -1
        end

        return "List<" .. _M.typeText(self, type.node) .. ", " .. size .. ">"
    end

    if type.type == KINDS.TYPE_DYNAMIC then
        return "Dynamic<" .. _M.typeText(self, type.node) .. ">"
    end

    if type.type == KINDS.TYPE_STRUCT then
        return "Struct<" .. tostring(type.struct) .. ">"
    end

    local name = __type_to_name[type.type]

    if not name then
        self:error("Unknown type " .. tostring(type.type))
        return "<error>"
    end

    return name
end

local function isLiteral(kind)
    return kind == KINDS.LITERAL_INT or kind == KINDS.LITERAL_FLOAT or kind == KINDS.LITERAL_BOOL
end

local function isString(kind)
    return kind == KINDS.LITERAL_STRING
end

function _M.sameType(a, b)
    if not a or not b then
        return true
    end
    if a.type == KINDS.TYPE_EXTERN or b.type == KINDS.TYPE_EXTERN then
        return true
    end
    if a.type ~= b.type then
        return false
    end
    if a.type == KINDS.TYPE_LIST then
        return _M.sameType(a.node, b.node)
    end

    if a.type == KINDS.TYPE_DYNAMIC then
        return _M.sameType(a.node, b.node)
    end
    return true
end

local __lua_keywords = {}
for word in ([[and break do else elseif end false for function goto if in local nil not or repeat return then true
    until while]]):gmatch("%a+") do
    __lua_keywords[word] = true
end

local function fieldRead(object, node)
    return "__nano_read_field(" .. object .. ", \"" .. node.field .. "\", \"" .. node.label .. "\")"
end

local function fieldWrite(object, field)
    if __lua_keywords[field] then
        return object .. "[\"" .. field .. "\"]"
    end
    return object .. "." .. field
end

function _M.expression(self, expression)
    if isLiteral(expression.kind) then
        return tostring(expression.value)
    end

    if isString(expression.kind) then
        return "\"" .. expression.value .. "\""
    end

    if expression.kind == KINDS.VAR_REF then
        return expression.name
    end

    if expression.kind == KINDS.LITERAL_LIST then
        local values = expression.values
        local f = {}
        for i, v in ipairs(values) do
            f[#f + 1] = _M.expression(self, v)
        end
        return "{" .. table.concat(f, ", ") .. "}"
    end

    if expression.kind == KINDS.LITERAL_DYNAMIC then
        local values = expression.values
        local f = {}
        for i, v in ipairs(values) do
            f[#f + 1] = _M.expression(self, v)
        end
        return "__nano_dynamic_new({" .. table.concat(f, ", ") .. "})"
    end

    if expression.kind == KINDS.BINARY_EXPRESSION then
        local left = _M.expression(self, expression.left)
        local right = _M.expression(self, expression.right)
        local op = expression.operation
        if op == "!=" then
            op = "~="
        end

        local bothString = false
        if expression.left.type and expression.right.type then
            local l, r = expression.left.type, expression.right.type
            if _M.sameType(l, r) and l.type == KINDS.TYPE_STRING then
                bothString = true
            end
        end

        if bothString or isString(expression.left.kind) and isString(expression.right.kind) then
            io.stderr:write(color8.sfcolor(255, 128, 0) .. "Warning" .. color8.sreset() ..
                                ": Attempt to perform a binary expression on two strings.\n")
            io.stderr:write(
                "In some languages, a string is a pointer, so the expression may behave differently in other languages.\n")
            io.stderr:write("Use \"extern.str.equal\" as a safer alternative.")
        end

        return "(" .. left .. " " .. op .. " " .. right .. ")"
    end

    if expression.kind == KINDS.CAST then
        return _M.expression(self, expression.value)
    end

    if expression.kind == KINDS.FUNCTION_CALL then
        return _M.functionCall(self, expression, true)
    end

    if expression.kind == KINDS.LITERAL_STRUCT then
        local f = {}
        for _, entry in ipairs(expression.fields) do
            local key = entry.name
            if __lua_keywords[key] then
                key = "[\"" .. key .. "\"]"
            end
            f[#f + 1] = key .. " = " .. _M.expression(self, entry.expression)
        end
        return "{" .. table.concat(f, ", ") .. "}"
    end

    if expression.kind == KINDS.FIELD_ACCESS then
        local object = _M.expression(self, expression.base)
        if expression.base.kind == KINDS.LITERAL_STRUCT then
            object = "(" .. object .. ")"
        end
        return fieldRead(object, expression)
    end

    if expression.kind == KINDS.ARRAY_INDEX then
        local result = _M.expression(self, expression.base)
        if expression.base.kind == KINDS.LITERAL_STRUCT or expression.base.kind == KINDS.LITERAL_LIST then
            result = "(" .. result .. ")"
        end
        for _, v in ipairs(expression.ops) do
            result = result .. "[" .. _M.expression(self, v.index) .. " + 1 ]"
        end
        return result
    end

    if expression.kind == KINDS.UNARY_EXPRESSION then
        local op = expression.operation

        return "(" .. op .. " " .. _M.expression(self, expression.expr) .. ")"
    end

    self:error("Unknown expression " .. tostring(expression.kind))
    return "<error: unknown expression>"
end

function _M.writeTarget(self, target)
    if target.kind ~= KINDS.VAR_REF_FIELDS then
        return _M.expression(self, target)
    end

    local result = target.base.name
    local inStruct = false

    for i, v in ipairs(target.ops) do
        local key
        if v.kind == KINDS.STRUCT_FIELD_ACCESS then
            key = "\"" .. v.field .. "\""
        else

            key = _M.expression(self, v.index) .. " + 1"
        end

        if i < #target.ops and (inStruct or v.kind == KINDS.STRUCT_FIELD_ACCESS) then

            result = "__nano_write_field(" .. result .. ", " .. key .. ")"
        elseif v.kind == KINDS.STRUCT_FIELD_ACCESS then
            result = fieldWrite(result, v.field)
        else
            result = result .. "[" .. key .. " ]"
        end

        inStruct = inStruct or v.kind == KINDS.STRUCT_FIELD_ACCESS
    end

    return result
end

function _M.declareVariable(self, branch)
    local name = branch.name
    local expression = _M.expression(self, branch.expression)

    _M.typeText(self, branch.type)
    self:write("local " .. name)
    self:write(" = " .. tostring(expression))
    self:newLine(true, ";")
end

function _M.varAssignment(self, branch)
    local t = _M.writeTarget(self, branch.target)
    local e = _M.expression(self, branch.expression)

    self:write(t)
    self:write(" = " .. tostring(e))
    self:newLine(true, ";")
end

function _M.functionArguments(self, branch)
    local f = {}
    for i, v in ipairs(branch) do
        f[#f + 1] = v.name
    end
    return table.concat(f, ", ")
end

function _M.functionDeclaration(self, branch)
    local args = branch.args
    local body = branch.body
    local name = branch.name

    local fa = _M.functionArguments(self, args)

    if branch.private then
        self:write("local function " .. name)
    else
        self:write("function _M." .. name)
    end

    self:write("(" .. tostring(fa) .. ")")
    self:openScope()
    if #body ~= 0 then
        self:newLine(true)
    end

    for i, b in ipairs(body) do
        _M._emit(self, b)
    end

    self:closeScope()
    self:newLine(true)
    self:write("end")
    self:newLine(true, ";")
end

function _M.functuionReturn(self, branch)
    local expression = _M.expression(self, branch.expression)

    self:write("return " .. tostring(expression))
    self:newLine(true, ";")
end

function _M._if(self, branch)
    local expression = _M.expression(self, branch.expression)

    local body = branch.body

    self:write("if " .. tostring(expression) .. " then")
    self:openScope()
    if #body ~= 0 then
        self:newLine(true)
    end

    for i, b in ipairs(body) do
        _M._emit(self, b)
    end

    self:closeScope()
    self:newLine(true)
    self:write("end")
    self:newLine(true, ";")
end

function _M._while(self, branch)
    local expression = _M.expression(self, branch.expression)

    local body = branch.body

    self:write("while " .. tostring(expression) .. " do")
    self:openScope()
    if #body ~= 0 then
        self:newLine(true)
    end

    for i, b in ipairs(body) do
        _M._emit(self, b)
    end

    self:closeScope()
    self:newLine(true)
    self:write("end")
    self:newLine(true, ";")
end

function _M.functionCall(self, branch, write)
    local pre = self.moduleFunctions[branch.name] and "_M." or ""

    local f = {}
    for _, v in ipairs(branch.args) do
        f[#f + 1] = _M.expression(self, v.expression)
    end

    local call = pre .. branch.name .. "(" .. table.concat(f, ", ") .. ")"

    if write then
        return call
    end

    self:write(call)
    self:newLine(true, ";")
end

function _M._break(self, branch)
    self:write("do break end")
    self:newLine(true, ";")
end

local BUILD = {
    [KINDS.PROGRAM] = _M.program,
    [KINDS.VAR_DECLARATION] = _M.declareVariable,
    [KINDS.FUNCTION_DECLARATION] = _M.functionDeclaration,
    [KINDS.VAR_ASSIGNMENT] = _M.varAssignment,
    [KINDS.RETURN] = _M.functuionReturn,
    [KINDS.IF] = _M._if,
    [KINDS.WHILE] = _M._while,
    [KINDS.FUNCTION_CALL] = _M.functionCall,
    [KINDS.BREAK] = _M._break
}

function _M._emit(self, tree)
    local func = BUILD[tree.kind]
    if not func then
        self:error("Unknown AST kind " .. tostring(tree.kind))
        return
    end

    func(self, tree)
end

function _M.getModuleFunctionName(self, mangled_name)
    for i, functions in ipairs(self.ast.externs) do
        if functions.mangled_name == mangled_name then
            return functions.name
        end
    end
    self:error("Failed to get function name \"" .. mangled_name .. "\"")
    return "<error>"
end

function _M.getModuleFunctionMangledName(self, name, module)
    for _, func in ipairs(self.ast.externs) do
        if func.name == name and func.module == module then
            return func.mangled_name
        end
    end
    self:error("Failed to get function name \"" .. module .. "." .. name .. "\"")
    return "<error>"
end

function _M.loadModules(self)
    if modules.__init then
        modules.__init(self)
    end

    local requirements = self.ast.module.requirements

    local names = {}
    for k in pairs(requirements) do
        names[#names + 1] = k
    end
    table.sort(names)

    for _, k in ipairs(names) do
        local module = modules[k]

        if module then
            if module.__init then
                module.__init(self)
            end

            for _, func in ipairs(requirements[k]) do
                local build = module[func]
                if build then
                    build(self, _M.getModuleFunctionMangledName(self, func, k))
                else
                    self:error("Failed to load function \"" .. func .. "\" from module \"" .. k .. "\"")
                end
            end
        end
    end
end

local function readsField(node)
    return node.kind == KINDS.FIELD_ACCESS
end

local function writesThroughField(node)
    if node.kind ~= KINDS.VAR_REF_FIELDS then
        return false
    end
    for i = 1, #node.ops - 1 do
        if node.ops[i].kind == KINDS.STRUCT_FIELD_ACCESS then
            return true
        end
    end
    return false
end

local function anyNode(node, predicate)
    if predicate(node) then
        return true
    end
    for _, value in pairs(node) do
        if type(value) == "table" and anyNode(value, predicate) then
            return true
        end
    end
    return false
end

local function buildFieldRead(self)

end

local function buildFieldWrite(self)
    buildFunction(self, "__nano_write_field", "object, field", function(self)
        self:write("local value = object[field]")
        self:newLine(true)
        self:write("if value == nil then")
        self:openScope()
        self:newLine(true)
        self:write("value = {}")
        self:newLine(true, ";")
        self:write("object[field] = value")
        self:closeScope()
        self:newLine(true, ";")
        self:write("end")
        self:newLine(true, ";")
        self:write("return value")
    end)
end

function _M.emit(self, ast, program)
    self.moduleFunctions = {}
    for _, b in ipairs(ast.body) do
        if b.kind == KINDS.FUNCTION_DECLARATION and not b.private then
            self.moduleFunctions[b.name] = true
        end
    end
    _M.loadModules(self)
    if anyNode(ast.body, readsField) then
        buildFieldRead(self)
    end
    if anyNode(ast.body, writesThroughField) then
        buildFieldWrite(self)
    end
    self:write("local _M = {extern = {}}")
    self:newLine(true, ";")
    _M._emit(self, ast)

    self:write("function _M.call(name, ...)")
    self:openScope()
    self:newLine(true)
    self:write("local nameToMangled = {}")
    self:newLine(true, ";")
    for k, v in pairs(ast.module.public) do
        self:write("nameToMangled[\"" .. k .. "\"] = _M." .. v.mangle_name .. "")
        self:newLine(true, ";")
    end
    self:write("local func = nameToMangled[name]")
    self:newLine(true, ";")
    self:write("if not func then")
    self:openScope()
    self:newLine(true)
    self:write("return nil, \"the function \" .. name .. \" is not declared in the script\"")
    self:closeScope()
    self:newLine(true, ";")
    self:write("end")
    self:newLine(true, ";")
    self:write("local ok, result = pcall(func, ...)")
    self:newLine(true, ";")
    self:write("if not ok then")
    self:openScope()
    self:newLine(true)
    self:write("__nano_preruntime_error(result, 1)")
    self:closeScope()
    self:newLine(true, ";")
    self:write("end")
    self:newLine(true, ";")
    self:write("return result")
    self:closeScope()
    self:newLine(true, ";")
    self:write("end")
    self:newLine(true, ";")

    self:write("return _M")
end

return _M
