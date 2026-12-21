local inspect = require("C_inspect")

local cnano = require("cnano")
local IRKINDS = cnano.IRkinds

local color8 = cnano.color8

local KINDS = cnano.ASTkinds

local _M = {}

local IR = {
    build = {}
}
IR.__index = IR

function _M.newIR()
    local self = setmetatable({}, IR)

    self.AST = {}
    self.file_path = "?"

    self.builtin = {}

    self.errors = {}
    self.warns = {}

    self.program = {}

	self.id = 0

    self.done = false

    return self
end

function IR:set(AST, file_path)
    self.AST = AST
    self.file_path = file_path or self.file_path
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

function IR:error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg, "ERROR")
end

function IR:warn(msg)
    self.warns[#self.warns + 1] = buildMessage(self, msg, "WARNING")
end

function IR:pushBack(body)
    self.program[#self.program + 1] = body
end

function IR:newTempVar(type)
	self.id = self.id + 1
	local var = {
		name = "r" .. self.id,
		type = type
	}
	return var
end

local opToName = {
	["+"] = "add",
	["-"] = "sub",
	["*"] = "mul",
	["/"] = "div",
	["+"] = "add",
	["+"] = "add",
}

function IR.build.expression(self, expression)
	if expression.kind == KINDS.BINARY_EXPRESSION then
		local op = expression.op
		local left = expression.left
		local right = expression.right

	end
end

function IR.build.program(self, branch)
    self:generate(branch.body)
end

function IR.build.varDeclaration(self, branch)
	
end

local BUILD = {
    [KINDS.PROGRAM] = IR.build.program,
    [KINDS.VAR_DECLARATION] = IR.build.varDeclaration,
    [KINDS.VAR_ASSIGNMENT] = IR.build.ignore,
    [KINDS.IF] = IR.build.ignore,
    [KINDS.WHILE] = IR.build.ignore,
    [KINDS.FUNCTION_DECLARATION] = IR.build.ignore,
    [KINDS.RETURN] = IR.build.ignore,
    [KINDS.IMPORT] = IR.build.ignore,
    [KINDS.FUNCTION_CALL] = IR.build.ignore,
    [KINDS.EXTERN_FUNCTION_CALL] = IR.build.ignore,
    [KINDS.BREAK] = IR.build.ignore
}

function IR:generate(branch)
    local handler = BUILD[branch.kind]

    if handler then
        handler(self, branch)
    end

    if branch.kind == KINDS.PROGRAM then
        self.done = true
    end

    return 0, 0
end

function IR:start(tree)
	print(inspect(tree))
    self:generate(tree)
end

function IR:finished()
    return self.done
end

function IR:getFailed()
    return #self.errors ~= 0
end

function IR:getWarned()
    return #self.warns ~= 0
end

function IR:getErrors()
    return self.errors
end

function IR:getWarns()
    return self.warns
end

function IR:getProgram()
    return {
        kind = IRKINDS.PROGRAM,
        body = self.program
    }
end

return _M
