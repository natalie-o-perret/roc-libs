## API documentation pages for OpenAPI specs.
import Scalar
import Swagger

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

	## `List` opens the tag groups, `Full` every operation, `Collapsed` nothing.
	SwaggerExpansion : Swagger.Expansion

	## `spec_url` is required. The rest has defaults: `title`, `color_scheme`
	## (`System`, `Light` or `Dark`),
	## `expansion` (`List`), `deep_linking` (on), `try_it_out` (off), and
	## `dist_url`, swagger-ui-dist 5.36.0 from jsDelivr.
	SwaggerOptions : Swagger.Options

	## A full HTML page showing the spec with Swagger UI.
	swagger_page : SwaggerOptions -> Str
	swagger_page = Swagger.page
}

expect ApiDocs.scalar_page({ spec_url: "/openapi.json", title: "Pets" }).contains("<title>Pets</title>")
expect ApiDocs.swagger_page({ spec_url: "/openapi.json", title: "Pets" }).contains("<title>Pets</title>")
