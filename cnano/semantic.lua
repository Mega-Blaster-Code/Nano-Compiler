local inspect = require("C_inspect")

local cnano = require("cnano")

local color8 = cnano.color8

local KINDS = cnano.ASTkinds

local __name_to_type = {
    ["bool"] = KINDS.TYPE_BOOL,
    ["int"] = KINDS.TYPE_INT,
    ["float"] = KINDS.TYPE_FLOAT,
    ["string"] = KINDS.TYPE_STRING
}

local __types = {
    [KINDS.TYPE_BOOL] = true,
    [KINDS.TYPE_INT] = true,
    [KINDS.TYPE_FLOAT] = true,
    [KINDS.TYPE_STRING] = true
}

local _M = {}

local semantic = {
    build = {}
}
semantic.__index = semantic

function _M.newSemantic()
    local self = setmetatable({}, semantic)

    self.AST = {}
    self.file_path = "?"

    self.line = 0
    self.column = 0

    self.functions = {}
    self.scopes = {}

    self.errors = {}
    self.warns = {}
    self.operations = 0

    self.done = false

    return self
end

function semantic:getLocalScope()
    return self.scopes[#self.scopes]
end

function semantic:openScope()
    self.scopes[#self.scopes + 1] = {}
end

function semantic:closeScope()
    self.scopes[#self.scopes] = nil
end

function semantic:getVar(name)
    for i = #self.scopes, 1, -1 do
        local scope = self.scopes[i]
        if scope[name] then
            return scope[name]
        end
    end
    return nil
end

function semantic:defineVar(name, _type)
    local scope = self:getLocalScope()
    if scope[name] then
        self:error("Variable already declared " .. name)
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

    local prevError = color8.error
    color8.error = true

    local blue = color8.sfcolor(50, 150, 255)
    local teal = color8.sfcolor(0, 128, 128)
    local red = color8.sfcolor(255, 0, 0)
    local orange = color8.sfcolor(255, 128, 0)
    local gray = color8.sfcolor(128, 128, 128)
    local reset = color8.sreset()

    local color = gray

    if level == "ERROR" then
        color = red
    elseif level == "WARNING" then
        color = orange
    end

    local header = string.format("%s%s%s ['%s'] %s%s\n%s\n", color, level, reset, self.file_path, blue, reset, msg)

    local result = header .. teal .. reset

    color8.error = prevError

    return result
end

function semantic:error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg, "ERROR")
end

function semantic:warn(msg)
    self.warns[#self.warns + 1] = buildMessage(self, msg, "WARNING")
end

function semantic.build.analyzeExpression(self, branch)
	local kind = branch.kind

	if kind == KINDS.LITERAL_INT then
		
	elseif kind == KINDS.LITERAL_FLOAT then

	elseif kind == KINDS.LITERAL_BOOL then

	elseif kind == KINDS.LITERAL_STRING then

	elseif kind == KINDS.VAR_REF then
		local var = self:getVar(branch.name)
		if not var then
			self:error("Variable \"" .. branch.name .. "\" is not declared in expression")
		end
	elseif kind == KINDS.BINARY_EXPRESSION then
		local left = branch.left
		local right = branch.right

		semantic.build.analyzeExpression(self, left)
		semantic.build.analyzeExpression(self, right)
	elseif kind == KINDS.UNARY_EXPRESSION then
		semantic.build.analyzeExpression(self, branch.expr)
	elseif kind == KINDS.CAST then
		semantic.build.analyzeExpression(self, branch.value)
	elseif kind == KINDS.ARRAY_INDEX then
		print(inspect(branch))
		semantic.build.analyzeExpression(self, branch.base)
		for i, v in ipairs(branch.ops) do
			semantic.build.analyzeExpression(self, v.index)
		end
	else
		self:error("what " .. kind)
	end

	--print("EXPRESSION", inspect(branch))
end

function semantic.build.analyzeProgram(self, branch)
    for i, instruction in ipairs(branch.body) do
        self:analyze(instruction)
    end
end

function semantic.build.analyzeVarDeclaration(self, branch)
    self:defineVar(branch.name, branch.type)
end

function semantic.build.analyzeVarAssignment(self, branch)
	local left = branch.target
	local right = branch.expression
	semantic.build.analyzeExpression(self, left)
	semantic.build.analyzeExpression(self, right)
end

function semantic.build.analyzeIf(self, branch)
    self:openScope()
	semantic.build.analyzeExpression(self, branch.expression)
    for i, instruction in ipairs(branch.body) do
        self:analyze(instruction)
    end
end

function semantic.build.analyzeWhile(self, branch)
    self:openScope()
	semantic.build.analyzeExpression(self, branch.expression)
    for i, instruction in ipairs(branch.body) do
        self:analyze(instruction)
    end
end

local BUILD = {
    [KINDS.PROGRAM] = semantic.build.analyzeProgram,
    [KINDS.VAR_DECLARATION] = semantic.build.analyzeVarDeclaration,
    [KINDS.VAR_ASSIGNMENT] = semantic.build.analyzeVarAssignment,
    [KINDS.IF] = semantic.build.analyzeIf,
    [KINDS.WHILE] = semantic.build.analyzeWhile
}

function semantic:analyze(branch)

    local kind = branch.kind

    local program = BUILD[kind]

    io.stderr:write(kind)
    io.stderr:write("\n")

    program(self, branch)

    if kind == KINDS.PROGRAM then
        self.done = true
    end

    return 0, 0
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
