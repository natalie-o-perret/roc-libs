app [main!] {
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
}

import pf.Cmd
import pf.Duration
import pf.Stdout

## util-linux script supplies a local PTY. No remote terminal or network is used.
main! = |_args| {
	command = "before=$(stty -g)\n./tui-demo\ncode=$?\n[ \"$(stty -g)\" = \"$before\" ] || exit 99\nprintf 'TTY_RESTORED\\n'\nexit \"$code\""
	child = Cmd.new("script").args(["-qec", command, "/dev/null"]).env("SHELL", "/bin/sh").stdin(Pipe).stdout(Pipe).stderr(Inherit).timeout(Duration.seconds(15)).output_limit(MaxBytes(65536)).spawn!()?
	result = exercise!(child)
	finished = match result {
		Ok(_) => match child.wait!() {
			Ok(output) => output.require_success().map_ok(|_| {})
			Err(err) => Err(err)
		}
		Err(_) => Ok({})
	}
	closed = child.close!()
	_ = result?
	_ = finished?
	_ = closed?
	Stdout.line!("TUI PTY passed: typing, split arrow sequence, insertion, submit, Ctrl-C and terminal restoration.")
}

exercise! : Cmd.Child => Try({}, _)
exercise! = |child| {
	_ = until!(child, "\u(001b)[12;3H\u(001b)[?25h", [])?
	_ = child.write_bytes!(Str.to_utf8("ac"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[2K> ac", [])?
	_ = child.write_bytes!([27], Duration.seconds(2))?
	_ = until!(child, "\u(001b)[12;5H\u(001b)[?25h", [])?
	_ = child.write_bytes!(Str.to_utf8("[D"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[12;4H\u(001b)[?25h", [])?
	_ = child.write_bytes!(Str.to_utf8("b\r"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[2;1H\u(001b)[2Kabc", [])?
	_ = child.write_bytes!([3], Duration.seconds(2))?
	output = until!(child, "TTY_RESTORED", [])?
	if (output.contains("\u(001b)[?25h\u(001b)[?1049l")) Ok({}) else Err(MissingScreenCleanup)
}

until! : Cmd.Child, Str, List(U8) => Try(Str, _)
until! = |child, marker, buffer| {
	text = Str.from_utf8_lossy(buffer)
	if (text.contains(marker)) Ok(text) else {
		_ = (if (buffer.len() < 65536) Ok({}) else Err(OutputLimit))?
		chunk = match child.read!(Duration.seconds(3))? {
			Stdout(bytes) => bytes
			Stderr(_) => {
				return Err(UnexpectedStderr)
			}
		}
		until!(child, marker, buffer.concat(chunk))
	}
}
