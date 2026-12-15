local cnano = require("cnano")

local color8 = cnano.color8

local TOKENS, MATCHES
do
    local INFO = cnano.tokens
    TOKENS, MATCHES = INFO.tokens, INFO.matches
end

local SYMBOLS, KEYWORDS = {}, {}
for _, info in ipairs(MATCHES.simple) do
    if info.str:match("^[%a_][%w_]*$") then
        KEYWORDS[info.str] = info.type
    else
        SYMBOLS[#SYMBOLS + 1] = info
    end
end
table.sort(SYMBOLS, function(a, b)
    return #a.str > #b.str
end)

local function isDigit(c)
    return c:match("%d") ~= nil
end

local function isHexDigit(c)
    return c:match("%x") ~= nil
end

local SIMPLE_ESCAPES = {
    n = "\n",
    t = "\t",
    r = "\r",
    a = "\a",
    b = "\b",
    f = "\f",
    v = "\v",
    ["\\"] = "\\",
    ['"'] = '"',
    ["'"] = "'"
}

local function isNameStart(c)
    return c:match("[%a_]") ~= nil
end

local function isNameChar(c)
    return c:match("[%w_]") ~= nil
end

local function isSpace(c)
    return c:match("%s") ~= nil
end

local _M = {}

local token = {}
token.__index = token

function _M.newToken()
    local self = setmetatable({}, token)
    self:clean()
    return self
end

function token:push(char)
    self.buffer[#self.buffer + 1] = char
end

function token:getSize()
    return #self.buffer
end

function token:getString()
    return table.concat(self.buffer)
end

function token:isType(t)
    return t == self.type
end

function token:matchBuffer(pattern, init)
    return self:getString():gmatch(pattern, init)
end

function token:equal(buffer)
    local bsize = #buffer
    if bsize ~= #self.buffer then
        return false
    end
    for i = 1, bsize do
        if buffer[i] ~= self.buffer[i] then
            return false
        end
    end
    return true
end

function token:clean()
    self.buffer = {}
    self.type = TOKENS.NULL
    self.line = 0
    self.column = 0
end

function token:__tostring()
    return string.format("{\n  buffer = \"%s\",\n  %s, #%d, %s, %d:%d\n}", self:getString(), tostring(self.value),
        #self.buffer, self.type, self.line, self.column)
end

local lexer = {}
lexer.__index = lexer

function _M.newLexer()
    local self = setmetatable({}, lexer)

    self.content = {}
    self.size = 0
    self.pointer = 1

    self.line = 1
    self.column = 0

    self.workingToken = _M.newToken()
    self.tokens = {}

    self.done = false

    self.errors = {}

    self.operations = 0

    return self
end

local function buildMessage(self, msg, level)
    local line = {}

    line[#line + 1] = string.format("%d:%d %s ['%s'] line:%d column:%d%s", self.line, self.column, level,
        color8.sfcolor(50, 150, 255), self.line, self.column, color8.sreset())
    line[#line + 1] = string.format("%s", msg)

    return table.concat(line, "\n")
end

function lexer:error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg, "ERROR")
end

function lexer:warn()

end

function lexer:pushToToken(char)
    self.workingToken:push(char)
end

function lexer:pushNewToken(type)
    local t = self.workingToken
    t.line = self.line
    t.column = self.column - t:getSize() + 1
    t.type = type or TOKENS.NULL
    self.tokens[#self.tokens + 1] = t
    self.workingToken = _M.newToken()
end

function lexer:set(file_path, content)
    self.size = #content
    local t = {}
    for i = 1, self.size do
        t[i] = content:sub(i, i)
    end
    self.file_path = file_path
    self.content = t
    self.pointer = 1
    self.line = 1
    self.column = 0
    self.tokens = {}
    self.workingToken = _M.newToken()
    return self
end

function lexer:peek(off)
    self.operations = self.operations + 1
    local p = self.pointer + (off or 0)
    if p < 1 or p > self.size then
        return nil
    end
    return self.content[p]
end

function lexer:peekString(n)
    self.operations = self.operations + 1
    local p = self.pointer
    if p + n - 1 > self.size then
        return nil
    end
    return table.concat(self.content, "", p, p + n - 1)
end

function lexer:consume()
    self.operations = self.operations + 1
    local p = self.pointer
    local char = self.content[p]
    self.pointer = p + 1
    if char == "\n" then
        self.column = 0
        self.line = self.line + 1
    else
        self.column = self.column + 1
    end
    return char
end

function lexer:finished()
    return self.pointer > self.size or self:getFailed()
end

function lexer:consumeWhile(pred)
    self.operations = self.operations + 1
    while true do
        local c = self:peek()
        if not c or not pred(c) then
            break
        end
        self:pushToToken(self:consume())
    end
end

function lexer:skipWhitespace()
    while true do
        local c = self:peek()
        if not c or not isSpace(c) then
            break
        end
        self:consume()
    end
end

function lexer:lexBasic()
    for _, info in ipairs(SYMBOLS) do
        if self:peekString(#info.str) == info.str then
            for _ = 1, #info.str do
                self:pushToToken(self:consume())
            end
            self:pushNewToken(info.type)
            return true
        end
    end
    return false
end

function lexer:lexEscape()
    local startLine, startColumn = self.line, self.column

    local function fail(msg)
        self:error(string.format("invalid scape [%s]", msg))
        return
    end

    local c = self:peek()
    if not c then
        self:error("unfinished string")
        return
    end

    if SIMPLE_ESCAPES[c] then
        self:pushToToken(self:consume())
        return SIMPLE_ESCAPES[c]
    end

    if c == "x" or c == "X" then
        self:pushToToken(self:consume())
        local digits = ""
        for _ = 1, 2 do
            local h = self:peek()
            if not h or not isHexDigit(h) then
                fail("\\x invalid. expected 2 hex numbers")
            end
            digits = digits .. h
            self:pushToToken(self:consume())
        end
        return string.char(tonumber(digits, 16))
    end

    if isDigit(c) then
        local digits = ""
        for _ = 1, 3 do
            local d = self:peek()
            if not d or not isDigit(d) then
                break
            end
            digits = digits .. d
            self:pushToToken(self:consume())
        end
        local value = tonumber(digits)
        if value > 255 then
            fail(string.format("\\%s invalid (max \\255)", digits))
        end
        return string.char(value)
    end

    if c == "\n" then
        fail("invalid '\\'")
    end

    fail(string.format("invalid '\\%s'", c))
end

function lexer:lexString()
    local quote = self:consume()

    local value = {}
    while true do
        local ch = self:peek()

        if not ch or ch == "\n" then
            self:error("unfinished string")
            return
        end

        if ch == quote then
            self:consume()
            break
        end

        self:pushToToken(self:consume())

        if ch == "\\" then
            value[#value + 1] = self:lexEscape()
        else
            value[#value + 1] = ch
        end
    end

    self.workingToken.value = table.concat(value)
    self:pushNewToken(TOKENS.STRING)
    return true
end

function lexer:lexComment()
    self:consume()
    self:consume()

    while true do
        local ch = self:peek()

        if not ch then
            break
        end

        if ch == "\n" then
            break
        end

        self:consume()
    end

    return true
end

function lexer:lexNumber()
    local c, nxt = self:peek(), self:peek(1)
    local kind = TOKENS.NUMBER_INT

    if c == "0" and nxt and (nxt == "x" or nxt == "X") then
        self:pushToToken(self:consume())
        self:pushToToken(self:consume())

        local before = self.workingToken:getSize()
        self:consumeWhile(isHexDigit)
        if self.workingToken:getSize() == before then
            self:error("invalid hex")
            return
        end
    elseif c == "." then
        self:pushToToken(self:consume())
        self:consumeWhile(isDigit)
        kind = TOKENS.NUMBER_FLOAT
    else
        self:consumeWhile(isDigit)
        if self:peek() == "." then
            self:pushToToken(self:consume())
            self:consumeWhile(isDigit)
            kind = TOKENS.NUMBER_FLOAT
        end
    end

    local tail = self:peek()
    if tail and isNameChar(tail) then
        self:error(string.format("invalid number: '%s%s'", self.workingToken:getString(), tail))
        return
    end

    local value = tonumber(self.workingToken:getString())
    if kind == TOKENS.NUMBER_FLOAT then
        value = value + 0.0
    end
    self.workingToken.value = value

    self:pushNewToken(kind)
    return true
end

function lexer:lexName()
    self:consumeWhile(isNameChar)
    local str = self.workingToken:getString()
    self:pushNewToken(KEYWORDS[str] or TOKENS.NAME)
    return true
end

function lexer:lexComplex()
    local c = self:peek()
    if not c then
        return false
    end

    if c == "/" and self:peek(1) == "/" then
        return self:lexComment()
    end

    if isDigit(c) then
        return self:lexNumber()
    end

    if c == "." then
        local nxt = self:peek(1)
        if nxt and isDigit(nxt) then
            return self:lexNumber()
        end
        return false
    end

    if c == '"' or c == "'" then
        return self:lexString()
    end

    if isNameStart(c) then
        return self:lexName()
    end

    return false
end

function lexer:tick()
    local clock = os.clock()
    self.operations = 0

    self:skipWhitespace()

    if self:finished() then
        return 0, os.clock() - clock
    end

    if not self:lexComplex() and not self:lexBasic() then
        self:error(string.format("unexpected char '%s'", self:peek()))
        return os.clock() - clock
    end

    return self.operations, os.clock() - clock
end

function lexer:start()
    while not self:finished() do
        self:tick()
    end
    return self.tokens
end

function lexer:__tostring()
    return string.format("lexer(%d, %d, #%d, %s)", self.line, self.column, #self.tokens,
        self:finished() and "true" or "false")
end

function lexer:showTokens()
    for i = 1, #self.tokens do
        print(self.tokens[i])
    end
end

function lexer:getTokens()
    return self.tokens
end

function lexer:clean(content)
    content = content or self.content
    self.size = #content
    local t = {}
    for i = 1, self.size do
        t[i] = content:sub(i, i)
    end
    self.content = t
    self.pointer = 1
    self.line = 1
    self.column = 0
    self.tokens = {}
    self.workingToken = _M.newToken()
end

function lexer:getFailed()
    return #self.errors ~= 0
end

function lexer:getErrors()
    return self.errors
end

return _M
