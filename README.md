# NANO

A small, statically typed scripting language that compiles to Lua or any other target language.


NANO has no VM for the bytecode of its own in this pipeline. this compiler can only compile to lua by default.

## Requirements
a computer (optional).

lua 5.1+ or lua 5.5.

inspect.lua [https://github.com/kikito/inspect.lua](https://github.com/kikito/inspect.lua)

file2io.lua [https://github.com/Mega-Blaster-Code/Simple-Lua-File-Handler](https://github.com/Mega-Blaster-Code/Simple-Lua-File-Handler)

**NOT** compatible LuaJIT (not tested).


## Setup

`main.lua` is a demo: it writes `out.lua`, then calls `add` and `main`.

## NANO language

```go
module "main"; // every file needs a module name
import "io";

var limit: int = 10; // explicit type
var name = "nano"; // inferred type

function square(x: int): int{
	return x * x;
}

public function main(): int{
	var i = 0;
	while(i < limit){
		if(i > 2 and i < 6){
			io.printInt(square(i));
			io.printNewLine();
		}
		if(i == 6){
			break;
		}
		i = i + 1;
	}
	io.printString(name);
	io.printNewLine();
	return 0; // a function must end with return
}
```

### Types

 `int`, `float`, `bool`, `string`

 `List<T, N>`

 `Dynamic<T>`

 `opaque`

Use `public extern` for everything the host can call

### Lists, dynamic lists and strings

```go
module "main";
import "io";
import "str";
import "dynamic";

public function main(): int{
	var l: List<int, 3> = [1, 2, 3];
	l[0] = 10;
	io.printInt(l[0] + l[2]); // 13
	io.printNewLine();

	var parts: Dynamic<string> = str.split("on,off,auto", ",");
	io.printString(dynamic.peek(parts, 1)); // off
	io.printNewLine();

	var d: Dynamic<int> = {1, 2};
	dynamic.poke(d, 4, 7);  // grows to fit index 4
	io.printInt(dynamic.capacity(d)); // 5
	io.printNewLine();
	return 0;
}
```

## Importing other modules

you can import other .nano modules that are not built-in

```go
module "main";
import "other_module";

public function main(): int{
	var result: int = other_module.do_something(1);
	
	return result;
}

```

### From a Lua host

`host.lua`:

```lua
local sandbox = { type = type, ipairs = ipairs, math = math, string = string}
local rules = assert(loadfile("script.lua", "t", sandbox))()

print(rules.call("add_10", 31.5)) --> 41.5
print(rules.call("add_20", 20.0)) --> 40.0
```

Scripts that print also need `io` in the sandbox. Other library functions may need more globals. `call` does not check argument types, so validate values in the host.

## Current limitations

- No `else` or `elseif`. Use separate `if` blocks or an early `return`.
- Some functions on the lua library are not yet implemented