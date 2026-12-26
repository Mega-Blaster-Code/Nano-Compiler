local tokens = {
    NAME = "NAME",

    -- symbos
    COMMA = "COMMA", -- ,
    DOT = "DOT", -- .
    SEMICOLON = "SEMICOLON", -- ;
    LESS = "LESS", -- <
    LESS_EQUAL = "LESS_EQUAL", -- <=
    GREATER = "GREATER", -- >
    GREATER_EQUAL = "GREATER_EQUAL", -- >=
    COLON = "COLON", -- :
    POINTER = "POINTER", -- ->

    OPEN_BRACES = "OPEN_BRACES", -- {
    OPEN_BRACKETS = "OPEN_BRACKETS", -- [
    OPEN_PARENTHESES = "OPEN_PARENTHESES", -- (
    CLOSED_PARENTHESES = "CLOSED_PARENTHESES", -- )
    CLOSED_BRACES = "CLOSED_BRACES", -- }
    CLOSED_BRACKETS = "CLOSED_BRACKETS", -- ]

    EQUAL_COMPARISON = "EQUAL_COMPARISON", -- ==
    EQUAL_ASSIGNING = "EQUAL_ASSIGNING", -- =
    DIFFERENT = "DIFFERENT", -- !=

    -- expression

    NUMBER_INT = "NUMBER_INT",
    NUMBER_FLOAT = "NUMBER_FLOAT",

    STRING = "STRING",
    ADD = "ADD",
    SUB = "SUB",
    MUL = "MUL",
    DIV = "DIV",
    MOD = "MOD",
    TRUE = "TRUE",
    FALSE = "FALSE",

    OR = "OR",
    AND = "AND",
    NOT = "NOT",

    -- keywords
    VAR = "VAR",

    TYPE_INT = "TYPE_INT",
    TYPE_FLOAT = "TYPE_FLOAT",
    TYPE_BOOL = "TYPE_BOOL",
    TYPE_STRING = "TYPE_STRING",
    TYPE_LIST = "TYPE_LIST",
    TYPE_OPAQUE = "TYPE_OPAQUE",
    TYPE_DYNAMIC = "TYPE_DYNAMIC",

	STRUCT = "STRUCT",

    FUNCTION = "FUNCTION",
    WHILE = "WHILE",
    BREAK = "BREAK",
    RETURN = "RETURN",

    IMPORT = "IMPORT",
    PUBLIC = "PUBLIC",
    PRIVATE = "PRIVATE",
    MODULE = "MODULE",

    IF = "IF",
    ELSE = "ELSE",
    ELSEIF = "ELSEIF",

    NULL = "NULL",
    COMMENT = "COMMENT"
}

local matches = {
    complex = {{
        pattern = "%d*%.?%d+",
        type = tokens.NUMBER
    }, {
        pattern = "%d+%.?%d*",
        type = tokens.NUMBER
    }, {
        pattern = '"[^"]*"',
        type = tokens.STRING
    }, {
        pattern = "'[^']*'",
        type = tokens.STRING
    }, {
        pattern = "^[%a_][%w_]*$",
        type = tokens.NAME
    }},

    simple = {
    {
        str = ",",
        type = tokens.COMMA
    }, {
        str = ".",
        type = tokens.DOT
    }, {
        str = ";",
        type = tokens.SEMICOLON
    }, {
        str = "<=",
        type = tokens.LESS_EQUAL
    }, {
        str = ">=",
        type = tokens.GREATER_EQUAL
    }, {
        str = "<",
        type = tokens.LESS
    }, {
        str = ">",
        type = tokens.GREATER
    }, {
        str = ":",
        type = tokens.COLON
    }, {
        str = "{",
        type = tokens.OPEN_BRACES
    }, {
        str = "}",
        type = tokens.CLOSED_BRACES
    }, {
        str = "(",
        type = tokens.OPEN_PARENTHESES
    }, {
        str = ")",
        type = tokens.CLOSED_PARENTHESES
    }, {
        str = "[",
        type = tokens.OPEN_BRACKETS
    }, {
        str = "]",
        type = tokens.CLOSED_BRACKETS
    },
    {
        str = "==",
        type = tokens.EQUAL_COMPARISON
    }, {
        str = "=",
        type = tokens.EQUAL_ASSIGNING
    }, {
        str = "!=",
        type = tokens.DIFFERENT
    },
    {
        str = "+",
        type = tokens.ADD
    }, {
        str = "-",
        type = tokens.SUB
    }, {
        str = "->",
        type = tokens.POINTER
    }, {
        str = "*",
        type = tokens.MUL
    }, {
        str = "/",
        type = tokens.DIV
    }, {
        str = "%",
        type = tokens.MOD
    },
    {
        str = "var",
        type = tokens.VAR
    }, {
        str = "int",
        type = tokens.TYPE_INT
    }, {
        str = "float",
        type = tokens.TYPE_FLOAT
    }, {
        str = "bool",
        type = tokens.TYPE_BOOL
    }, {
        str = "string",
        type = tokens.TYPE_STRING
    }, {
        str = "List",
        type = tokens.TYPE_LIST
    }, {
        str = "opaque",
        type = tokens.TYPE_OPAQUE
    }, {
        str = "Dynamic",
        type = tokens.TYPE_DYNAMIC
    }, {
		str = "Struct",
		type = tokens.STRUCT
	},{
        str = "import",
        type = tokens.IMPORT
    }, {
        str = "public",
        type = tokens.PUBLIC
    }, {
        str = "private",
        type = tokens.PRIVATE
    }, {
        str = "module",
        type = tokens.MODULE
    }, {
        str = "function",
        type = tokens.FUNCTION
    }, {
        str = "while",
        type = tokens.WHILE
    }, {
        str = "break",
        type = tokens.BREAK
    }, {
        str = "return",
        type = tokens.RETURN
    }, {
        str = "if",
        type = tokens.IF
    }, {
        str = "else",
        type = tokens.ELSE
    }, {
        str = "elseif",
        type = tokens.ELSEIF
    }, {
        str = "true",
        type = tokens.TRUE
    }, {
        str = "false",
        type = tokens.FALSE
    }, {
        str = "or",
        type = tokens.OR
    }, {
        str = "and",
        type = tokens.AND
    }, {
        str = "not",
        type = tokens.NOT
    }}
}

return {
    tokens = tokens,
    matches = matches
}
