app [main!] {
	irc: "../main.roc",
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
}

import BouncerApp
import Settings

main! = |args| match Settings.words(args)? {
	[listen_port, upstream_port, nick] => BouncerApp.run!(U16.from_str(listen_port) ? |_| InvalidPort, U16.from_str(upstream_port) ? |_| InvalidPort, nick, Settings.password!({})?)
	_ => Err(Usage("bouncer <listen-port> <upstream-port> <nick>"))
}
