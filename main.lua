local arg = arg

local inspect = require("C_inspect")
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
    end
else
	local program = compiler:getProgram()
    print(inspect(program))
	print(program.text)
end

for k, v in ipairs(compiler:getWarns()) do
    io.stderr:write(v)
    io.stderr:write("\n")
end
