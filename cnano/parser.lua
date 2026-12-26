local inspect = require("C_inspect")

local cnano = require("cnano")

local NUMBER_OF_RANDOM_CHARS = 16

local color8 = cnano.color8

local KINDS = cnano.ASTkinds

local builtin = cnano.builtins

local TOKENS, MATCHES
do
    local INFO = cnano.tokens
    TOKENS, MATCHES = INFO.tokens, INFO.matches
end

local __types = {TOKENS.TYPE_INT, TOKENS.TYPE_FLOAT, TOKENS.TYPE_BOOL, TOKENS.TYPE_STRING, TOKENS.TYPE_LIST,
                 TOKENS.TYPE_OPAQUE, TOKENS.TYPE_DYNAMIC, TOKENS.STRUCT}

local __name_to_type = {
    ["bool"] = KINDS.TYPE_BOOL,
    ["int"] = KINDS.TYPE_INT,
    ["float"] = KINDS.TYPE_FLOAT,
    ["string"] = KINDS.TYPE_STRING,
    ["opaque"] = KINDS.TYPE_OPAQUE
}

local __numbers = {TOKENS.NUMBER_INT, TOKENS.NUMBER_FLOAT}

local __math_priority_1 = {TOKENS.OR}

local __math_priority_2 = {TOKENS.AND}

local __math_priority_3 = {TOKENS.EQUAL_COMPARISON, TOKENS.GREATER_EQUAL, TOKENS.GREATER, TOKENS.LESS_EQUAL,
                           TOKENS.LESS, TOKENS.DIFFERENT}

local __math_priority_4 = {TOKENS.ADD, TOKENS.SUB}

local __math_priority_5 = {TOKENS.DIV, TOKENS.MUL, TOKENS.MOD}

local __math_unary = {TOKENS.SUB, TOKENS.NOT}

local __type_display = {
    [KINDS.TYPE_INT] = "int",
    [KINDS.TYPE_FLOAT] = "float",
    [KINDS.TYPE_BOOL] = "bool",
    [KINDS.TYPE_STRING] = "string",
    [KINDS.TYPE_OPAQUE] = "opaque"
}

local function typeName(t)
    if type(t) ~= "table" then
        return tostring(t)
    end
    if t.type == KINDS.TYPE_LIST then
        return "List<" .. typeName(t.node) .. ">"
    end
    if t.type == KINDS.TYPE_DYNAMIC then
        return "Dynamic<" .. typeName(t.node) .. ">"
    end
    if t.type == KINDS.TYPE_STRUCT then
        return "Struct<" .. (t.module and (t.module .. ".") or "") .. tostring(t.struct) .. ">"
    end
    return __type_display[t.type] or tostring(t.type)
end

local function findField(def, name)
    for _, field in ipairs(def.fields) do
        if field.name == name then
            return field
        end
    end
    return nil
end

local _M = {}

local parser = {}
parser.__index = parser

function _M.newParser()
    local self = setmetatable({}, parser)

    self.tokens = {}
    self.size = 0
    self.pointer = 1
    self.file_path = "?"

    self.line = 0
    self.column = 0

    self.buffer = {
        kind = KINDS.PROGRAM,
        body = {},
        module = {
            name = nil,
            public = {},
            structs = {},
            structImports = {},
            requirements = {},
            prequirements = {}
        }
    }

    self.ids = {}

    self.scopes = {self.buffer.body}

    self.errors = {}
    self.warns = {}
    self.operations = 0

    self.eof_checked = false

    return self
end

function parser:newId()
    while true do
        local id = math.random(0, 4294967295)
        if not self.ids[id] then
            return id
        end
    end
end

