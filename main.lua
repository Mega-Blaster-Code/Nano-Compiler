local arg = arg

inspect = require("C_inspect")
local file2io = require("file2io")

local cnano = require("cnano")

local compiler = cnano.newCompiler()
compiler:set(arg[1])

if not compiler:finished() then
    while not compiler:finished() and not compiler:getFailed() do
        compiler:tick()
    end
    compiler:tick()
end

if compiler:getFailed() then
    for k, v in ipairs(compiler:getErrors()) do
        io.stderr:write(v)
        io.stderr:write("\n")
		os.exit(1)
    end
else
	local program = compiler:getProgram()
    --print(inspect(program))
	--print(program.text)
end

for k, v in ipairs(compiler:getWarns()) do
    io.stderr:write(v)
    io.stderr:write("\n")
end

local program = compiler:getProgram()
local emiter = cnano.emiter.newEmiter("lua", "lua")

emiter:setFormat(true)

emiter:run(compiler:getLinkedResult(), program)

if emiter:getFailed() then
	for k, v in ipairs(emiter:getErrors()) do
        io.stderr:write(v)
        io.stderr:write("\n")
    end
	os.exit(1)
end

local code = emiter:getResult()
local f = file2io.open("out.lua", file2io.modes.write_binary)
f:write(code)
f:close()
local f, err = load(code)
if err then
	error(err)
end
local env = f()
_G.arg = {"./main.nano", "this is a test!"}
print(env.call("add", 1, 2))
print(env.call("main"))