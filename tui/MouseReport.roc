## Decode the decimal fields of an SGR mouse report, without interpreting buttons.
MouseReport :: [].{
	read : List(U8) -> Try({ code : U8, x : U64, y : U64, release : Bool }, [InvalidMouse])
	read = |bytes| {
		release = ending(bytes)?
		parts = fields(bytes.drop_last(1))?
		code = button_code(parts.code)?
		x = coordinate(parts.column)?
		y = coordinate(parts.row)?
		Ok({ code, x, y, release })
	}
}

ending : List(U8) -> Try(Bool, [InvalidMouse])
ending = |bytes| match bytes.last() {
	Ok('M') => Ok(False)
	Ok('m') => Ok(True)
	_ => Err(InvalidMouse)
}

fields : List(U8) -> Try({ code : Str, column : Str, row : Str }, [InvalidMouse])
fields = |bytes| {
	text = Str.from_utf8(bytes).map_err(|_| InvalidMouse)?
	match text.split_on(";") {
		[code, column, row] => Ok({ code, column, row })
		_ => Err(InvalidMouse)
	}
}

number : Str -> Try(U16, [InvalidMouse])
number = |text| match Str.to_utf8(text) {
	[] => Err(InvalidMouse)
	bytes if bytes.len() <= 5 and bytes.all(|byte| byte >= '0' and byte <= '9') => U16.from_str(text).map_err(|_| InvalidMouse)
	_ => Err(InvalidMouse)
}

button_code : Str -> Try(U8, [InvalidMouse])
button_code = |text| match number(text)? {
	value if value <= 255 => Ok(value.to_u8_wrap())
	_ => Err(InvalidMouse)
}

coordinate : Str -> Try(U64, [InvalidMouse])
coordinate = |text| match number(text)? {
	0 => Err(InvalidMouse)
	value => Ok(value.to_u64() - 1)
}
