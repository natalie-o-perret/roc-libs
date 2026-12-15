## Colour policy is pure. The platform supplies the output stream's terminal status.
TerminalColor :: [].{
	Mode : [Auto, Always, Never]
	Context : { is_terminal : Bool, no_color : Str, term : Str }
	enabled : Mode, Context -> Bool
	enabled = |mode, context| match mode {
		Always => True
		Never => False
		Auto => context.is_terminal and context.no_color == "" and context.term != "dumb"
	}
}

expect TerminalColor.enabled(Auto, { is_terminal: True, no_color: "", term: "xterm-256color" })
expect !TerminalColor.enabled(Auto, { is_terminal: False, no_color: "", term: "xterm-256color" })
expect !TerminalColor.enabled(Auto, { is_terminal: True, no_color: "1", term: "xterm-256color" })
expect !TerminalColor.enabled(Auto, { is_terminal: True, no_color: "0", term: "xterm-256color" })
expect !TerminalColor.enabled(Auto, { is_terminal: True, no_color: "", term: "dumb" })
expect TerminalColor.enabled(Always, { is_terminal: False, no_color: "1", term: "dumb" })
expect !TerminalColor.enabled(Never, { is_terminal: True, no_color: "", term: "xterm" })
