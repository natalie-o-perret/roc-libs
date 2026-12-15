import ParameterValue
import Form

ParameterPath :: [].{
	encode : Str, Str, Bool, ParameterValue -> Try(Str, [InvalidStyle, DotSegment])
	encode = |name, style, explode, value| {
		if style == "matrix" {
			pairs = match value {
				Array(items) if explode => items.map(|item| (name, item))
				Object(fields) if explode => fields
				_ => return Ok(";${escape(name)}=${delimited(value, ",", False)}")
			}
			return Ok(Str.join_with(pairs.map(|(key, item)| ";${escape(key)}=${escape(item)}"), ""))
		}
		if style != "simple" and style != "label" {
			return Err(InvalidStyle)
		}
		prefix = if (style == "label") "." else ""
		separator = if (style == "label" and explode) "." else ","
		encoded = prefix.concat(delimited(value, separator, explode))
		if encoded == "." or encoded == ".." {
			return Err(DotSegment)
		}
		Ok(encoded)
	}
}

delimited = |value, separator, explode| {
	parts = match value {
		Scalar(text) => [escape(text)]
		Array(items) => items.map(escape)
		Object(fields) => fields.map(|(key, text)| if (explode) ["${escape(key)}=${escape(text)}"] else [escape(key), escape(text)]).join()
	}
	Str.join_with(parts, separator)
}

escape = |text| {
	encoded = Form.component(text).replace_each("+", "%20")
	[("%24", "$"), ("%26", "&"), ("%2B", "+"), ("%3A", ":"), ("%3D", "="), ("%40", "@")]
		.fold(encoded, |out, (from, to)| out.replace_each(from, to))
}

expect ParameterPath.encode("id", "simple", False, Scalar("a/b +é")) == Ok("a%2Fb%20+%C3%A9")
expect ParameterPath.encode("id", "label", True, Array(["a", "b"])) == Ok(".a.b")
expect ParameterPath.encode("id", "matrix", True, Array(["a/b", "c"])) == Ok(";id=a%2Fb;id=c")
expect ParameterPath.encode("id", "simple", True, Object([("x", "a/b"), ("y", "2")])) == Ok("x=a%2Fb,y=2")
expect ParameterPath.encode("id", "simple", False, Scalar("..")) == Err(DotSegment)
expect ParameterPath.encode("id", "label", False, Scalar(".")) == Err(DotSegment)
