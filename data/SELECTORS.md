# Data selectors

`DataPath.get(value, pointer)` and `set(value, pointer, replacement)` implement
RFC 6901 string pointers. Empty pointer selects/replaces the root. Replacements
require existing keys/indexes, preserve siblings and never mutate the original.
Pointers are capped at 128 segments. URI fragments are not accepted as pointers.

`DataQuery.compile(text)` builds a reusable selector, `apply(program, value)` runs
it, and `select(value, text)` combines both steps.

Supported syntax:

- Identity `.` or `@`, bare/dotted fields, quoted keys and signed array indexes
- Array/object iteration `[]`, pipelines, `map(...)`, `select(...)` on truthy values
- Array collection `[.items[].name]` and object projections `{label: .name}`
- JSON literals, length, keys, values, first, last, reverse, type, tostring, tonumber, not

Empty result streams become null, one result becomes that value, and multiple
results become an array. JSON decimal tokens remain exact. Query input is capped
at 64 KiB, syntax nesting at 64 and result streams at 100,000 values.

This is not a full jq or Restish shorthand implementation. Arithmetic, comparison
operators, recursive descent, slices, assignments, functions and modules are not
supported. Do not claim jq compatibility based only on the common path syntax.

`Pretty.ndjson`, `lines`, `gron` and `csv` are also pure. Lines rejects nested
structures rather than flattening them silently. CSV accepts records or record
arrays, sorts the union of keys, and uses LF terminators. Gron uses bracket-quoted
keys for non-ASCII identifiers as well as punctuation. Rendered data is not a
terminal-safety boundary, so applications must still sanitise untrusted output.

`JsonC.decode` adds line/block comments and trailing commas to the strict JSON
codec without rounding numbers. `strip` replaces comments and trailing commas
with whitespace, retaining byte offsets and newlines for parser errors. It does
not validate the resulting JSON, use `decode` when validation is needed. It rejects
unterminated strings/comments. Comment markers inside strings remain literal.
