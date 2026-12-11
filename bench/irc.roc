## Benchmarks for the irc package: `roc build bench/irc.roc --opt=speed`.
app [main!] {
	irc: "../protocols/irc/main.roc",
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
}

import pf.OsStr
import irc.Irc
import Measure

main! : List(OsStr) => Try({}, _)
main! = |os_args| {
	# a runtime value, so the compiler can't evaluate the work ahead of time
	count = 100_000 + os_args.len()
	lines = List.repeat("@time=2026-09-08T12:00:00.000Z;msgid=abc\\s123 :nick!user@host.example PRIVMSG #roc :hello there, how is it going?", count)
	parsed = lines.map(|line| Irc.parse(line)).keep_oks(|result| result)
	bytes = lines.map(Str.count_utf8_bytes).sum()
	Measure.time!("Irc.parse (100k lines)", bytes, 5, || lines.map(Irc.parse).keep_oks(|result| result).len())?
	Measure.time!("Irc.format (100k lines)", bytes, 5, || parsed.map(Irc.format).map(Str.count_utf8_bytes).sum())
}
