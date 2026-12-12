import Mouse

## The application supplies monotonic milliseconds and its double-click interval.
Clicks :: [].{
	State : [Empty, Previous({ event : Mouse.Event, at : U64 })]
	Result : { state : State, click : [NoClick, Single, Double] }
	empty : State
	empty = Empty
	update : State, Mouse.Event, U64, U64 -> Result
	update = |state, event, now, interval| match (event.action, event.button) {
		(Press, Primary) | (Press, Middle) | (Press, Secondary) => press(state, event, now, interval)
		(Press, _) => { state: Empty, click: NoClick }
		_ => { state: retain(state, event), click: NoClick }
	}
}

press : Clicks.State, Mouse.Event, U64, U64 -> Clicks.Result
press = |state, event, now, interval| match is_double(state, event, now, interval) {
	True => { state: Empty, click: Double }
	False => { state: Previous({ event, at: now }), click: Single }
}

is_double : Clicks.State, Mouse.Event, U64, U64 -> Bool
is_double = |state, event, now, interval| match state {
	Empty => False
	Previous(last) => {
		elapsed = now.minus_saturated(last.at)
		same = last.event == event
		forward = now >= last.at
		interval > 0 and same and forward and elapsed <= interval
	}
}

retain : Clicks.State, Mouse.Event -> Clicks.State
retain = |state, event| match state {
	Previous(last) if stays_at_click(last.event, event) => state
	_ => Empty
}

stays_at_click : Mouse.Event, Mouse.Event -> Bool
stays_at_click = |last, event| {
	same_cell = last.x == event.x and last.y == event.y
	same_button = last.button == event.button or event.button == NoButton
	same_cell and same_button
}

point = { x: 2, y: 3, button: Primary, action: Press, shift: False, alt: False, ctrl: False }

first = Clicks.update(Clicks.empty, point, 100, 400)
expect first.click == Single
expect Clicks.update(first.state, point, 500, 400) == { state: Empty, click: Double }
expect Clicks.update(first.state, point, 501, 400).click == Single
expect Clicks.update(first.state, point, 99, 400).click == Single
expect Clicks.update(first.state, point, 100, 0).click == Single
expect Clicks.update(first.state, { ..point, x: 3 }, 101, 400).click == Single
expect Clicks.update(first.state, { ..point, button: Secondary }, 101, 400).click == Single
expect Clicks.update(first.state, { ..point, shift: True }, 101, 400).click == Single
expect Clicks.update(first.state, { ..point, action: Release }, 101, 400).state == first.state
expect Clicks.update(first.state, { ..point, action: Move, x: 3 }, 101, 400).state == Empty
expect Clicks.update(first.state, { ..point, button: WheelUp }, 101, 400) == { state: Empty, click: NoClick }
expect Clicks.update(Clicks.update(first.state, point, 101, 400).state, point, 102, 400).click == Single
