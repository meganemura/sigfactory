# frozen_string_literal: true

# A cycle where one write is a hash that loses its keys: the reason of the row names a write that has a type.
#
#   CHECKOUT=<sigfactory> bundle exec ruby keys_lost.rb
require "#{ENV.fetch("CHECKOUT")}/lib/sigfactory/results"
R = Sigfactory::Results
w = ->(n, t, l, b = false) { R::Assignment.new(path: "a.rb", line: l, owner: "::P", name: n, type: t, within: "x", singleton: false, built: b) }
reads = [["a.rb", 2, "@opts", "@copy"], ["a.rb", 3, "@copy", "@opts"]]
rows = []
8.times { held = rows.to_h { [_1.name, _1.type || "untyped"] }
 ws = [w.("@opts", "::Hash[::Symbol, ::Integer]", 1, true), w.("@opts", held.fetch("@copy", "untyped"), 2), w.("@copy", held.fetch("@opts", "untyped"), 3), w.("@copy", "::String", 4)]
 rows = R.variables(ws, reads:, before: R.respond_to?(:waiting_rows) ? R.waiting_rows(rows, ws, reads, {}) : rows) }
rows.each { p [_1.name, _1.type, _1.reason.to_s[0, 90]] }
