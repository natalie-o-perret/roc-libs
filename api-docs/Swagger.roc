## A Swagger UI page for an OpenAPI spec.
import Escape

Swagger :: [].{

	## `List` opens the tag groups, `Full` every operation, `Collapsed` nothing.
	Expansion : [List, Full, Collapsed]

	## Only `spec_url` is required: `Swagger.page({ spec_url: "/openapi.json" })`.
	## `dist_url` is where `swagger-ui-bundle.js`, the preset and the css live.
	Options := {
		spec_url : Str,
		title : Str ?? "API Reference",
		color_scheme : [System, Light, Dark] ?? System,
		expansion : Expansion ?? List,
		deep_linking : Bool ?? True,
		try_it_out : Bool ?? False,
		dist_url : Str ?? "https://cdn.jsdelivr.net/npm/swagger-ui-dist@5.36.0",
	}

	page : Options -> Str
	page = |options| {
		dist = Escape.html(options.dist_url.drop_suffix("/"))
		config = Str.join_with(
			[
				"\"url\": ${Escape.json_string(options.spec_url)}",
				"\"dom_id\": \"#swagger-ui\"",
				"\"deepLinking\": ${Escape.json_bool(options.deep_linking)}",
				"\"docExpansion\": ${Escape.json_string(expansion_name(options.expansion))}",
				"\"tryItOutEnabled\": ${Escape.json_bool(options.try_it_out)}",
				"\"presets\": [SwaggerUIBundle.presets.apis, SwaggerUIStandalonePreset]",
				"\"plugins\": [SwaggerUIBundle.plugins.DownloadUrl]",
				"\"layout\": \"StandaloneLayout\"",
			],
			", ",
		)
		Str.join_with(
			[
				"<!DOCTYPE html>",
				html_tag(options.color_scheme),
				"<head>",
				"  <title>${Escape.html(options.title)}</title>",
				"  <meta charset=\"utf-8\"/>",
				"  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"/>",
				"  <link rel=\"stylesheet\" href=\"${dist}/swagger-ui.css\"/>",
				"  <style>body { margin: 0; } .swagger-ui .topbar { display: none; }</style>",
				"</head>",
				"<body>",
				"<div id=\"swagger-ui\"></div>",
				"<script src=\"${dist}/swagger-ui-bundle.js\"></script>",
				"<script src=\"${dist}/swagger-ui-standalone-preset.js\"></script>",
				"<script>window.onload = () => { ${keep_light(options.color_scheme)}window.ui = SwaggerUIBundle({ ${config} }); };</script>",
				"</body>",
				"</html>",
				"",
			],
			"\n",
		)
	}
}

## Swagger UI turns dark by adding `dark-mode` to <html> when the system
## prefers it. `Dark` sets the class up front, `Light` keeps removing it,
## only when it's there, as removing rewrites the attribute and would loop.
html_tag : [System, Light, Dark] -> Str
html_tag = |scheme| match scheme {
	Dark => "<html class=\"dark-mode\">"
	_ => "<html>"
}

keep_light : [System, Light, Dark] -> Str
keep_light = |scheme| match scheme {
	Light => "const root = document.documentElement; new MutationObserver(() => root.classList.contains('dark-mode') && root.classList.remove('dark-mode')).observe(root, { attributes: true }); "
	_ => ""
}

expansion_name : Swagger.Expansion -> Str
expansion_name = |expansion| match expansion {
	List => "list"
	Full => "full"
	Collapsed => "none"
}

expect Swagger.page({ spec_url: "/openapi.json" }).contains("{ \"url\": \"/openapi.json\", \"dom_id\": \"#swagger-ui\", \"deepLinking\": true, \"docExpansion\": \"list\", \"tryItOutEnabled\": false")
expect Swagger.page({ spec_url: "/x", expansion: Collapsed, try_it_out: True }).contains("\"docExpansion\": \"none\", \"tryItOutEnabled\": true")
expect Swagger.page({ spec_url: "/x", dist_url: "/static/" }).contains("<script src=\"/static/swagger-ui-bundle.js\"></script>")
expect Swagger.page({ spec_url: "/x", color_scheme: Dark }).contains("<html class=\"dark-mode\">")
expect Swagger.page({ spec_url: "/x", color_scheme: Light }).contains("MutationObserver")
expect Swagger.page({ spec_url: "/x" }).contains("MutationObserver").not()
expect Swagger.page({ spec_url: "</script><script>alert(1)//" }).contains("</script><script>alert").not()
