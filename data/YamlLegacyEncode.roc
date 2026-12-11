## YAML 1.1 resolves scientific notation only with a dot and signed exponent.
YamlLegacyEncode :: [].{
	number : Str -> Str
	number = |token| {
		parts = match token.split_first("e") {
			Ok(value) => Present((value.before, "e", value.after))
			Err(_) => match token.split_first("E") {
				Ok(value) => Present((value.before, "E", value.after))
				Err(_) => Absent
			}
		}
		match parts {
			Absent => token
			Present((coefficient, marker, exponent)) => {
				whole = if (coefficient.contains(".")) coefficient else coefficient.concat(".0")
				sign = if (exponent.starts_with("+") or exponent.starts_with("-")) "" else "+"
				"${whole}${marker}${sign}${exponent}"
			}
		}
	}
}

expect YamlLegacyEncode.number("1e2") == "1.0e+2"
expect YamlLegacyEncode.number("-1.20E-03") == "-1.20E-03"
