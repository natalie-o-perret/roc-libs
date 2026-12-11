## FTP commands: `NAME arg`, the name uppercased.
Command :: [].{

	parse : Str -> Try({ name : Str, arg : Str }, [Empty])
	parse = |line| match line.drop_suffix("\n").drop_suffix("\r") {
		"" => Err(Empty)
		text =>
			match text.split_first(" ") {
				Ok({ before, after }) => Ok({ name: before.with_ascii_uppercased(), arg: after })
				Err(NotFound) => Ok({ name: text.with_ascii_uppercased(), arg: "" })
			}
	}

	## With the CRLF that ends every command.
	format : { name : Str, arg : Str } -> Str
	format = |{ name, arg }| match arg {
		"" => "${name}\r\n"
		_ => "${name} ${arg}\r\n"
	}
}

expect Command.parse("retr file name.txt\r\n") == Ok({ name: "RETR", arg: "file name.txt" })
expect [Command.parse("PASV\r\n"), Command.parse("\r\n")] == [Ok({ name: "PASV", arg: "" }), Err(Empty)]
expect [Command.format({ name: "USER", arg: "anonymous" }), Command.format({ name: "PASV", arg: "" })] == ["USER anonymous\r\n", "PASV\r\n"]
