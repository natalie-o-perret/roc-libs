## Only called after TOML validation, so bare value tokens are known scalars.
import HighlightSource
import SyntaxHighlight
import TomlStrings
import TomlLex

TomlHighlightLex :: [].{
	read : List(U8), TomlStrings.Version -> Try(List(SyntaxHighlight.Token), TomlStrings.Err)
	read = |bytes, version| scan(bytes, 0, { key: True, header: False, stack: [] }, version, [])
}

State : { key : Bool, header : Bool, stack : List([Array, Inline]) }

scan : List(U8), U64, State, TomlStrings.Version, List(SyntaxHighlight.Token) -> Try(List(SyntaxHighlight.Token), TomlStrings.Err)
scan = |bytes, pos, state, version, out| match bytes.get(pos) {
	Err(_) => Ok(out)
	Ok(byte) => {
		(kind, next, updated) = step(bytes, pos, byte, state, version)?
		scan(bytes, next, updated, version, out.append(HighlightSource.token(bytes, pos, next, kind)))
	}
}

step : List(U8), U64, U8, State, TomlStrings.Version -> Try((SyntaxHighlight.Kind, U64, State), TomlStrings.Err)
step = |bytes, pos, byte, state, version| match byte {
	'#' => Ok((Comment, HighlightSource.until(bytes, pos, ['\r', '\n']), state))
	' ' | '\t' => Ok((Plain, TomlLex.horizontal(bytes, pos), state))
	'\r' | '\n' => Ok((Plain, pos + 1, { ..state, key: if (state.stack.is_empty()) True else state.key }))
	'"' | '\'' => {
		(_, next) = TomlStrings.read(bytes, pos, version)?
		Ok((if (state.key) Key else String, next, state))
	}
	'=' => Ok((Punctuation, pos + 1, { ..state, key: False }))
	'[' if state.key and state.stack.is_empty() => Ok((Punctuation, pos + 1, { ..state, header: True }))
	'[' => Ok((Punctuation, pos + 1, { ..state, stack: state.stack.prepend(Array) }))
	']' if state.header => Ok((Punctuation, pos + 1, { ..state, header: False }))
	']' | '}' => Ok((Punctuation, pos + 1, { ..state, key: False, stack: state.stack.drop_first(1) }))
	'{' => Ok((Punctuation, pos + 1, { ..state, key: True, stack: state.stack.prepend(Inline) }))
	',' => Ok((Punctuation, pos + 1, { ..state, key: state.stack.first() == Ok(Inline) }))
	'.' if state.key => Ok((Punctuation, pos + 1, state))
	_ => {
		stops = if (state.key) [' ', '\t', '\r', '\n', '.', '=', ']'] else [' ', '\t', '\r', '\n', ',', ']', '}', '#']
		next = HighlightSource.until(bytes, pos, stops)
		text = HighlightSource.text(bytes, pos, next)
		kind = if (state.key) Key else if (text == "true" or text == "false") Boolean else Number
		Ok((kind, next, state))
	}
}
