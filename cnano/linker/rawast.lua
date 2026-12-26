local cnano = require("cnano")
local semantic_module = cnano.semantic_module

local color8 = cnano.color8

local KINDS = cnano.ASTkinds
local builtins = cnano.builtins
local semantic = require("cnano.semantic.basic")

local _M = {}

local linker = {}
linker.__index = linker

function _M.newLinker()
    local self = setmetatable({}, linker)

    self.file_path = "?"
    self.semantic = nil

    self.tree = {}
    self.body = {}
    self.order = {}
    self.visited = {}
    self.functions = {}
    self.globals = {}

    self.errors = {}
    self.warns = {}

    self.done = false

    return self
end

function linker:set(file_path, semantic)
    self.file_path = file_path or self.file_path
    self.semantic = semantic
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

function linker:error(msg)
    self.errors[#self.errors + 1] = buildMessage(self, msg, "ERROR")
end

function linker:warn(msg)
    self.warns[#self.warns + 1] = buildMessage(self, msg, "WARNING")
end

function linker:pushBack(instr)
    self.body[#self.body + 1] = instr
end

function linker:rewrite(node)
    for key, value in pairs(node) do
        if key ~= "resolved" and type(value) == "table" then
            self:rewrite(value)
        end
    end

    if node.kind == KINDS.EXTERN_FUNCTION_CALL then
        local resolved = node.resolved

        if not resolved then
            self:error("Unresolved call " .. tostring(node.name))
            return
        end

        node.kind = KINDS.FUNCTION_CALL
        node.name = resolved.mangled_name
        node.private = resolved.private
        node.builtin = resolved.builtin
        node.module = nil
        node.resolved = nil
    end
end

function linker:collectExterns()
    local used = {}

    local function walk(node)
        if node.builtin then
            used[node.name] = builtins.getSymbol(node.name)
        end
        for _, value in pairs(node) do
            if type(value) == "table" then
                walk(value)
            end
        end
    end

    walk(self.body)

    local externs = {}
    for mangled_name, fn in pairs(used) do
        externs[#externs + 1] = {
            module = fn.module,
            name = fn.name,
            mangled_name = mangled_name,
            args = fn.args,
            type = fn.type
        }
    end

    table.sort(externs, function(a, b)
        return a.mangled_name < b.mangled_name
    end)

    return externs
end

function linker:visit(path)
    if self.visited[path] then
        return
    end
    self.visited[path] = true

    local entry = semantic_module.getEntry(path)

    if not entry or entry.state ~= "done" then
        self:error("Missing module " .. path)
        return
    end

    for _, instr in ipairs(entry.tree.body or {}) do
        if instr.kind == KINDS.IMPORT then
            local mod = (entry.modules or {})[instr.module]
            if mod and not mod.builtin then
                self:visit(mod.path)
            end
        end
    end

    self.order[#self.order + 1] = entry
end

function linker:emit(tree, root)
    self:rewrite(tree)

    local mod = tree.module or {}

    if mod.name == "main" then
        if self.hasMain then
            self:error("Duplicate module main")
        end
        self.hasMain = true
    end

    for _, instr in ipairs(tree.body or {}) do
        local kind = instr.kind

        if kind == KINDS.FUNCTION_DECLARATION then

            if root or instr.name ~= "main" then
                if self.functions[instr.name] then
                    self:error("Duplicate function " .. instr.name)
                else
                    self.functions[instr.name] = true
                    self:pushBack(instr)
                end
            end

        elseif kind == KINDS.VAR_DECLARATION then
            if self.globals[instr.name] then
                self:error("Duplicate global " .. instr.name)
            else
                self.globals[instr.name] = true
                self:pushBack(instr)
            end

        elseif kind ~= KINDS.IMPORT then
            self:pushBack(instr)
        end
    end
end

function linker:checkLinked(tree)
    local units = {}

    for _, entry in ipairs(self.order) do
        units[#units + 1] = entry
    end

    units[#units + 1] = {
        path = self.file_path,
        tree = tree,
        modules = self.semantic.modules
    }

    local pass = semantic.checkLinked(units)

    for _, err in ipairs(pass:getErrors()) do
        self.errors[#self.errors + 1] = err
    end
    for _, warn in ipairs(pass:getWarns()) do
        self.warns[#self.warns + 1] = warn
    end
end

function linker:start(tree)
    for _, instr in ipairs(tree.body or {}) do
        if instr.kind == KINDS.IMPORT then
            local mod = self.semantic.modules[instr.module]
            if mod and not mod.builtin then
                self:visit(mod.path)
            end
        end
    end

    if not self:getFailed() then
        for _, entry in ipairs(self.order) do
            self:emit(entry.tree, false)
        end
        self:emit(tree, true)
    end

    if not self:getFailed() then
        self:checkLinked(tree)
    end

    local module = {}
    for key, value in pairs(tree.module or {}) do
        module[key] = value
    end

    module.requirements = {}
    for modName, names in pairs((tree.module or {}).requirements or {}) do
        module.requirements[modName] = {}
        for i, name in ipairs(names) do
            module.requirements[modName][i] = name
        end
    end

    for _, entry in ipairs(self.order) do
        for modName, names in pairs((entry.tree.module or {}).requirements or {}) do
            local mod = (entry.modules or {})[modName]

            if mod and mod.builtin then
                local list = module.requirements[modName] or {}
                module.requirements[modName] = list

                for _, name in ipairs(names) do
                    local found = false
                    for _, existing in ipairs(list) do
                        if existing == name then
                            found = true
                            break
                        end
                    end

                    if not found then
                        list[#list + 1] = name
                    end
                end
            end
        end
    end

    self.tree = {
        kind = KINDS.PROGRAM,
        body = self.body,
        externs = self:collectExterns(),
        module = module
    }
    self.done = true

    return 0, 0
end

function linker:getTree()
    return self.tree
end

function linker:finished()
    return self.done
end

function linker:getFailed()
    return #self.errors ~= 0
end

function linker:getWarned()
    return #self.warns ~= 0
end

function linker:getErrors()
    return self.errors
end

function linker:getWarns()
    return self.warns
end

return _M
