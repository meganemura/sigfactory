# frozen_string_literal: true

# Aggregate only. These counts describe defaults, not emitted type gains.
require "json"

old, current = ARGV.map { |path| JSON.parse(File.read(path)).to_h { |key, kind, type| [key, [kind, type]] } }
abort "mismatched inputs" unless old.keys.sort == current.keys.sort
changes = current.filter_map do |key, (kind, type)|
  previous_kind, before = old.fetch(key)
  abort "input changed" unless kind == previous_kind
  [kind, before, type] unless type == before
end
puts "parameters #{old.size}, changed #{changes.size}"
changes.tally.each { |change, count| puts JSON.generate([change, count]) }
