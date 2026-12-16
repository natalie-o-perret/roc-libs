import DataValue
import JsonCodec

ExampleScalar :: [].{
	normalise : Str, DataValue -> Try(DataValue, [InvalidExample])
	normalise = |kind, value| match (kind, value) {
		("string", String(_)) | ("boolean", Boolean(_)) | ("null", Null) => Ok(value)
		("boolean", String(text)) => match text.trim() {
			"true" | "TRUE" | "True" | "t" | "T" | "1" => Ok(Boolean(True))
			"false" | "FALSE" | "False" | "f" | "F" | "0" => Ok(Boolean(False))
			_ => Err(InvalidExample)
		}
		("integer", String(text)) => I64.from_str(text.trim()).map_ok(|number| Number(number.to_str())).map_err(|_| InvalidExample)
		("integer", Number(text)) => integer(text)
		("number", Number(text)) | ("number", String(text)) => match JsonCodec.decode(text.trim()) {
			Ok(Number(number)) => Ok(Number(number))
			_ => Err(InvalidExample)
		}
		_ => Err(InvalidExample)
	}
}

integer = |text| {
	# Decimal parsing is exact and rejects excess precision rather than rounding.
	whole = Dec.from_str(text).map_ok(|number| number.to_str().drop_suffix(".0")).map_err(|_| InvalidExample)?
	I64.from_str(whole).map_ok(|number| Number(number.to_str())).map_err(|_| InvalidExample)
}

expect ExampleScalar.normalise("integer", Number("2.00e1")) == Ok(Number("20"))
expect ExampleScalar.normalise("integer", Number("9007199254740993")) == Ok(Number("9007199254740993"))
expect ExampleScalar.normalise("integer", Number("1.5")).is_err()
expect ExampleScalar.normalise("integer", Number("1.00000000000000000001")).is_err()
expect ExampleScalar.normalise("integer", Number("9223372036854775807")) == Ok(Number("9223372036854775807"))
expect ExampleScalar.normalise("integer", Number("-9223372036854775808")) == Ok(Number("-9223372036854775808"))
expect ExampleScalar.normalise("integer", Number("9223372036854775808")).is_err()
