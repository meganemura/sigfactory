# frozen_string_literal: true

require_relative "../../targets/slots"

# Index identical diagnostics pointing to one actual source line. No guesses
# based on a shared method name, and no assumption that one edit fixes a group.
ARGV.each do |root|
  results = JSON.parse(File.read(File.join(root, ".sigfactory/results.json")))
  slots = Slots.slots(Slots.without_db(results, root)).reject { _1.typed || _1.interface }
  groups = slots.group_by(&:reason).select do |reason, _|
    sites = reason.to_s.scan(%r{(?<![\w./-])((?:app|lib|test|spec)/[\w./-]+\.(?:rb|erb)):(\d+)}).uniq
    next false unless sites.one?

    path, line = sites.first
    next false if path.split("/").include?("..")

    file = File.join(root, path)
    File.file?(file) && line.to_i.between?(1, File.foreach(file).count)
  end
  shared = groups.values.select { _1.size > 1 }.sort_by { -_1.size }
  puts "untyped #{slots.size}, shared #{shared.sum(&:size)} in #{shared.size} groups"
  puts "unique located #{groups.size - shared.size}, other #{slots.size - groups.values.sum(&:size)}"
  puts "top 20 repeated diagnostics touch #{shared.take(20).sum(&:size)}"
  puts "largest group #{shared.first&.map(&:kind)&.tally}"
end
