# frozen_string_literal: true

# The literal default of a private method's parameter in a plain project: a call
# that leaves the parameter out passes it. A public method keeps no type.
W = ->(body) { "class Shelf\n#{body.gsub(/^/, "  ")}\nend\n" }
CASES = [
  ["omitted", W.("def go = keep\n\nprivate\n\ndef keep(size = 3) = size"), "Shelf.new.go", "Shelf#keep"],
  ["omitted key", W.("def go = keep(1)\n\nprivate\n\ndef keep(size, name: \"tea\") = name"), "Shelf.new.go", "Shelf#keep"],
  ["given and omitted", W.("def go = [keep(1), keep(1, name: :odd)].last\n\nprivate\n\ndef keep(size, name: \"tea\") = name"), "Shelf.new.go", "Shelf#keep"],
  ["explicit nil", W.("def go = keep(1, name: nil)\n\nprivate\n\ndef keep(size, name: \"tea\") = name"), "Shelf.new.go", "Shelf#keep"],
  ["parameter", W.("def go = keep(1)\n\nprivate\n\ndef keep(size, name: \"tea\") = name.size + size"), "Shelf.new.go", "Shelf#keep(name)"],
  ["public", W.("def go = keep(1)\n\ndef keep(size, name: \"tea\") = name.size + size"), "Shelf.new.go", "Shelf#keep"]
].freeze
