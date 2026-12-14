local inspect = require("C_inspect")

local cnano = require("cnano")

local color8 = cnano.color8

local KINDS = cnano.ASTkinds

local TOKENS, MATCHES
do
    local INFO = cnano.tokens
    TOKENS, MATCHES = INFO.tokens, INFO.matches
end

local __types = {TOKENS.TYPE_INT, TOKENS.TYPE_FLOAT, TOKENS.TYPE_BOOL, TOKENS.TYPE_STRING, TOKENS.TYPE_LIST}

local __name_to_type = {
    ["bool"] = KINDS.TYPE_BOOL,
    ["int"] = KINDS.TYPE_INT,
    ["float"] = KINDS.TYPE_FLOAT,
    ["string"] = KINDS.TYPE_STRING
}

local __numbers = {TOKENS.NUMBER_INT, TOKENS.NUMBER_FLOAT}

local __math_priority_1 = {TOKENS.OR}

local __math_priority_2 = {TOKENS.AND}

local __math_priority_3 = {TOKENS.EQUAL_COMPARISON, TOKENS.GREATER_EQUAL, TOKENS.GREATER, TOKENS.LESS_EQUAL,
                           TOKENS.LOWER, TOKENS.DIFFERENT}

local __math_priority_4 = {TOKENS.ADD, TOKENS.SUB}

local __math_priority_5 = {TOKENS.DIV, TOKENS.MUL, TOKENS.MOD}

local __math_unary = {TOKENS.SUB, TOKENS.NOT}

local _M = {}

local parser = {}
parser.__index = parser

function _M.newParser()
    local self = setmetatable({}, parser)

    self.tokens = {}
    self.size = 0
    self.pointer = 1
    self.file_path = "?"

    self.buffer = {
        kind = KINDS.PROGRAM,
        body = {}
    }

    self.scopes = {self.buffer.body}

    self.errors = {}
    self.warns = {}
    self.operations = 0

    return self
end

function parser:set(tokens, file_path)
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

local function buildMessage(self, msg, level)
    local window = getContext(self)

    local prevError = color8.error
    color8.error = true

    local blue = color8.sfcolor(50, 150, 255)
    local teal = color8.sfcolor(0, 128, 128)
    local red = color8.sfcolor(255, 0, 0)
    local reset = color8.sreset()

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
            markParts[#markParts + 1] = (isError and red or teal) .. string.rep(isError and "^" or "-", #buf)
        end
    end

    color8.error = prevError

    local line = errToken and errToken.line or -1
    local column = errToken and errToken.column or -1

    local header = string.format("%s ['%s'] %sline:%s column:%s%s\n%s\n\n", level, self.file_path, blue, line, column,
        reset, msg)

    return header .. table.concat(textParts) .. "\n" .. table.concat(markParts) .. reset
end

function parser:error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg, "ERROR")
end

