# frozen_string_literal: true

require "rbs"
require "json"
require_relative "../../../targets/slots"

# Compare against exact owner/name pairs in an already measured product.
# Missing, overloaded and interface rows are not gains.
path, root = ARGV
facts = JSON.parse(File.read(File.join(root, ".sigfactory/facts.json")))
raise "product inference disabled" unless facts["infer_types"]

results = JSON.parse(File.read(File.join(root, ".sigfactory/results.json")))
rows = Slots.without_db(results, root).fetch("variables").group_by do |row|
  [row.fetch("owner").delete_prefix("::"), row.fetch("name")]
end
untyped = rows.select { |_, a| a.one? && !Slots.typed?(a.first) && !Slots.interface?(a.first) }
puts "product fields #{rows.size}, uniquely untyped #{untyped.size}"
Dir.glob(File.join(path, "*.rbs")).sort.each do |file|
  keys = RBS::Parser.parse_signature(File.read(file)).last.flat_map do |decl|
    decl.members.map { |member| [decl.name.to_s, member.name.to_s] }
  end
  raise "duplicate row" if keys.uniq.size != keys.size

  puts "#{File.basename(file)} rows #{keys.size}, matching untyped #{(keys & untyped.keys).size}, absent #{(keys - rows.keys).size}"
end
