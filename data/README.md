# data

Structured-data formatting for Roc.

## JsonPretty

Re-indents JSON with two spaces per level, without parsing or validating it, so any JSON works whatever its shape.

```roc
import data.JsonPretty

JsonPretty.reindent_str("{\"a\":[1,2],\"b\":{}}")
# {
#   "a": [
#     1,
#     2
#   ],
#   "b": {}
# }
```

`JsonPretty.reindent` does the same on `List(U8)`, handy for HTTP bodies.
Invalid JSON is not rejected: it's re-indented as best effort.
