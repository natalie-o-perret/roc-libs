## YAML 1.1 lexical number and timestamp recognition.
YamlLegacyLex :: [].{
	radix : List(U8) -> (U8, List(U8))
	radix = |bytes| match bytes {
		['0', 'x', .. as rest] => (16, rest)
		['0', 'b', .. as rest] => (2, rest)
		['0', .. as rest] if !rest.is_empty() => (8, rest)
		_ => (10, bytes)
	}

	digit : U8, U8 -> Bool
	digit = |byte, base| (byte >= '0' and byte <= '9' and byte - '0' < base)
		or (base == 16 and ((byte >= 'a' and byte <= 'f') or (byte >= 'A' and byte <= 'F')))

	floating : Str -> Bool
	floating = |raw| {
		lower = Str.from_utf8_lossy(Str.to_utf8(raw).map(|byte| if (byte == 'E') 'e' else byte))
		coefficient = match lower.split_on("e") {
			[only] => only
			[before, exponent] => {
				exp_bytes = Str.to_utf8(exponent)
				signed = exp_bytes.get(0) == Ok('+') or exp_bytes.get(0) == Ok('-')
				if !signed or exp_bytes.len() < 2 or !exp_bytes.drop_first(1).all(|byte| digit(byte, 10)) {
					return False
				}
				before
			}
			_ => {
				return False
			}
		}
		match coefficient.split_on(".") {
			[whole, fraction] => {
				whole_ok = whole == "" or match Str.to_utf8(whole) {
					[first, .. as rest] => digit(first, 10) and rest.all(|byte| digit(byte, 10) or byte == '_')
					_ => False
				}
				whole_ok and Str.to_utf8(fraction).all(|byte| digit(byte, 10) or byte == '_')
			}
			_ => False
		}
	}

	timestamp : Str -> Bool
	timestamp = |raw| {
		bytes = Str.to_utf8(raw)
		date = bytes.len() >= 10
			and bytes.get(4) == Ok('-')
			and bytes.get(7) == Ok('-')
			and [0, 1, 2, 3, 5, 6, 8, 9].all(
				|index| match bytes.get(index) {
					Ok(byte) => digit(byte, 10)
					_ => False
				},
			)
		date and (
			bytes.len() == 10 or match bytes.get(10) {
				Ok('T') | Ok('t') | Ok(' ') | Ok('\t') => True
				_ => False
			}
		)
	}
}
