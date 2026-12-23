-- made by Mega-Blaster-Code 2026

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

_M.builtins = require(path .. ".builtins")

local lexer = require(path .. ".lexer")
local parser = require(path .. ".parser")
local semantic_module = require(path .. ".semantic.module")
_M.semantic_module = semantic_module
local semantic = require(path .. ".semantic.basic")

local linker = require(path .. ".linker.rawast")

_M.IRkinds = require(path .. ".IRkinds")
_M.IRtext = require(path .. ".IR.text")
_M.IRbytecode = require(path .. ".IR.bytecode")
local IR = require(path .. ".IR.generator")

local emiter = require(path .. ".emiter.emiter")

local compiler = {}
compiler.__index = compiler

function _M.newCompiler()
    local self = setmetatable({}, compiler)

    self.stage = "IDLE"

    self.lexer = nil
    self.parser = nil
    self.semantic = nil

    self.file_path = ""
    self.content = ""

    self.tokens = {}
    self.tree = {}

    self.errors = {}
    self.warns = {}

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

function compiler:getWarns()
    return self.warns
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
        self.stage = "SEMANTIC"
        for i, v in ipairs(self.parser:getWarns()) do
            print("Warning!")
            self.warns[#self.warns + 1] = v
        end

        self.semantic = semantic.newSemantic()
        self.semantic:set(self.tree, self.file_path)
        return 0, 0
    end

    local before = p.pointer
    local op, time = self:step(p)

    return op, time
end

function compiler:tickSemantic()
    local s = self.semantic

    if not s then
        return 0, 0
    end

    if s:finished() then
        self.stage = "LINKER"
        for i, v in ipairs(self.semantic:getWarns()) do
            print("Warning!")
            self.warns[#self.warns + 1] = v
        end
        if self.semantic:getFailed() then
            self:fail(self.semantic:getErrors())
        end

        self.linker = linker.newLinker()
        self.linker:set(self.file_path, self.semantic)

        return 0, 0
    end

    local op, time = s:start(self.tree)

    return op, time
end

function compiler:tickLinker()
    local l = self.linker

    if not l then
        return 0, 0
    end

    if l:finished() then
        self.linked = l:getTree()
        for i, v in ipairs(l:getWarns()) do
            self.warns[#self.warns + 1] = v
        end
        if l:getFailed() then
            self:fail(l:getErrors())
        else
            self.stage = "IR"
			self.IR = IR.newIR()
			self.IR:set(self.linked, self.file_path)
        end
        return 0, 0
    end

    return l:start(self.tree)
end

function compiler:tickIR()
	local ir = self.IR

	if not self.IR then
		return 0, 0
	end

    if ir:finished() then
        self.program = ir:getProgram()
        self.irText = ir:getText()
        for i, v in ipairs(ir:getWarns()) do
            self.warns[#self.warns + 1] = v
        end

        if ir:getFailed() then
            self:fail(ir:getErrors())
        else
            self.stage = "DONE"
        end
        return 0, 0
    end

    return ir:start(self.linked)
end

function compiler:tick()
    if self.stage == "LEXER" then
        return self:tickLexer()
    end

    if self.stage == "PARSER" then
        return self:tickParser()
    end

    if self.stage == "SEMANTIC" then
        return self:tickSemantic()
    end

	if self.stage == "LINKER" then
        return self:tickLinker()
    end

	if self.stage == "IR" then
		return self:tickIR()
	end

    return 0, 0
end

function compiler:getTokens()
    return self.tokens
end

function compiler:getTree()
    return self.tree
end

function compiler:getLinkedResult()
    return self.linked
end

function compiler:getIRText()
    return self.irText
end

function compiler:getProgram()
	return self.program
end

return _M
