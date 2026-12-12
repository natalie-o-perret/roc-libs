## Time a pure function: run it several times, each run timed on its own,
## and print the median and the throughput.
import pf.Monotonic
import pf.Stdout

Measure :: [].{

	## `work` returns a number derived from its result, so the compiler
	## can't skip the computation. `bytes` is what one run processes.
	time! : Str, U64, U64, (() -> U64) => Try({}, _)
	time! = |label, bytes, runs, work| {
		samples = collect!(runs, work, [])?
		nanos = samples.map(|(elapsed, _)| elapsed).sort_with(|left, right| left.order_relative_to(right))
		median = nanos.get(nanos.len() // 2).ok_or(1).max(1)
		checksum = samples.map(|(_, sum)| sum).sum()
		padding = Str.repeat(" ", 30 - label.count_utf8_bytes().min(30))
		Stdout.line!("${label}${padding} ${duration(median)}  ${throughput(bytes, median)}  (checksum ${checksum.to_str()})")
	}
}

collect! : U64, (() -> U64), List((U64, U64)) => Try(List((U64, U64)), _)
collect! = |remaining, work, samples| match remaining {
	0 => Ok(samples)
	_ => {
		start = Monotonic.now!()
		sum = work()
		elapsed = start.elapsed!().to_nanos()
		collect!(remaining - 1, work, samples.append((elapsed, sum)))
	}
}

## Milliseconds with 1 decimal, or microseconds under 1 ms.
duration : U64 -> Str
duration = |nanos| match nanos < 1_000_000 {
	True => "${((nanos + 500) // 1000).to_str()} µs"
	False => {
		tenths = (nanos + 50_000) // 100_000
		"${(tenths // 10).to_str()}.${(tenths % 10).to_str()} ms"
	}
}

throughput : U64, U64 -> Str
throughput = |bytes, nanos| match bytes {
	0 => ""
	_ => "${(bytes * 1000 // nanos).to_str()} MB/s"
}
