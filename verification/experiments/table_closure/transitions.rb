# frozen_string_literal: true

require_relative "../../targets/slots"

def inventory(root)
  data = Slots.without_db(JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))), root)
  rows = %w[methods parameters variables].flat_map { data.fetch(_1) }
  index = Slots.slots(data).zip(rows).map do |slot, row|
    status = if slot.interface
               :interface
             elsif slot.void
               :void
             elsif slot.typed
               :typed
             else
               :untyped
             end
    [Slots.id(slot), [status, row["type"], row["interface"]]]
  end
  raise "Ambiguous key" unless index.size == index.to_h.size

  index.to_h
end

if $PROGRAM_NAME == __FILE__
  before, after = ARGV.map { inventory(_1) }
  puts "slots #{before.size} -> #{after.size}"
  puts "initial #{before.values.map(&:first).tally} final #{after.values.map(&:first).tally}"
  changes = (before.keys | after.keys).filter_map do |key|
    left, right = [before, after].map { _1.fetch(key, [:absent]) }
    next if left == right

    [key[0], left.first, right.first]
  end
  puts changes.tally.inspect
end
