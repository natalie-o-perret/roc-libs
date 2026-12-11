## Small text helpers shared by the IRC modules.
Text :: [].{

	## Drop any trailing CR and LF, but keep other trailing spaces.
	strip_crlf : Str -> Str
	strip_crlf = |text|
		if (text.ends_with("\r"))
			strip_crlf(text.drop_suffix("\r"))
		else if (text.ends_with("\n"))
			strip_crlf(text.drop_suffix("\n"))
		else
			text

	## Drop leading spaces only, as IRC separates words with spaces.
	trim_spaces : Str -> Str
	trim_spaces = |text| if (text.starts_with(" ")) trim_spaces(text.drop_prefix(" ")) else text
}

expect Text.strip_crlf("PING x \r\n") == "PING x "
expect Text.strip_crlf("\n\r") == ""
expect Text.trim_spaces("   a b") == "a b"
expect Text.trim_spaces("\ta") == "\ta"
