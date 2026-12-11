## A Scalar API reference page for an OpenAPI spec.
import Escape

Scalar :: [].{
	Theme : [Default, Alternate, Moon, Purple, Solarized, BluePlanet, DeepSpace, Saturn, Kepler, Mars, NoTheme]

	## Only `spec_url` is required: `Scalar.page({ spec_url: "/openapi.json" })`.
	Options := {
		spec_url : Str,
		title : Str ?? "API Reference",
		theme : Theme ?? Default,
		layout : [Modern, Classic] ?? Modern,
		dark_mode : Bool ?? False,
		js_url : Str ?? "https://cdn.jsdelivr.net/npm/@scalar/api-reference@1.52.6/dist/browser/standalone.js",
	}

	page : Options -> Str
	page = |options| {
		(background, text) = match options.dark_mode {
			True => ("#09090c", "#f3f3f4")
			False => ("#ffffff", "#09090c")
		}
		config = Str.join_with(
			[
				"\"url\": ${Escape.json_string(options.spec_url)}",
				"\"theme\": ${Escape.json_string(theme_name(options.theme))}",
				"\"layout\": ${Escape.json_string(layout_name(options.layout))}",
				"\"darkMode\": ${Escape.json_bool(options.dark_mode)}",
			],
			", ",
		)
		Str.join_with(
			[
				"<!DOCTYPE html>",
				"<html>",
				"<head>",
				"  <title>${Escape.html(options.title)}</title>",
				"  <meta charset=\"utf-8\"/>",
				"  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"/>",
				"  <style>body { margin: 0; background: ${background}; color: ${text}; }</style>",
				"</head>",
				"<body>",
				"<div id=\"scalar-mount\"></div>",
				"<script src=\"${Escape.html(options.js_url)}\"></script>",
				"<script>",
				"  window.Scalar.createApiReference(document.getElementById('scalar-mount'), { ${config} });",
				"</script>",
				"</body>",
				"</html>",
				"",
			],
			"\n",
		)
	}
}

theme_name : Scalar.Theme -> Str
theme_name = |theme| match theme {
	Default => "default"
	Alternate => "alternate"
	Moon => "moon"
	Purple => "purple"
	Solarized => "solarized"
	BluePlanet => "bluePlanet"
	DeepSpace => "deepSpace"
	Saturn => "saturn"
	Kepler => "kepler"
	Mars => "mars"
	NoTheme => "none"
}

layout_name : [Modern, Classic] -> Str
layout_name = |layout| match layout {
	Modern => "modern"
	Classic => "classic"
}

expect Scalar.page({ spec_url: "/openapi.json" }).contains("{ \"url\": \"/openapi.json\", \"theme\": \"default\", \"layout\": \"modern\", \"darkMode\": false }")
expect Scalar.page({ spec_url: "/x", title: "Pets <API>" }).contains("<title>Pets &lt;API&gt;</title>")
expect Scalar.page({ spec_url: "/x", theme: BluePlanet, layout: Classic, dark_mode: True }).contains("\"theme\": \"bluePlanet\", \"layout\": \"classic\", \"darkMode\": true")
expect Scalar.page({ spec_url: "/x", dark_mode: True }).contains("background: #09090c")
expect Scalar.page({ spec_url: "</script><script>alert(1)//" }).contains("</script><script>alert").not()
expect Scalar.page({ spec_url: "/x", js_url: "/scalar.js" }).contains("<script src=\"/scalar.js\"></script>")
