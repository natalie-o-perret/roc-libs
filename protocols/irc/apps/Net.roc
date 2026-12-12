import pf.Duration
import pf.Tcp

Net :: [].{
	read! : Tcp.Connection => Try([Line(Str), Idle, Ended], _)
	read! = |connection| match connection.with_timeout(Duration.millis(5)).read_line!() {
		Ok(line) => Ok(Line(line))
		Err(TcpErr(TimedOut)) => Ok(Idle)
		Err(EndOfInput) => Ok(Ended)
		Err(err) => Err(err)
	}
	write! : Tcp.Connection, List(Str) => Try({}, _)
	write! = |connection, lines| match lines {
		[] => Ok({})
		[line, .. as rest] => {
			_ = connection.write_utf8!("${line}\r\n")?
			write!(connection, rest)
		}
	}
}
