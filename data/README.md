# data

Structured-data formatting for Roc.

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
