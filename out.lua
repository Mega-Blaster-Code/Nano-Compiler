local function __nano_precolor8_fgcolor(r, g, b)
	return string.format("\027[38;2;%d;%d;%dm", r, g, b);
end;
local function __nano_precolor8_reset()
	return "\27[0m";
end;
local function __nano_preruntime_error(msg, code)
	io.stderr:write(__nano_precolor8_fgcolor(255, 0, 0) .. "runtime error" .. __nano_precolor8_reset() .. ":\n" .. msg .. "\n\n");
	os.exit(code or -1);
end;
local function __nano_dynamic_new(tbl)
	local t_to_t = {
		["string"] = "TYPE_STRING",
		["boolean"] = "TYPE_BOOL",
	};
	if type(tbl) ~= "table" then
		return tbl;
	end;
	local f = {
		selfType = "TYPE_DYNAMIC",
		inerType = "TYPE_INT"
	};
	if tbl.selfType then;
		f[1] = tbl;
		f.size = #tbl;
		f.inerType = tbl.selfType;
		return f;
	end;
	local inType = "null";
	for i, item in ipairs(tbl) do;
		f[i] = item;
		local itemType = type(item);
		if itemType == "number" then;
			if math.type then;
				inType = math.type(item) == "integer" and "TYPE_INT" or "TYPE_FLOAT";
			else;
				inType = item % 1 == 0 and "TYPE_INT" or "TYPE_FLOAT";
			end;
		elseif itemType == "table" then;
			inType = item.selfType or "TYPE_LIST";
		else;
			inType = t_to_t[itemType] or "TYPE_OPAQUE";
		end;
	end;
	f.inerType = inType;
	f.size = #tbl;
	return f;
end;
local function __nano_read_field(object, field, label)
	local value = object[field];
	if value == nil then;
		__nano_preruntime_error("read of empty field " .. label, 2);
	end;
	return value;
end;
local function __nano_dynamic_capacity(dynamic)
	local size = dynamic.size;
	return size;
end;
local function __nano_dynamic_insert(dynamic, index, value)
	local size = dynamic.size;
	index = index + 1;
	if index < 1 then
		__nano_preruntime_error("attempt to insert at negative index: " .. (index - 1));
	end;
	if index > size then
		for i = (size + 1), (index - 1) do
			dynamic[i] = dynamic[size];
		end;
		dynamic[index] = value;
		dynamic.size = index;
	else
		table.insert(dynamic, index, value);
		dynamic.size = size + 1;
	end;
	return 0;
end;
local function __nano_dynamic_peek(dynamic, index)
	local size = dynamic.size;
	index = index + 1;
	if index > size then
		for i = (size + 1), index do
			dynamic[i] = dynamic[size];
		end;
		dynamic.size = index;
	end;
	return dynamic[index];
end;
local function __nano_io_printInt(value)
	io.stdout:write(value);
	return 0;
end;
local function __nano_io_printNewLine()
	io.stdout:write("\n");
	return 0;
end;
local function __nano_io_printString(value)
	io.stdout:write(value);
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
local function __nano_unpackFloat(data)
	if string.unpack then
		return (string.unpack("<d", data));
	end;
	local b1, b2, b3, b4, b5, b6, b7, b8 = data:byte(1, 8)
	local sign = b8 >= 128 and -1 or 1
	local exponent = (b8 % 128) * 16 + math.floor(b7 / 16)
	local fraction = b7 % 16
	for _, byte in ipairs({b6, b5, b4, b3, b2, b1}) do
		fraction = fraction * 256 + byte;
	end;
	if exponent == 2047 then
		if fraction == 0 then
			return sign * math.huge;
		end;
		return 0 / 0;
	end;
	if exponent == 0 then
		return sign * math.ldexp(fraction, -1074);
	end;
	return sign * math.ldexp(fraction + 4503599627370496, exponent - 1075);
end;
local function __nano_unpackInt(data)
	if string.unpack then
		return (string.unpack("<i8", data));
	end;
	local negative = data:byte(8) >= 128
	local value = 0
	for i = 8, 1, -1 do
		local byte = data:byte(i)
		if negative then
			byte = 255 - byte;
		end;
		value = value * 256 + byte;
	end;
	if negative then
		return -value - 1;
	end;
	return value;
