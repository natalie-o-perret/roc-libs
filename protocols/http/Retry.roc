## Policies take randomness as input so retry timing remains deterministic to test.
Retry :: [].{
	method : Str, Bool -> Bool
	method = |name, unsafe| unsafe or ["GET", "HEAD"].contains(name.with_ascii_uppercased())
	status : U16 -> Bool
	status = |code| [408, 429, 500, 502, 503, 504].contains(code)

	delay : List((Str, Str)), U64, U64, U64 -> U64
	delay = |headers, attempt, cap_ms, random| {
		retry_after = header(headers, "retry-after")
		seconds = match decimal(retry_after) {
			Ok(value) => Ok(value)
			Err(_) => decimal(header(headers, "x-retry-in"))
		}
		match seconds {
			Ok(value) => return value.times_saturated(1000).min(cap_ms)
			Err(_) => {}
		}
		base = List.repeat(0, attempt.min(6)).fold(1000, |value, _| (value * 2).min(30_000))
		(base // 2 + random % base).min(cap_ms)
	}
}

header = |headers, name| headers.find_first(|(key, _)| key.with_ascii_lowercased() == name).map_ok(|(_, value)| value).ok_or("")

decimal = |text| {
	if text == "" or !text.to_utf8().all(|b| b >= '0' and b <= '9') {
		return Err(BadDelay)
	}
	U64.from_str(text).map_err(|_| BadDelay)
}

expect Retry.method("get", False) and !Retry.method("POST", False) and Retry.method("POST", True)
expect [408, 429, 500, 502, 503, 504].all(Retry.status)
expect !Retry.status(501) and !Retry.status(404)
expect Retry.delay([("Retry-After", "999")], 0, 300_000, 0) == 300_000
expect Retry.delay([("Retry-After", "0")], 0, 300_000, 0) == 0
expect Retry.delay([("X-Retry-In", "2")], 0, 300_000, 0) == 2000
expect Retry.delay([], 1_000_000, 300_000, 0) == 15_000
