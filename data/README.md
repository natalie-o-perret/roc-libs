# data

Structured-data codecs and formatting for Roc.

## Validation profiles

Each codec exposes `validate(text, version)` with an explicit profile:

| Codec | Profiles | Existing decode default |
| --- | --- | --- |
| `JsonCodec` | `Rfc4627`, `Rfc7159`, `Rfc8259` | RFC 8259 |
| `TomlCodec` | `V1_0`, `V1_1` | TOML 1.0 |
| `XmlCodec` | `V1_0`, `V1_1` | XML 1.0 Fifth Edition |
| `YamlCodec` | `V1_1`, `V1_2` | YAML 1.2 core resolution |

Validation checks syntax/version rules, not JSON Schema, XML DTD/XSD or
application-level schemas. TOML/XML/YAML still have the supported grammar
subsets described below. `Ok({})` means that grammar was checked completely.
`UnsupportedToml`, `UnsupportedXml` and `UnsupportedYaml` mean validation is
incomplete, not that the input is valid or invalid. `TooDeep` is a resource
limit, not a syntax error. Declaration mismatches and unknown declared versions
also have separate errors. Do not collapse all failures into "invalid format".

## JsonCodec

Decode JSON of any shape into a value tree, then encode, format or compact it.
For records whose type is known in advance, use Roc's builtin `Json` codec.

```roc
import data.JsonCodec

value = JsonCodec.decode("{\"z\":9007199254740993,\"a\":[]}")?
JsonCodec.encode(value) # Ok("{\"a\":[],\"z\":9007199254740993}")
JsonCodec.format("{\"b\":1.20e+4,\"a\":[]}") # sorted keys, two spaces, final newline
JsonCodec.compact("{ \"b\": 1.00, \"a\": [] }") # Ok("{\"b\":1.00,\"a\":[]}")
```

`JsonCodec.Value` has `Null`, `Boolean(Bool)`, `Number(Str)`, `String(Str)`,
`Array(List(Value))` and `Object(Dict(Str, Value))` cases.
Number tokens stay exact, including large integers, trailing zeros and exponents.
Encoding rejects invalid `Number` tokens rather than emitting malformed JSON.
Object keys are sorted by UTF-8 bytes when encoding, and duplicate keys keep the
last value when decoding. Compaction preserves key order and duplicate keys.

Decoding and encoding support up to 128 nested containers.
`InvalidJson(offset)` counts UTF-8 bytes. Escaped surrogate pairs are decoded,
and unpaired surrogates are rejected, following Roc's string codec.
Unicode decoding errors point to the string's opening quote.

`JsonCodec.validate(text, Rfc8259)` validates syntax independently of decoding.
Choose `Rfc4627`, `Rfc7159` or `Rfc8259` explicitly. RFC 4627 requires an object
or array root, while the later RFCs allow any value. All inputs to these APIs
are UTF-8. `JsonValidator.check_version(bytes, version)` also rejects malformed
UTF-8 with `InvalidUtf8(offset)`, unlike the older grammar-only `check` helper.
This is not JSON Schema validation, and JSON5 is a separate format, not a version.
The versioned validator reports `TooDeep` beyond its 10000-container bound,
independently of the tree decoder's 128-container bound. The older `check`
helper retains its `InvalidJson(offset)` depth error for compatibility.
Escaped unpaired surrogates fit JSON's ABNF and
can pass syntax validation even though the decoded Unicode tree rejects them.

## SchemaExample

`SchemaExample.request(root, schema)` builds a request example as a `Data.Value`.
Local JSON pointer references resolve against `root`, which can be a whole OpenAPI
document. Examples prefer `example`, the 1st `examples` entry, `const`, `default`
and the 1st `enum` entry, then fall back to object/array/scalar shapes.
Scalar annotations are normalised to their declared types without float rounding.
Read-only properties are omitted. Sensitive property names and password formats
are replaced with `<redacted>`, including in nested annotated objects.

