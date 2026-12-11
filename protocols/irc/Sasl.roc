## SASL over IRC (IRCv3): PLAIN and EXTERNAL payloads, and the base64
## AUTHENTICATE chunks both ways.
import data.Base64

Sasl :: [].{

	## `authzid\0username\0password`. Leave `authzid` empty to act as yourself.
	plain : Str, Str, Str -> List(U8)
	plain = |authzid, username, password| Str.to_utf8("${authzid}\u(0000)${username}\u(0000)${password}")

	## EXTERNAL sends just the authzid, the TLS client certificate does the rest.
	external : Str -> List(U8)
	external = |authzid| Str.to_utf8(authzid)

	## The params of the AUTHENTICATE lines to send: base64 in 400-character
	## chunks, `+` after a last chunk of exactly 400, and `+` alone when empty.
	params : List(U8) -> List(Str)
	params = |payload| {
		chunks = Str.to_utf8(Base64.encode(payload)).chunks_of(400).map(Str.from_utf8_lossy)
		match chunks.last() {
			Ok(last) if last.count_utf8_bytes() == 400 => chunks.append("+")
			Ok(_) => chunks
			Err(ListWasEmpty) => ["+"]
		}
	}

	## Add a server AUTHENTICATE param to what came before. A chunk of 400
	## means more is coming, anything shorter ends the challenge.
	read : Str, Str -> [More(Str), Done(List(U8)), Abort]
	read = |buffer, param| {
		size = param.count_utf8_bytes()
		joined = if (param == "+") buffer else buffer.concat(param)
		match (size > 400, size == 400, joined) {
			(True, _, _) => Abort
			(False, True, _) => More(joined)
			(False, False, "") => Done([])
			(False, False, _) => Base64.decode(joined).map_ok(|bytes| Done(bytes)).ok_or(Abort)
		}
	}
}

expect Sasl.plain("", "jilles", "sesame") == Str.to_utf8("\u(0000)jilles\u(0000)sesame")
expect Sasl.params(Sasl.plain("", "jilles", "sesame")) == ["AGppbGxlcwBzZXNhbWU="]
expect Sasl.params([]) == ["+"]
expect Sasl.params(List.repeat(1, 300)).map(Str.count_utf8_bytes) == [400, 1]
expect Sasl.params(List.repeat(1, 301)).map(Str.count_utf8_bytes) == [400, 4]

chunk = Str.repeat("A", 400)

expect [Sasl.read("", "+"), Sasl.read("", "Zm9v")] == [Done([]), Done(Str.to_utf8("foo"))]
expect Sasl.read("", chunk) == More(chunk)
expect Sasl.read(chunk, "+") == Done(List.repeat(0, 300))
expect [Sasl.read("", chunk.concat("A")), Sasl.read("", "!!!!")] == [Abort, Abort]
