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
	;
	return f;
end;
local _M = {extern = {}};
local function aMhidGtkQlaGrahR_do_something_nBKBEwYapdARInvz(x)
	return (x + 2);
	
end;
function _M.main()
	aMhidGtkQlaGrahR_do_something_nBKBEwYapdARInvz(1);
	local l = {1, 2, 3};
	l[0 + 1 ] = 10;
	__nano_io_printInt((l[0 + 1 ] + l[2 + 1 ]));
	__nano_io_printNewLine();
	local parts = __nano_str_split("on,off,auto", ",");
	__nano_io_printString(__nano_dynamic_peek(parts, 1));
	__nano_io_printNewLine();
	local d = __nano_dynamic_new({1, 2});
	__nano_dynamic_poke(d, 4, 7);
	__nano_io_printInt(__nano_dynamic_capacity(d));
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
	return func(...);
end;
return _M