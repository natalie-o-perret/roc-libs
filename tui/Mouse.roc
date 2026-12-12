## Opt-in xterm SGR mouse reporting, with zero-based cell coordinates.
import MouseReport

Mouse :: [].{
	Button : [Primary, Middle, Secondary, NoButton, WheelUp, WheelDown, WheelLeft, WheelRight, Other(U8)]
	Event : { x : U64, y : U64, button : Button, action : [Press, Release, Move], shift : Bool, alt : Bool, ctrl : Bool }
	enable : Str
	enable = "\u(001b)[?1003h\u(001b)[?1006h"
	disable : Str
	disable = "\u(001b)[?1003l\u(001b)[?1006l"

	## Payload after CSI '<', including the final M/m. Invalid reports become Unknown keys.
	read : List(U8) -> Try(Event, [InvalidMouse])
	read = |bytes| {
		report = MouseReport.read(bytes)?
		button = button_of(report.code)
		action = action_of(report.release, report.code, button)
		Ok({
			x: report.x,
			y: report.y,
			button,
			action,
			shift: report.code.bitwise_and(4) != 0,
			alt: report.code.bitwise_and(8) != 0,
			ctrl: report.code.bitwise_and(16) != 0,
		})
	}
}

action_of : Bool, U8, Mouse.Button -> [Press, Release, Move]
action_of = |release, code, button| match (release, code.bitwise_and(32), button) {
	(True, _, _) => Release
	(_, 32, _) => Move
	(_, _, NoButton) => Release
	_ => Press
}

button_of : U8 -> Mouse.Button
button_of = |code| match (code.bitwise_and(128), code.bitwise_and(64), code.bitwise_and(3)) {
	(128, _, _) => Other(code)
	(_, 64, 0) => WheelUp
	(_, 64, 1) => WheelDown
	(_, 64, 2) => WheelLeft
	(_, 64, _) => WheelRight
	(_, _, 0) => Primary
	(_, _, 1) => Middle
	(_, _, 2) => Secondary
	_ => NoButton
}

expect Mouse.read(Str.to_utf8("0;1;2M")) == Ok({ x: 0, y: 1, button: Primary, action: Press, shift: False, alt: False, ctrl: False })
expect Mouse.read(Str.to_utf8("28;60;12m")).map_ok(|event| (event.action, event.shift, event.alt, event.ctrl)) == Ok((Release, True, True, True))
expect Mouse.read(Str.to_utf8("35;4;5M")).map_ok(|event| (event.button, event.action)) == Ok((NoButton, Move))
expect Mouse.read(Str.to_utf8("64;1;1M")).map_ok(|event| event.button) == Ok(WheelUp)
expect Mouse.read(Str.to_utf8("65;1;1M")).map_ok(|event| event.button) == Ok(WheelDown)
expect ["0;0;1M", "256;1;1M", "0;65536;1M", "0;1M", "0;1;1X", "0;1_0;2M", "0;1;1;1M", "-1;1;1M", "0;0x1;1M"].all(|text| Mouse.read(Str.to_utf8(text)) == Err(InvalidMouse))
expect Mouse.read([48, 59, 255, 59, 49, 77]) == Err(InvalidMouse)
expect Mouse.read(Str.to_utf8("2;4;6M")).map_ok(|event| (event.button, event.action)) == Ok((Secondary, Press))
