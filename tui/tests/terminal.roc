app [main!] {
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
}

import pf.Cmd
import pf.Duration
import pf.Stdout
import TerminalPeer
import Navigation

## util-linux script supplies a local PTY. No remote terminal or network is used.
main! = |_args| {
	command = "before=$(stty -g)\n./tui-demo\ncode=$?\n[ \"$(stty -g)\" = \"$before\" ] || exit 99\nprintf 'TTY_RESTORED\\n'\nexit \"$code\""
	child = Cmd.new("script")
		.args(["-qec", command, "/dev/null"])
		.env("SHELL", "/bin/sh")
		.stdin(Pipe)
		.stdout(Pipe)
		.stderr(Inherit)
		.timeout(Duration.seconds(15))
		.output_limit(MaxBytes(65536))
		.spawn!()?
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
	Stdout.line!("TUI PTY passed: solid tables, four arrow keys, double-click editing, right-click actions, mouse scrolling and terminal restoration.")
}

exercise! : Cmd.Child => Try({}, _)
exercise! = |child| {
	initial = until!(child, "\u(001b)[12;3H\u(001b)[?25h", [])?
	colours = ["\u(001b)[0;1;37;44m", "\u(001b)[0;38;5;208;49m", "\u(001b)[0;38;2;80;180;255;49m"]
	if !colours.all(|code| initial.contains(code)) {
		return Err(MissingColours)
	}
	top = "┌${Str.repeat("─", 6)}┬${Str.repeat("─", 51)}┐"
	bottom = "└${Str.repeat("─", 6)}┴${Str.repeat("─", 51)}┘"
	if !initial.contains(top) or !initial.contains(bottom) {
		return Err(MissingSolidTable)
	}
	mouse = initial.contains("\u(001b)[?1003h\u(001b)[?1006h")
	gradient = initial.contains("\u(001b)[0;38;2;80;180;255;49m \u(001b)[0m")
	if !mouse or !gradient {
		return Err(MissingMouseOrGradient)
	}
	_ = child.write_bytes!(Str.to_utf8("ac"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[2K\u(001b)[0;32;49m> ac\u(001b)[0m", [])?
	_ = child.write_bytes!([27], Duration.seconds(2))?
	_ = until!(child, "\u(001b)[12;5H\u(001b)[?25h", [])?
	_ = child.write_bytes!(Str.to_utf8("[D"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[12;4H\u(001b)[?25h", [])?
	_ = child.write_bytes!(Str.to_utf8("\u(001b)[C"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[12;5H\u(001b)[?25h", [])?
	_ = child.write_bytes!(Str.to_utf8("\u(001b)[D"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[12;4H\u(001b)[?25h", [])?
	_ = child.write_bytes!(Str.to_utf8("b\r"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[0;32;49mabc", [])?
	_ = child.write_bytes!(Str.to_utf8("\u(001b)[<0;4;6M"), Duration.seconds(2))?
	_ = until!(child, "selected: 1", [])?
	_ = child.write_bytes!(Str.to_utf8("\u(001b)[<35;8;4M"), Duration.seconds(2))?
	_ = until!(child, "mouse: 7,3", [])?
	_ = child.write_bytes!(Str.to_utf8("xy"), Duration.seconds(2))?
	_ = until!(child, "> xy", [])?
	_ = child.write_bytes!(Str.to_utf8("\u(001b)[<0;4;12M"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[12;4H\u(001b)[?25h", [])?
	_ = child.write_bytes!(Str.to_utf8("Z\r"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[0;32;49mxZy", [])?
	_ = child.write_bytes!(Str.to_utf8("one\rtwo\rthree\r"), Duration.seconds(2))?
	_ = until!(child, "Rows: 5/100", [])?
	_ = child.write_bytes!(Str.to_utf8("\u(001b)[<64;4;6M"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[0;32;49mabc", [])?
	_ = child.write_bytes!(Str.to_utf8("\u(001b)[<65;4;6M"), Duration.seconds(2))?
	_ = until!(child, "\u(001b)[0;32;49mxZy", [])?
	_ = Navigation.run!(child).map_err(|error| NavigationFailed(Str.inspect(error)))?
	_ = child.write_bytes!([3], Duration.seconds(2))?
	output = until!(child, "TTY_RESTORED", [])?
	if !output.contains("\u(001b)[?1003l\u(001b)[?1006l\u(001b)[0m\u(001b)[?25h\u(001b)[?1049l") {
		return Err(MissingScreenCleanup)
	}
	Ok({})
}

until! : Cmd.Child, Str, List(U8) => Try(Str, _)
until! = TerminalPeer.until!