function parser:set(tokens, file_path)
    self.eof_checked = false
    self.tokens = tokens
    self.size = #tokens
    self.pointer = 1
    self.file_path = file_path or self.file_path
    if self.size == 0 then
        self:error("no tokens (parser:set)")
    end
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
    local yellow = color8.sfcolor(255, 128, 0)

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
            markParts[#markParts + 1] = (isError and (level == "ERROR" and red or yellow) or teal) ..
                                            string.rep(isError and "^" or "-", #buf)
        end
    end

    color8.error = prevError

    local line = line or errToken and errToken.line or -1
    local column = column or errToken and errToken.column or -1

    local color = color8.sfcolor(255, 0, 0)
    if level == "WARNING" then
        color = yellow
    elseif level == "ERROR" then
        color = color8.sfcolor(255, 0, 0)
    else
        color = color8.sfcolor(128, 128, 128)
    end

    local header = string.format("%s%s%s ['%s'] %sline:%s column:%s%s\n%s\n\n", color, level, reset, self.file_path,
        blue, line, column, reset, msg)

    return header .. table.concat(textParts) .. "\n" .. table.concat(markParts) .. reset
end

function parser:error(msg)
    -- error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg, "ERROR")
end

function parser:warn(msg, line, column)
    self.warns[#self.warns + 1] = buildMessage(self, msg, "WARNING", line, column)
end

function parser:Epeek(off)
    self.operations = self.operations + 1
    local f = self.tokens[self.pointer + (off or 0)]
    if not f then
        self:EOFError()
        return self.tokens[1] -- fallback to not crash but will result in error
    end
    return f
end

function parser:peek(off)
    self.operations = self.operations + 1
    return self.tokens[self.pointer + (off or 0)]
end

function parser:isWhileScope()
    for i = #self.scopes, 1, -1 do
        local ls = self.scopes[i]
        if ls._from_while then
            return true
        end
    end
    return false
end

function parser:defineVar(var)
    local ls = self:getLocalScope()
    ls._vars = ls._vars or {}
    ls._vars[var.name] = var
    var.id = self:newId()
    ls._vars[var.name]._was_used = {
        used = false,
        line = self.line,
        column = self.column
    }
end

function parser:getVar(name)
    for i = #self.scopes, 1, -1 do
        local ls = self.scopes[i]
        ls._vars = ls._vars or {}
        local _vars = ls._vars
        if _vars[name] then
            if _vars[name] then
                _vars[name]._was_used = _vars[name]._was_used or {}
                _vars[name]._was_used.used = true
            end

            return _vars[name]
        end
    end
    return nil
end

function parser:setReturnType(type)
    self._return_type = type
end

function parser:getReturnType()
    return self._return_type
end

local function randomChars(n)
    local t = {}
    for i = 1, n do
        t[#t + 1] = string.char(math.random(0, 1) == 1 and math.random(65, 90) or math.random(97, 122))
    end
    return table.concat(t)
end

function parser:mangleName(name)
    return randomChars(NUMBER_OF_RANDOM_CHARS) .. "_" .. name .. "_" .. randomChars(NUMBER_OF_RANDOM_CHARS)
end

function parser:defineFunc(fn)
    self._funcs = self._funcs or {}
    self._mfuncs = self._mfuncs or {}
    local newName = self:mangleName(fn.name)
    if self._structs and self._structs[fn.name] then
        self:error("Function " .. fn.name .. " has the same name as a struct")
        return
    end
    if self._mfuncs[fn.name] then
        self:error("Function " .. fn.name .. " already declared")
        return
    end
    if fn.name == "main" then
        newName = "main"
    end
    self._mfuncs[fn.name] = newName
    fn.name = newName
    self._funcs[newName] = fn
end

function parser:getFunc(name)
    self._mfuncs = self._mfuncs or {}
    self._funcs = self._funcs or {}
    return self._funcs[self._mfuncs[name] or name]
end

-- structs declared in this module, by source name and by mangled name
function parser:getStruct(name)
    return self._structs and self._structs[name]
end

function parser:getStructByMangled(mangled)
    return self._mstructs and self._mstructs[mangled]
end

function parser:getLocalScope()
    return self.scopes[#self.scopes]
end

function parser:openScope(body_pointer)
    self.scopes[#self.scopes + 1] = body_pointer
end

function parser:closeScope()
    if #self.scopes <= 1 then
        self:error("Can't close global scope")
        return nil
    end

    for name, var in pairs(self.scopes[#self.scopes]._vars or {}) do
        local msg = "Variable " .. name .. " is unused"
        if var._was_used and not var._was_used.used then
            self:warn(msg, var._was_used.line, var._was_used.column)
        end
        if not var._was_used then
            self:warn(msg, var._was_used.line, var._was_used.column)
        end
    end

    local localScope = self:getLocalScope()
    if localScope._from_function then
        local last = localScope[#localScope]
        if not last or last.kind ~= KINDS.RETURN then
            self:error("Expected a return at the end of function")
            return {}
        end
    end

    return table.remove(self.scopes)
end

function parser:pushBack(content)
    local local_scope = self:getLocalScope()
    local_scope[#local_scope + 1] = content
end

function parser:pushOut()
    local local_scope = self:getLocalScope()
    local content = local_scope[#local_scope]
    local_scope[#local_scope] = nil
    return content
end

function parser:EOFError()
    self:error("Expected Token but reached end of file")
end

function parser:consume()
    local p = self.pointer
    local token = self.tokens[p]
    self.pointer = self.pointer + 1

    self.operations = self.operations + 1

    if not token then
        self:error("Try to consume nil")
        return
    end

    self.line = token.line
    self.column = token.column

    return token
end

function parser:Econsume()
    local p = self.pointer
    local token = self:consume()

    if not token then
        self:EOFError()
        return self.tokens[1] -- fallback to not crash but will result in error
    end

    return token
end

function parser:expect(token, off)
    local p = self:peek(off)
    if not p then
        return false
    end
    return token == p.type
end

function parser:Texpect(tokenList, off)
    local p = self:peek(off)
    if not p then
        return false
    end
    for i, token in ipairs(tokenList) do
        if token == p.type then
            return true
        end
    end
    return false
end

function parser:Cexpect(token)
    local p = self:peek()
    if not p or token ~= p.type then
        return false
    end
    return self:consume()
end

function parser:CEexpect(token)
    local p = self:peek()
    if not p or token ~= p.type then
        self:error(string.format("Expected %s but received %s", token, (p or {}).type or "EOF"))
    end
    return self:Econsume()
end

function parser:Eexpect(token)
    local p = self:peek()
    if not p or token ~= p.type then
        self:error(string.format("Expected %s but received %s", token, tostring((p or {}).type)))
        return self.tokens[1]
    end
    return p
end

function parser:finished()
    return self.eof_checked or #self.errors > 0
end

function parser:parseCallArguments(fn, extern)
    local args = {}
    local expected = #((fn or {}).args or {})
    local index = 1

    while not self:expect(TOKENS.CLOSED_PARENTHESES) do
        if not self:peek() then
            self:EOFError()
            return args
        end

        local expression = self:parseExpression(true)
        local actualType = self:getExpressionType(expression)

        if not actualType then
            self:error("Failed to evaluate argument type")
        else
            if not extern then
                local param = fn.args[index]

                if not param then
                    self:error("Expected " .. expected .. " arguments but received " .. index .. " or more")
                elseif not self:compareTypes(param.type, actualType) then
                    self:error("Expected " .. param.type.type .. " received " .. actualType.type .. " on function " ..
                                   fn.name)
                elseif actualType.type == KINDS.TYPE_LIST and expression.kind == KINDS.LITERAL_LIST then
                    self:checkInitializerType(param.type, expression)
                end
            end

            args[#args + 1] = {
                extern = extern ~= nil,
                kind = KINDS.ARG_CALL,
                expression = expression,
                type = actualType.type,
                resolved_type = actualType
            }
        end

        index = index + 1

        if not self:expect(TOKENS.COMMA) then
            break
        end

        self:consume()
    end

    self:CEexpect(TOKENS.CLOSED_PARENTHESES)

    if index - 1 < expected then
        self:error(string.format("Too few arguments in call to '%s'. Expected %d arguments, received %d", fn.name,
            expected, index - 1))
    end

    return args
end

function parser:parseCall(extern)
    local name = self:CEexpect(TOKENS.NAME):getString()

    local fn
    if not extern then
        fn = self:getFunc(name)
        if not fn then
            self:error("Attempt to call undefined function '" .. name .. "'")
            return {}
        end
        name = fn.name
    end

    self:CEexpect(TOKENS.OPEN_PARENTHESES)

    local args = self:parseCallArguments(fn, extern)

    return {
        kind = KINDS.FUNCTION_CALL,
        private = (fn or {}).private,
        args = args,
        name = name
    }
end

function parser:getConstantInteger(expression)
    if not expression then
        return nil
    end

    if expression.kind == KINDS.LITERAL_INT then
        return tonumber(expression.value)
    end

    if expression.kind == KINDS.UNARY_EXPRESSION then
        local value = self:getConstantInteger(expression.expr)

        if value and expression.operation == "-" then
            return -value
        end
    end

    if expression.kind == KINDS.CAST then
        return self:getConstantInteger(expression.value)
    end

    return nil
end

function parser:parsePrimary(canAcceptList)
    local tok = self:peek()
    if not tok then
        self:EOFError()
        return {
            kind = KINDS.ERROR,
            value = 0
        }
    end

    if self:expect(TOKENS.NAME) and self:expect(TOKENS.DOT, 1) then
        return self:parseExternCall()
    end

    if tok.type == TOKENS.STRUCT then
        return self:parseStructLiteral()
    end

    if tok.type == TOKENS.OPEN_PARENTHESES then
        self:consume()
        local expr = self:parseExpression(canAcceptList)
        self:CEexpect(TOKENS.CLOSED_PARENTHESES)
        return expr
    end

    if self:expect(TOKENS.NUMBER_INT) or self:expect(TOKENS.NUMBER_FLOAT) then
        if self:expect(TOKENS.NUMBER_INT) then
            local tok = self:consume()
            return {
                kind = KINDS.LITERAL_INT,
                type = {
                    node = {},
                    type = KINDS.TYPE_INT
                },
                value = tok:getString()
            }
        elseif self:expect(TOKENS.NUMBER_FLOAT) then
            local tok = self:consume()
            return {
                kind = KINDS.LITERAL_FLOAT,
                type = {
                    node = {},
                    type = KINDS.TYPE_FLOAT
                },
                value = tok:getString()
            }
        end
    end

    if self:expect(TOKENS.STRING) then
        local tok = self:consume()
        return {
            kind = KINDS.LITERAL_STRING,
            type = {
                node = {},
                type = KINDS.TYPE_STRING
            },
            value = tok:getString()
        }
    end

    if self:expect(TOKENS.FALSE) or self:expect(TOKENS.TRUE) then
        local tok = self:consume()
        return {
            kind = KINDS.LITERAL_BOOL,
            type = {
                node = {},
                type = KINDS.TYPE_BOOL
            },
            value = tok:getString()
        }
    end

    if self:expect(TOKENS.NAME) then
        if self:expect(TOKENS.OPEN_PARENTHESES, 1) then
            return self:parseCall()
        end

        local tok = self:consume()

        local var = self:getVar(tok:getString())
        local id = -1
        local type = ""
        if var then
            id = var.id
            type = var.type
        end

        local node = {
            kind = KINDS.VAR_REF,
            id = id,
            type = type,
            name = tok:getString() -- self:validateName(tok:getString())
        }

        return node
    end

    if self:expect(TOKENS.OPEN_BRACKETS) then
        if not canAcceptList then
            self:error("Can't declare a List on a generic declaration")
            return {}
        end
        self:consume()
        local values_of_array = {}
        while true do
            if self:expect(TOKENS.CLOSED_BRACKETS) then
                break
            end
            local expr = self:parseExpression(canAcceptList)
            values_of_array[#values_of_array + 1] = expr
            if not self:expect(TOKENS.COMMA) then
                break
            end
            self:consume()
        end
        self:Eexpect(TOKENS.CLOSED_BRACKETS)
        self:consume()
        return {
            kind = KINDS.LITERAL_LIST,
            values = values_of_array
        }
    end

    if self:expect(TOKENS.OPEN_BRACES) then
        if not canAcceptList then
            self:error("Can't declare a Dynamic on a generic declaration")
            return {}
        end
        self:consume()
        local values_of_array = {}
        while true do
            if self:expect(TOKENS.CLOSED_BRACES) then
                break
            end
            local expr = self:parseExpression(canAcceptList)
            values_of_array[#values_of_array + 1] = expr
            if not self:expect(TOKENS.COMMA) then
                break
            end
            self:consume()
        end
        self:Eexpect(TOKENS.CLOSED_BRACES)
        self:consume()
        return {
            kind = KINDS.LITERAL_DYNAMIC,
            values = values_of_array
        }
    end

    if self:peek() == nil then
        self:EOFError()
        return
    end

    self:error(string.format("Invalid primary expression ['%s'] ['%s']", tok.type, tok:getString()))
end

function parser:parseCast(value)
    self:consume() -- opening ':'

    local source = self:getExpressionType(value)
    local target = self:parseType()

    self:CEexpect(TOKENS.COLON) -- closing ':'

    local numeric = {
        [KINDS.TYPE_INT] = true,
        [KINDS.TYPE_FLOAT] = true
    }

    if not source or (source.type ~= KINDS.TYPE_EXTERN and not numeric[source.type]) or not numeric[target.type] then
        self:error("Can't cast from " .. tostring(source and source.type) .. " to " .. tostring(target.type))
    end

    return {
        kind = KINDS.CAST,
        target = target,
        value = value
    }
end

function parser:parsePostfix(canAcceptList)
    local expr = self:parsePrimary(canAcceptList)

    while true do
        if self:expect(TOKENS.OPEN_BRACKETS) then
            self:consume()

            local index = self:parseExpression(false)
            self:CEexpect(TOKENS.CLOSED_BRACKETS)

            if expr.kind ~= KINDS.ARRAY_INDEX then
                expr = {
                    kind = KINDS.ARRAY_INDEX,
                    base = expr,
                    ops = {}
                }
            end

            expr.ops[#expr.ops + 1] = {
                index = index
            }
        elseif self:expect(TOKENS.POINTER) then
            self:consume()
            expr = {
                kind = KINDS.FIELD_ACCESS,
                base = expr,
                field = self:CEexpect(TOKENS.NAME):getString()
            }
        elseif self:expect(TOKENS.COLON) then
            expr = self:parseCast(expr)
        else
            return expr
        end
    end
end

function parser:parseStructName()
    local name = self:CEexpect(TOKENS.NAME):getString()

    if self:expect(TOKENS.DOT) then
        self:consume()
        local alias = name
        name = self:CEexpect(TOKENS.NAME):getString()

        if not self.buffer.module.requirements[alias] then
            self:error("Module \"" .. alias .. "\" was not imported (used by Struct<" .. alias .. "." .. name .. ">)")
        end
        self.buffer.module.structImports[alias] = true

        return {
            type = KINDS.TYPE_STRUCT,
            node = {},
            module = alias,
            struct = name
        }
    end

    local def = self:getStruct(name)
    if not def then
        self:error("Undefined struct '" .. name .. "'")
    end

    return {
        type = KINDS.TYPE_STRUCT,
        node = {},
        struct = name,
        name = def and def.mangle_name
    }
end

function parser:parseStructLiteral()
    self:CEexpect(TOKENS.STRUCT)
    self:CEexpect(TOKENS.LESS)
    local target = self:parseStructName()
    self:CEexpect(TOKENS.COMMA)
    self:CEexpect(TOKENS.OPEN_BRACES)

    local def = not target.module and self:getStruct(target.struct)
    local fields = {}
    local filled = {}

    while #self.errors == 0 and not self:expect(TOKENS.CLOSED_BRACES) do
        self:CEexpect(TOKENS.DOT)
        local name = self:CEexpect(TOKENS.NAME):getString()
        self:CEexpect(TOKENS.EQUAL_ASSIGNING)
        local expression = self:parseExpression(true)

        if filled[name] then
            self:error("Field '" .. name .. "' is filled twice in " .. typeName(target))
        end
        filled[name] = true

        if def then
            local field = findField(def, name)
            if not field then
                self:error(typeName(target) .. " has no field '" .. name .. "'")
            elseif #self.errors == 0 then
                self:checkInitializerType(field.type, expression)
            end
        end

        fields[#fields + 1] = {
            name = name,
            expression = expression
        }

        if not self:expect(TOKENS.COMMA) then
            break
        end
        self:consume()
    end

    self:CEexpect(TOKENS.CLOSED_BRACES)
    self:CEexpect(TOKENS.GREATER)

    if def then
        for _, field in ipairs(def.fields) do
            if not field.private and not filled[field.name] then
                self:error("Missing public field '" .. field.name .. "' in " .. typeName(target))
            end
        end
    end

    return {
        kind = KINDS.LITERAL_STRUCT,
        target = target,
        fields = fields
    }
end

function parser:parseUnary(canAcceptList)
    if self:Texpect(__math_unary) then
        local op = self:consume()
        return {
            kind = KINDS.UNARY_EXPRESSION,
            operation = op:getString(),
            expr = self:parsePostfix(canAcceptList)
        }
    end

    return self:parsePostfix(canAcceptList)
end

function parser:parseMul(canAcceptList)
    local left = self:parseUnary(canAcceptList)

    while self:Texpect(__math_priority_5) do
        local op = self:consume()
        left = {
            kind = KINDS.BINARY_EXPRESSION,
            operation = op:getString(),
            left = left,
            right = self:parseUnary(canAcceptList)
        }
    end

    return left
end

function parser:parseAdd(canAcceptList)
    local left = self:parseMul(canAcceptList)

    while self:Texpect(__math_priority_4) do
        local op = self:consume()
        left = {
            kind = KINDS.BINARY_EXPRESSION,
            operation = op:getString(),
            left = left,
            right = self:parseMul(canAcceptList)
        }
    end

    return left
end

function parser:parseComparison(canAcceptList)
    local left = self:parseAdd(canAcceptList)

    if self:Texpect(__math_priority_3) then
        local op = self:consume()
        left = {
            kind = KINDS.BINARY_EXPRESSION,
            operation = op:getString(),
            left = left,
            right = self:parseAdd(canAcceptList)
        }
    end

    return left
end

function parser:parseAnd(canAcceptList)
    local left = self:parseComparison(canAcceptList)

    while self:Texpect(__math_priority_2) do
        local op = self:consume()
        left = {
            kind = KINDS.BINARY_EXPRESSION,
            operation = op:getString(),
            left = left,
            right = self:parseComparison(canAcceptList)
        }
    end

    return left
end

function parser:parseOr(canAcceptList)
    local left = self:parseAnd(canAcceptList)

    while self:Texpect(__math_priority_1) do
        local op = self:consume()
        left = {
            kind = KINDS.BINARY_EXPRESSION,
            operation = op:getString(),
            left = left,
            right = self:parseAnd(canAcceptList)
        }
    end

    return left
end

function parser:parseExpression(canAcceptList)
    return self:parseOr(canAcceptList)
end

function parser:checkInitializerType(expected, expression)
    if not expected or not expression then
        return false
    end

    if expression.kind == KINDS.LITERAL_LIST then
        if expected.type ~= KINDS.TYPE_LIST then
            self:error("Cannot initialize a non-list type with a list " .. expected.type)
            return false
        end

        local size = #expression.values

        if expected.maxSize and size > expected.maxSize then
            self:error("List has more elements then supported max:" .. expected.maxSize .. " received:" .. size)
            return false
        end

        for _, value in ipairs(expression.values) do
            self:checkInitializerType(expected.node, value)
        end

        return true
    end

    local a = self:getExpressionType(expression)

    if not a then
        self:error("Failed to evaluate expression type")
        return false
    end
    if not self:compareTypes(expected, a) then
        self:error("Expected " .. typeName(expected) .. " received " .. typeName(a))
        return false
    end

    return true
end

function parser:makeType(typeKind)
    return {
        type = typeKind,
        node = {}
    }
end

function parser:makeListType(elementType)
    return {
        type = KINDS.TYPE_LIST,
        node = elementType
    }
end

function parser:makeDynamicType(elementType)
    return {
        type = KINDS.TYPE_DYNAMIC,
        node = elementType
    }
end

function parser:compareTypes(a, b)
    if not a or not b then
        return false
    end

    local ta, tb = a, b

    if type(a) == "table" then
        ta = a.type
    end

    if type(b) == "table" then
        tb = b.type
    end

    if ta == KINDS.TYPE_EXTERN or tb == KINDS.TYPE_EXTERN then
        return true -- semantic work
    end

    if ta ~= tb then
        return false
    end

    if ta == KINDS.TYPE_STRUCT then
        return type(a) == "table" and type(b) == "table" and a.name == b.name and a.module == b.module and a.struct ==
                   b.struct
    end

    if ta == KINDS.TYPE_LIST then
        local na
        local nb
        if type(a) == "table" then
            na = a.node
        end
        if type(b) == "table" then
            nb = b.node
        end

        if not na or not nb then
            return false
        end

        return self:compareTypes(na, nb)
    end

    if ta == KINDS.TYPE_DYNAMIC then
        local na
        local nb
        if type(a) == "table" then
            na = a.node
        end
        if type(b) == "table" then
            nb = b.node
        end

        if not na or not nb then
            return false
        end

        return self:compareTypes(na, nb)
    end

    return true
end

function parser:getArrayIndexType(expression)
    local _type = self:getExpressionType(expression.base)

    if not _type then
        return nil
    end

    for _, op in ipairs(expression.ops) do
        local indexType = self:getExpressionType(op.index)

        if not indexType or (indexType.type ~= KINDS.TYPE_INT and indexType.type ~= KINDS.TYPE_EXTERN) then
            self:error("List index must be INT")
            return nil
        end

        if _type.type == KINDS.TYPE_EXTERN then
            return _type -- semantic work
        end

        if _type.type ~= KINDS.TYPE_LIST then
            self:error("Indexing a non-list value " .. _type.type)
            return nil
        end

        local index = self:getConstantInteger(op.index)

        if index ~= nil then
            if index < 0 or (_type.maxSize and index >= _type.maxSize) then
                self:error("List index out of bounds")
                return nil
            end
        end

        _type = _type.node
    end

    return _type
end

function parser:getFieldType(base, name)
    if not base then
        return nil
    end

    -- value or definition comes from another module: checked after linking
    if base.type == KINDS.TYPE_EXTERN or (base.type == KINDS.TYPE_STRUCT and base.module) then
        return self:makeType(KINDS.TYPE_EXTERN)
    end

    if base.type ~= KINDS.TYPE_STRUCT then
        self:error("'->" .. name .. "' used on a non-struct value " .. typeName(base))
        return nil
    end

    local def = self:getStructByMangled(base.name)
    local field = def and findField(def, name)

    if not field then
        self:error(typeName(base) .. " has no field '" .. name .. "'")
        return nil
    end

    return field.type
end

function parser:getExpressionType(expression)
    if not expression then
        self:error("Expected expression")
        return nil
    end

    local kind = expression.kind

    if kind == KINDS.EXPRESSION then
        return self:getExpressionType(expression.values)

    elseif kind == KINDS.LITERAL_INT then
        return self:makeType(KINDS.TYPE_INT)

    elseif kind == KINDS.LITERAL_FLOAT then
        return self:makeType(KINDS.TYPE_FLOAT)

    elseif kind == KINDS.LITERAL_STRING then
        return self:makeType(KINDS.TYPE_STRING)

    elseif kind == KINDS.EXTERN_FUNCTION_CALL then
        return self:makeType(KINDS.TYPE_EXTERN)

    elseif kind == KINDS.LITERAL_BOOL then
        return self:makeType(KINDS.TYPE_BOOL)

    elseif kind == KINDS.CAST then
        return expression.target

    elseif kind == KINDS.LITERAL_STRUCT then
        return expression.target

    elseif kind == KINDS.FIELD_ACCESS then
        return self:getFieldType(self:getExpressionType(expression.base), expression.field)

    elseif kind == KINDS.ARRAY_INDEX then
        return self:getArrayIndexType(expression)

    elseif kind == KINDS.LITERAL_LIST then
        local elementType

        for _, value in ipairs(expression.values) do
            local currentType = self:getExpressionType(value)

            if not currentType then
                return nil
            end

            if elementType and not self:compareTypes(elementType, currentType) then
                self:error("Incompatible list element types")
                return nil
            end

            elementType = elementType or currentType
        end

        if not elementType then
            return self:makeType(KINDS.TYPE_EXTERN) -- empty: semantic work
        end

        return self:makeListType(elementType)
    elseif kind == KINDS.LITERAL_DYNAMIC then
        local elementType

        for _, value in ipairs(expression.values) do
            local currentType = self:getExpressionType(value)

            if not currentType then
                return nil
            end

            if elementType and not self:compareTypes(elementType, currentType) then
                self:error("Incompatible list element types")
                return nil
            end

            elementType = elementType or currentType
        end

        if not elementType then
            return self:makeType(KINDS.TYPE_EXTERN) -- empty: semantic work
        end

        return self:makeDynamicType(elementType)

    elseif kind == KINDS.UNARY_EXPRESSION then
        local op = expression.operation
        local operand = self:getExpressionType(expression.expr)

        if not operand then
            return nil
        end

        if op == "!" or op == "not" then
            if operand.type ~= KINDS.TYPE_BOOL and operand.type ~= KINDS.TYPE_EXTERN then
                self:error("Unary operator '" .. op .. "' requires BOOL")
            end

            return self:makeType(KINDS.TYPE_BOOL)
        end

        if operand.type ~= KINDS.TYPE_INT and operand.type ~= KINDS.TYPE_FLOAT and operand.type ~= KINDS.TYPE_EXTERN then
            self:error("Unary operator '" .. op .. "' requires a numeric type")
        end

        return operand

    elseif kind == KINDS.BINARY_EXPRESSION then
        local op = expression.operation

        local left = self:getExpressionType(expression.left)
        local right = self:getExpressionType(expression.right)

        if not left or not right then
            self:error("Unable to determine expression types")
            return nil
        end

        local leftType = left.type or left
        local rightType = right.type or right

        local numeric = {
            [KINDS.TYPE_INT] = true,
            [KINDS.TYPE_FLOAT] = true
        }

        if leftType == KINDS.TYPE_EXTERN or rightType == KINDS.TYPE_EXTERN then
            if op == "+" or op == "-" or op == "*" or op == "/" or op == "%" then
                if op == "/" or leftType == KINDS.TYPE_FLOAT or rightType == KINDS.TYPE_FLOAT then
                    return self:makeType(KINDS.TYPE_FLOAT)
                end
                return self:makeType(KINDS.TYPE_EXTERN)
            end
            return self:makeType(KINDS.TYPE_BOOL)
        end

        if op == "and" or op == "or" then
            if leftType ~= KINDS.TYPE_BOOL or rightType ~= KINDS.TYPE_BOOL then
                self:error("Operator '" .. op .. "' requires BOOL operands")
                return nil
            end

            return self:makeType(KINDS.TYPE_BOOL)

        elseif op == "==" or op == "!=" then
            if not self:compareTypes(left, right) then
                self:error("Cannot compare incompatible types")
                return nil
            end

            return self:makeType(KINDS.TYPE_BOOL)

        elseif op == "<" or op == ">" or op == "<=" or op == ">=" then
            if not self:compareTypes(left, right) or not numeric[leftType] then
                self:error("Operator '" .. op .. "' requires compatible numeric operands")
                return nil
            end

            return self:makeType(KINDS.TYPE_BOOL)

        elseif op == "+" or op == "-" or op == "*" or op == "/" or op == "%" then
            if not numeric[leftType] or not numeric[rightType] then
                self:error("Operator '" .. op .. "' requires numeric operands")
                return nil
            end

            if leftType == KINDS.TYPE_FLOAT or rightType == KINDS.TYPE_FLOAT or op == "/" then
                return self:makeType(KINDS.TYPE_FLOAT)
            end

            return self:makeType(KINDS.TYPE_INT)
        end

        self:error("Unknown binary operator '" .. tostring(op) .. "'")
        return nil

    elseif kind == KINDS.VAR_REF then
        local var = self:getVar(expression.name)
        if not var then
            self:error("Undefined variable " .. expression.name)
            return self:makeType(KINDS.TYPE_BOOL)
        end
        return var.type
    elseif kind == KINDS.FUNCTION_CALL then
        local fn = self:getFunc(expression.name)
        if not fn then
            self:error("Attemp to call undefined function " .. expression.name)
            return self:makeType(KINDS.TYPE_BOOL)
        end
        return fn.type
    end

    self:error("Cannot determine expression type for '" .. tostring(kind) .. "'")
end

function parser:parseType()
    if not self:Texpect(__types) then
        local p = self:peek()
        self:error("Expected 'TYPE_*' but received '" .. tostring((p or {}).type) .. "'")
    end

    local tok = self:Econsume()

    if tok.type == TOKENS.TYPE_LIST then
        self:CEexpect(TOKENS.LESS)

        local elementType = self:parseType()

        self:CEexpect(TOKENS.COMMA)

        local size = self:CEexpect(TOKENS.NUMBER_INT):getString()

        self:CEexpect(TOKENS.GREATER)

        return {
            type = KINDS.TYPE_LIST,
            node = elementType,
            maxSize = tonumber(size)
        }
    end

    if tok.type == TOKENS.TYPE_DYNAMIC then
        self:CEexpect(TOKENS.LESS)

        local elementType = self:parseType()

        local size = 4

        self:CEexpect(TOKENS.GREATER)

        return {
            type = KINDS.TYPE_DYNAMIC,
            node = elementType,
            maxSize = tonumber(size)
        }
    end

    if tok.type == TOKENS.STRUCT then
        self:CEexpect(TOKENS.LESS)
        local structType = self:parseStructName()
        self:CEexpect(TOKENS.GREATER)
        return structType
    end

    local typeKind = __name_to_type[tok:getString()]

    if not typeKind then
        self:error("Unknown type '" .. tok:getString() .. "'")
    end

    return {
        type = typeKind,
        node = {}
    }
end

function parser:parseVarDef()
    local name = self:CEexpect(TOKENS.NAME)

    local tbl = {
        kind = KINDS.VAR_DECLARATION,
        name = name:getString(),
        type = KINDS.VAR_ANY_TYPE
    }

    if self:expect(TOKENS.COLON) then
        self:consume()
        tbl.type = self:parseType()
    end

    self:CEexpect(TOKENS.EQUAL_ASSIGNING)

    tbl.expression = self:parseExpression(true)

    if tbl.type ~= KINDS.VAR_ANY_TYPE then
        self:checkInitializerType(tbl.type, tbl.expression)
    else
        local layers = {}
        local level = {tbl.expression}
        local leaf

        while not leaf and #self.errors == 0 do
            if #level == 0 then
                self:error("List is empty.")
                break
            end

            local found
            local size = 0
            local literals = {}
            local nextLevel = {}

            for _, item in ipairs(level) do
                local current

                if item.kind == KINDS.LITERAL_LIST or item.kind == KINDS.LITERAL_DYNAMIC then
                    local isList = item.kind == KINDS.LITERAL_LIST
                    current = {
                        type = isList and KINDS.TYPE_LIST or KINDS.TYPE_DYNAMIC
                    }
                    size = math.max(size, isList and #item.values or 4)
                    literals[#literals + 1] = item

                    for _, value in ipairs(item.values) do
                        nextLevel[#nextLevel + 1] = value
                    end
                else

                    current = item
                    if item.kind then
                        current = self:getExpressionType(item)
                    end

                    if current and (current.type == KINDS.TYPE_LIST or current.type == KINDS.TYPE_DYNAMIC) then
                        size = math.max(size, current.maxSize or 0)
                        nextLevel[#nextLevel + 1] = current.node
                    end
                end

                if not current then
                    self:error("Failed to ifer variable type")
                    break
                end

                if current.type ~= KINDS.TYPE_EXTERN then
                    if not found then
                        found = current
                    elseif found.type ~= current.type or
                        (current.type ~= KINDS.TYPE_LIST and current.type ~= KINDS.TYPE_DYNAMIC and
                            not self:compareTypes(found, current)) then
                        self:error("Inconpatible list element")
                        break
                    end
                end
            end

            if found and (found.type == KINDS.TYPE_LIST or found.type == KINDS.TYPE_DYNAMIC) then
                layers[#layers + 1] = {
                    type = found.type,
                    maxSize = size,
                    literals = literals
                }
                level = nextLevel
            else
                leaf = found or self:makeType(KINDS.TYPE_EXTERN)
            end
        end

        local result = leaf or self:makeType(KINDS.TYPE_EXTERN)

        for i = #layers, 1, -1 do
            local layer = layers[i]
            result = {
                type = layer.type,
                node = result,
                maxSize = layer.maxSize
            }

            for _, literal in ipairs(layer.literals) do
                literal.type = result
            end
        end

        tbl.type = result
    end

    self:defineVar(tbl)

    return tbl
end

function parser:checkParseVarDef()
    if self:expect(TOKENS.VAR) then
        self:consume()
        return true
    end
    return false
end

function parser:checkParseComment()
    if self:expect(TOKENS.COMMENT) then
        return true
    end
    return false
end

function parser:parseNameNTypeDef()
    local args = {}
    while true do
        if self:expect(TOKENS.CLOSED_PARENTHESES) then
            self:consume()
            break
        end
        local name = self:CEexpect(TOKENS.NAME):getString()
        self:CEexpect(TOKENS.COLON)
        local type = self:parseType()

        local field = {
            name = name,
            type = type,
            kind = KINDS.ARG_DEF
        }

        args[#args + 1] = field

        if not self:expect(TOKENS.COMMA) then
            self:CEexpect(TOKENS.CLOSED_PARENTHESES)
            break
        end
        self:consume()
    end

    return args
end

function parser:parseFunctionDef()
    if #self.scopes ~= 1 then
        self:error("Can't create a function inside of a another function or block")
        return {}
    end

    local private = true

    if self:expect(TOKENS.PRIVATE) or self:expect(TOKENS.PUBLIC) then
        if self:expect(TOKENS.PUBLIC) then
            private = false
        end
        self:consume()
    end

    self:CEexpect(TOKENS.FUNCTION)

    local name = self:CEexpect(TOKENS.NAME):getString()
    self:CEexpect(TOKENS.OPEN_PARENTHESES)

    local args = self:parseNameNTypeDef()

    self:CEexpect(TOKENS.COLON)
    local fn_type = self:parseType()

    self:CEexpect(TOKENS.OPEN_BRACES)

    local tbl = {
        name = name,
        args = args,
        type = fn_type,
        private = private,
        kind = KINDS.FUNCTION_DECLARATION,
        body = {
            _from_function = {
                name = name,
                type = fn_type
            }
        }
    }

    self:defineFunc(tbl)
    self:setReturnType(fn_type)

    if not private then
        self.buffer.module.public[name] = {
            mangle_name = tbl.name,
            name = name,
            args = tbl.args,
            type = tbl.type
        }
    end

    return tbl
end

function parser:checkParseFunctionDef()
    local t = self:Epeek().type
    local t1 = self:peek(1)
    local t2 = self:peek(2)

    if not t1 or not t2 then
        return false
    end

    t1 = t1.type
    t2 = t2.type

    local public = false
    local has = false
    if t == TOKENS.PUBLIC or t == TOKENS.PRIVATE then
        public = t == TOKENS.PUBLIC
        has = true
    end
    if has then
        if t1 == TOKENS.FUNCTION then
            return true
        end
    end

    if t == TOKENS.FUNCTION then
        return true
    end

    return false
end

function parser:parseIf()
    self:consume()
    self:CEexpect(TOKENS.OPEN_PARENTHESES)
    local expression = self:parseExpression()
    local type = self:getExpressionType(expression)
    if not type then
        self:error("Failed to evalueate expression type")
        return {}
    end

    if type.type ~= KINDS.TYPE_BOOL and type.type ~= KINDS.TYPE_EXTERN then

        self:error("Expression don't evaluate to boolean " .. inspect(type))
        return {}
    end

    self:CEexpect(TOKENS.CLOSED_PARENTHESES)
    self:CEexpect(TOKENS.OPEN_BRACES)

    local tbl = {
        expression = expression,
        body = {},
        kind = KINDS.IF
    }

    return tbl
end

function parser:checkParseIf()
    if self:Epeek().type == TOKENS.IF then
        return true
    end
    return false
end

function parser:parseWhile()
    self:consume()
    self:CEexpect(TOKENS.OPEN_PARENTHESES)
    local expression = self:parseExpression()
    local type = self:getExpressionType(expression)
    if not type then
        self:error("Failed to evaluate expression type")
        return {}
    end

    if type.type ~= KINDS.TYPE_BOOL and type.type ~= KINDS.TYPE_EXTERN then
        self:error("Expression don't evaluate to boolean " .. inspect(type))
        return {}
    end

    self:CEexpect(TOKENS.CLOSED_PARENTHESES)
    self:CEexpect(TOKENS.OPEN_BRACES)

    local tbl = {
        expression = expression,
        body = {
            _from_while = true
        },
        kind = KINDS.WHILE
    }

    return tbl
end

function parser:checkParseWhile()
    if self:Epeek().type == TOKENS.WHILE then
        return true
    end
    return false
end

function parser:parseReturn()
    self:consume()

    local fn

    for i = #self.scopes, 1, -1 do
        local scope = self.scopes[i]

        if scope._from_function then
            fn = scope._from_function
            break
        end
    end

    if not fn then
        self:error("Can't return outside a function")
    end

    local expression = self:parseExpression()
    local actualType = self:getExpressionType(expression)

    if fn and actualType then
        if not self:compareTypes(fn.type, actualType) then
            self:error("Expected return type " .. tostring(fn.type.type) .. " but received " ..
                           tostring(actualType.type))
        end
    end

    return {
        kind = KINDS.RETURN,
        expression = expression
    }
end

function parser:getAssignableType(target)
    if target.kind == KINDS.VAR_REF then
        local var = self:getVar(target.name)

        if not var then
            self:error("Undefined variable '" .. target.name .. "'")
            return nil
        end

        return var.type

    elseif target.kind == KINDS.VAR_REF_FIELDS then
        local _type = self:getAssignableType(target.base)

        if not _type then
            return nil
        end

        for _, op in ipairs(target.ops) do
            if op.kind == KINDS.STRUCT_FIELD_ACCESS then
                _type = self:getFieldType(_type, op.field)

                if not _type then
                    return nil
                end

            elseif op.kind == KINDS.INDEX_FIELD_ACCESS then
                local indexType = self:getExpressionType(op.index)

                if not indexType or (indexType.type ~= KINDS.TYPE_INT and indexType.type ~= KINDS.TYPE_EXTERN) then
                    self:error("List index must be INT")
                    return nil
                end

                if _type.type == KINDS.TYPE_EXTERN then
                    return _type -- semantic work
                end

                if _type.type ~= KINDS.TYPE_LIST then
                    self:error("Indexing a non-list variable")
                    return nil
                end

                local index = self:getConstantInteger(op.index)

                if index and _type.type ~= KINDS.TYPE_DYNAMIC and _type.maxSize then
                    if index < 0 or index >= _type.maxSize then
                        self:error(string.format("List index out of bounds. Maximum size: %d, received index: %d",
                            _type.maxSize, index))
                        return nil
                    end
                end

                _type = _type.node
            end
        end

        return _type
    end

    self:error("Invalid assignment")
    return nil
end

function parser:parseAssignmentTarget()
    local name = self:CEexpect(TOKENS.NAME):getString()

    local base = {
        kind = KINDS.VAR_REF,
        name = name
    }

    local ops = {}

    while self:expect(TOKENS.OPEN_BRACKETS) or self:expect(TOKENS.POINTER) do
        if self:consume().type == TOKENS.POINTER then
            ops[#ops + 1] = {
                kind = KINDS.STRUCT_FIELD_ACCESS,
                field = self:CEexpect(TOKENS.NAME):getString()
            }
        else
            local i = self:parseExpression(false)

            self:CEexpect(TOKENS.CLOSED_BRACKETS)

            ops[#ops + 1] = {
                kind = KINDS.INDEX_FIELD_ACCESS,
                index = i
            }
        end
    end

    if #ops == 0 then
        return base
    end

    return {
        kind = KINDS.VAR_REF_FIELDS,
        base = base,
        ops = ops
    }
end

function parser:parseVarAssignment()
    local target = self:parseAssignmentTarget()

    self:CEexpect(TOKENS.EQUAL_ASSIGNING)

    local expression = self:parseExpression(false)

    local target_type = self:getAssignableType(target)
    local expression_type = self:getExpressionType(expression)

    if target_type and expression_type then
        if not self:compareTypes(target_type, expression_type) then
            self:error("Cannot assign incompatible types. Expected " .. typeName(target_type) .. ", received " ..
                           typeName(expression_type))
        end
    end

    return {
        kind = KINDS.VAR_ASSIGNMENT,
        target = target,
        expression = expression
    }
end

function parser:checkParseVarAssignment()
    if not self:expect(TOKENS.NAME) then
        return false
    end

    local offset = 1

    while true do
        if self:expect(TOKENS.POINTER, offset) then
            offset = offset + 2
        elseif self:expect(TOKENS.OPEN_BRACKETS, offset) then
            local depth = 0

            repeat
                local token = self:peek(offset)

                if not token then
                    return false
                end

                if token.type == TOKENS.OPEN_BRACKETS then
                    depth = depth + 1
                elseif token.type == TOKENS.CLOSED_BRACKETS then
                    depth = depth - 1
                end

                offset = offset + 1
            until depth == 0
        else
            break
        end
    end

    return self:expect(TOKENS.EQUAL_ASSIGNING, offset)
end

function parser:checkParseImport()
    if self:expect(TOKENS.IMPORT) then
        return true
    end
    return false
end

function parser:parseExternCall()
    local modName = self:CEexpect(TOKENS.NAME):getString()
    self:CEexpect(TOKENS.DOT)
    local tbl = {}
    local call = self:parseCall(true)
    local mod = self.buffer.module.requirements[modName] or self.buffer.module.prequirements[modName]
    if not mod then
        self:error("Attemp to call a undeclared extern function. Module \"" .. modName .. "\" was not imported")
        return {}
    end
    local found = false
    for i, v in ipairs(mod) do
        if v == call.name then
            found = true
        end
    end
    if not found then
        mod[#mod + 1] = call.name
    end
    return {
        kind = KINDS.EXTERN_FUNCTION_CALL,
        args = call.args,
        name = call.name,
        module = modName
    }
end

function parser:checkParseStructDef()
    local t = self:Epeek().type
    local t1 = self:peek(1)
    if not t1 then
        return false
    end
    t1 = t1.type

    local has = false
    if t == TOKENS.PUBLIC or t == TOKENS.PRIVATE then
        has = true
    end

    if has then
        if t1 == TOKENS.STRUCT then
            return true
        end
    else
        if t == TOKENS.STRUCT then
            return true
        end
    end

    return false
end

function parser:parseStructDef()
    if #self.scopes ~= 1 then
        self:error("Can't declare a struct inside of a function or block")
        return
    end

    local private = true
    if self:expect(TOKENS.PRIVATE) or self:expect(TOKENS.PUBLIC) then
        private = self:consume().type ~= TOKENS.PUBLIC
    end

    self:CEexpect(TOKENS.STRUCT)
    self:CEexpect(TOKENS.LESS)
    local name = self:CEexpect(TOKENS.NAME):getString()
    self:CEexpect(TOKENS.GREATER)

    self._structs = self._structs or {}
    self._mstructs = self._mstructs or {}

    if self._structs[name] then
        self:error("Struct " .. name .. " already declared")
        return
    end

    if self._mfuncs and self._mfuncs[name] then
        self:error("Struct " .. name .. " has the same name as a function")
        return
    end

    local first = name:sub(1, 1)
    if first:lower() == first then
        self:warn("Struct \"" .. name .. "\" has first caracter in lower case.\nRecomended to use a upper character.")
    end

    local def = {
        name = name,
        mangle_name = self:mangleName(name),
        private = private,
        fields = {}
    }

    self._structs[name] = def
    self._mstructs[def.mangle_name] = def

    self:CEexpect(TOKENS.OPEN_BRACES)

    while #self.errors == 0 and not self:expect(TOKENS.CLOSED_BRACES) do
        local field_private = true
        if self:expect(TOKENS.PRIVATE) or self:expect(TOKENS.PUBLIC) then
            field_private = self:consume().type ~= TOKENS.PUBLIC
        end

        local field_name = self:CEexpect(TOKENS.NAME):getString()
        self:CEexpect(TOKENS.COLON)
        local field_type = self:parseType()
        self:CEexpect(TOKENS.SEMICOLON)

        if findField(def, field_name) then
            self:error("Field '" .. field_name .. "' declared twice in struct " .. name)
        end

        def.fields[#def.fields + 1] = {
            name = field_name,
            type = field_type,
            private = field_private
        }
    end

    self:CEexpect(TOKENS.CLOSED_BRACES)

    local structs = self.buffer.module.structs
    structs[#structs + 1] = def
end

function parser:tick()
    self.operations = 0
    local clock = os.clock()

    if #self.errors > 0 then
        return self.operations, os.clock() - clock
    end

    if self.pointer > self.size then
        self.eof_checked = true

        if #self.scopes > 1 then
            self:error("Scope was not closed")
        end

        if not self.buffer.module.name then
            self:error("Module has no name")
        end

        return self.operations, os.clock() - clock
    end

    local p = self:peek()

    if self:expect(TOKENS.NAME) and self:expect(TOKENS.DOT, 1) then
        self:pushBack(self:parseExternCall())
        goto continue_tick
    end

    if self:expect(TOKENS.NAME) and self:expect(TOKENS.OPEN_PARENTHESES, 1) then
        self:pushBack(self:parseCall())
        goto continue_tick
    end

    if self:expect(TOKENS.CLOSED_BRACES) then
        self:consume()

        if #self.scopes <= 1 then
            self:error("Can't close global scope '}'")
        else
            self:closeScope()
        end

        goto continue_tick
    end

    if self:expect(TOKENS.RETURN) then
        self:pushBack(self:parseReturn())

        goto continue_tick
    end

    if self:checkParseVarDef() then
        self:pushBack(self:parseVarDef())
        goto continue_tick
    end

    if self:checkParseVarAssignment() then
        self:pushBack(self:parseVarAssignment())
        goto continue_tick
    end

    if self:checkParseComment() then
        self:consume()
        goto continue_tick
    end

    if self:checkParseStructDef() then
        self:parseStructDef()

        goto continue_tick
    end

    if self:checkParseFunctionDef() then
        local branch = self:parseFunctionDef()
        self:pushBack(branch)
        self:openScope(branch.body, true)

        for i, v in ipairs(branch.args) do
            self:defineVar(v)
        end

        goto continue_tick
    end

    if self:checkParseIf() then
        local branch = self:parseIf()
        self:pushBack(branch)
        self:openScope(branch.body)
        goto continue_tick
    end

    if self:checkParseWhile() then
        local branch = self:parseWhile()
        self:pushBack(branch)
        self:openScope(branch.body)
        goto continue_tick
    end

    if self:expect(TOKENS.BREAK) then
        if not self:isWhileScope() then
            self:error("Can't break on non loop scope")
            goto continue_tick
        end

        self:consume()
        self:pushBack({
            kind = KINDS.BREAK
        })

        goto continue_tick
    end

    if self:checkParseImport() then
        self:consume()
        local fmodule = self:CEexpect(TOKENS.STRING):getString()
        local module = fmodule
        local match = false
        if fmodule:match("^core%:.+$") then
            module = fmodule:match("^core%:(.+)$")
            match = true
        end
        local b = builtin.getModule(module)
        if b and not match then
            self:error("Module \"" .. fmodule .. "\" has the same name as a builtin module \"core:" .. b.name .. "\".")
        end
        self.buffer.module.requirements[module] = {}
        self:pushBack({
            kind = KINDS.IMPORT,
            module = module
        })
        goto continue_tick
    end

    if self:expect(TOKENS.MODULE) then
        self:consume()
        local modName = self:CEexpect(TOKENS.STRING):getString()

        if self.buffer.module.name then
            self:warn("Module has two name definitions")
            if self.buffer.module.name ~= modName then
                self:warn("The module name has been overwritten.")
            end
        end
        self.buffer.module.name = modName
        goto continue_tick
    end

    if self:expect(TOKENS.SEMICOLON) then
        self:consume()
        goto continue_tick
    end

    self:error("Unknown token/sintax " .. tostring(p.type))

    ::continue_tick::

    return self.operations, os.clock() - clock
end

function parser:start()
    while not self:finished() do
        self:tick()
    end
    return self.tree
end

function parser:__tostring() -- todo
end

function parser:showTree() -- todo
end

function parser:clean()
    self.tokens = {}
    self.size = 0
    self.pointer = 1
    self.scope = {}
    self.tree = {}
    self.errors = {}
    self.warns = {}
    self.operations = 0
end

function parser:getFailed()
    return #self.errors ~= 0
end

function parser:getWarned()
    return #self.warns ~= 0
end

function parser:getErrors()
    return self.errors
end

function parser:getWarns()
    return self.warns
end

local function cleanTree(tree)
    if type(tree) ~= "table" then
        return tree
    end

    local f = {}

    for k, v in pairs(tree) do
        if type(k) ~= "string" or k:sub(1, 1) ~= "_" then
            f[k] = cleanTree(v)
        end
    end

    return f
end

function parser:getTree()
    return cleanTree(self.buffer)
end

return _M
