## Opt-in xterm SGR mouse reporting, with zero-based cell coordinates.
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
		last = bytes.last() ? |_| InvalidMouse
		_ = (if (last == 'M' or last == 'm') Ok({}) else Err(InvalidMouse))?
		match Str.from_utf8_lossy(bytes.drop_last(1)).split_on(";") {
			[raw, column, row] => {
				code = number(raw)?
				x = number(column)?
				y = number(row)?
				_ = (if (code <= 255 and x > 0 and y > 0) Ok({}) else Err(InvalidMouse))?
				button = button_of(code.to_u8_wrap())
				action = if (last == 'm') Release else if (code.bitwise_and(32) != 0) Move else if (button == NoButton) Release else Press
				Ok({ x: x.to_u64() - 1, y: y.to_u64() - 1, button, action, shift: code.bitwise_and(4) != 0, alt: code.bitwise_and(8) != 0, ctrl: code.bitwise_and(16) != 0 })
			}
			_ => Err(InvalidMouse)
		}
	}
}

number : Str -> Try(U16, [InvalidMouse])
number = |text| {
	_ = (if (!text.is_empty() and text.count_utf8_bytes() <= 5 and Str.to_utf8(text).all(|byte| byte >= '0' and byte <= '9')) Ok({}) else Err(InvalidMouse))?
	U16.from_str(text).map_err(|_| InvalidMouse)
}

button_of : U8 -> Mouse.Button
button_of = |code| {
	if (code.bitwise_and(128) != 0) Other(code)
	else if (code.bitwise_and(64) != 0) match code.bitwise_and(3) {
		0 => WheelUp
		1 => WheelDown
		2 => WheelLeft
		_ => WheelRight
	}
	else match code.bitwise_and(3) {
		0 => Primary
		1 => Middle
		2 => Secondary
		_ => NoButton
	}
}

expect Mouse.read(Str.to_utf8("0;1;2M")) == Ok({ x: 0, y: 1, button: Primary, action: Press, shift: False, alt: False, ctrl: False })
expect Mouse.read(Str.to_utf8("28;60;12m")).map_ok(|event| (event.action, event.shift, event.alt, event.ctrl)) == Ok((Release, True, True, True))
expect Mouse.read(Str.to_utf8("35;4;5M")).map_ok(|event| (event.button, event.action)) == Ok((NoButton, Move))
expect Mouse.read(Str.to_utf8("64;1;1M")).map_ok(|event| event.button) == Ok(WheelUp)
expect Mouse.read(Str.to_utf8("65;1;1M")).map_ok(|event| event.button) == Ok(WheelDown)
expect ["0;0;1M", "256;1;1M", "0;65536;1M", "0;1M", "0;1;1X", "0;1_0;2M", "0;1;1;1M", "-1;1;1M", "0;0x1;1M"].all(|text| Mouse.read(Str.to_utf8(text)) == Err(InvalidMouse))
