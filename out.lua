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
local function __nano_str_split(str, delim)
	local result = {};
	if delim == "" then;
		for i = 1, #str do;
			result[#result + 1] = string.sub(str, i, i);
		end;
		return result;
	end;
	local start = 1;
	while true do;
		local pos = string.find(str, delim, start, true);
		if not pos then;
			result[#result + 1] = string.sub(str, start);
			break;
		end;
		result[#result + 1] = string.sub(str, start, pos - 1);
		start = pos + #delim;
	end;
	local f = __nano_dynamic_new(result);
	print(inspect(f));
	return f;
end;
local function __nano_dynamic_poke(dynamic, index, value)
	local size = dynamic.size;
	index = index + 1;
	if index > size then
		for i = (size + 1), index do
			dynamic[i] = dynamic[size];
		end;
		dynamic.size = index;
	end;
	dynamic[index] = value;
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
local function __nano_dynamic_capacity(dynamic)
	local size = dynamic.size;
	return size;
end;
local function __nano_io_printInt(value)
	io.stdout:write(value)
	return 0;
end;
local function __nano_io_printNewLine()
	io.stdout:write("\n")
	return 0;
end;
local function __nano_io_printString(value)
	io.stdout:write(value)
	return 0;
end;
local _M = {extern = {}};
function _M.MPyHerBfSzOjfYxC_add_LzBMtRtjKxxBDBys(a, b)
	return (a + b);
	
end;
function _M.main()
	local dy = __nano_dynamic_new({__nano_dynamic_new({_M.MPyHerBfSzOjfYxC_add_LzBMtRtjKxxBDBys(1, 2)})});
	__nano_io_printInt(_M.MPyHerBfSzOjfYxC_add_LzBMtRtjKxxBDBys(5, 5));
	__nano_io_printNewLine();
	__nano_dynamic_poke(dy, 1, __nano_dynamic_new({5, 2, 3}));
	local ls = __nano_dynamic_peek(dy, 1);
	local value = __nano_dynamic_peek(ls, 1);
	__nano_io_printInt(value);
	local fromsplit = __nano_str_split("this is a test !", " ");
	local size = __nano_dynamic_capacity(fromsplit);
	__nano_io_printNewLine();
	__nano_io_printString("Size of my dynamic list: ");
	__nano_io_printInt(size);
	__nano_io_printNewLine();
	local i = 0;
	while (i < size) do
		__nano_io_printString(__nano_dynamic_peek(fromsplit, i));
		__nano_io_printNewLine();
		i = (i + 1);
		
	end;
	__nano_io_printString(__nano_dynamic_peek(fromsplit, 9));
	__nano_io_printNewLine();
	size = __nano_dynamic_capacity(fromsplit);
	__nano_io_printString("Size of my dynamic list: ");
	__nano_io_printInt(size);
	__nano_io_printNewLine();
	__nano_dynamic_poke(ls, 0, (__nano_dynamic_peek(ls, 1) + 10));
	__nano_io_printInt(__nano_dynamic_peek(__nano_dynamic_peek(dy, 1), 0));
	__nano_io_printNewLine();
	return 0;
	
end;
function _M.call(name, ...)
	local nameToMangled = {};
	nameToMangled["main"] = _M.main;
	nameToMangled["add"] = _M.MPyHerBfSzOjfYxC_add_LzBMtRtjKxxBDBys;
	local func = nameToMangled[name];
	if not func then
		return nil, "the function " .. name .. " is not declared in the script";
	end;
	return func(...);
end;
return _M