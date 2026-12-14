local inspect = require("C_inspect")
local file2io = require("file2io")

local cnano = require("cnano")

local compiler = cnano.newCompiler()
compiler:set("one.nano")

if not compiler:finished() then
    while not compiler:finished() and not compiler:getFailed() do
        print(compiler:tick())
    end
	compiler:tick()
end

if compiler:getFailed() then
    for k, v in ipairs(compiler:getErrors()) do
        print(v)
    end
else
	
	print(inspect(compiler:getLexerResult()))
	print(inspect(compiler:getParserResult()))
end

