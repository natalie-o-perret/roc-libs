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
