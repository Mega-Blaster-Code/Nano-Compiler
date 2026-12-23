local inspect = require("inspect")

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
        self:newLine(true)
        self:write("return 0")
    end)
end

local function buildMath(self, name, args, expression)
    buildReturn(self, name, args, expression)
end

local modules = {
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
            buildCall(self, name, "value", "io.stdout:write(value)")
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
            buildMath(self, name, "value", "math.sinh(value)")
        end,

        acos = function(self, name)
            buildMath(self, name, "value", "math.acos(value)")
        end,
        cos = function(self, name)
            buildMath(self, name, "value", "math.cos(value)")
        end,
        cosh = function(self, name)
            buildMath(self, name, "value", "math.cosh(value)")
        end,

        atan = function(self, name)
            buildMath(self, name, "value", "math.atan(value)")
        end,
        atan2 = function(self, name)
            buildMath(self, name, "y, x", "math.atan(y, x)")
        end,
        tan = function(self, name)
            buildMath(self, name, "value", "math.tan(value)")
        end,
        tanh = function(self, name)
            buildMath(self, name, "value", "math.tanh(value)")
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
            buildMath(self, name, "", "math.maxinteger or " .. math.maxinteger)
        end,
        minInteger = function(self, name)
            buildMath(self, name, "", "math.mininteger or " .. math.mininteger)
        end,

        exp = function(self, name)
            buildMath(self, name, "value", "math.exp(value)")
        end,
        log = function(self, name)
            buildMath(self, name, "value", "math.log(value)")
        end,
        log10 = function(self, name)
            buildMath(self, name, "value", "math.log10(value)")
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
    lib = {
        alloc = function(self, name)
            buildFunction(self, name, "size", function(self)
                self:write("local tbl = {freed = false}")
                self:newLine(true)
                self:write("for i = 1, size, 1 do")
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
                self:write("if opaque.freed then")
                self:openScope()
                self:newLine(true)
				self:write("io.stderr:write(\"attemp to write to a freed memory\\n\")")
				self:newLine(true, ";")
                self:write("return 1")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("opaque[index + 1] = value")
                self:newLine(true)
                self:write("return 0")
            end)
        end,
        writeInt = function(self, name)
            buildFunction(self, name, "opaque, index, value", function(self)
                self:write("if opaque.freed then")
                self:openScope()
                self:newLine(true)
				self:write("io.stderr:write(\"attemp to write to a freed memory\\n\")")
				self:newLine(true, ";")
                self:write("return 1")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("opaque[index + 1] = value")
                self:newLine(true)
                self:write("return 0")
            end)
        end,
        writeString = function(self, name)
            buildFunction(self, name, "opaque, index, value", function(self)
                self:write("if opaque.freed then")
                self:openScope()
                self:newLine(true)
				self:write("io.stderr:write(\"attemp to write to a freed memory\\n\")")
				self:newLine(true, ";")
                self:write("return 1")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("opaque[index + 1] = value")
                self:newLine(true)
                self:write("return 0")
            end)
        end,
        writeBool = function(self, name)
            buildFunction(self, name, "opaque, index, value", function(self)
                self:write("if opaque.freed then")
                self:openScope()
                self:newLine(true)
				self:write("io.stderr:write(\"attemp to write to a freed memory\\n\")")
				self:newLine(true, ";")
                self:write("return 1")
                self:closeScope()
                self:newLine(true, ";")
                self:write("end")
                self:newLine(true, ";")
                self:write("opaque[index + 1] = value")
                self:newLine(true)
                self:write("return 0")
            end)
        end,
        getString = function(self, name)
            buildReturn(self, name, "opaque", "table.concat(opaque)")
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

    if type.type == KINDS.VAR_LIST_TYPE then
        local size = type.maxSize

        if not size or size < 0 then
            size = -1
        end

        return "List<" .. _M.typeText(self, type.node) .. ", " .. size .. ">"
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

function _M.expression(self, expression)
    if isLiteral(expression.kind) then
        return expression.value
    end

    if expression.kind == KINDS.LITERAL_STRING then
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

    if expression.kind == KINDS.BINARY_EXPRESSION then
        local left = _M.expression(self, expression.left)
        local right = _M.expression(self, expression.right)
        local op = expression.operation
        return "(" .. left .. " " .. op .. " " .. right .. ")"
    end

    if expression.kind == KINDS.CAST then
        return _M.expression(self, expression.value)
    end

    if expression.kind == KINDS.FUNCTION_CALL then
        return _M.functionCall(self, expression, true)
    end

    if expression.kind == KINDS.ARRAY_INDEX or expression.kind == KINDS.VAR_REF_FIELDS then
        local ops = expression.ops
        local f = {}
        for i, v in ipairs(ops) do
            f[#f + 1] = "[" .. _M.expression(self, v.index) .. "]"
        end
        return _M.expression(self, expression.base) .. table.concat(f)
    end

    if expression.kind == KINDS.UNARY_EXPRESSION then
        local expr = expression.expr
        local op = expression.operation
        return "(" .. op .. _M.expression(self, expression.expr) .. ")"
    end

    self:error("Unknown expression " .. expression.kind)
    return "<error: unknown expression>"
end

function _M.declareVariable(self, branch)
    local name = branch.name
    local type = branch.type
    local expression = _M.expression(self, branch.expression, type)
    local ttype = _M.typeText(self, type)
    self:write("local " .. name)
    self:write(" = " .. tostring(expression))
    self:newLine(true, ";")
end

function _M.varAssignment(self, branch)
    local target = branch.target
    local expression = branch.expression

    local t = _M.expression(self, target)

    local e = _M.expression(self, expression)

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

    if not branch.private and name == "main" then
        self:write("function _M." .. name)
    else
        self:write("local function " .. name)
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
    local name = branch.name
    local f = {}
    for i, v in ipairs(branch.args) do
        f[#f + 1] = _M.expression(self, v.expression)
    end
    if not write then
        self:write(name .. "(" .. table.concat(f, ", ") .. ")")
        self:newLine(true, ";")
    else
        return name .. "(" .. table.concat(f, ", ") .. ")"
    end
end

local BUILD = {
    [KINDS.PROGRAM] = _M.program,
    [KINDS.VAR_DECLARATION] = _M.declareVariable,
    [KINDS.FUNCTION_DECLARATION] = _M.functionDeclaration,
    [KINDS.VAR_ASSIGNMENT] = _M.varAssignment,
    [KINDS.RETURN] = _M.functuionReturn,
    [KINDS.IF] = _M._if,
    [KINDS.WHILE] = _M._while,
    [KINDS.FUNCTION_CALL] = _M.functionCall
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

function _M.getModuleFunctionMangledName(self, name)
    for i, functions in ipairs(self.ast.externs) do
        if functions.name == name then
            return functions.mangled_name
        end
    end
    self:error("Failed to get function name \"" .. name .. "\"")
    return "<error>"
end

function _M.loadModules(self)
    for k, v in pairs(self.ast.module.requirements) do
        for i, func in ipairs(v) do
            local f = modules[k]
            if f then
                f = f[func]
                if not f then
                    self:error("Failed to load function \"" .. func .. "\" from module \"" .. k .. "\"")
                    return
                end
                local mname = _M.getModuleFunctionMangledName(self, func)
                f(self, mname)
            else
                self:error("unknown module \"" .. k .. "\"")
                return
            end
        end
    end
end

function _M.emit(self, ast, program)
    _M.loadModules(self)
    self:write("local _M = {}")
    self:newLine(true, ";")
    _M._emit(self, ast)
    self:write("return _M")
end

return _M
