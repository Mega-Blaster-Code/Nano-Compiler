# NANO Compiler
### a simple and small compiler for a custom language called NANO

``` go

var x: int = 10;

function max(a: int, b: int): int{
	if(a > b){
		return a;
	}
	if (b > a){
		return b;
	}
	return a;
}

```

### How it was designed

## Lexer

the lexer is built from scratch using the lexer of Clua as reference in some aspects.
some objects like, number, strings and comments are built-in but other simpler tokens are defined in tokens.lua and are customizable.

## Parser

parser is doing most of the heavy lifiting. it checks the sintax, var declaration, scope handling, type of expressions and much more that my older compiler Clua, was all checked on the Semantic part.