end;
local function __nano_stdlib_alloc(size)
	local tbl = {freed = false, size = size}
	for i = 1, size do
		tbl[i] = 0;
	end;
	return tbl;
end;
local function __nano_stdlib_free(pointer)
	if pointer.freed then
		__nano_preruntime_error("attempt to free freed memory", 10);
		return 1;
	end;
	pointer.freed = true
	return 0;
end;
local function __nano_stdlib_writeInt(opaque, index, value)
	local result = __nano_writeBytes(opaque, index, __nano_packInt(value))
	if result ~= 0 then
		__nano_preruntime_error("failed to write int: " .. result .. "", 12);
		return result;
	end;
	return 0;
end;
local function __nano_stdlib_sizeOfInt()
	return 8;
end;
local function __nano_stdlib_readInt(opaque, index)
	local result = __nano_readBytes(opaque, index, 8)
	if not result then
		__nano_preruntime_error("failed to read int", 17);
		return 0;
	end;
	return __nano_unpackInt(result);
end;
local function __nano_stdlib_writeFloat(opaque, index, value)
	local result = __nano_writeBytes(opaque, index, __nano_packFloat(value))
	if result ~= 0 then
		__nano_preruntime_error("failed to write float: " .. result .. "", 11);
		return result;
	end;
	return 0;
end;
local function __nano_stdlib_sizeOfFloat()
	return 8;
end;
local function __nano_stdlib_readFloat(opaque, index)
	local result = __nano_readBytes(opaque, index, 8)
	if not result then
		__nano_preruntime_error("failed to read float", 16);
		return 0;
	end;
	return __nano_unpackFloat(result);
end;
local function __nano_stdlib_writeBool(opaque, index, value)
	local result = __nano_writeBytes(opaque, index, string.char(value and 1 or 0))
	if result ~= 0 then
		__nano_preruntime_error("failed to write bool: " .. result .. "", 14);
		return result;
	end;
	return 0;
end;
local function __nano_stdlib_sizeOfBool()
	return 1;
end;
local function __nano_stdlib_readBool(opaque, index)
	local result = __nano_readBytes(opaque, index, 1)
	if not result then
		__nano_preruntime_error("failed to read bool", 19);
		return false;
	end;
	return string.byte(result) ~= 0;
end;
local function __nano_stdlib_writeString(opaque, index, value)
	local result = __nano_writeBytes(opaque, index, value)
	if result ~= 0 then
		__nano_preruntime_error("failed to write string: " .. result .. "", 13);
		return result;
	end;
	return 0;
end;
local function __nano_stdlib_readString(opaque, index, size)
	local result = __nano_readBytes(opaque, index, size)
	if not result then
		__nano_preruntime_error("failed to read string", 18);
		return "";
	end;
	return result;
end;
local function __nano_str_intToString(value)
	return tostring(value);
end;
local function __nano_str_join(str, sep, count)
	return table.concat(str, sep, 1, count);
end;
local function __nano_str_len(str)
	return #str;
end;
local _M = {extern = {}};
function _M.eIiMQJKmxbDJMcXM_newStack_TVSndNEIQFiYUAxU(size, count)
	local totalSize = (size * count);
	local stack = {stack = __nano_stdlib_alloc(totalSize), size = totalSize, pointer = 0};
	return stack;
	
end;
function _M.PAntKSZUITVNvpCw_pushInt_HJzDGDXuNIanBnhf(stack, value)
	__nano_stdlib_writeInt(__nano_read_field(stack, "stack", "Stack.stack"), __nano_read_field(stack, "pointer", "Stack.pointer"), value);
	stack.pointer = (__nano_read_field(stack, "pointer", "Stack.pointer") + __nano_stdlib_sizeOfInt());
	return 0;
	
