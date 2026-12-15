## OpenAPI parameter styles. Callers validate types, HTTP fields and URL origins.
import ParameterValue
import ParameterPath
import Form

Parameters :: [].{
	Value : ParameterValue
	path : Str, Str, Bool, Value -> Try(Str, [InvalidStyle, DotSegment])
	path = ParameterPath.encode
	query : Str, Str, Bool, Value -> Try(List((Str, Str)), [InvalidStyle])
	query = |name, style, explode, value| match value {
		Scalar(text) if style == "form" => Ok([(name, text)])
		Array(items) => match style {
			"spaceDelimited" => Ok([(name, Str.join_with(items, " "))])
			"pipeDelimited" => Ok([(name, Str.join_with(items, "|"))])
			"deepObject" if explode => Ok(items.map(|item| ("${name}[]", item)))
			"deepObject" => Ok([(name, Str.join_with(items, ","))])
			"form" if explode => Ok(items.map(|item| (name, item)))
			"form" => Ok([(name, Str.join_with(items, ","))])
			_ => Err(InvalidStyle)
		}
		Object(fields) => match style {
			"deepObject" => Ok(fields.map(|(key, text)| ("${name}[${key}]", text)))
			"form" if explode => Ok(fields)
			"form" => Ok([(name, flatten(fields))])
			_ => Err(InvalidStyle)
		}
		_ => Err(InvalidStyle)
	}
	header : Bool, Value -> Str
	header = |explode, value| match value {
		Scalar(text) => text
		Array(items) => Str.join_with(items, ",")
		Object(fields) if explode => Str.join_with(fields.map(|(key, text)| "${key}=${text}"), ",")
		Object(fields) => flatten(fields)
	}
	cookies : Str, Bool, Value -> List(Str)
	cookies = |name, explode, value| {
		pairs = match value {
			Scalar(text) => [(name, text)]
			Array(items) if explode => items.map(|text| (name, text))
			Object(fields) if explode => fields
			_ => [(name, header(False, value))]
		}
		pairs.map(|(key, text)| "${Form.component(key)}=${Form.component(text)}")
	}
	array : List(Str) -> List(Str)
	array = |values| match values {
		[one] => {
			parts = split(one.to_utf8(), [], [], False)
			if (parts.len() > 1) parts else values
		}
		_ => values
	}
}

flatten = |fields| Str.join_with(fields.map(|(key, text)| [key, text]).join(), ",")

split : List(U8), List(U8), List(Str), Bool -> List(Str)
split = |bytes, current, out, escaped| match bytes {
	[] => out.append(Str.from_utf8_lossy(if (escaped) current.append('\\') else current).trim())
	[byte, .. as rest] if escaped => split(rest, current.append(byte), out, False)
	['\\', .. as rest] => split(rest, current, out, True)
	[',', .. as rest] => split(rest, [], out.append(Str.from_utf8_lossy(current).trim()), False)
	[byte, .. as rest] => split(rest, current.append(byte), out, False)
}

expect Parameters.query("tag", "form", True, Array(["a b", "c"])) == Ok([("tag", "a b"), ("tag", "c")])
expect Parameters.query("q", "deepObject", False, Object([("a", "1")])) == Ok([("q[a]", "1")])
expect Parameters.query("tag", "pipeDelimited", False, Array(["a", "b"])) == Ok([("tag", "a|b")])
expect Parameters.header(True, Object([("a", "1"), ("b", "2")])) == "a=1,b=2"
expect Parameters.cookies("tag", True, Array(["a b", "c"])) == ["tag=a+b", "tag=c"]
expect Parameters.array(["a\\,b, c"]) == ["a,b", "c"]
expect Parameters.array(["a,b", "c"]) == ["a,b", "c"]
expect Parameters.array(["a\\b"]) == ["a\\b"]
expect Parameters.query("x", "broken", False, Scalar("x")) == Err(InvalidStyle)
