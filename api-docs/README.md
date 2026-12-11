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

`ApiDocs.swagger_page` does the same with [Swagger UI](https://swagger.io/tools/swagger-ui/).

```roc
ApiDocs.swagger_page({ spec_url: "/openapi.json", expansion: Full, try_it_out: True, color_scheme: Dark })
```

Only `spec_url` is required. `color_scheme` is `System` by default, which follows the browser, or `Light` / `Dark` to force one.
Swagger UI loads from jsDelivr, swagger-ui-dist 5.36.0. Point `dist_url` at a folder with your own copy of its files to serve it yourself.
