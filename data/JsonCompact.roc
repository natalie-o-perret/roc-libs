## Validating compaction keeps key order, duplicate keys and number tokens.
import JsonValidator

JsonCompact :: [].{
	read : Str -> Try(Str, [InvalidJson(U64)])
	read = |text| {
		bytes = Str.to_utf8(text)
		_ = JsonValidator.check(bytes)?
		final = bytes.fold({ quoted: False, escaped: False, out: List.reserve([], bytes.len()) }, step)
		Ok(Str.from_utf8_lossy(final.out))
	}
}

State : { quoted : Bool, escaped : Bool, out : List(U8) }

step : State, U8 -> State
step = |state, byte| match (state.quoted, state.escaped, byte) {
	(True, True, _) => { quoted: True, escaped: False, out: state.out.append(byte) }
	(True, False, '\\') => { quoted: True, escaped: True, out: state.out.append(byte) }
	(_, False, '"') => { quoted: state.quoted.not(), escaped: False, out: state.out.append(byte) }
	(False, _, ' ') | (False, _, '\n') | (False, _, '\r') | (False, _, '\t') => state
	_ => { ..state, out: state.out.append(byte) }
}
