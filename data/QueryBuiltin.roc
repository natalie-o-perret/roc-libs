import DataValue
import JsonCodec

QueryBuiltin :: [].{
	run : Str, DataValue -> Try(DataValue, [QueryTypeError])
	run = |name, value| match (name, value) {
		("type", _) => Ok(String(kind(value)))
		("not", _) => Ok(Boolean(!truthy(value)))
		("length", Array(items)) => Ok(Number(items.len().to_str()))
		("length", Object(fields)) => Ok(Number(fields.len().to_str()))
		("length", String(text)) => Ok(Number(text.to_utf8().keep_if(|b| b < 128 or b >= 192).len().to_str()))
		("length", Null) => Ok(Number("0"))
		("keys", Object(fields)) => Ok(Array(DataValue.entries(fields).map(|(key, _)| String(key))))
		("keys", Array(items)) => Ok(Array(items.map_with_index(|_, index| Number(index.to_str()))))
		("first", Array(items)) => Ok(items.first().ok_or(Null))
		("last", Array(items)) => Ok(items.last().ok_or(Null))
		("reverse", Array(items)) => Ok(Array(items.fold([], |out, item| out.prepend(item))))
		("tostring", String(_)) => Ok(value)
		("tostring", _) => JsonCodec.encode(value).map_ok(|text| String(text)).map_err(|_| QueryTypeError)
		("tonumber", Number(_)) => Ok(value)
		("tonumber", String(text)) => match JsonCodec.decode(text) {
			Ok(Number(number)) => Ok(Number(number))
			_ => Err(QueryTypeError)
		}
		_ => Err(QueryTypeError)
	}
	truthy : DataValue -> Bool
	truthy = |value| value != Null and value != Boolean(False)
}

kind = |value| match value {
	Null => "null"
	Boolean(_) => "boolean"
	Number(_) => "number"
	String(_) => "string"
	Array(_) => "array"
	Object(_) => "object"
}
