## Preserve raw line endings, comments and multi-word plain YAML scalars.
import YamlLex

YamlHighlightText :: [].{
	line_start : List(U8), U64, YamlLex.Version -> Bool
	line_start = |bytes, pos, version| {
		if pos == 0 or bytes.get(pos - 1) == Ok('\n') or bytes.get(pos - 1) == Ok('\r') {
			return True
		}
		if pos == 3 and bytes.take_first(3) == [0xEF, 0xBB, 0xBF] {
			return True
		}
		if version == V1_1 and pos >= 2 and line_break(bytes, pos - 2, version) == 2 {
			return True
		}
		version == V1_1 and pos >= 3 and line_break(bytes, pos - 3, version) == 3
	}
	line_break : List(U8), U64, YamlLex.Version -> U64
	line_break = |bytes, pos, version| match bytes.drop_first(pos) {
		['\r', '\n', ..] => 2
		['\r', ..] | ['\n', ..] => 1
		[0xC2, 0x85, ..] if version == V1_1 => 2
		[0xE2, 0x80, byte, ..] if version == V1_1 and (byte == 0xA8 or byte == 0xA9) => 3
		_ => 0
	}
	line_end : List(U8), U64, YamlLex.Version -> U64
	line_end = |bytes, pos, version| {
		if pos == bytes.len() or line_break(bytes, pos, version) > 0 {
			return pos
		}
		line_end(bytes, pos + 1, version)
	}
	space : List(U8), U64, YamlLex.Version -> U64
	space = |bytes, pos, version| {
		after = YamlLex.space(bytes, pos)
		width = line_break(bytes, after, version)
		if (width > 0) space(bytes, after + width, version) else after
	}
	comment : List(U8), U64 -> Bool
	comment = |bytes, pos| bytes.get(pos) == Ok('#') and (pos == 0 or bytes.get(pos - 1) == Ok(' ') or bytes.get(pos - 1) == Ok('\t'))
	colon : List(U8), U64, Bool -> Bool
	colon = |bytes, pos, flow| bytes.get(pos) == Ok(':') and match bytes.get(pos + 1) {
		Err(_) | Ok(' ') | Ok('\t') | Ok('\r') | Ok('\n') => True
		Ok('[') | Ok('{') | Ok('}') | Ok(',') => flow
		_ => False
	}
	plain_end : List(U8), U64, Bool, Bool, YamlLex.Version -> U64
	plain_end = |bytes, pos, flow, key, version| {
		if pos == bytes.len() or line_break(bytes, pos, version) > 0 or comment(bytes, pos) {
			return pos
		}
		if flow and [Ok(','), Ok(']'), Ok('}')].contains(bytes.get(pos)) {
			return pos
		}
		if (!flow or key) and (colon(bytes, pos, flow) or (bytes.get(pos) == Ok(':') and line_break(bytes, pos + 1, version) > 0)) {
			return pos
		}
		plain_end(bytes, pos + 1, flow, key, version)
	}
	trim_end : List(U8), U64, U64 -> U64
	trim_end = |bytes, start, end| {
		if end > start and (bytes.get(end - 1) == Ok(' ') or bytes.get(end - 1) == Ok('\t')) {
			return trim_end(bytes, start, end - 1)
		}
		end
	}
}
