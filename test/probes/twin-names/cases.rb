# frozen_string_literal: true

# Ruby allows two parameters of one name where it starts with `_`. A type by
# that name may be the other one's, so neither gets one.
W = ->(body) { "class Shelf\n#{body.gsub(/^/, "  ")}\nend\n" }
CASES = [
  ["first is read", W.("def go = row(1, \"x\")\n\nprivate\n\ndef row(_, _) = _.to_s"), "Shelf.new.go", "Shelf#row"],
  ["returned", W.("def go = pick(1, \"x\")\n\nprivate\n\ndef pick(_, _) = _"), "Shelf.new.go", "Shelf#pick"],
  ["public returned", W.("def go = pick(1, \"x\")\n\ndef pick(_, _) = _"), "Shelf.new.go", "Shelf#pick"],
  ["asked", W.("def go = ask(\"a\", 1)\n\ndef ask(_, _) = _.upcase"), "Shelf.new.go", "Shelf#ask"],
  ["stored", W.("def go = keep(1, \"x\")\n\ndef keep(_a, _a)\n  @size = _a\nend"), "Shelf.new.go", "Shelf#keep"],
  ["a list of the same name", W.("def go = pick(1, \"x\")\n\ndef pick(_a, *_a) = _a"), "Shelf.new.go", "Shelf#pick"],
  ["a block of the same name", W.("def go = pick(1)\n\ndef pick(_a, &_a) = _a"), "Shelf.new.go", "Shelf#pick"],
  ["one in a list taken apart", W.("def go = pick(1, [2, \"x\"])\n\ndef pick(_a, (_a, b)) = _a"), "Shelf.new.go", "Shelf#pick"],
  ["a keyword of the same name", W.("def go = pick(1, _a: \"x\")\n\nprivate\n\ndef pick(_a, _a:) = _a"), "Shelf.new.go", "Shelf#pick"],
  ["in a block", W.("def go = { 1 => \"x\" }.map { |_a, _a| _a }"), "Shelf.new.go", "Shelf#go"],
  ["a block's own local", W.("def go = [\"x\"].map { |_a; _a| _a }"), "Shelf.new.go", "Shelf#go"],
  ["read behind a colon", W.("def go = pick(1, 2)\n\ndef pick(_a, *_a) = { k:_a }[:k]"), "Shelf.new.go", "Shelf#pick"]
].freeze
