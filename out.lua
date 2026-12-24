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
local __nano_unpack = table.unpack or unpack;
local function __nano_packFloat(value)
	if string.pack then
		return string.pack("<d", value);
	end;
	local sign = (value < 0 or (value == 0 and 1 / value < 0)) and 1 or 0
	value = math.abs(value)
	local exponent, fraction = 0, 0
	if value ~= value then
		exponent, fraction = 2047, 2251799813685248;
	elseif value == math.huge then
		exponent = 2047;
	elseif value ~= 0 then
		local m, e = math.frexp(value)
		if e - 1 >= -1022 then
			exponent = e + 1022
			fraction = math.floor((m * 2 - 1) * 4503599627370496 + 0.5)
			if fraction >= 4503599627370496 then
				fraction = 0
				exponent = exponent + 1;
			end;
		else
			fraction = math.floor(value / (2 ^ -1074) + 0.5);
		end;
	end;
	local low = fraction % 4294967296
	local high = math.floor(fraction / 4294967296)
	high = high + exponent * 1048576 + sign * 2147483648
	local bytes = {}
	for i = 1, 4 do
		bytes[i] = low % 256
		low = math.floor(low / 256);
	end;
	for i = 5, 8 do
		bytes[i] = high % 256
		high = math.floor(high / 256);
	end;
	return string.char(__nano_unpack(bytes));
end;
local function __nano_packInt(value)
	if string.pack then
		return string.pack("<i8", value);
	end;
	local bytes = {}
	for i = 1, 8 do
		local byte = value % 256
		bytes[i] = byte
		value = (value - byte) / 256;
	end;
	return string.char(__nano_unpack(bytes));
end;
local function __nano_writeBytes(opaque, index, data)
	if opaque.freed then
		return 1;
	end;
	if index < 0 or index + #data > opaque.size then
		return 2;
	end;
	for i = 1, #data do
		opaque[index + i] = data:byte(i);
	end;
	return 0;
end;
local function __nano_readBytes(opaque, index, size)
	if opaque.freed then
		return nil;
	end;
	if size < 0 or index < 0 or index + size > opaque.size then
		return nil;
	end;
	local bytes = {}
	for i = 1, size do
		bytes[i] = string.char(opaque[index + i]);
	end;
	return table.concat(bytes);
end;
local function __nano_lib_alloc(size)
	local tbl = {freed = false, size = size}
	for i = 1, size do
		tbl[i] = 0;
	end;
	return tbl;
end;
local function __nano_lib_writeString(opaque, index, value)
	local result = __nano_writeBytes(opaque, index, value)
	if result ~= 0 then
		io.stderr:write("failed to write string: " .. result .. "\n");
		return result;
	end;
	return 0;
end;
local function __nano_lib_sizeOfFloat()
	return 8;
end;
local function __nano_lib_getString(opaque, index, size)
	index = index or 0
	size = size or (opaque.size - index)
	local result = __nano_readBytes(opaque, index, size)
	if not result then
		io.stderr:write("failed to read string\n");
		return "";
	end;
	return result;
end;
local function __nano_lib_free(pointer)
	if pointer.freed then
		io.stderr:write("attempt to free freed memory\n");
		return 1;
	end;
	pointer.freed = true
	return 0;
end;
local function __nano_compiler_language()
	return "lua";
end;
local _M = {};
local function gHAzkvnZiFPkTjyv_test_djyvinbPMgIXyIBF()
	do return 0 end;
	
end;
function _M.main()
	gHAzkvnZiFPkTjyv_test_djyvinbPMgIXyIBF();
	local argc = __nano_prog_argc();
	local argv = __nano_prog_argv();
	__nano_io_printInt(__nano_math_maxInteger());
	__nano_io_printNewLine();
	local myFloat = __nano_math_pow(1.0, (- 5.0));
	__nano_io_printFloat(myFloat);
	__nano_io_printNewLine();
	local pointer = __nano_lib_alloc(16);
	__nano_lib_writeString(pointer, 0, "12345678");
	__nano_lib_writeString(pointer, __nano_lib_sizeOfFloat(), "test wow");
	local memory = __nano_lib_getString(pointer);
	__nano_io_printString("My Memory: \n");
	__nano_io_printString(memory);
	__nano_io_printNewLine();
	__nano_lib_free(pointer);
	__nano_io_printString("This code was compiled on: \"");
	__nano_io_printString(__nano_compiler_language());
	__nano_io_printString("\"");
	__nano_io_printNewLine();
	local i = 0;
	while (not (i < argc)) do
		__nano_io_printString(argv[i + 1 ]);
		__nano_io_printNewLine();
		i = (i + 1);
		
	end;
	do return 0 end;
	
end;
return _M
