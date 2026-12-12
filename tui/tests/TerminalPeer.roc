import pf.Cmd
import pf.Duration

TerminalPeer :: [].{
	until! : Cmd.Child, Str, List(U8) => Try(Str, _)
	until! = |child, marker, buffer| {
		text = Str.from_utf8_lossy(buffer)
		match (text.contains(marker), buffer.len() < 65536) {
			(True, _) => Ok(text)
			(False, False) => Err(OutputLimit)
			_ => {
				bytes = read_stdout!(child)?
				until!(child, marker, buffer.concat(bytes))
			}
		}
	}
}

read_stdout! : Cmd.Child => Try(List(U8), _)
read_stdout! = |child| match child.read!(Duration.seconds(3))? {
	Stdout(bytes) => Ok(bytes)
	Stderr(_) => Err(UnexpectedStderr)
}
