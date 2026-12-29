# frozen_string_literal: true

require_relative "diagnostic_rank"
require "tempfile"

Tempfile.create do |io|
  row = {owner: "::Shop", subject: "method buy", reason: "the value its body ends with is untyped because the result of `price` on line 1 is untyped (the def at shop.rb:1)"}
  io.puts JSON.generate(row), JSON.generate(row.merge(reason: "other")), JSON.generate(row.merge(library: true))
  io.flush
  kinds = []
  ids = inventory(io.path) { |_, item| kinds << diagnostic(item.fetch("reason")) }
  raise unless ids == Set[[:r, "Shop", "buy"]] && kinds == %i[result other]
end
raise unless diagnostic("the value passed at shop.rb:2 is untyped") == :passed
raise unless diagnostic("the value written at shop.rb:2 is untyped (first unknown: x)") == :first_write
