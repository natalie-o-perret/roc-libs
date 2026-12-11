## CHATHISTORY message references: `timestamp=...` or `msgid=...`.
import Line

Reference :: [].{
	Entry : { time : Str, msg : Line.Message }

	## `time` sorts like the timestamp. `index` is set for a `msgid=` reference,
	## which then compares by position in the history instead of by time.
	Ref : { time : U64, index : [NoIndex, Index(U64)] }

	Err : [InvalidTimestamp, InvalidMsgId, UnsupportedReference]

	resolve : List(Entry), Str -> Try([Found(Ref), NotFound], Err)
	resolve = |entries, selector| match selector.split_first("=") {
		Ok({ before: kind, after: value }) => match kind {
			"timestamp" => time_key(value).map_ok(|time| Found({ time, index: NoIndex }))
			"msgid" => by_msgid(entries, value)
			_ => Err(UnsupportedReference)
		}
		Err(NotFound) => Err(UnsupportedReference)
	}

	## The digits of `YYYY-MM-DDThh:mm:ss.sssZ` in order, which sort like the time.
	## shortcut: checks the shape, not the ranges (month 13 passes), add a date
	## check if a client ever sends one.
	time_key : Str -> Try(U64, [InvalidTimestamp])
	time_key = |text| {
		bytes = Str.to_utf8(text)
		shape = Str.to_utf8("dddd-dd-ddTdd:dd:dd.dddZ")
		fits = List.map2(
			bytes,
			shape,
			|byte, expected| match expected {
				'd' => is_digit(byte)
				_ => byte == expected
			},
		)
		match (bytes.len() == shape.len(), fits.all(|ok| ok)) {
			(True, True) => U64.from_str(Str.from_utf8_lossy(bytes.keep_if(is_digit))).map_err(|_| InvalidTimestamp)
			_ => Err(InvalidTimestamp)
		}
	}

	before : Ref, Entry, U64 -> Bool
	before = |ref, entry, index| match ref.index {
		Index(position) => index < position
		NoIndex => entry_time(entry) < ref.time
	}

	after : Ref, Entry, U64 -> Bool
	after = |ref, entry, index| match ref.index {
		Index(position) => index > position
		NoIndex => entry_time(entry) > ref.time
	}
}

by_msgid : List(Reference.Entry), Str -> Try([Found(Reference.Ref), NotFound], Reference.Err)
by_msgid = |entries, id| match id {
	"" => Err(InvalidMsgId)
	_ =>
		match entries.find_first_index(|entry| entry.msg.tags.get("msgid") == Ok(id)) {
			Ok(index) => Ok(Found({ time: entries.get(index).map_ok(entry_time).ok_or(0), index: Index(index) }))
			Err(NotFound) => Ok(NotFound)
		}
}

## Entries come from the server itself, so a malformed time just sorts first.
entry_time : Reference.Entry -> U64
entry_time = |entry| Reference.time_key(entry.time).ok_or(0)

is_digit : U8 -> Bool
is_digit = |byte| byte >= '0' and byte <= '9'

expect Reference.time_key("2026-09-08T12:00:01.000Z") == Ok(20260908120001000)
expect Reference.time_key("2026-09-08 12:00:01.000Z") == Err(InvalidTimestamp)
expect Reference.time_key("2026-09-08T12:00:01Z") == Err(InvalidTimestamp)
expect Reference.resolve([], "msgid=") == Err(InvalidMsgId)
expect Reference.resolve([], "msgid=x") == Ok(NotFound)
expect Reference.resolve([], "nope") == Err(UnsupportedReference)
expect Reference.resolve([], "timestamp=2026-09-08T12:00:01.000Z") == Ok(Found({ time: 20260908120001000, index: NoIndex }))
