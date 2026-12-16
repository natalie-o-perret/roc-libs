import data.Base64

Text :: [].{
	encode : Str -> List(U8)
	encode = |body| wrap(Base64.encode(body.to_utf8()).to_utf8())
	decode : List((Str, Str)), List(U8) -> Try(Str, [InvalidHeader, UnsupportedContent, InvalidText])
	decode = |headers, body| {
		# shortcut: plain UTF-8/ASCII text only, add MIME parts and codecs before accepting richer content.
		media = field(headers, "content-type", "text/plain; charset=us-ascii")?.with_ascii_lowercased()
		parts = media.split_on(";").map(Str.trim)
		if parts.first() != Ok("text/plain") {
			return Err(UnsupportedContent)
		}
		parameters = parts.drop_first(1)
		if !parameters.all(|parameter| ["charset=utf-8", "charset=\"utf-8\"", "charset=us-ascii", "charset=\"us-ascii\""].contains(parameter)) or parameters.len() > 1 {
			return Err(UnsupportedContent)
		}
		utf8 = parameters.any(|parameter| parameter.contains("utf-8"))
		encoding = field(headers, "content-transfer-encoding", "7bit")?.trim().with_ascii_lowercased()
		bytes = match encoding {
			"base64" => {
				raw = Str.from_utf8(body).map_err(|_| InvalidText)?
				compact = raw.replace_each("\r", "").replace_each("\n", "").replace_each("\t", "").replace_each(" ", "")
				Base64.decode(compact).map_err(|_| InvalidText)?
			}
			"7bit" => {
				if body.any(|byte| byte > 127 or byte == 0) {
					return Err(InvalidText)
				}
				body
			}
			"8bit" => body
			_ => return Err(UnsupportedContent)
		}
		if !utf8 and bytes.any(|byte| byte > 127) {
			return Err(InvalidText)
		}
		Str.from_utf8(bytes).map_err(|_| InvalidText)
	}
}

field = |headers, key, fallback| match headers.keep_if(|(name, _)| name.with_ascii_lowercased() == key) {
	[] => Ok(fallback)
	[(_, value)] => Ok(value.trim())
	_ => Err(InvalidHeader)
}

wrap = |bytes| {
	var $remaining = bytes
	var $wrapped = []
	while !$remaining.is_empty() {
		$wrapped = $wrapped.concat($remaining.take_first(76)).concat(['\r', '\n'])
		$remaining = $remaining.drop_first(76)
	}
	$wrapped
}

expect Text.decode([("Content-Transfer-Encoding", "base64")], "SGVsbG8=\r\n".to_utf8()) == Ok("Hello")
expect Text.decode([], "hello\r\n".to_utf8()) == Ok("hello\r\n")
expect Text.decode([("Content-Type", "multipart/mixed")], []) == Err(UnsupportedContent)
expect Text.decode([("Content-Type", "text/plain; charset=iso-8859-1")], []) == Err(UnsupportedContent)
expect Text.decode([("Content-Transfer-Encoding", "base64"), ("content-transfer-encoding", "7bit")], []) == Err(InvalidHeader)
expect Text.decode([("Content-Transfer-Encoding", "base64")], "bad=".to_utf8()) == Err(InvalidText)
