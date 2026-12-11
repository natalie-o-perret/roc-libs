## API documentation pages for OpenAPI specs.
import Scalar

ApiDocs :: [].{

	## `Default`, `Moon`, `Purple`, `BluePlanet`... or `NoTheme`.
	ScalarTheme : Scalar.Theme

	## `spec_url` is required. The rest has defaults: `title` ("API Reference"),
	## `theme`, `layout` (`Modern` or `Classic`), `dark_mode`, and `js_url`,
	## Scalar 1.52.6 from jsDelivr.
	ScalarOptions : Scalar.Options

	## A full HTML page showing the spec with Scalar. Serve it from any route.
	scalar_page : ScalarOptions -> Str
	scalar_page = Scalar.page
}

expect ApiDocs.scalar_page({ spec_url: "/openapi.json", title: "Pets" }).contains("<title>Pets</title>")
