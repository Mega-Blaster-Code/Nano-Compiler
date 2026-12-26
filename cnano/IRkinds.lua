local _M = {
	PROGRAM = "PROGRAM",
	FUNCTION = "FUNCTION",

	REGISTER = "REGISTER",

	DYNAMIC = "DYNAMIC", -- dynamic %r1
	DECLARE = "DECLARE", -- %r1 int 0;
	MOVE = "MOVE", -- mov %r1 %r2;
	BINARY = "BINARY", -- %r1 int %r2 + 1;   add %r1 %r2 1;
	UNARY = "UNARY", -- %r1 int neg %r2;   neg %r1 %r2;
	CAST = "CAST", -- %r1 float cast %r2;
	INDEX = "INDEX", -- %r1 int index %r2 %r3;
	STORE = "STORE", -- store %r2 %r3 %r1;
	NEW = "NEW", -- %r1 Struct<A> new;
	SETFIELD = "SETFIELD", -- setfield %r1 name %r2;
	GETFIELD = "GETFIELD", -- %r2 float getfield %r1 name;   getfieldchk raises if the field is empty
	PUSH = "PUSH",
	POP = "POP",
	CALL = "CALL",
	EXCALL = "EXCALL",
	RETURN = "RETURN",
	JMP = "JMP",
	JIF = "JIF" -- jump if false
}

return _M
