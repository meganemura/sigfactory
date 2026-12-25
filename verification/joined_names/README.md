# A send by a name with "=" at its end

`row.send(name + "=", nil)` reaches no Binding where every caller writes a string for `name`. `texts.rb CHECKOUT` asks the rule about 90 texts.

At a94f0069 a def that no text calls by its name counts as one whose callers all write a string (`no caller`, `initialize`), and a second def is found only where the text says `def wipe` with one space.

At d959bbc0 both are mended. What is still taken needs a `+` of another kind on a string, which no real program writes.
