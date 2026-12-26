# Counts how many of the wire-loss rows already have a check or a
# conversion on the line the table names. A check or a conversion can
# give a narrower type than the wire algebra. The count reads the
# pinned application trees and the table; it does not run the apps.
#
#   ruby verification/research/grok47high-wire-algebra/narrow_count.rb UNTYPED.tsv TARGETS_DIR

tsv, targets = ARGV
abort "usage: ruby narrow_count.rb UNTYPED.tsv TARGETS_DIR" unless tsv && targets && File.file?(tsv) && File.directory?(targets)

rows = File.readlines(tsv, chomp: true).drop(1).map { |line| line.split("\t", -1) }
wire = /JSON#parse|json_body|ActionController::Parameters#|RouteParameters|Cookies|Metal#session|JSON column/
places = rows.select { |row| row[5] =~ wire }

def kind(line)
  return "check is_a?(String)" if line.include?("is_a?(String)")
  return "to_s" if line =~ /\.to_s\b/
  return "to_i" if line =~ /\.to_i\b/
  return "to_sym" if line =~ /\.to_sym\b/
  return "find with a raw wire value" if line =~ /\.find[\s(]/
  "no check or conversion on that line"
end

counts = Hash.new(0)
places.each do |row|
  path = File.join(targets, row[0], row[2].to_s)
  abort "missing #{path}" unless File.file?(path)
  line = File.readlines(path)[row[3].to_i - 1].to_s
  counts[kind(line)] += 1
end

puts "wire places\t#{places.size}"
counts.sort_by { |_, n| -n }.each { |name, n| puts "#{n}\t#{name}" }
narrow = counts["check is_a?(String)"] + counts["to_s"] + counts["to_i"] + counts["to_sym"]
puts "narrower from a check or conversion on that line\t#{narrow}"
