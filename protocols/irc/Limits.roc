## Line length limits from the IRCv3 message-tags spec.
import Text

Limits :: [].{

	## Whether a received line is over the limits: 4094 bytes of tag data,
	## and 510 bytes for the rest, without CR/LF.
	input_too_long : Str -> Bool
	input_too_long = |raw| {
		line = Text.strip_crlf(raw)
		if (line.starts_with("@"))
			match line.split_first(" ") {
				Ok({ before, after }) => before.count_utf8_bytes() - 1 > 4094 or after.count_utf8_bytes() > 510
				Err(NotFound) => line.count_utf8_bytes() - 1 > 4094
			}
		else
			line.count_utf8_bytes() > 510
	}
}

expect Limits.input_too_long("@${Str.repeat("a", 4094)} PING x").not()
expect Limits.input_too_long("@${Str.repeat("a", 4095)} PING x")
expect Limits.input_too_long(Str.repeat("a", 511))
expect Limits.input_too_long("${Str.repeat("a", 510)}\r\n").not()
