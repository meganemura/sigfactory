# frozen_string_literal: true

require_relative "../../../targets/slots"

# Run on private artifacts, never by evaluating the application.
out, app, root = ARGV
data = Slots.without_db(JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))), root)
params = Slots.slots(data).select { _1.kind == "parameters" }
by_key = params.group_by { [_1.owner.delete_prefix("::"), _1.method, _1.name] }
keys = File.readlines(File.join(out, "#{app}.tsv"), chomp: true).map { _1.split("\t") }
raise "Duplicate candidate" unless keys.uniq.size == keys.size
matched = keys.filter_map { |key| by_key.fetch(key, []).then { _1.first if _1.one? } }
untyped = matched.count { !_1.typed && !_1.interface }
puts "#{app} #{params.size} product parameters, #{keys.size} proposed, #{matched.size} matched, #{untyped} untyped"
