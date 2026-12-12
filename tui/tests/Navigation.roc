import pf.Cmd
import pf.Duration
import TerminalPeer

## The parent fixture has submitted five rows and scrolled back to the latest four.
Navigation :: [].{
	run! : Cmd.Child => Try({}, _)
	run! = |child| {
		_ = child.write_bytes!(Str.to_utf8("\u(001b)[A"), Duration.seconds(2))?
		_ = TerminalPeer.until!(child, "selected: 5", [])?
		_ = child.write_bytes!(Str.to_utf8(Str.repeat("\u(001b)[A", 4)), Duration.seconds(2))?
		_ = TerminalPeer.until!(child, "selected: 1", [])?
		_ = child.write_bytes!(Str.to_utf8("\u(001b)[B"), Duration.seconds(2))?
		_ = TerminalPeer.until!(child, "selected: 2", [])?
		_ = child.write_bytes!(Str.to_utf8(Str.repeat("\u(001b)[B", 3)), Duration.seconds(2))?
		_ = TerminalPeer.until!(child, "selected: 5", [])?
		_ = child.write_bytes!(Str.to_utf8("\u(001b)[<0;4;6M\u(001b)[<0;4;6m\u(001b)[<0;4;6M"), Duration.seconds(2))?
		_ = TerminalPeer.until!(child, "> xZy", [])?
		_ = child.write_bytes!(Str.to_utf8("\u(001b)[<2;4;7M"), Duration.seconds(2))?
		_ = TerminalPeer.until!(child, "Enter activates", [])?
		_ = child.write_bytes!(Str.to_utf8("\u(001b)[C\r"), Duration.seconds(2))?
		_ = TerminalPeer.until!(child, "selected: 3", [])?
		_ = child.write_bytes!(Str.to_utf8("\u(001b)[<2;4;7M"), Duration.seconds(2))?
		_ = TerminalPeer.until!(child, "Enter activates", [])?
		_ = child.write_bytes!(Str.to_utf8("\u(001b)[<0;2;11M"), Duration.seconds(2))?
		_ = TerminalPeer.until!(child, "> one", [])?
		_ = child.write_bytes!(Str.to_utf8("\t"), Duration.seconds(2))?
		_ = TerminalPeer.until!(child, "Enter activates", [])?
		_ = child.write_bytes!(Str.to_utf8("\u(001b)[B\r"), Duration.seconds(2))?
		_ = TerminalPeer.until!(child, "selected: 3", [])?
		Ok({})
	}
}