function parser:warn(msg)
    self.warns[#self.warns + 1] = buildMessage(self, msg, "WARNING")
end

function parser:peek(off)
    self.operations = self.operations + 1
    return self.tokens[self.pointer + (off or 0)]
end

function parser:getLocalScope()
    return self.scopes[#self.scopes]
end

function parser:openScope(body_pointer)
    self.scopes[#self.scopes + 1] = body_pointer
end

function parser:closeScope()
    if #self.scopes < 1 then
        self:error("Can't close global scope")
    end
    table.remove(self.scopes, #self.scopes)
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
    return self.pointer > self.size or #self.errors > 0
end

function parser:parsePrimary(canAcceptList)
    local tok = self:peek()
    if not tok then
        self:EOFError()
        return {
            kinds = KINDS.ERROR,
            value = 0
        }
    end

    if tok.type == TOKENS.OPEN_PARENTHESES then
        self:consume()
        local expr = self:parseExpression(canAcceptList)
        self:CEexpect(TOKENS.CLOSE_PARENTHESES)
        return expr
    end

    if self:expect(TOKENS.NUMBER_INT) or self:expect(TOKENS.NUMBER_FLOAT) then
        if self:expect(TOKENS.NUMBER_INT) then
            local tok = self:consume()
            return {
                kind = KINDS.LITERAL_INT,
                value = tok:getString()
            }
        elseif self:expect(TOKENS.NUMBER_FLOAT) then
            local tok = self:consume()
            return {
                kind = KINDS.LITERAL_FLOAT,
                value = tok:getString()
            }
        end
    end

    if self:expect(TOKENS.STRING) then
        local tok = self:consume()
        return {
            kind = KINDS.LITERAL_STRING,
            value = tok:getString()
        }
    end

    if self:expect(TOKENS.FALSE) or self:expect(TOKENS.TRUE) then
        local tok = self:consume()
        return {
            kind = KINDS.LITERAL_BOOL,
            value = tok:getString()
        }
    end

    if self:expect(TOKENS.NAME) then
        if self:expect(TOKENS.OPEN_PARENTHESES, 1) then
            return self:parseCall()
        end

        local tok = self:consume()

        local node = {
            kind = KINDS.VAR_REF,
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

    if self:peek() == nil then
        self:EOFError()
        return
    end

    self:error(string.format("Invalid primary expression ['%s'] ['%s']", tok.token, tok.buf))
end

function parser:parseCast(canAcceptList)
    local left = self:parsePrimary(canAcceptList)

    while self:expect(TOKENS.COLON) do
        self:consume()
        local info = self:parseType()
        self:CEexpect(TOKENS.COLON)
        left = {
            kind = KINDS.CAST,
            target = info,
            value = left
        }
    end

    return left
end

function parser:parsePostfix(canAcceptList)
    local base = self:parseCast(canAcceptList)

    local ops = {}

    while true do
        -- if self:expect(TOKENS.OPEN_BRACKETS) then
        --    self:consume()
        --    local index = self:parseExpression(canAcceptList)
        --    self:CEexpect(TOKENS.CLOSE_BRACKETS)
        --
        --    table.insert(ops, {
        --        kind = KINDS.INDEX_FIELD_ACCESS,
        --        index = index
        --    })
        -- else
        --    break
        -- end
        break
    end

    if #ops > 0 then
        return {
            kind = KINDS.VAR_REF_FIELDS,
            base = base,
            ops = ops
        }
    end

    return base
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

function parser:makeType(typeKind)
    return {
        type = typeKind,
        node = {}
    }
end

function parser:makeListType(elementType)
    return {
        type = KINDS.VAR_LIST_TYPE,
        node = elementType
    }
end

function parser:compareTypes(a, b)
    if not a or not b or a.type ~= b.type then
        return false
    end

    if a.type == KINDS.VAR_LIST_TYPE then
        return self:compareTypes(a.node, b.node)
    end

    return true
end

function parser:getExpressionType(expression)
    if not expression then
        print("NOT EXPRESSION")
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

    elseif kind == KINDS.LITERAL_BOOL then
        return self:makeType(KINDS.TYPE_BOOL)

    elseif kind == KINDS.CAST then
        return expression.target

    elseif kind == KINDS.LITERAL_LIST then
        local elementType

        for _, value in ipairs(expression.values) do
            local currentType = self:getExpressionType(value)

            if not currentType then
                return nil
            end

            if elementType and not self:compareTypes(elementType, currentType) then
                return nil
            end

            elementType = elementType or currentType
        end

        if not elementType then
            return nil
        end

        return self:makeListType(elementType)

    elseif kind == KINDS.UNARY_EXPRESSION then
        local op = expression.operation

        if op == "!" or op == "not" then
            return self:makeType(KINDS.TYPE_BOOL)
        end

        return self:getExpressionType(expression.expr)

    elseif kind == KINDS.BINARY_EXPRESSION then
        local op = expression.operation

        if op == "==" or op == "!=" or op == "<" or op == ">" or op == "<=" or op == ">=" or op == "and" or op == "or" then
            return self:makeType(KINDS.TYPE_BOOL)
        end

        local left = self:getExpressionType(expression.left)
        local right = self:getExpressionType(expression.right)

        if not left or not right then
            return nil
        end

        if op == "/" or left.type == KINDS.TYPE_FLOAT or right.type == KINDS.TYPE_FLOAT then
            return self:makeType(KINDS.TYPE_FLOAT)
        end

        if self:compareTypes(left, right) then
            return left
        end

        return nil

    elseif kind == KINDS.VAR_REF then
        return nil
    end

    return nil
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

        self:CEexpect(TOKENS.GREATER)

        return {
            type = KINDS.VAR_LIST_TYPE,
            node = elementType
        }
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

    local canAcceptList = false

    if self:expect(TOKENS.COLON) then
        canAcceptList = true
        self:consume()

        tbl.type = self:parseType()
        self:CEexpect(TOKENS.COLON)
    end

    self:CEexpect(TOKENS.EQUAL_ASSIGNING)

    tbl.expression = self:parseExpression(canAcceptList)

    if tbl.type == KINDS.VAR_ANY_TYPE then
        tbl.type = (self:getExpressionType(tbl.expression) or {}).type
    end

    return tbl
end

function parser:checkParseVarDef()
    if self:expect(TOKENS.VAR) then
        self:consume()
        return true
    end
    return false
end

function parser:tick()
    self.operations = 0
    local clock = os.clock()

    if self:finished() then
        return self.operations, os.clock() - clock
    end

    local body = {}

    if self:checkParseVarDef() then
        body = self:parseVarDef()

        goto continue_tick
    end

    ::continue_tick::

    self:pushBack(body)

    if self:expect(TOKENS.SEMICOLON) then
        self:consume()
    end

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

function parser:getTree()
    return self.buffer
end

return _M
