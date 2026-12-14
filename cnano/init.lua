local path = ...

local file2io = require("cnano.file2io")

local _M = {}

package.loaded[path] = _M

_M.tokens = require(path .. ".tokens")
_M.color8 = require(path .. ".color8")
_M.ASTkinds = require(path .. ".ASTkinds")

_M.file2io = file2io.open
_M.file2ioSeted = false

function _M.setFileReadCallback(fn)
    _M.file2io = fn
    _M.file2ioSeted = true
end

-- names that parser.lua uses but tokens.lua spells differently
_M.tokens.tokens.LOWER = _M.tokens.tokens.LESS
_M.tokens.tokens.CLOSE_PARENTHESES = _M.tokens.tokens.CLOSED_PARENTHESES

local lexer = require(path .. ".lexer")
local parser = require(path .. ".parser")

local compiler = {}
compiler.__index = compiler

function _M.newCompiler()
    local self = setmetatable({}, compiler)

    self.stage = "IDLE"

    self.lexer = nil
    self.parser = nil

    self.file_path = ""
    self.content = ""

    self.tokens = {}
    self.tree = {}

    self.errors = {}

    return self
end

function compiler:getParserResult()
    return self.tree
end

function compiler:getLexerResult()
    return self.tokens
end

function compiler:finished()
    return self.stage == "DONE" or self.stage == "FAILED"
end

function compiler:getStage()
    return self.stage
end

function compiler:finishedLexer()
    if not self.lexer then
        return false
    end
    return self.lexer:finished()
end

function compiler:finishedParser()
    if not self.parser then
        return false
    end
    return self.parser:finished()
end

function compiler:getFailed()
    return self.stage == "FAILED"
end

function compiler:getErrors()
    return self.errors
end

function compiler:fail(errors)
    self.errors = {}
    self.stage = "FAILED"

    for i, err in ipairs(errors) do
        local text = type(err) == "table" and err.message or tostring(err)
        self.errors[i] = text
    end
end

function compiler:step(worker)
    local op, time = worker:tick()

    if worker:getFailed() then
        self:fail(worker:getErrors())
    end

    return op, time
end

function compiler:set(file_path)
    self.stage = "IDLE"

    self.lexer = nil
    self.parser = nil

    self.tokens = {}
    self.tree = {}
    self.errors = {}

    self.file_path = file_path

    local content, err = _M.file2io(file_path, "rb")

    if not content then
        err = err or ("Fail to open file " .. tostring(file_path))
        self:fail({err})
        return false, err
    end

    if not _M.file2ioSeted then
        local handle = content
        content = handle:read("*a")
        handle:close()
    end

    if type(content) ~= "string" then
        err = "FileOpen function returned invalid data"
        self:fail({err})
        return false, err
    end

    self.content = content

    local lex = lexer.newLexer():set(file_path, content)

    self.lexer = lex
    self.stage = "LEXER"

    return true
end

function compiler:tickLexer()
    local lex = self.lexer

    if not lex then
        return 0, 0
    end

    if not lex:finished() then
        return self:step(lex)
    end

    print("FINSHED", lex:getTokens())
    self.tokens = lex:getTokens()
    self.parser = parser.newParser():set(self.tokens, self.file_path)
    self.stage = "PARSER"

    if self.parser:getFailed() then
        self:fail(self.parser:getErrors())
    end

    return 0, 0
end

function compiler:tickParser()
    local p = self.parser

    if not p then
        return 0, 0
    end

    if p:finished() then
        self.tree = p:getTree()
        self.stage = "DONE"
        return 0, 0
    end

    local before = p.pointer
    local op, time = self:step(p)

    return op, time
end

function compiler:tick()
    if self.stage == "LEXER" then
        return self:tickLexer()
    end

    if self.stage == "PARSER" then
        return self:tickParser()
    end

    return 0, 0
end

function compiler:getTokens()
    return self.tokens
end

function compiler:getTree()
    return self.tree
end

return _M
