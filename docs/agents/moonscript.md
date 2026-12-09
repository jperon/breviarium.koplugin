# MoonScript reference

Quick MoonScript reference (compiles to Lua for redbean / cosmopolitan),
based on the official documentation (moonscript.org/reference, v0.7.0) and
the Learn X in Y Minutes guide (https://learnxinyminutes.com/moonscript/).

## Nature of the language

MoonScript is a language that compiles to **Lua 5.1**. It removes Lua's verbose
syntax (`do`/`end`, implicit local variables, functions with `->`) in favour of
an indentation-based syntax and concise expressions.

For redbean / cosmopolitan: the redbean binary embeds Lua 5.4 and serves
`.lua` scripts. You write `.moon`, compile with `moon` (or via
`require("moonscript").to_lua`) to `.lua`, then serve through redbean.

## Basic syntax

### Whitespace (indentation)

No `do` / `end` and no `{` `}`. Indentation (at least 1 space or 1 tab) defines
the block. One tab = 4 spaces in the compiler's counting. Be consistent.

### Variables

- `hello = "world"` → automatically compiled to an implicit local variable
  (the `local` keyword is NEVER written in `.moon`).
- `export x` → `x = ...` (explicit global, the only way to create a global).
- `a,b,c = 1, 2, 3` → multiple local declarations.
- Update: `x += 10`, `s ..= "world"`, `b and= true`, `p |= 3`.

> ⚠️ **GOLDEN RULE**: in MoonScript, every variable declared with `=` is local
> by default (the compiler emits `local` automatically). You must **NEVER**
> write the `local` keyword in a `.moon` script intended for
> redbean/cosmopolitan: it confuses the compiler and breaks the implicit
> model. To create a global variable, use `export` exclusively. For an early
> declaration (scope before a loop, for example), use `x = nil`.

### Functions

- Declaration: `func = -> ...` or `func = => ...` (fat arrow).
- `=>` automatically adds a `self` argument (useful for class methods).
- Arguments: `(x, y) -> x + y`.
- Default values: `(name="bob", h=100) -> ...`.
- Destructuring: `({label, pos: {x,y}}) -> ...`.
- `!` = call without arguments: `func!` instead of `func()`.
- Calls: `func 10, 20`, `func(10, 20)`, `func"hello" + 100` (mind precedence).
- Implicit return: the last expression of the body is returned. Explicit
  `return` is possible.
- Multiple returns: `-> x + y, x - y` (returns two values).

### Tables (objects)

- Keys with `:` (not `=`): `{name: "Bob", age: 30}`.
- Unquoted keys even for Lua keywords (`do`, `end`).
- Expression key: `{[1+2]: "hello"}`.
- Shorthand key `:key` in a table: `{name: "x"}` is `{name: name}` in a variable
  context.
- Nested tables without outer braces when a single block:
  ```moon
  profile =
    height: "4 feet"
    shoe_size: 13
  ```

### Comprehensions

- List: `[item * 2 for item in *items]` (`*` = iterate over an array).
- `when` filter: `[item for item in *items when item > 0]`.
- Table: `{k, v for k, v in pairs thing}`.
- Multi-for: `[point for x in *xs for y in *ys]`.
- Slicing: `*items[2,5]`, `*items[2,]`, `*items[,,2]`.
- Numeric for: `for i=1,10`.

### Conditionals

- `if x == 1 then ... else ... end` (`end` remains in MoonScript for the
  conditional block).
- `unless` = `if not ...`.
- Conditional expressions: `message = if cond then "a" else "b"` (no `end` if
  on one line, with `end` if multi-line).
- `with` assignment: `if user = db.find_user "moon" then print user.name`.

### Loops

- `for item in *items do print item` (body on one line, no `end` needed if one
  line, otherwise `end`).
- `while i > 0 do ... end`.
- `continue` to skip the iteration.
- Loops as expressions: `func_a = -> for i=1,10 do i` (returns `nil` because a
  loop expression at the end of a function returns nil unless there is an
  explicit `return`).

### Classes / OOP

- Declaration: `class Point ...`.
- Constructor: `new: => @x = 0` (`=>` for `self`).
- Method: `add: (v) => @x += v`.
- Inheritance: `class BackPack extends Inventory`.
- Shared properties (mind mutability): create them in the constructor
  (`new: => @items = {}`).
- Instance: `Point!` (call without parens for an argument-less function) or
  `Point()`.
- Method call: `p\add 5` (`\` injects `self`).
- Class variables: `@@count` (static).

> ⚠️⚠️ **DANGER #1 — `\` or `:`?** ⚠️⚠️
> The symbol to CALL A METHOD in MoonScript is **`\`** (backslash),
> NOT `:` (colon). `:` in an expression like `(expr):method(...)` is NOT a
> MoonScript method call — it is a **parse error** (or worse with the bundled
> moonscript 0.5.0: `b = (a):gsub("e","x")` → `Failed to parse`).
> **ALWAYS** write:
> - `(c.communeFile)\gsub "%.txt$", ""` (method on a parenthesis/expression)
> - `(c.dayname0)\gsub(" ", "-")` (same)
> - `value\lower!`, `str\find("n", 1, true)`, etc.
> The Lua-style line form `string.gsub(x, "%.txt$", "")` is a valid alternative
> (standalone function, not a method), but if you use the method syntax, it is
> **necessarily `\`**. A `.moon` containing `):`, `x:gsub`, or any
> `expression:method(...)` does NOT compile under moonscript 0.5.0.
> Classic trap for Lua→MoonScript porters.

> ⚠️⚠️ **DANGER #2 — never an explicit `end`** ⚠️⚠️
> MoonScript closes blocks by **indentation**, never by `end`. An explicit
> `end` (end of an `if`/`for`/`while` block, or one-liner
> `if s and s ~= "" then return rtrim(s) end`) does NOT compile correctly
> under moonscript 0.5.0: the system moonc lets it through by generating
> degenerate Lua (`return rtrim(s)(end)`, `local _ = end`) and the bundled
> moonscript fails outright (`unexpected symbol near 'end'`). Rewrite with
> indentation alone:
> ```moon
> if c.dayofweek == 6
>     if c.scripturaPath
>         for k in *keys
>             return rtrim(s) if s and s ~= ""
> ```
> (successive dedents instead of `end`, and `return ... if cond` instead of
> `if cond then return ... end`).
- `@` = `self.` in a method; `@@` = class variable.

### Import / Export / Module

- `import`: `import Module` or `from module import func`.
- `export`: `export my_var` or `export AllExport` to export everything.

### Stub functions / types

- Stubs: `stub_name = ->` (empty declaration).

### Key syntax (recap)

- Indentation = block.
- `:` for table keys.
- `=>` = fat arrow (implicit self).
- `!` = call without arguments.
- `..` = concatenation.
- `#{}` = string interpolation inside `"..."` (not inside `''`).
- `--` = comment (not in the compiled output).

## Quick verification

Before using MoonScript in a redbean / cosmopolitan context:
- Compile with `moon compile file.moon` or
  `luajit -e 'require("moonscript").to_lua(...)'`.
- Check that the generated code does not use explicit `local` (implicit local
  variables, no accidental globals).
- Use `export` explicitly for globals needed by the redbean script (`main`,
  etc.).
- Test the generated `.lua` with `redbean -D .` before integration.
