import pf.Duration
import pf.Tcp

SocketPeer :: [].{
	pair! : {} => Try({ peer : Tcp.Connection, application : Tcp.Connection }, _)
	pair! = |_| {
		listener = Tcp.listen!("127.0.0.1", 0, Duration.seconds(2))?
		port = listener.local_port!()?
		application = Tcp.connect!("127.0.0.1", port, { connect_timeout: Duration.seconds(2), io_timeout: Duration.seconds(2) })?.with_line_limit(4608)
		peer = listener.accept!({ accept_timeout: After(Duration.seconds(2)), io_timeout: Duration.seconds(2) })?.with_line_limit(4608)
		_ = listener.close!()?
		Ok({ peer, application })
	}

	write! : Tcp.Connection, List(Str) => Try({}, _)
	write! = |connection, lines| match lines {
		[] => Ok({})
		[line, .. as rest] => {
			_ = connection.write_utf8!("${line}\r\n")?
			write!(connection, rest)
		}
	}

	expect! : Tcp.Connection, List(Str) => Try({}, _)
	expect! = |connection, lines| match lines {
		[] => Ok({})
		[line, .. as rest] => {
			actual = connection.read_line!()?
			_ = check(actual == line, "wire reply")?
			expect!(connection, rest)
		}
	}

	check : Bool, Str -> Try({}, [Mismatch(Str)])
	check = |condition, label| if (condition) Ok({}) else Err(Mismatch(label))
}
