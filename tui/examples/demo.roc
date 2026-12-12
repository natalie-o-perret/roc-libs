app [main!] {
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
	tui: "../main.roc",
}

import pf.Stdin
import pf.Stdout
import pf.Tty
import tui.Tui
import Demo

main! = |_args| {
	_ = Tty.enable_raw_mode!()?
	result = run!()
	left = Stdout.write!(Tui.Mouse.disable.concat(Tui.Screen.leave))
	restored = Tty.disable_raw_mode!()
	_ = result?
	_ = left?
	restored
}

run! = || {
	_ = Stdout.write!(Tui.Screen.enter.concat(Tui.Mouse.enable))?
	loop!(Demo.empty, Tui.Keys.empty, First)
}

loop! : Demo.State, Tui.Keys.State, [First, After(Tui.Screen.Frame)] => Try({}, _)
loop! = |state, keys, previous| {
	next = Demo.frame(state)?
	_ = Stdout.write!(Tui.Screen.render(previous, next))?
	match Stdin.bytes!() {
		Err(EndOfInput) => Ok({})
		Err(Interrupted) => Ok({})
		Err(err) => Err(err)
		Ok(bytes) => {
			decoded = Tui.Keys.feed(keys, bytes)
			updated = decoded.keys.fold(state, Demo.update)
			if (updated.done) Ok({}) else loop!(updated, decoded.state, After(next))
		}
	}
}