end;
function _M.blsyZjdWZuGpwNks_popInt_WcWcZWFIOYxvXBSw(stack)
	stack.pointer = (__nano_read_field(stack, "pointer", "Stack.pointer") - __nano_stdlib_sizeOfInt());
	return __nano_stdlib_readInt(__nano_read_field(stack, "stack", "Stack.stack"), __nano_read_field(stack, "pointer", "Stack.pointer"));
	
end;
function _M.PDeMDxIKKqfdAuQy_pushFloat_aYpdREZtroLtwwmW(stack, value)
	__nano_stdlib_writeFloat(__nano_read_field(stack, "stack", "Stack.stack"), __nano_read_field(stack, "pointer", "Stack.pointer"), value);
	stack.pointer = (__nano_read_field(stack, "pointer", "Stack.pointer") + __nano_stdlib_sizeOfFloat());
	return 0;
	
end;
function _M.lDuxMjAUsHCeRHZH_popFloat_mNOTXUfGDwjLzLDD(stack)
	stack.pointer = (__nano_read_field(stack, "pointer", "Stack.pointer") - __nano_stdlib_sizeOfFloat());
	return __nano_stdlib_readFloat(__nano_read_field(stack, "stack", "Stack.stack"), __nano_read_field(stack, "pointer", "Stack.pointer"));
	
end;
function _M.BEDtOJzLdaJhxMjz_pushBool_dfkoxMpxcRNhuTfP(stack, value)
	__nano_stdlib_writeBool(__nano_read_field(stack, "stack", "Stack.stack"), __nano_read_field(stack, "pointer", "Stack.pointer"), value);
	stack.pointer = (__nano_read_field(stack, "pointer", "Stack.pointer") + __nano_stdlib_sizeOfBool());
	return 0;
	
end;
function _M.XkHZiTvyPugKGqWM_popBool_BPTIIiTudraFiMyV(stack)
	stack.pointer = (__nano_read_field(stack, "pointer", "Stack.pointer") - __nano_stdlib_sizeOfBool());
	return __nano_stdlib_readBool(__nano_read_field(stack, "stack", "Stack.stack"), __nano_read_field(stack, "pointer", "Stack.pointer"));
	
end;
function _M.qpxwDSSFAzzbCpNE_pushString_gytkYsmbezUXIXzC(stack, value)
	__nano_stdlib_writeString(__nano_read_field(stack, "stack", "Stack.stack"), __nano_read_field(stack, "pointer", "Stack.pointer"), value);
	stack.pointer = (__nano_read_field(stack, "pointer", "Stack.pointer") + __nano_str_len(value));
	return 0;
	
end;
function _M.yNrYZYONiCadsHaN_popString_fNVYWlTGTMqqZJGv(stack, len)
	stack.pointer = (__nano_read_field(stack, "pointer", "Stack.pointer") - len);
	return __nano_stdlib_readString(__nano_read_field(stack, "stack", "Stack.stack"), __nano_read_field(stack, "pointer", "Stack.pointer"), len);
	
end;
function _M.MFllEgXdACVvpXRH_newPerson_VkViPRoLVIcqcxku(name, age)
	return {name = name, age = age};
	
end;
function _M.PEqGKWkjEfcJnCrd_setParent_HqTVZwJUwkNNrXfi(child, parent)
	child.parent = parent;
	return 0;
	
end;
function _M.AHFIuVEreBYBZtjc_getParent_tBufQBBhTfHezctk(child)
	return __nano_read_field(child, "parent", "Person.parent");
	
end;
function _M.zEFaDGLvOijGNwLM_getName_jUPdHKvtHPXJEmuI(person)
	return __nano_read_field(person, "name", "Person.name");
	
end;
function _M.UyoAlwIvzaILzGdZ_getAge_pIaPaPOjBqAmanbO(person)
	return __nano_read_field(person, "age", "Person.age");
	
end;
local function fFAQYZHnKjMeFkyj_recu_USugTAqvDMTuAyaF(depth, value)
	if (depth <= 0) then
		return (value + 1);
		
	end;
	depth = (depth - 1);
	return fFAQYZHnKjMeFkyj_recu_USugTAqvDMTuAyaF(depth, (value + 1));
	
