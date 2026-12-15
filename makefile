lua = C:/lua/lua.exe

cnano = ./main.lua

script = ./code/script.nano

output = ./output/out.txt

all:
	@clear
	@$(lua) $(cnano) $(script) > $(output)