
local function __nano_math_maxInteger()
	return math.maxinteger or 9223372036854775807;
end;
local function __nano_math_pow(base, exponent)
	return base ^ exponent;
end;
local function __nano_io_printInt(value)
	io.stdout:write(value)
	return 0;
end;
local function __nano_io_printNewLine()
	io.stdout:write("\n")
	return 0;
end;
local function __nano_io_printFloat(value)
	io.stdout:write(value)
	return 0;
end;
local function __nano_io_printString(value)
	io.stdout:write(value)
	return 0;
end;
local function __nano_prog_argc()
	return #arg;
end;
local function __nano_prog_argv()
	return arg;
end;
local function __nano_lib_alloc(size)
	local tbl = {freed = false}
	for i = 1, size, 1 do
		tbl[i] = 0;
	end;
	return tbl;
end;
local function __nano_lib_writeFloat(opaque, index, value)
	if opaque.freed then
		io.stderr:write("attemp to write to a freed memory\n");
		return 1;
	end;
	opaque[index + 1] = value
	return 0;
end;
local function __nano_lib_sizeOfFloat()
	return 8;
end;
local function __nano_lib_writeInt(opaque, index, value)
	if opaque.freed then
		io.stderr:write("attemp to write to a freed memory\n");
		return 1;
	end;
	opaque[index + 1] = value
	return 0;
end;
local function __nano_lib_getString(opaque)
	return table.concat(opaque);
end;
local function __nano_lib_free(pointer)
	if pointer.freed then
		return 1;
	end;
	pointer.freed = true
	return 0;
end;
local _M = {};
local function plHFVnNnGkREbdWZ_test_gBZvWSpAsUGGxnKu()
	return 0;
	
end;
function _M.main()
	plHFVnNnGkREbdWZ_test_gBZvWSpAsUGGxnKu();
	local argc = __nano_prog_argc();
	local argv = __nano_prog_argv();
	__nano_io_printInt(__nano_math_maxInteger());
	__nano_io_printNewLine();
	local myFloat = __nano_math_pow(1.0, (-5.0));
	__nano_io_printFloat(myFloat);
	__nano_io_printNewLine();
	local pointer = __nano_lib_alloc(16);
	__nano_lib_writeFloat(pointer, 0, myFloat);
	__nano_lib_writeInt(pointer, __nano_lib_sizeOfFloat(), argc);
	local memory = __nano_lib_getString(pointer);
	__nano_io_printString("My Memory: \n");
	__nano_io_printString(memory);
	__nano_io_printNewLine();
	__nano_lib_free(pointer);
	local i = 0;
	while (i < argc) do
		__nano_io_printString(argv[i]);
		i = (i + 1);
		
	end;
	return 0;
	
end;
return _M