end;
function _M.main()
	local result = fFAQYZHnKjMeFkyj_recu_USugTAqvDMTuAyaF(10, 0);
	__nano_io_printInt(result);
	__nano_io_printNewLine();
	local mydy = __nano_dynamic_new({});
	local dysize = __nano_dynamic_capacity(mydy);
	local i = 0;
	while (i < ((dysize + 10) * 2)) do
		local index = __nano_str_intToString(i);
		local name = __nano_str_join({"robert", index}, "_", 2);
		__nano_dynamic_insert(mydy, 0, _M.MFllEgXdACVvpXRH_newPerson_VkViPRoLVIcqcxku(name, i));
		i = (i + 1);
		
	end;
	dysize = __nano_dynamic_capacity(mydy);
	__nano_io_printString("dynamic size: ");
	__nano_io_printInt(dysize);
	__nano_io_printNewLine();
	__nano_io_printNewLine();
	i = 0;
	while (i < dysize) do
		local person = __nano_dynamic_peek(mydy, i);
		local name = _M.zEFaDGLvOijGNwLM_getName_jUPdHKvtHPXJEmuI(person);
		local age = _M.UyoAlwIvzaILzGdZ_getAge_pIaPaPOjBqAmanbO(person);
		__nano_io_printString("name: ");
		__nano_io_printString(name);
		__nano_io_printNewLine();
		__nano_io_printString("age: ");
		__nano_io_printInt(age);
		__nano_io_printNewLine();
		__nano_io_printNewLine();
		i = (i + 1);
		
	end;
	local mystack = _M.eIiMQJKmxbDJMcXM_newStack_TVSndNEIQFiYUAxU(8, 4);
	_M.PAntKSZUITVNvpCw_pushInt_HJzDGDXuNIanBnhf(mystack, 0x7777777777777777);
	local myint = _M.yNrYZYONiCadsHaN_popString_fNVYWlTGTMqqZJGv(mystack, 2);
	__nano_io_printString(myint);
	__nano_io_printNewLine();
	myint = _M.yNrYZYONiCadsHaN_popString_fNVYWlTGTMqqZJGv(mystack, 2);
	__nano_io_printString(myint);
	__nano_io_printNewLine();
	myint = _M.yNrYZYONiCadsHaN_popString_fNVYWlTGTMqqZJGv(mystack, 2);
	__nano_io_printString(myint);
	__nano_io_printNewLine();
	myint = _M.yNrYZYONiCadsHaN_popString_fNVYWlTGTMqqZJGv(mystack, 2);
	__nano_io_printString(myint);
	__nano_io_printNewLine();
	local parent = _M.MFllEgXdACVvpXRH_newPerson_VkViPRoLVIcqcxku("robert", 42);
	local child = _M.MFllEgXdACVvpXRH_newPerson_VkViPRoLVIcqcxku("clara", 22);
	local memory = __nano_stdlib_alloc(16);
	__nano_stdlib_free(memory);
	__nano_io_printInt(__nano_read_field(parent, "age", "Person.age"));
	__nano_io_printNewLine();
	_M.PEqGKWkjEfcJnCrd_setParent_HqTVZwJUwkNNrXfi(child, parent);
	__nano_io_printString(_M.zEFaDGLvOijGNwLM_getName_jUPdHKvtHPXJEmuI(parent));
	__nano_io_printNewLine();
	__nano_io_printString(_M.zEFaDGLvOijGNwLM_getName_jUPdHKvtHPXJEmuI(child));
	__nano_io_printNewLine();
	local claraParent = _M.AHFIuVEreBYBZtjc_getParent_tBufQBBhTfHezctk(child);
	__nano_io_printString(_M.zEFaDGLvOijGNwLM_getName_jUPdHKvtHPXJEmuI(claraParent));
	__nano_io_printNewLine();
	return 0;
	
end;
function _M.call(name, ...)
	local nameToMangled = {};
	nameToMangled["main"] = _M.main;
	local func = nameToMangled[name];
	if not func then
		return nil, "the function " .. name .. " is not declared in the script";
	end;
	local ok, result = pcall(func, ...);
	if not ok then
		__nano_preruntime_error(result, 1);
	end;
	return result;
end;
return _M