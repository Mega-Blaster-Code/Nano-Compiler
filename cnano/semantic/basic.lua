local cnano = require("cnano")
local semantic_module = cnano.semantic_module

local color8 = cnano.color8

local KINDS = cnano.ASTkinds

local _M = {}

local semantic = {
    build = {}
}
semantic.__index = semantic

function _M.newSemantic()
    local self = setmetatable({}, semantic)

    self.AST = {}
    self.file_path = "?"

    self.modules = {}
    self.failedModules = {}
    self.toCompile = {}

    self.functions = {}
    self.scopes = {}
    self.currentFunction = nil

    self.errors = {}
    self.warns = {}

    self.done = false

    return self
end

function semantic:openScope()
    self.scopes[#self.scopes + 1] = {}
end

function semantic:closeScope()
    self.scopes[#self.scopes] = nil
end

function semantic:getVar(name)
    for i = #self.scopes, 1, -1 do
        local v = self.scopes[i][name]
        if v then
            return v
        end
    end
    return nil
end

function semantic:defineVar(name, _type)
    local scope = self.scopes[#self.scopes]
    if scope[name] then
        self:error("Already declared " .. name)
    end
    scope[name] = {
        name = name,
        type = _type
    }
end

function semantic:set(AST, file_path)
    self.AST = AST
    self.file_path = file_path or self.file_path
    self.scopes = {}
    self:openScope()
    return self
end

local function buildMessage(self, msg, level)
    local prev = color8.error
    color8.error = true

    local blue = color8.sfcolor(50, 150, 255)
    local red = color8.sfcolor(255, 0, 0)
    local orange = color8.sfcolor(255, 128, 0)
    local reset = color8.sreset()
    color8.error = prev

    local color = level == "ERROR" and red or orange

    return color .. level .. reset .. " ['" .. self.file_path .. "'] " .. blue .. reset .. "\n" .. msg .. "\n"
end

function semantic:error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg, "ERROR")
end

function semantic:warn(msg)
    self.warns[#self.warns + 1] = buildMessage(self, msg, "WARNING")
end

local numeric = {
    [KINDS.TYPE_INT] = true,
    [KINDS.TYPE_FLOAT] = true
}

local typeNames = {
    [KINDS.TYPE_INT] = "int",
    [KINDS.TYPE_FLOAT] = "float",
    [KINDS.TYPE_BOOL] = "bool",
    [KINDS.TYPE_STRING] = "string",
    [KINDS.TYPE_OPAQUE] = "opaque"
}

local function simple(kind)
    return {
        type = kind,
        node = {}
    }
end

local function typeName(t)
    if not t or not t.type then
        return "?"
    end
    if t.type == KINDS.TYPE_LIST then
        return "List<" .. typeName(t.node) .. ">"
    end
    if t.type == KINDS.TYPE_DYNAMIC then
        return "Dynamic<" .. typeName(t.node) .. ">"
    end
    return typeNames[t.type] or tostring(t.type)
end

local function isOpen(t)
    if type(t) ~= "table" or not t.type then
        return true
    end
    if t.type == KINDS.TYPE_EXTERN or t.type == KINDS.TYPE_GENERIC then
        return true
    end
    if t.type == KINDS.TYPE_LIST or t.type == KINDS.TYPE_DYNAMIC then
        return isOpen(t.node)
    end
    return false
end

function semantic:sameType(a, b)

    if not a or not b or not a.type or not b.type then
        return true
    end
    if a.type ~= b.type then
        return false
    end
    if a.type == KINDS.TYPE_LIST or a.type == KINDS.TYPE_DYNAMIC then
        return self:sameType(a.node, b.node)
    end
    return true
end

function semantic:expect(actual, expected, context)
    if actual and expected and not self:sameType(expected, actual) then
        self:error(context .. ": expected " .. typeName(expected) .. " received " .. typeName(actual))
        return false
    end
    return true
end

function semantic:inferLiteral(e, expected, containerKind)
    local element
    if expected and expected.type == containerKind and not isOpen(expected.node) then
        element = expected.node
    end

    for _, value in ipairs(e.values) do
        local t = self:infer(value, element)
        self:expect(t, element, "Incompatible element types")
        element = element or t
    end

    if not element then
        if #e.values == 0 then
            self:error("Can't infer the type of an empty literal")
        end
        return nil
    end

    return {
        type = containerKind,
        node = element,
        maxSize = containerKind == KINDS.TYPE_LIST and #e.values or nil
    }
end

function semantic:inferIndex(e)
    local t = self:infer(e.base)

    for _, op in ipairs(e.ops) do
        self:expect(self:infer(op.index), simple(KINDS.TYPE_INT), "List index")

        if t then
            if t.type ~= KINDS.TYPE_LIST then
                self:error("Indexing a non-list value " .. typeName(t))
                t = nil
            else
                local index = op.index.kind == KINDS.LITERAL_INT and tonumber(op.index.value)
                if index and t.maxSize and t.maxSize >= 0 and index >= t.maxSize then
                    self:error("List index out of bounds")
                end
                t = t.node
            end
        end
    end

    return t
end

function semantic:inferBinary(e)
    local op = e.operation
    local l = self:infer(e.left)
    local r = self:infer(e.right)

    if not l or not r then
        return nil
    end

    if op == "and" or op == "or" then
        local bool = simple(KINDS.TYPE_BOOL)
        self:expect(l, bool, "Operator '" .. op .. "'")
        self:expect(r, bool, "Operator '" .. op .. "'")
        return bool
    end

    if op == "==" or op == "!=" then
        self:expect(r, l, "Operator '" .. op .. "'")
        return simple(KINDS.TYPE_BOOL)
    end

    local arithmetic = op == "+" or op == "-" or op == "*" or op == "/" or op == "%"

    if not numeric[l.type] or not numeric[r.type] or (not arithmetic and l.type ~= r.type) then
        self:error("Operator '" .. op .. "' can't be used with " .. typeName(l) .. " and " .. typeName(r))
        return nil
    end

    if not arithmetic then
        return simple(KINDS.TYPE_BOOL)
    end

    if l.type == KINDS.TYPE_FLOAT or r.type == KINDS.TYPE_FLOAT or op == "/" then
        return simple(KINDS.TYPE_FLOAT)
    end

    return simple(KINDS.TYPE_INT)
end

function semantic:infer(e, expected)
    local kind = e.kind

    if kind == KINDS.LITERAL_INT then
        return simple(KINDS.TYPE_INT)
    elseif kind == KINDS.LITERAL_FLOAT then
        return simple(KINDS.TYPE_FLOAT)
    elseif kind == KINDS.LITERAL_BOOL then
        return simple(KINDS.TYPE_BOOL)
    elseif kind == KINDS.LITERAL_STRING then
        return simple(KINDS.TYPE_STRING)
    elseif kind == KINDS.LITERAL_LIST then
        return self:inferLiteral(e, expected, KINDS.TYPE_LIST)
    elseif kind == KINDS.LITERAL_DYNAMIC then
        return self:inferLiteral(e, expected, KINDS.TYPE_DYNAMIC)

    elseif kind == KINDS.VAR_REF then
        local v = self:getVar(e.name)
        if v and e.type then
            e.type = v.type
        end
        return v and v.type

    elseif kind == KINDS.ARRAY_INDEX or kind == KINDS.VAR_REF_FIELDS then
        return self:inferIndex(e)

    elseif kind == KINDS.BINARY_EXPRESSION then
        return self:inferBinary(e)

    elseif kind == KINDS.UNARY_EXPRESSION then
        local t = self:infer(e.expr)
        if e.operation == "not" or e.operation == "!" then
            local bool = simple(KINDS.TYPE_BOOL)
            self:expect(t, bool, "Operator '" .. e.operation .. "'")
            return bool
        end
        if t and not numeric[t.type] then
            self:error("Operator '" .. e.operation .. "' requires a numeric type, received " .. typeName(t))
            return nil
        end
        return t

    elseif kind == KINDS.CAST then
        local t = self:infer(e.value)
        if t and (not numeric[t.type] or not numeric[e.target.type]) then
            self:error("Can't cast from " .. typeName(t) .. " to " .. typeName(e.target))
        end
        return e.target

    elseif kind == KINDS.FUNCTION_CALL then
        local fn = self.functions[e.name]
        for i, arg in ipairs(e.args or {}) do
            local p = fn and fn.args[i]
            local t = self:infer(arg.expression, p and p.type)
            if p then
                self:expect(t, p.type, "Argument " .. i)
                arg.resolved_type = p.type
                arg.type = p.type.type
            end
        end
        return fn and fn.type

    elseif kind == KINDS.EXTERN_FUNCTION_CALL then
        local t = self:externCall(e)
        if not t and e.resolved and not e.resolved.type then
            self:error(e.module .. "." .. e.name .. " does not return a value")
        end
        return t
    end

    self:error("Can't get the type of " .. tostring(kind))
    return nil
end

function semantic:checkListSize(expected, actual, value)
    if expected.type ~= KINDS.TYPE_LIST then
        return true
    end

    local anySize = expected.maxSize < 0

    if value and value.kind == KINDS.LITERAL_LIST then
        if not anySize and #value.values ~= expected.maxSize then
            self:error("List size mismatch: expected " .. expected.maxSize .. " received " .. #value.values)
            return false
        end

        for _, element in ipairs(value.values) do
            if not self:checkListSize(expected.node, self:valueType(element), element) then
                return false
            end
        end

        return true
    end

    if not actual or actual.type ~= KINDS.TYPE_LIST then
        return true
    end

    if not anySize and actual.maxSize ~= expected.maxSize then
        self:error("List size mismatch: expected " .. expected.maxSize .. " received " .. tostring(actual.maxSize))
        return false
    end

    return self:checkListSize(expected.node, actual.node)
end

function semantic:externCall(branch)
    local mod = self.modules[branch.module]
    local fn = mod and mod.public[branch.name]

    if not fn then
        if mod then
            self:error("No public function " .. branch.name .. " in module " .. branch.module)
        end
        for _, arg in ipairs(branch.args or {}) do
            self:infer(arg.expression)
        end
        return nil
    end

    if #branch.args ~= #fn.args then
        self:error("Wrong argument count")
    end

    local element

    for i, arg in ipairs(branch.args) do
        local p = fn.args[i]
        local want = p and p.type
        local generic = want ~= nil and want.type == KINDS.TYPE_GENERIC
        if generic then
            want = element
        end

        local expression = arg.expression
        local actual = self:infer(expression, want)
        local anyDynamic = p ~= nil and p.type.type == KINDS.TYPE_DYNAMIC and not p.type.node.type

        if p and actual and (want or not generic) then
            if self:expect(actual, want, "Argument " .. i .. " of " .. branch.module .. "." .. branch.name) then
                local resolved = actual

                if anyDynamic then
                    element = actual.node
                elseif generic then
                    self:checkListSize(want, actual, expression)
                    resolved = want
                elseif mod.builtin then
                    if self:checkListSize(want, actual, expression) and not (want.maxSize and want.maxSize < 0) then
                        resolved = want
                    end
                elseif expression.kind == KINDS.LITERAL_LIST and want.maxSize and #expression.values > want.maxSize then
                    self:error("List too big")
                else
                    resolved = want
                end

                arg.resolved_type = resolved
                arg.type = resolved.type
            end
        end
    end

    local returnType = fn.type
    if returnType and returnType.type == KINDS.TYPE_GENERIC then
        returnType = element
        if not returnType then
            self:error("Can't resolve the generic type of " .. branch.module .. "." .. branch.name)
        end
    end

    branch.type = returnType
    branch.resolved = {
        module = branch.module,
        path = mod.path,
        builtin = mod.builtin,
        name = fn.name,
        mangled_name = fn.mangle_name,
        args = fn.args,
        type = fn.type
    }

    return returnType
end

function semantic.build.analyzeBody(self, body)
    for _, instruction in ipairs(body) do
        self:analyze(instruction)
    end
end

function semantic.build.analyzeProgram(self, branch)
    semantic.build.analyzeBody(self, branch.body)
end

function semantic.build.analyzeVarDeclaration(self, branch)
    local declared = branch.type

    if isOpen(declared) then
        local t = self:infer(branch.expression)
        if isOpen(t) then
            self:error("Failed to infer the type of " .. branch.name)
        else
            branch.type = t
        end
    else
        self:expect(self:infer(branch.expression, declared), declared, "Variable " .. branch.name)
    end

    self:defineVar(branch.name, branch.type)
end

function semantic.build.analyzeVarAssignment(self, branch)
    local target = self:infer(branch.target)
    self:expect(self:infer(branch.expression, target), target, "Assignment")
end

function semantic.build.analyzeIf(self, branch)
    self:openScope()
    self:expect(self:infer(branch.expression), simple(KINDS.TYPE_BOOL), "Condition")
    semantic.build.analyzeBody(self, branch.body)
    self:closeScope()
end

function semantic.build.analyzeFunction(self, branch)
    local previous = self.currentFunction
    self.currentFunction = branch

    self.functions[branch.name] = {
        name = branch.name,
        args = branch.args,
        type = branch.type
    }

    self:openScope()
    for _, arg in ipairs(branch.args) do
        self:defineVar(arg.name, arg.type)
    end
    semantic.build.analyzeBody(self, branch.body)
    self:closeScope()

    self.currentFunction = previous
end

function semantic.build.analyzeReturn(self, branch)
    local expected = self.currentFunction and self.currentFunction.type
    self:expect(self:infer(branch.expression, expected), expected, "Return")
end

function semantic.build.analyzeImport(self)
    if #self.scopes > 1 then
        self:error("Import inside scope")
    end
end

function semantic.build.analyzeCall(self, branch)

    if branch.kind == KINDS.EXTERN_FUNCTION_CALL then
        self:externCall(branch)
    else
        self:infer(branch)
    end
end

local function ignore()
end

local BUILD = {
    [KINDS.PROGRAM] = semantic.build.analyzeProgram,
    [KINDS.VAR_DECLARATION] = semantic.build.analyzeVarDeclaration,
    [KINDS.VAR_ASSIGNMENT] = semantic.build.analyzeVarAssignment,
    [KINDS.IF] = semantic.build.analyzeIf,
    [KINDS.WHILE] = semantic.build.analyzeIf,
    [KINDS.FUNCTION_DECLARATION] = semantic.build.analyzeFunction,
    [KINDS.RETURN] = semantic.build.analyzeReturn,
    [KINDS.IMPORT] = semantic.build.analyzeImport,
    [KINDS.FUNCTION_CALL] = semantic.build.analyzeCall,
    [KINDS.EXTERN_FUNCTION_CALL] = semantic.build.analyzeCall,
    [KINDS.BREAK] = semantic.build.ignore
}

function semantic:analyze(branch)
    local handler = BUILD[branch.kind]

    if handler then
        handler(self, branch)
    end

    if branch.kind == KINDS.PROGRAM then
        self.done = true
    end

    return 0, 0
end

function semantic:start(tree)
    semantic_module.start(self, tree)
    self:analyze(tree)
end

function semantic:clean()
end

function semantic:finished()
    return self.done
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
