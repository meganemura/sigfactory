# frozen_string_literal: true

# Report changes in emitted slots. Changes between written types need manual
# review for narrowing, widening and incomparable alternatives.
require "json"

def index(path)
  rows = JSON.parse(File.read(path))
  slots = rows.to_h { |kind, owner, name, types, _| [[kind, owner, name], types] }
  abort "ambiguous slot in #{path}" unless slots.size == rows.size
  slots
end

before, after = ARGV.map { index(_1) }
counts = { gained: 0, changed: 0, lost: 0 }
(before.keys | after.keys).each do |key|
  old = before[key]
  current = after[key]
  next if old == current
  kind = if old.nil? then :gained
         elsif current.nil? then :lost
         else :changed
         end
  counts[kind] += 1
  puts JSON.generate([kind, *key, old, current])
end
warn JSON.generate(counts)
