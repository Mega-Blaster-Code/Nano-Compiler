local cnano = require("cnano")
local IRKINDS = cnano.IRkinds
local KINDS = cnano.ASTkinds
local color8 = cnano.color8
local builtins = cnano.builtins
local text = cnano.IRtext
local bytecode = cnano.IRbytecode

local _M = {}

local IR = {}
IR.__index = IR

local INIT_NAME = "__init"

function _M.newIR()
    local self = setmetatable({}, IR)

    self.file_path = "?"

    self.errors = {}
    self.warns = {}

	self.text = text.newWriter()
	self.byte = bytecode.newWriter()

    self.imports = {}
    self.globals = {}
    self.program = {}

    self.funcs = {}
    self.structNames = {}
    self.usedStructNames = {}
    self.names = {
        main = true,
        [INIT_NAME] = true
    }

    self.globalScope = {}
    self.globalCount = 0

	self.gtext = ""
	self.btext = ""
    self.tree = nil
    self.done = false

    return self
end

function IR:set(tree, file_path)
    self.tree = tree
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
	error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg, "ERROR")
end

function IR:warn(msg)
    self.warns[#self.warns + 1] = buildMessage(self, msg, "WARNING")
end

function IR:fail(msg)
    self:error("IR generator encoutered a unknown AST: " .. msg)
end

local function simple(kind)
    return {
        type = kind,
        node = {}
    }
end

local function isList(t)
    return t and t.type == KINDS.TYPE_LIST
end

local numeric = {
    [KINDS.TYPE_INT] = true,
    [KINDS.TYPE_FLOAT] = true
}

local function hasCall(node)
    if node.kind == KINDS.FUNCTION_CALL then
        return true
    end
    for _, value in pairs(node) do
        if type(value) == "table" and hasCall(value) then
            return true
        end
    end
    return false
end

local function defaultValue(t)
    local kind = t.type

    if kind == KINDS.TYPE_INT then
        return {
            kind = KINDS.LITERAL_INT,
            value = "0"
        }
    elseif kind == KINDS.TYPE_FLOAT then
        return {
            kind = KINDS.LITERAL_FLOAT,
            value = "0.0"
        }
    elseif kind == KINDS.TYPE_BOOL then
        return {
            kind = KINDS.LITERAL_BOOL,
            value = "false"
        }
    elseif kind == KINDS.TYPE_STRING then
        return {
            kind = KINDS.LITERAL_STRING,
            value = ""
        }
    elseif kind == KINDS.TYPE_LIST then
        return {
            kind = KINDS.LITERAL_LIST,
            values = {defaultValue(t.node)}
        }
	elseif kind == KINDS.TYPE_DYNAMIC then
        return {
            kind = KINDS.LITERAL_DYNAMIC,
            values = {defaultValue(t.node)}
        }
    elseif kind == KINDS.TYPE_STRUCT then
        return {
            kind = KINDS.LITERAL_NULL
        }
    elseif kind == KINDS.TYPE_OPAQUE then
		return {
			kind = KINDS.LITERAL_OPAQUE,
			values = "%opaque%"
		}
	end

    error("no default value for type " .. tostring(kind))
end

local function readableName(mangled)
    local pattern = "^" .. string.rep("%a", 16) .. "_(.-)_" .. string.rep("%a", 16) .. "$"
    return mangled:match(pattern) or mangled
end

function IR:openScope()
    self.scopes[#self.scopes + 1] = {}
end

function IR:closeScope()
    self.scopes[#self.scopes] = nil
end

function IR:define(name, reg)
    self.scopes[#self.scopes][name] = reg
end

function IR:lookup(name)
    for i = #self.scopes, 1, -1 do
        local reg = self.scopes[i][name]
        if reg then
            return reg
        end
    end

    local reg = self.globalScope[name]
    if reg then
        return reg
    end

    self:fail("Undefined variable " .. tostring(name))
end

function IR:newReg(t, global)
    local id
    if global then
        self.globalCount = self.globalCount + 1
        id = self.globalCount
    else
        self.regCount = self.regCount + 1
        id = self.regCount
    end

    return {
        kind = IRKINDS.REGISTER,
        id = id,
        global = global or false,
        type = self:irType(t)
    }
end

function IR:irType(t)
    if not t or t.ir then
        return t
    end

    if t.type == KINDS.TYPE_STRUCT then
        local name = self.structNames[t.name]
        if not name then
            local base = readableName(t.name)
            name = base
            local n = 1
            while self.usedStructNames[name] do
                n = n + 1
                name = base .. "_" .. n
            end
            self.usedStructNames[name] = true
            self.structNames[t.name] = name
        end
        return {
            type = t.type,
            node = {},
            name = name,
            ir = true
        }
    end

    if t.type == KINDS.TYPE_LIST or t.type == KINDS.TYPE_DYNAMIC then
        return {
            type = t.type,
            node = self:irType(t.node),
            maxSize = t.maxSize,
            ir = true
        }
    end

    return t
end

function IR:emit(instr)
    local code = self.code
    code[#code + 1] = instr
    instr.pos = #code
    return instr
end

function IR:newLabel()
    return {}
end

function IR:mark(label)
    label.index = #self.code + 1
end

function IR:jump(label)
    local instr = self:emit({
        kind = IRKINDS.JMP,
        label = label
    })
    self.jumps[#self.jumps + 1] = instr
end

function IR:jumpIfFalse(cond, label)
    local instr = self:emit({
        kind = IRKINDS.JIF,
        cond = cond,
        label = label
    })
    self.jumps[#self.jumps + 1] = instr
end

function IR:assign(dest, new, src)
    if new then
        self:emit({
            kind = IRKINDS.DECLARE,
            dest = dest,
            init = src
        })
    else
        self:emit({
            kind = IRKINDS.MOVE,
            dest = dest,
            src = src
        })
    end
end

function IR:typeOf(e, hint)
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
        local first = e.values[1]
        local node
        if first then
            node = self:typeOf(first, hint and hint.node)
        else
            node = (hint and hint.node) or simple(KINDS.TYPE_INT)
        end
        return {
            type = KINDS.TYPE_LIST,
            node = node,
            maxSize = #e.values
        }
	elseif kind == KINDS.LITERAL_DYNAMIC then
        local first = e.values[1]
        local node
        if first then
            node = self:typeOf(first, hint and hint.node)
        else
            node = (hint and hint.node) or simple(KINDS.TYPE_INT)
        end
        return {
            type = KINDS.TYPE_DYNAMIC,
            node = node, 
        }

    elseif kind == KINDS.VAR_REF then
        return self:lookup(e.name).type

    elseif kind == KINDS.LITERAL_STRUCT then
        return e.target

    elseif kind == KINDS.FIELD_ACCESS then
        return e.type

    elseif kind == KINDS.CAST then
        return e.target

    elseif kind == KINDS.UNARY_EXPRESSION then
        if e.operation == "not" or e.operation == "!" then
            return simple(KINDS.TYPE_BOOL)
        end
        return self:typeOf(e.expr)

    elseif kind == KINDS.ARRAY_INDEX then
        local t = self:typeOf(e.base)
        for _ = 1, #e.ops do
            t = t.node
        end
        return t

    elseif kind == KINDS.BINARY_EXPRESSION then
        local op = e.operation

        if op == "+" or op == "-" or op == "*" or op == "/" or op == "%" then
            local l = self:typeOf(e.left).type
            local r = self:typeOf(e.right).type
            if l == KINDS.TYPE_FLOAT or r == KINDS.TYPE_FLOAT or op == "/" then
                return simple(KINDS.TYPE_FLOAT)
            end
            return simple(KINDS.TYPE_INT)
        end

        return simple(KINDS.TYPE_BOOL)

    elseif kind == KINDS.FUNCTION_CALL then
        if e.builtin then
            return e.type or self:fail("Builtin call without a type " .. tostring(e.name))
        end
        local fn = self.funcs[e.name] or self:fail("Call to unknown function " .. tostring(e.name))
        return fn.type
    end

    self:fail("Can't get the type of " .. tostring(kind))
end

function IR:constant(e)
    local kind = e.kind

    if kind == KINDS.LITERAL_INT or kind == KINDS.LITERAL_FLOAT or kind == KINDS.LITERAL_BOOL or kind ==
        KINDS.LITERAL_STRING then
        return {
            kind = kind,
            value = e.value
        }
    end

    if kind == KINDS.UNARY_EXPRESSION and e.operation == "-" then
        local inner = e.expr
        if inner.kind == KINDS.LITERAL_INT or inner.kind == KINDS.LITERAL_FLOAT then
            local value = inner.value
            if value:sub(1, 1) == "-" then
                value = value:sub(2)
            else
                value = "-" .. value
            end
            return {
                kind = inner.kind,
                value = value
            }
        end
    end

    if kind == KINDS.LITERAL_LIST then
        local values = {}
        for i, v in ipairs(e.values) do
            local c = self:constant(v)
            if not c then
                return nil
            end
            values[i] = c
        end
        return {
            kind = KINDS.LITERAL_LIST,
            values = values
        }
    end


	if kind == KINDS.LITERAL_DYNAMIC then
        local values = {}
        for i, v in ipairs(e.values) do
            local c = self:constant(v)
            if not c then
                return nil
            end
            values[i] = c
        end
        return {
            kind = KINDS.LITERAL_DYNAMIC,
            values = values
        }
    end

    return nil
end

local function constantBool(e)
    if e.kind == KINDS.LITERAL_BOOL then
        return e.value == "true"
    end
    return nil
end

function IR:stable(operand, later)
    if operand.kind == IRKINDS.REGISTER and operand.global and hasCall(later) then
        local copy = self:newReg(operand.type)
        self:assign(copy, true, operand)
        return copy
    end
    return operand
end

function IR:value(e, hint)
    if e.kind ~= KINDS.LITERAL_LIST then
        local c = self:constant(e)
        if c then
            return c
        end
    end

	if e.kind ~= KINDS.LITERAL_DYNAMIC then
        local c = self:constant(e)
        if c then
            return c
        end
    end

    if e.kind == KINDS.VAR_REF then
        return self:lookup(e.name)
    end

    local reg = self:newReg(self:typeOf(e, hint))
    self:into(reg, true, e)
    return reg
end

function IR:into(dest, new, e)
    local kind = e.kind

    if kind == KINDS.LITERAL_LIST then
        return self:intoList(dest, new, e)
	elseif kind == KINDS.LITERAL_DYNAMIC then
        return self:intoList(dest, new, e)

    elseif kind == KINDS.BINARY_EXPRESSION then
        local op = e.operation

        if op == "and" or op == "or" then
            return self:intoLogic(dest, new, e)
        end

        local left = self:value(e.left)
        left = self:stable(left, e.right)
        local right = self:value(e.right)

        self:emit({
            kind = IRKINDS.BINARY,
            op = op,
            dest = dest,
            left = left,
            right = right,
            declare = new
        })

    elseif kind == KINDS.UNARY_EXPRESSION and not self:constant(e) then
        local op = e.operation
        op = (op == "not" or op == "!") and "not" or "neg"

        self:emit({
            kind = IRKINDS.UNARY,
            op = op,
            dest = dest,
            operand = self:value(e.expr),
            declare = new
        })

    elseif kind == KINDS.CAST then
        self:emit({
            kind = IRKINDS.CAST,
            dest = dest,
            operand = self:value(e.value),
            declare = new
        })

    elseif kind == KINDS.ARRAY_INDEX then
        self:intoIndex(dest, new, e)

    elseif kind == KINDS.LITERAL_STRUCT then
        self:intoStruct(dest, new, e)

    elseif kind == KINDS.FIELD_ACCESS then
        local object = self:value(e.base)
        self:getField(dest, new, object, e)

    elseif kind == KINDS.FUNCTION_CALL then
        if new then
            self:assign(dest, true, defaultValue(dest.type))
        end
        self:callSequence(e)
        self:emit({
            kind = IRKINDS.POP,
            dest = dest
        })

    else

        self:assign(dest, new, self:value(e))
    end
end

function IR:intoLogic(dest, new, e)
    if not new then
        local temp = self:newReg(dest.type)
        self:intoLogic(temp, true, e)
        self:assign(dest, false, temp)
        return
    end

    self:into(dest, true, e.left)

    local skip = self:newLabel()

    if e.operation == "and" then
        self:jumpIfFalse(dest, skip)
    else
        local right = self:newLabel()
        self:jumpIfFalse(dest, right)
        self:jump(skip)
        self:mark(right)
    end

    self:into(dest, false, e.right)
    self:mark(skip)
end

function IR:intoIndex(dest, new, e)
    local list = self:value(e.base)
    local ops = e.ops

    for i, op in ipairs(ops) do
        local index = self:value(op.index)
        list = self:stable(list, op.index)

        local last = i == #ops
        local target = dest
        local declare = new

        if not last then
            target = self:newReg(list.type.node)
            declare = true
        end

        self:emit({
            kind = IRKINDS.INDEX,
            dest = target,
            list = list,
            index = index,
            declare = declare
        })

        list = target
    end
end

function IR:intoList(dest, new, e)
    if not new then
        local temp = self:newReg(dest.type)
        self:intoList(temp, true, e)
        self:assign(dest, false, temp)
        return
    end

    local constant = self:constant(e)

    if constant then
        self:assign(dest, true, constant)
        return
    end

    self:assign(dest, true, defaultValue(dest.type))

    for i, element in ipairs(e.values) do
        local hint = isList(dest.type) and dest.type.node or nil
        self:emit({
            kind = IRKINDS.STORE,
            list = dest,
            index = {
                kind = KINDS.LITERAL_INT,
                value = tostring(i - 1)
            },
            value = self:value(element, hint)
        })
    end
end

function IR:getField(dest, new, object, node)
    self:emit({
        kind = IRKINDS.GETFIELD,
        dest = dest,
        object = object,
        field = node.field,
        checked = node.checked,
        declare = new
    })
end

function IR:intoStruct(dest, new, e)
    if not new then
        local temp = self:newReg(dest.type)
        self:intoStruct(temp, true, e)
        self:assign(dest, false, temp)
        return
    end

    local values = {}

    for i, entry in ipairs(e.fields) do
        local operand = self:value(entry.expression)
        for j = i + 1, #e.fields do
            operand = self:stable(operand, e.fields[j].expression)
        end
        values[i] = operand
    end

    self:emit({
        kind = IRKINDS.NEW,
        dest = dest,
        declare = true
    })

    for i, entry in ipairs(e.fields) do
        self:emit({
            kind = IRKINDS.SETFIELD,
            object = dest,
            field = entry.name,
            value = values[i]
        })
    end
end

function IR:callSequence(call)
    local params, instr

    if call.builtin then
        local symbol = builtins.getSymbol(call.name)
        if not symbol then
            self:fail("Unknown builtin " .. tostring(call.name))
            return
        end
        params = symbol.args
        self.usedModules[symbol.module] = true

        instr = {
            kind = IRKINDS.EXCALL,
            module = symbol.module,
            name = symbol.name
        }
    else
        local fn = self.funcs[call.name]
        if not fn then
            self:fail("Call to unknown function " .. tostring(call.name))
            return
        end
        params = fn.args

        instr = {
            kind = IRKINDS.CALL,
            name = fn.name
        }
    end

    for i, arg in ipairs(call.args) do
        local hint = arg.resolved_type or (params[i] and params[i].type)
        self:emit({
            kind = IRKINDS.PUSH,
            value = self:value(arg.expression, hint)
        })
    end

    self:emit(instr)
end

function IR:block(body)
    self:openScope()
    for _, statement in ipairs(body) do
        self:statement(statement)
    end
    self:closeScope()
end

function IR:varDeclaration(s)
    local t = s.type
    if type(t) ~= "table" then
        t = self:typeOf(s.expression)
    end

    local reg = self:newReg(t)
    self:into(reg, true, s.expression)

    self:define(s.name, reg)
end

function IR:assignment(s)
    local target = s.target

    if target.kind == KINDS.VAR_REF then
        self:into(self:lookup(target.name), false, s.expression)
        return
    end

    local list = self:value(target.base)
    local ops = target.ops

    for i = 1, #ops - 1 do
        local op = ops[i]

        if op.kind == KINDS.STRUCT_FIELD_ACCESS then
            local inner = self:newReg(op.type)
            self:getField(inner, true, list, op)
            list = inner
        else
            local index = self:value(op.index)
            list = self:stable(list, op.index)
            local inner = self:newReg(list.type.node)
            self:emit({
                kind = IRKINDS.INDEX,
                dest = inner,
                list = list,
                index = index,
                declare = true
            })
            list = inner
        end
    end

    local last = ops[#ops]

    if last.kind == KINDS.STRUCT_FIELD_ACCESS then
        list = self:stable(list, s.expression)
        self:emit({
            kind = IRKINDS.SETFIELD,
            object = list,
            field = last.field,
            value = self:value(s.expression, last.type)
        })
        return
    end

    local index = self:value(last.index)
    list = self:stable(list, last.index)
    list = self:stable(list, s.expression)
    local hint = isList(list.type) and list.type.node or nil

    self:emit({
        kind = IRKINDS.STORE,
        list = list,
        index = index,
        value = self:value(s.expression, hint)
    })
end

function IR:ifStatement(s)
    local always
    if s.expression.kind == KINDS.LITERAL_BOOL then
        always = s.expression.value == "true"
    end

    if always == false then
        return
    end

    local finish = self:newLabel()

    if always == nil then
        self:jumpIfFalse(self:value(s.expression), finish)
    end

    self:block(s.body)
    self:mark(finish)
end

function IR:whileStatement(s)
    local always
    if s.expression.kind == KINDS.LITERAL_BOOL then
        always = s.expression.value == "true"
    end

    if always == false then
        return
    end

    local top = self:newLabel()
    local bottom = self:newLabel()

    self:mark(top)

    if always == nil then
        self:jumpIfFalse(self:value(s.expression), bottom)
    end

    self.loops[#self.loops + 1] = bottom
    self:block(s.body)
    self.loops[#self.loops] = nil

    self:jump(top)
    self:mark(bottom)
end

function IR:statement(s)
    local kind = s.kind

    if kind == KINDS.VAR_DECLARATION then
        self:varDeclaration(s)

    elseif kind == KINDS.VAR_ASSIGNMENT then
        self:assignment(s)

    elseif kind == KINDS.IF then
        self:ifStatement(s)

    elseif kind == KINDS.WHILE then
        self:whileStatement(s)

    elseif kind == KINDS.RETURN then
        self:emit({
            kind = IRKINDS.PUSH,
            value = self:value(s.expression, self.returnType)
        })
        self:emit({
            kind = IRKINDS.RETURN
        })

    elseif kind == KINDS.FUNCTION_CALL then
        self:callSequence(s)
        self:emit({
            kind = IRKINDS.POP
        })

    elseif kind == KINDS.BREAK then
        local j = self.loops[#self.loops]
        if not j then
            self:fail("break outside of a loop")
            return
        end
        self:jump(j)

    elseif kind ~= KINDS.IMPORT then
        self:fail("Unsupported statement " .. tostring(kind))
    end
end

function IR:beginFunction(returnType)
    self.code = {}
    self.jumps = {}
    self.loops = {}
    self.scopes = {{}}
    self.regCount = 0
    self.returnType = returnType
end

local registerFields = {"dest", "src", "init", "left", "right", "operand", "list", "index", "value", "cond", "object"}

local function renumber(code)
    local seen = {}
    local count = 0

    for _, instr in ipairs(code) do
        for _, field in ipairs(registerFields) do
            local reg = instr[field]
            if type(reg) == "table" and reg.kind == IRKINDS.REGISTER and not reg.global and not seen[reg] then
                count = count + 1
                seen[reg] = count
            end
        end
    end

    for reg, id in pairs(seen) do
        reg.id = id
    end
end

function IR:endFunction()
    local code = self.code
    local last = code[#code]
    local lands = false

    for _, j in ipairs(self.jumps) do
        if j.label.index == #code + 1 then
            lands = true
        end
    end

    if not last or last.kind ~= IRKINDS.RETURN or lands then
        self:emit({
            kind = IRKINDS.PUSH,
            value = defaultValue(self.returnType)
        })
        self:emit({
            kind = IRKINDS.RETURN
        })
    end

    renumber(code)

    for _, j in ipairs(self.jumps) do
        if not j.label.index then
            self:fail("Jump to a label that was never placed")
            return
        end
        j.offset = j.label.index - j.pos
        j.label = nil
    end

    return code
end

function IR:uniqueName(mangled)
    local base = readableName(mangled)
    local name = base
    local n = 1

    while self.names[name] and not (name == "main" and mangled == "main") do
        n = n + 1
        name = base .. "_" .. n
    end

    self.names[name] = true
    return name
end

function IR:buildFunction(node)
    local info = self.funcs[node.name]

    self:beginFunction(node.type)

    local params = {}
    for i, arg in ipairs(node.args or {}) do
        local reg = self:newReg(arg.type)
        params[i] = reg
        self:assign(reg, true, defaultValue(arg.type))
        self:define(arg.name, reg)
    end

    for i = #params, 1, -1 do
        self:emit({
            kind = IRKINDS.POP,
            dest = params[i]
        })
    end

    if node.name == "main" and self.hasInit then
        self:emit({
            kind = IRKINDS.CALL,
            name = INIT_NAME
        })
        self:emit({
            kind = IRKINDS.POP
        })
    end

    for _, statement in ipairs(node.body) do
        self:statement(statement)
    end

    return {
        kind = IRKINDS.FUNCTION,
        name = info.name,
        params = #params,
        type = node.type,
        body = self:endFunction()
    }
end

function IR:buildInit(items)
    self:beginFunction(simple(KINDS.TYPE_INT))

    for _, item in ipairs(items) do
        if item.global then
            self:into(item.global, false, item.expression)
        else
            self:statement(item.statement)
        end
    end

    return {
        kind = IRKINDS.FUNCTION,
        name = INIT_NAME,
        params = 0,
        type = simple(KINDS.TYPE_INT),
        body = self:endFunction()
    }
end

function IR:generate(tree)
    self.usedModules = {}

    for _, node in ipairs(tree.body) do
        if node.kind == KINDS.FUNCTION_DECLARATION then
            self.funcs[node.name] = {
                name = self:uniqueName(node.name),
                args = node.args or {},
                type = node.type
            }
        end
    end

    local items = {}
    self:beginFunction(simple(KINDS.TYPE_INT))

    for _, node in ipairs(tree.body) do
        if node.kind == KINDS.VAR_DECLARATION then
            local reg = self:newReg(node.type, true)
            local constant = self:constant(node.expression)

            self.globals[#self.globals + 1] = {
                kind = IRKINDS.DECLARE,
                dest = reg,
                init = constant or defaultValue(node.type)
            }

            if not constant then
                items[#items + 1] = {
                    global = reg,
                    expression = node.expression
                }
            end

            self.globalScope[node.name] = reg

        elseif node.kind ~= KINDS.FUNCTION_DECLARATION then
            items[#items + 1] = {
                statement = node
            }
        end
    end

    self.hasInit = #items > 0

    local functions = {}

    if self.hasInit then
        functions[#functions + 1] = self:buildInit(items)
    end

    for _, node in ipairs(tree.body) do
        if node.kind == KINDS.FUNCTION_DECLARATION then
            functions[#functions + 1] = self:buildFunction(node)
        end
    end

    local imports = {}
    for name in pairs(self.usedModules) do
        imports[#imports + 1] = name
    end
    table.sort(imports)

    self.imports = imports
    self.program = functions
end

function IR:start(tree)
    tree = tree or self.tree

    local ok, err = true, self.generate(self, tree)

    if not ok then
        if type(err) == "table" and err.ir then
            self:error(err.ir)
        else
            self:error("IR generator failed: " .. tostring(err))
        end
    else
        local wp = self.text:writeProgram(self:getProgram())
		self.gtext = wp:getText()
		if self.text:getFailed() then
			for i, v in ipairs(self.text:getErrors()) do
				self.errors[#self.errors + 1] = "IR text: " .. v
			end
		end
		local bp = self.byte:writeProgram(self:getProgram())
		self.btext = bp:getBytes()
		if self.byte:getFailed() then
			for i, v in ipairs(self.byte:getErrors()) do
				self.errors[#self.errors + 1] = "IR byte: " .. v
			end
		end
    end

    self.done = true

    return 0, 0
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
        imports = self.imports,
        globals = self.globals,
        body = self.program,
		text = self.gtext,
		bytecode = self.btext,
    }
end

function IR:getText()
    return self.gtext
end

return _M
