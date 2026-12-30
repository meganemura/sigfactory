# frozen_string_literal: true

# Ruby allows two parameters of one name where it starts with `_`. A type by
# that name may be the other one's, so neither gets one.
W = ->(body) { "class Shelf\n#{body.gsub(/^/, "  ")}\nend\n" }
CASES = [
  ["first is read", W.("def go = row(1, \"x\")\n\nprivate\n\ndef row(_, _) = _.to_s"), "Shelf.new.go", "Shelf#row"],
  ["returned", W.("def go = pick(1, \"x\")\n\nprivate\n\ndef pick(_, _) = _"), "Shelf.new.go", "Shelf#pick"],
  ["public returned", W.("def go = pick(1, \"x\")\n\ndef pick(_, _) = _"), "Shelf.new.go", "Shelf#pick"],
  ["asked", W.("def go = ask(\"a\", 1)\n\ndef ask(_, _) = _.upcase"), "Shelf.new.go", "Shelf#ask"],
  ["stored", W.("def go = keep(1, \"x\")\n\ndef keep(_a, _a)\n  @size = _a\nend"), "Shelf.new.go", "Shelf#keep"]
].freeze