This is not schema validation. Generated values can still need editing to meet
constraints. Compositions, external references and recursive schemas fail explicitly.
The helper bounds depth to 32 levels and generation work to at most 4096 nodes.
`TooDeep`, `TooLarge`, `MissingReference`, `UnsupportedSchema` and `InvalidSchema`
are distinct errors. The helper has no I/O and never modifies a schema or request.

## TomlCodec

Pure configuration-oriented TOML decoding, encoding and formatting, using the
same value tree as `JsonCodec`. No process, platform or foreign library is used.

```roc
import data.TomlCodec

value = TomlCodec.decode("[server]\nport = 8080\nenabled = true")?
TomlCodec.encode(value)?
TomlCodec.format("z = 0xff\na = ['hello', true]")?
TomlCodec.validate("x={a=1,}", V1_1)?
TomlCodec.decode_version("x=\"\\xE9\"", V1_1)?
```

Supports comments, CRLF, bare and quoted dotted keys, regular table headers,
single-line basic/literal strings, Unicode escapes, booleans, signed 64-bit
integers (including hex/octal/binary and digit separators), decimal floats,
arrays and inline tables with dotted keys. Duplicate keys, conflicting tables,
invalid escapes and excessive nesting fail. Number separators and integer bases
are normalised without floating-point rounding. Decimal float tokens stay exact.

