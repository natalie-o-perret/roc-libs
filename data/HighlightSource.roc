## Byte ranges shared by source-preserving syntax lexers.
import SyntaxHighlight

HighlightSource :: [].{
	token : List(U8), U64, U64, SyntaxHighlight.Kind -> SyntaxHighlight.Token
	token = |bytes, start, end, kind| { kind, text: text(bytes, start, end) }
	text : List(U8), U64, U64 -> Str
	text = |bytes, start, end| Str.from_utf8_lossy(bytes.sublist({ start, len: end - start }))
	until : List(U8), U64, List(U8) -> U64
	until = |bytes, pos, delimiters| match bytes.get(pos) {
		Ok(byte) if !delimiters.contains(byte) => until(bytes, pos + 1, delimiters)
		_ => pos
	}
}
