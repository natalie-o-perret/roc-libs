## IRCv3 CHATHISTORY selection: LATEST, BEFORE, AFTER, AROUND and BETWEEN.
import Reference

History :: [].{

	## A stored message, with its `time` in the IRCv3 server-time format.
	Entry : Reference.Entry

	Selection : { entries : List(Reference.Entry), complete : Bool }
	Err : [InvalidLimit, InvalidSelectors, InvalidSelector, UnknownSubcommand, InvalidTimestamp, InvalidMsgId, UnsupportedReference]

	select : List(Reference.Entry), Str, List(Str), U64 -> Try(Selection, Err)
	select = |entries, subcommand, selectors, limit| match (limit, subcommand.with_ascii_uppercased(), selectors) {
		(0, _, _) => Err(InvalidLimit)
		(_, "LATEST", ["*"]) => Ok(latest(entries, limit))
		(_, _, ["*"]) | (_, "BETWEEN", ["*", _]) => Err(InvalidSelector)
		(_, "BETWEEN", [first, second]) => with_ref(entries, first, |from| with_ref(entries, second, |to| Ok(between(entries, from, to, limit))))
		(_, "BETWEEN", _) => Err(InvalidSelectors)
		(_, command, [first]) => with_ref(entries, first, |ref| one_sided(entries, command, ref, limit))
		_ => Err(InvalidSelectors)
	}
}

## An unknown msgid selects nothing, and that's the complete answer.
with_ref : List(Reference.Entry), Str, (Reference.Ref -> Try(History.Selection, History.Err)) -> Try(History.Selection, History.Err)
with_ref = |entries, selector, next| match Reference.resolve(entries, selector) {
	Ok(Found(ref)) => next(ref)
	Ok(NotFound) => Ok({ entries: [], complete: True })
	Err(InvalidTimestamp) => Err(InvalidTimestamp)
	Err(InvalidMsgId) => Err(InvalidMsgId)
	Err(UnsupportedReference) => Err(UnsupportedReference)
}

one_sided : List(Reference.Entry), Str, Reference.Ref, U64 -> Try(History.Selection, History.Err)
one_sided = |entries, command, ref, limit| {
	before = keep(entries, |entry, index| Reference.before(ref, entry, index))
	after = keep(entries, |entry, index| Reference.after(ref, entry, index))
	match command {
		"LATEST" => Ok(latest(after, limit))
		"AFTER" => Ok(earliest(after, limit))
		"BEFORE" => Ok(latest(before, limit))
		"AROUND" => Ok(around(before, after, limit))
		_ => Err(UnknownSubcommand)
	}
}

## Half the limit before the reference, the rest after, then fill up the other side.
around : List(Reference.Entry), List(Reference.Entry), U64 -> History.Selection
around = |before, after, limit| {
	right = after.len().min(limit - before.len().min(limit // 2))
	left = before.len().min(limit - right)
	{ entries: before.take_last(left).concat(after.take_first(right)), complete: before.len() + after.len() <= limit }
}

between : List(Reference.Entry), Reference.Ref, Reference.Ref, U64 -> History.Selection
between = |entries, from, to, limit| {
	forward = match (from.index, to.index) {
		(Index(from_index), Index(to_index)) => from.time < to.time or (from.time == to.time and from_index < to_index)
		_ => from.time < to.time
	}
	inside = |first, last| keep(entries, |entry, index| Reference.after(first, entry, index) and Reference.before(last, entry, index))
	if (forward) earliest(inside(from, to), limit) else latest(inside(to, from), limit)
}

keep : List(Reference.Entry), (Reference.Entry, U64 -> Bool) -> List(Reference.Entry)
keep = |entries, wanted| entries.map_with_index(|entry, index| (entry, index)).keep_if(|(entry, index)| wanted(entry, index)).map(|(entry, _)| entry)

latest = |list, limit| { entries: list.take_last(limit), complete: list.len() <= limit }

earliest = |list, limit| { entries: list.take_first(limit), complete: list.len() <= limit }

entry = |second, id| { time: "2026-09-08T12:00:0${second}.000Z", msg: { tags: Dict.from_list([("msgid", id)]), prefix: NoPrefix, command: "PRIVMSG", params: [] } }

history = [entry("0", "a"), entry("1", "b"), entry("2", "c"), entry("3", "d"), entry("4", "e")]

ids = |result| result.map_ok(|selection| selection.entries.map(|picked| picked.msg.tags.get("msgid").ok_or("")))

expect ids(History.select(history, "latest", ["*"], 2)) == Ok(["d", "e"])
expect ids(History.select(history, "BEFORE", ["msgid=d"], 2)) == Ok(["b", "c"])
expect ids(History.select(history, "AFTER", ["msgid=b"], 2)) == Ok(["c", "d"])
expect ids(History.select(history, "AROUND", ["msgid=c"], 4)) == Ok(["a", "b", "d", "e"])
expect ids(History.select(history, "BETWEEN", ["msgid=a", "msgid=e"], 5)) == Ok(["b", "c", "d"])
expect ids(History.select(history, "BETWEEN", ["msgid=e", "msgid=a"], 2)) == Ok(["c", "d"])
expect ids(History.select(history, "BEFORE", ["timestamp=2026-09-08T12:00:02.000Z"], 10)) == Ok(["a", "b"])
expect History.select(history, "LATEST", ["msgid=zz"], 3) == Ok({ entries: [], complete: True })
expect History.select(history, "LATEST", ["*"], 0) == Err(InvalidLimit)
expect History.select(history, "BEFORE", ["*"], 1) == Err(InvalidSelector)
expect History.select(history, "BEFORE", ["msgid=a", "msgid=b"], 1) == Err(InvalidSelectors)
expect History.select(history, "SIDEWAYS", ["msgid=a"], 1) == Err(UnknownSubcommand)