`Version` is `V1_0` or `V1_1`. `decode` / `format` default to TOML 1.0.
`decode_version`, `format_version` and `validate` take an explicit version.
[TOML 1.1](https://toml.io/en/v1.1.0) additionally permits `\e`, `\xHH`,
multiline inline tables, comments in them and trailing inline-table commas.
The encoder writes the common 1.0/1.1 syntax, so no encoding switch is needed.

This is a supported TOML subset, not a complete TOML 1.0/1.1 parser. Multiline
strings, dates/times, infinities/NaNs and arrays of tables are not implemented.
Inline tables are self-contained, so later keys cannot extend them or their
sub-tables. Unsupported input returns an error, never a partial tree.
`InvalidToml(offset)` and `UnsupportedToml(offset)` use UTF-8 byte offsets.
`validate` returns `Ok({})` only after checking the whole supported grammar.
`UnsupportedToml` means validation is incomplete, not that the input is valid
or invalid. Integer values outside the supported range are also unsupported.
Nesting limits return `TooDeep`, separately from malformed syntax.

Encoding requires an object root, rejects null and invalid/unsupported numbers,
sorts keys, writes nested objects as inline tables, and ends with a newline.
Formatting is value-based: it drops comments and original layout.
Both directions cap nesting at 128 containers.

## XmlCodec

Pure XML tree codecs, without filesystem or network access.

```roc
import data.XmlCodec

document = XmlCodec.decode("<greeting lang='en'>Hello <name>Alex</name>!</greeting>")?
XmlCodec.encode(document)?
XmlCodec.format("<root x='&amp;'><child/></root>")?
XmlCodec.validate("<?xml version='1.1'?><root>&#1;</root>", V1_1)?
```

`XmlCodec.Document` contains `declaration`, `before`, `root` and `after`.
`Node` has `Element({ name, attributes, children })`, `Text(Str)`, `Comment(Str)`
and `Instruction({ target, data })` cases. Attributes are ordered `(name, value)`
pairs. Names use XML 1.0 Unicode name rules. Qualified names and `xmlns`
attributes stay literal: namespace binding and expanded-name validation are
not performed.

Decoding requires one root element, validates matching tags, duplicate literal
attributes, XML characters and numeric references, and caps element nesting at
128. It decodes the five predefined entities. CDATA becomes text, line endings
are normalised per XML, and raw attribute whitespace becomes spaces while
character references retain their values. Surrounding whitespace, comments and
instructions are kept. Adjacent text-node boundaries are not preserved by encoding.

`Version` is `V1_0` (XML 1.0 Fifth Edition) or `V1_1` (XML 1.1 Second Edition).
Existing entry points default to 1.0. `validate`, `decode_version`,
`encode_version` and `format_version` select the rules explicitly.
Declarations must match the selected version. Missing declarations mean XML 1.0,
so XML 1.1 requires a declaration in both input and constructed documents.
Mismatches report `XmlVersionMismatch`, and unknown declarations report
`UnsupportedXmlVersion`. XML 1.1 permits restricted control characters only in
references, and normalises NEL / line-separator endings, including CR+NEL.
The encoder escapes those values to preserve the decoded content.

DTDs, custom entities and non-UTF-8 declarations remain unsupported.
XML declarations support optional case-insensitive `UTF-8` encoding, without a
standalone flag. `validate` checks well-formedness of the supported grammar,
not DTD/XSD validity or namespace constraints. `UnsupportedXml` means unvalidated,
not valid or invalid. Nesting exhaustion reports `TooDeep` separately.
`InvalidXml(offset)` / `UnsupportedXml(offset)` count bytes after line-ending
normalisation. No external entity is ever fetched or expanded.

Encoding validates names, values, comments and instruction targets before
escaping text and attributes. It rejects carriage returns in comments and
instruction data, and leading instruction whitespace, which cannot round-trip
through the normalised tree. XML 1.1 also rejects NEL/line-separator values in
comments and instructions, where they cannot be escaped. `format` uses compact rendering, not indentation:
inserting whitespace would change mixed content. It does not add a final newline.

## YamlCodec

Pure configuration-oriented YAML decoding, encoding and formatting, using the
same value tree as `JsonCodec` and `TomlCodec`.

```roc
import data.YamlCodec

value = YamlCodec.decode("server:\n  port: 8080\n  enabled: true\nusers:\n- name: Alex")?
YamlCodec.encode(value)?
YamlCodec.format("z: yes\na: null")? # {"a":null,"z":"yes"}, with a final newline
YamlCodec.validate("%YAML 1.1\n---\nenabled: yes", V1_1)?
YamlCodec.decode_version("[yes, 012, 1:20]", V1_1)? # true, 10, 80
```

Supports string-keyed block mappings, block sequences (including compact nested
collections and indentless mapping values), single-line flow arrays/mappings,
comments, single-line quoted strings and conservative plain scalars. Optional
document markers must be on their own lines. CRLF/CR line endings and an initial
UTF-8 BOM are accepted. Duplicate keys and invalid indentation fail.

`Version` is `V1_1` or `V1_2`. Existing entry points default to YAML 1.2 core
resolution. `validate`, `decode_version`, `encode_version` and `format_version`
select the rules explicitly. A `%YAML` directive must match the requested
version and must be followed by `---`. Mismatches and unknown versions report
`YamlVersionMismatch` and `UnsupportedYamlVersion`, without silently falling back.

YAML 1.2 core resolution recognises `null` / `~`, booleans, decimal integers
and floats, octal and hex. `yes`, `no`, `on`, `off` and dates remain strings.
YAML 1.1 uses its legacy boolean/integer/float types, including yes/no/on/off,
leading-zero octal, binary, numeric underscores and base-60 numbers.
For example `012` means 10 in 1.1, but 12 in 1.2. Scientific notation in 1.1
requires a decimal point and an explicit exponent sign. Legacy timestamps are
unsupported rather than silently decoded as strings. Quoting forces string
interpretation in both versions. Non-ASCII NEL/LS/PS breaks are recognised only
in 1.1. Decimal numbers are normalised lexically, without floating-point rounding.
Base-prefixed values must fit signed 64-bit integers. Base-60 accumulation is
bounded to unsigned 64-bit magnitude. Range exhaustion reports unsupported input.

This is not a complete YAML 1.1/1.2 parser. Aliases, anchors, tags, other directives,
multiline scalars/flow collections, complex or non-string mapping keys, implicit
flow pairs and special floats are unsupported. Plain scalars containing quotes
or flow brackets must be quoted instead. Single-line double-quoted strings
support YAML's named escapes and fixed-width `\x` / `\u` / `\U` scalar escapes.
YAML 1.2 permits raw non-C0 characters inside quoted scalars for JSON
compatibility. YAML 1.1 requires non-printable characters to be escaped.
Those characters remain invalid outside quotes and inside comments in both profiles.
Unsupported input returns an error, never a partial document. `UnsupportedYaml`
means unvalidated, not valid or invalid. Depth exhaustion reports `TooDeep`.
`InvalidYaml(line)` / `UnsupportedYaml(line)` carry 1-based physical line numbers.

Encoding reuses the JSON encoder to produce deterministic JSON-style flow YAML,
with sorted keys and a final newline. YAML 1.1 encoding adds a decimal point and
exponent sign where needed to preserve numeric interpretation, without rounding.
That normalises the number token's spelling. NEL/LS/PS and non-printable string
characters are escaped so strings survive both profiles. Other 1.2 number tokens
stay exact. Formatting drops comments and original layout.
Both directions cap nesting at 128 containers. No process or foreign library is used.

## Data

Walk or transform the same values returned by `JsonCodec.decode`.

```roc
import data.Data

paths = Data.walk(value, [], |path, _item, seen| Ok(seen.append(path)))?
strings = Data.transform(value, |_path, item| match item {
    Number(token) => Ok(String(token))
    _ => Ok(item)
})?
```

`walk` visits the root before its descendants. The callback takes the path,
value and current state, then returns new state or an error.
Paths start at `[]`, with `Key(name)` for object fields and zero-based
`Index(index)` for array elements. Object keys use lexical order, arrays keep
their order, and a shared subtree is visited at each occurrence.

`transform` visits children before their container, so its callback sees
already-transformed descendants. It returns a new tree and leaves the original
unchanged. Both operations stop at the 1st callback error and return it unchanged.
Unlike mutable Go maps, these immutable values cannot contain cycles.

## Pretty

Render the same data tree as text, without writing to a stream.

```roc
import data.Pretty
import data.JsonCodec

value = JsonCodec.decode("[{\"name\":\"Alex\",\"id\":1}]")?
Pretty.render(value)?
# | id | name |
# | --- | --- |
# | 1 | Alex |

Pretty.tree(value)?
# └── [0]
#     ├── "id": 1
#     └── "name": "Alex"
```

`render` chooses a Markdown table for arrays of flat objects, and a tree for
other values. `tree` and `table` select the format explicitly.
Keys and table columns use lexical order, arrays and rows keep their order.
Sparse rows have blank cells, while `null` is shown as `null`.
Explicit tables accept nested values as compact JSON cells.

Strings keep Unicode text, with terminal controls escaped rather than executed.
Table cells also escape Markdown syntax and raw HTML. Tables don't guess Unicode
terminal column widths. Output ends with a newline, and invalid number tokens or
more than 128 nested containers return an error. Empty tables print `(empty)`.

## JsonHighlight

Colour valid JSON for a terminal without reformatting or decoding its values.

```roc
import data.JsonHighlight

JsonHighlight.render("{\"port\":8080,\"enabled\":true}", True)? # ANSI colours
JsonHighlight.render("{\"port\":8080}", False)? # plain JSON
```

Both modes validate the complete input as RFC 8259 first. Errors are
`InvalidJson(offset)`, `InvalidUtf8(offset)` or `TooDeep`, as with
`JsonValidator.check_version`. Syntax-valid escaped unpaired surrogates stay
literal, without requiring a decoded Unicode value tree.

Whitespace, Unicode, duplicate keys, key order and number spelling are kept.
Raw DEL and C1 terminal controls are written as JSON Unicode escapes instead
of executed. Existing string escapes stay literal. Disabling colour therefore
preserves the document's meaning, but isn't always byte-for-byte identical.
ANSI-coloured output is for display, not for feeding into a JSON parser.

`JsonHighlight.tokens(text)` returns source tokens with `kind` and `text`
fields. `SyntaxHighlight.render(tokens, colour)` provides the shared renderer
and a fixed basic ANSI palette for keys, strings, numbers and literals.
The same renderer is used by the TOML, XML and YAML highlighters below.
It escapes terminal controls while preserving tabs and line endings, and does
not clip lines or assume Unicode character widths.

Validation, indentation and highlighting are separate: use `JsonPrettifier`
explicitly if you also want to change the layout.

## TomlHighlight, XmlHighlight and YamlHighlight

These modules have the same `tokens(source)` and `render(source, colour)` API.
They also expose `tokens_version(source, version)` and
`render_version(source, version, colour)`. Defaults match the codecs:
TOML 1.0, XML 1.0 and YAML 1.2.

```roc
import data.TomlHighlight
import data.XmlHighlight
import data.YamlHighlight

TomlHighlight.render("[server]\nport = 8080 # local\n", True)?
XmlHighlight.render("<greeting lang='en'>Hello <b/> world</greeting>", True)?
YamlHighlight.render_version("enabled: yes\n", V1_1, True)?
```

Validation uses the existing codecs and their documented grammar subsets.
Errors, unsupported syntax, resource limits and version mismatches propagate
unchanged. This does not add full TOML/YAML support or XML DTD validation.

Tokens preserve the original source, including comments, quote styles,
indentation, XML mixed content, CDATA, declarations and entity references.
YAML scalar colours follow the selected version, so `yes` is a boolean in 1.1
and a string in 1.2. XML tags and attributes have distinct token categories.

All renderers escape raw DEL/C1 controls for terminal safety, even with colour
disabled. Those visible `\u00xx` escapes are display text, not a format-aware
re-encoding. In particular, they can change XML text or TOML/YAML literal
strings. Keep the original source or use a codec when machine-readable output
must preserve meaning. `tokens` retains the exact source without sanitisation
and must not be printed directly when the input is untrusted.

## TerminalColor

Apply the colour-mode policy before calling any highlighter:

```roc
import data.TerminalColor

colour = TerminalColor.enabled(Auto, {
    is_terminal: stdout_is_terminal,
    no_color: no_color_value,
    term: term_value,
})
```

`Always` forces colour and `Never` disables it. `Auto` requires a terminal
output stream, an empty/unset `NO_COLOR`, and `TERM` other than `dumb`.
Pass the environment variable values as strings, using `""` when unset.
Explicit modes override the environment. Detection must concern the stream
being written, not stdin or the presence of a controlling terminal.

This module is pure policy, not native terminal detection. The pinned
`basic-cli` 0.28.1 platform exposes no `is_terminal` operation. Its raw-mode
operation changes terminal state and is not a suitable detection probe.
Callers need a platform-provided terminal-status flag. Do not infer it from
`TERM`, since redirected output can have the same environment as a terminal.

## JsonPrettifier

Re-indents JSON with tabs or any number of spaces per level, without parsing or validating it, so any JSON works whatever its shape.

```roc
import data.JsonPrettifier

JsonPrettifier.reindent_str("{\"a\":[1,2],\"b\":{}}", Spaces(2))
# {
#   "a": [
#     1,
#     2
#   ],
#   "b": {}
# }
```

Pass `Tab` instead of `Spaces(n)` to indent with tabs.
`JsonPrettifier.reindent` does the same on `List(U8)`, handy for HTTP bodies.
Invalid JSON is not rejected: it's re-indented as best effort.

## JsonValidator

Checks that bytes are exactly one JSON value (RFC 8259), like Go's `json.Valid`.

```roc
import data.JsonValidator

JsonValidator.is_valid(Str.to_utf8("{\"a\": [1, 2]}")) # True
JsonValidator.check(Str.to_utf8("[1, 2,]"))            # Err(InvalidJson(6))
```

The error carries the offset of the 1st byte that doesn't fit. Nesting is capped at 10000 levels, like Go's `encoding/json`.
It agrees with all the `y_` and `n_` cases of [JSONTestSuite](https://github.com/nst/JSONTestSuite).
Pair it with `JsonPrettifier` when invalid input should be rejected rather than re-indented.

## Base64

Base64 from RFC 4648, standard alphabet with `=` padding.

```roc
import data.Base64

Base64.encode(Str.to_utf8("foobar")) # "Zm9vYmFy"
Base64.decode("Zm9vYmFy")            # Ok(bytes of "foobar")
Base64.decode("Zm9v!A==")            # Err(InvalidBase64(4))
```

Decoding is strict: the length is a multiple of 4, and `=` only pads the last group.
