local _M = {}

local cnano = require("cnano")
local KINDS = cnano.ASTkinds
local builtins = cnano.builtins

local registry = {}
local stack = {}
local order = {}

function _M.getEntry(path)
    return registry[path]
end

function _M.reset()
    registry, stack, order = {}, {}, {}
end

function _M.getBuildOrder()
    return order
end

local function normalize(p)
    p = p:gsub("\\", "/")
    local abs = p:sub(1, 1) == "/"
    local parts = {}
    for seg in p:gmatch("[^/]+") do
        if seg == "." then
        elseif seg == ".." and #parts > 0 and parts[#parts] ~= ".." then
            parts[#parts] = nil
        else
            parts[#parts + 1] = seg
        end
    end
    return (abs and "/" or "") .. table.concat(parts, "/")
end

function _M.load(path)
    local entry = {
        state = "loading",
        path = path
    }
    registry[path] = entry
    stack[#stack + 1] = path

    local c = cnano.newCompiler()
    if c:set(path) then
        while not c:finished() do
            c:tick()
        end
    end

    stack[#stack] = nil

    if c:getFailed() then
        entry.state = "failed"
        entry.errors = c:getErrors()
        entry.warns = c:getWarns()
    else
        local tree = c:getTree()
        local mod = tree.module or {}
        entry.modules = c.semantic and c.semantic.modules or {}
        entry.state = "done"
        entry.tree = tree
        entry.name = mod.name
        entry.public = mod.public or {}
        entry.warns = c:getWarns()
        order[#order + 1] = path
    end

    return entry
end

local function warnUnused(self, alias, tree)
    local used = tree.module and tree.module.requirements and tree.module.requirements[alias]
    local structImports = (tree.module and tree.module.structImports) or {}
    if used and #used == 0 and not structImports[alias] then
        self:warn("Unused import " .. alias)
    end
end

function _M.resolveImport(self, instr, dir, tree)
    local alias = instr.module

    if self.modules[alias] or self.failedModules[alias] then
        self:warn("Duplicate import " .. alias)
        return
    end

    if builtins.isBuiltin(alias) then
        local mod = builtins.getModule(alias)
        self.modules[alias] = {
            alias = alias,
            name = mod.name,
            public = mod.public,
            builtin = true
        }
        warnUnused(self, alias, tree)
        return
    end

    local path = normalize(dir .. alias .. ".nano")
    self.toCompile[alias] = path

    local entry = registry[path]

    if entry and entry.state == "loading" then
        local from = 1
        for i, p in ipairs(stack) do
            if p == path then
                from = i
                break
            end
        end
        local chain = {}
        for i = from, #stack do
            chain[#chain + 1] = stack[i]
        end
        chain[#chain + 1] = path
        self:error("Circular import " .. table.concat(chain, " -> "))
        self.failedModules[alias] = true
        return
    end

    local first = entry == nil
    if first then
        entry = _M.load(path)
        for _, w in ipairs(entry.warns or {}) do
            self.warns[#self.warns + 1] = w
        end
    end

    if entry.state == "failed" then
        if first then
            for _, e in ipairs(entry.errors or {}) do
                self.errors[#self.errors + 1] = e
            end
        end
        self:error("Module " .. alias .. " failed!")
        self.failedModules[alias] = true
        return
    end

    self.modules[alias] = {
        alias = alias,
        path = path,
        name = entry.name,
        public = entry.public,
        tree = entry.tree
    }

    if entry.name ~= alias then
        self:warn("Module name differs from " .. alias)
    end

    warnUnused(self, alias, tree)
end

function _M.start(self, tree)
    local me = normalize(self.file_path)

    local isRoot = registry[me] == nil
    if isRoot then
        registry[me] = {
            state = "loading",
            path = me
        }
        stack[#stack + 1] = me
    end

    local dir = self.file_path:match("^(.*[/\\])") or ""

    for _, instr in ipairs(tree.body or {}) do
        if instr.kind == KINDS.IMPORT then
            _M.resolveImport(self, instr, dir, tree)
        end
    end

    if isRoot then
        registry[me] = nil
        stack[#stack] = nil
    end
end

return _M
