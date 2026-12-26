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
local _M = {extern = {}};
function _M.rJNCyRYmclqoOPQC_newPerson_FwqcytKfcmcbmkTW(name, age)
	return {name = name, age = age};
	
end;
function _M.THZRDzYqZqdQUIzw_setParent_cOfOzztpurDBewST(child, parent)
	child.parent = parent;
	return 0;
	
end;
function _M.gkRjiQgpEjQmgvDf_getParent_OSVzUIpLNpTQJEVT(child)
	return __nano_read_field(child, "parent", "Person.parent");
	
end;
function _M.lAjvKApklTBIxIUB_getName_xzZJvzKqsqlxktbr(person)
	return __nano_read_field(person, "name", "Person.name");
	
end;
function _M.nfJMrEzZTPrjAJuB_getAge_aGzagoSQdajexMoF(person)
	return __nano_read_field(person, "age", "Person.age");
	
end;
function _M.main()
	local parent = _M.rJNCyRYmclqoOPQC_newPerson_FwqcytKfcmcbmkTW("robert", 42);
	local child = _M.rJNCyRYmclqoOPQC_newPerson_FwqcytKfcmcbmkTW("clara", 8);
	local memory = __nano_stdlib_alloc(16);
	__nano_stdlib_free(memory);
	__nano_io_printInt(__nano_read_field(parent, "age", "Person.age"));
	__nano_io_printNewLine();
	_M.THZRDzYqZqdQUIzw_setParent_cOfOzztpurDBewST(child, parent);
	__nano_io_printString(_M.lAjvKApklTBIxIUB_getName_xzZJvzKqsqlxktbr(parent));
	__nano_io_printNewLine();
	__nano_io_printString(_M.lAjvKApklTBIxIUB_getName_xzZJvzKqsqlxktbr(child));
	__nano_io_printNewLine();
	local claraParent = _M.gkRjiQgpEjQmgvDf_getParent_OSVzUIpLNpTQJEVT(child);
	__nano_io_printString(_M.lAjvKApklTBIxIUB_getName_xzZJvzKqsqlxktbr(claraParent));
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
		__nano_preruntime_error("oh no", 1);
	end;
	return func(...);
end;
return _M