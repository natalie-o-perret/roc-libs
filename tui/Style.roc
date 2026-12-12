import Text

Style :: [].{
	Color : [Default, Black, Red, Green, Yellow, Blue, Magenta, Cyan, White, Indexed(U8), Rgb(U8, U8, U8)]
	Config := { fg : Color ?? Default, bg : Color ?? Default, bold : Bool ?? False, underline : Bool ?? False }.{
		is_eq : Config, Config -> Bool
		is_eq = |left, right| left.fg == right.fg and left.bg == right.bg and left.bold == right.bold and left.underline == right.underline
	}
	Span : { text : Str, style : Config }
	span : Str, Config -> Span
	span = |text, style| { text, style }

	## Inclusive RGB endpoints, interpolated per scalar with integer rounding down.
	gradient : Str, (U8, U8, U8), (U8, U8, U8) -> List(Span)
	gradient = |text, (r1, g1, b1), (r2, g2, b2)| {
		chars = Text.chars(text)
		steps = chars.len().minus_saturated(1).max(1)
		chars.map_with_index(|char, index| span(char, { fg: Rgb(blend(r1, r2, index, steps), blend(g1, g2, index, steps), blend(b1, b2, index, steps)) }))
	}

	## Clip visible cells before emitting trusted SGR sequences. Every styled span resets.
	line : List(Span), U64 -> Str
	line = |spans, width| {
		spans.fold(
			{ left: width, out: "" },
			|state, item| {
				if (state.left == 0) state else {
					cells = Text.cells(item.text).take_first(state.left)
					text = Str.join_with(cells, "")
					styled = item.style.fg != Default or item.style.bg != Default or item.style.bold or item.style.underline
					part = if (styled and !cells.is_empty()) "${sgr(item.style)}${text}\u(001b)[0m" else text
					{ left: state.left - cells.len(), out: state.out.concat(part) }
				}
			},
		).out
	}
}

blend : U8, U8, U64, U64 -> U8
blend = |start, end, index, steps| ((start.to_u64() * (steps - index) + end.to_u64() * index) // steps).to_u8_wrap()

sgr : Style.Config -> Str
sgr = |style| "\u(001b)[0${if (style.bold) ";1" else ""}${if (style.underline) ";4" else ""};${color(style.fg, False)};${color(style.bg, True)}m"

color : Style.Color, Bool -> Str
color = |value, background| match value {
	Default => if (background) "49" else "39"
	Indexed(index) => "${if (background) "48" else "38"};5;${index.to_str()}"
	Rgb(red, green, blue) => "${if (background) "48" else "38"};2;${red.to_str()};${green.to_str()};${blue.to_str()}"
	_ => {
		index = [Black, Red, Green, Yellow, Blue, Magenta, Cyan, White].find_first_index(|named| named == value).ok_or(0)
		((if (background) 40 else 30) + index).to_str()
	}
}

expect Style.line([Style.span("abcdef", {})], 3) == "abc"
expect Style.line([Style.span("red", { fg: Red })], 3) == "\u(001b)[0;31;49mred\u(001b)[0m"
expect Style.line([Style.span("abc", { fg: Cyan, bold: True, underline: True })], 2) == "\u(001b)[0;1;4;36;49mab\u(001b)[0m"
expect Style.line([Style.span("a", { bg: Indexed(255), fg: Rgb(1, 2, 3) })], 1) == "\u(001b)[0;38;2;1;2;3;48;5;255ma\u(001b)[0m"
expect Style.line([Style.span("x", { fg: Red }), Style.span("y", {})], 2) == "\u(001b)[0;31;49mx\u(001b)[0my"
expect Style.line([Style.span("\u(001b)[31mé", { fg: Green })], 7) == "\u(001b)[0;32;49m?[31m?\u(001b)[0m"
expect Style.line([Style.span("x", { fg: Red })], 0) == ""
expect Style.line([Style.span("", { fg: Red }), Style.span("x", {})], 1) == "x"
expect Style.line([Style.span("x", { fg: Indexed(8) }), Style.span("discarded", { bg: White })], 1) == "\u(001b)[0;38;5;8;49mx\u(001b)[0m"
expect [Black, Red, Green, Yellow, Blue, Magenta, Cyan, White].map_with_index(|value, index| Style.line([Style.span("x", { fg: value, bg: value })], 1) == "\u(001b)[0;${(30 + index).to_str()};${(40 + index).to_str()}mx\u(001b)[0m").all(|same| same)
expect Style.gradient("abc", (255, 0, 0), (0, 0, 255)).map(|item| item.style.fg) == [Rgb(255, 0, 0), Rgb(127, 0, 127), Rgb(0, 0, 255)]
expect Style.gradient("", (0, 0, 0), (255, 255, 255)) == []
expect Style.gradient("é", (1, 2, 3), (4, 5, 6)).map(|item| (item.text, item.style.fg)) == [("é", Rgb(1, 2, 3))]
expect Style.line([Style.span("┌──┐", {})], 3) == "┌──"
expect Style.line([Style.span("│", { fg: Red }), Style.span("x│", {})], 2) == "\u(001b)[0;31;49m│\u(001b)[0mx"
