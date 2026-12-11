# api-docs

API documentation pages for OpenAPI specs, ported from go-libs' `api-docs`.

## ApiDocs

`ApiDocs.scalar_page` builds a full HTML page that shows a spec with [Scalar](https://scalar.com).
Serve it from any route, next to the spec itself.

```roc
import docs.ApiDocs

ApiDocs.scalar_page({ spec_url: "/openapi.json" })

ApiDocs.scalar_page({ spec_url: "/openapi.json", title: "Pets API", theme: Purple, layout: Classic, dark_mode: True })
```

Only `spec_url` is required. `title`, `theme`, `layout`, `dark_mode` and `js_url` have defaults.
Scalar loads from jsDelivr, pinned to 1.52.6 like go-libs. Point `js_url` at your own copy to serve it yourself.
The title and urls are escaped for HTML, and the config for `<script>`, so a value can't inject markup.
