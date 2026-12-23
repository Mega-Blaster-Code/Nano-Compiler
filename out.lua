
local function __nano_prog_argc()
	return #arg;
end;
local function __nano_prog_argv()
	return arg;
end;
local function __nano_math_maxInteger()
	return math.maxinteger or 9223372036854775807;
end;
local function __nano_math_pow(base, exponent)
	return base ^ exponent;
end;
local function __nano_io_printInt(value)
	print(value)
	return 0;
end;
local function __nano_io_printNewLine()
	print()
	return 0;
end;
local function __nano_io_printFloat(value)
	print(value)
	return 0;
end;
local function __nano_io_printString(value)
	print(value)
	return 0;
end;
local _M = {};
local function kGmuzUIcIbMdMruH_test_CMTIvyHxCyHHByYa()
	return 0;
	
end;
function _M.main()
	kGmuzUIcIbMdMruH_test_CMTIvyHxCyHHByYa();
	local argc = __nano_prog_argc();
	local argv = __nano_prog_argv();
	__nano_io_printInt(__nano_math_maxInteger());
	__nano_io_printNewLine();
	local myFloat = __nano_math_pow(1.0, (-5.0));
	__nano_io_printFloat(myFloat);
	local pointer = __nano_lib_alloc(16);
	__nano_lib_writeFloat(pointer, 0, myFloat);
	__nano_lib_writeInt(pointer, __nano_lib_sizeOfFloat(), argc);
	local memory = __nano_lib_getString(pointer);
	__nano_io_printString(memory);
	__nano_lib_free(pointer);
	local i = 0;
	while (i < argc) do
		__nano_io_printString(argv[i]);
		i = (i + 1);
		
	end;
	return 0;
	
end;
return _M
