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

function semantic:sameType(a, b)
    if not a or not b then
        return true
    end
    if a.type == KINDS.TYPE_EXTERN or b.type == KINDS.TYPE_EXTERN then
        return true
    end
    if a.type ~= b.type then
        return false
    end
    if a.type == KINDS.VAR_LIST_TYPE then
        return self:sameType(a.node, b.node)
    end
    return true
end

function semantic:check(branch, expected)
    local kind = branch.kind

    if kind == KINDS.EXTERN_FUNCTION_CALL then
        local t = self:externCall(branch)
        if t and expected and not self:sameType(t, expected) then
            self:error("Type mismatch")
        end

    elseif kind == KINDS.LITERAL_LIST then
        for _, v in ipairs(branch.values) do
            self:check(v, expected and expected.node)
        end

    elseif kind == KINDS.FUNCTION_CALL then
        local fn = self.functions[branch.name]
        for i, arg in ipairs(branch.args or {}) do
            local p = fn and fn.args[i]
            self:check(arg.expression, p and p.type)
        end

    elseif kind == KINDS.BINARY_EXPRESSION then
        self:check(branch.left)
        self:check(branch.right)

    elseif kind == KINDS.UNARY_EXPRESSION then
        self:check(branch.expr)

    elseif kind == KINDS.CAST then
        self:check(branch.value)

    elseif kind == KINDS.ARRAY_INDEX then
        self:check(branch.base)
        for _, op in ipairs(branch.ops) do
            self:check(op.index)
        end
    end
end

function semantic:valueType(value, fallback)
    local kind = value.kind

    if kind == KINDS.VAR_REF or kind == KINDS.ARRAY_INDEX then
        return self:targetType(value)
    elseif kind == KINDS.FUNCTION_CALL then
        local fn = self.functions[value.name]
        return fn and fn.type
    elseif kind == KINDS.CAST then
        return value.target
    end

    return fallback
end

function semantic:checkListSize(expected, actual, value)
    if expected.type ~= KINDS.VAR_LIST_TYPE then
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

    if not actual or actual.type ~= KINDS.VAR_LIST_TYPE then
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

    if not mod then
        for _, arg in ipairs(branch.args or {}) do
            self:check(arg.expression)
        end
        return nil
    end

    local fn = mod.public[branch.name]
    if not fn then
        self:error("No public function " .. branch.name .. " in module " .. branch.module)
        for _, arg in ipairs(branch.args or {}) do
            self:check(arg.expression)
        end
        return nil
    end

    if #branch.args ~= #fn.args then
        self:error("Wrong argument count")
    end

    for i, arg in ipairs(branch.args) do
        local p = fn.args[i]
        self:check(arg.expression, p and p.type)

        if p then
            local expression = arg.expression
            if not self:sameType(arg.resolved_type, p.type) then
                self:error("Argument type mismatch")
            elseif mod.builtin then
                if self:checkListSize(p.type, arg.resolved_type, expression) and
                    not (p.type.maxSize and p.type.maxSize < 0) then
                    arg.resolved_type = p.type
                end
            elseif expression.kind == KINDS.LITERAL_LIST and p.type.maxSize and #expression.values > p.type.maxSize then
                self:error("List too big")
            else
                arg.resolved_type = p.type
            end
        end
    end

    branch.type = fn.type
    branch.resolved = {
        module = branch.module,
        path = mod.path,
        builtin = mod.builtin,
        name = fn.name,
        mangled_name = fn.mangle_name,
        args = fn.args,
        type = fn.type
    }

    return fn.type
end

function semantic:targetType(t)
    if t.kind == KINDS.VAR_REF then
        local v = self:getVar(t.name)
        return v and v.type
    end
    local ty = self:targetType(t.base)
    for _ in ipairs(t.ops) do
        ty = ty and ty.node
    end
    return ty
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
    self:check(branch.expression, branch.type)
    self:defineVar(branch.name, branch.type)
end

function semantic.build.analyzeVarAssignment(self, branch)
    self:check(branch.expression, self:targetType(branch.target))
end

function semantic.build.analyzeIf(self, branch)
    self:openScope()
    self:check(branch.expression)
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
    self:check(branch.expression, self.currentFunction and self.currentFunction.type)
end

function semantic.build.analyzeImport(self)
    if #self.scopes > 1 then
        self:error("Import inside scope")
    end
end

function semantic.build.analyzeCall(self, branch)
    self:check(branch)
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
