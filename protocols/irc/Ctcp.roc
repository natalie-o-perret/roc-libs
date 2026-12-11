## CTCP: a command and its args between two \x01 bytes, inside a PRIVMSG or NOTICE.
Ctcp :: [].{
	encode : Str, Str -> Str
	encode = |command, args| match args {
		"" => "\u(0001)${command}\u(0001)"
		_ => "\u(0001)${command} ${args}\u(0001)"
	}

	## The command is uppercased, like go-libs.
	decode : Str -> Try({ command : Str, args : Str }, [NotCtcp])
	decode = |text| match Str.to_utf8(text) {
		[0x01, .. as inner, 0x01] =>
			match Str.from_utf8_lossy(inner).split_first(" ") {
				Ok({ before, after }) => Ok({ command: before.with_ascii_uppercased(), args: after })
				Err(NotFound) => Ok({ command: Str.from_utf8_lossy(inner).with_ascii_uppercased(), args: "" })
			}
		_ => Err(NotCtcp)
	}
}

expect Ctcp.encode("VERSION", "") == "\u(0001)VERSION\u(0001)"
expect Ctcp.decode(Ctcp.encode("ACTION", "waves hello")) == Ok({ command: "ACTION", args: "waves hello" })
expect Ctcp.decode("\u(0001)version\u(0001)") == Ok({ command: "VERSION", args: "" })
expect [Ctcp.decode("hello"), Ctcp.decode("\u(0001)"), Ctcp.decode("\u(0001)PING 1")] == [Err(NotCtcp), Err(NotCtcp), Err(NotCtcp)]
