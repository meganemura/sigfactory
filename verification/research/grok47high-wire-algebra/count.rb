# Counts the untyped places a wire-algebra claim would settle, from the
# table of places. A row is settled only when `what` names the library
# call that first lost the type: giving that call a true type is what
# the later checker can carry. The script does not boot an application.
#
#   ruby verification/research/grok47high-wire-algebra/count.rb [untyped.tsv]

path = ARGV[0]
abort "usage: ruby count.rb UNTYPED.tsv" unless path && File.file?(path)

rows = File.readlines(path, chomp: true).drop(1).map { |line| line.split("\t", -1) }
abort "expected 1645 rows, got #{rows.size}" unless rows.size == 1645

FAMILIES = {
  "JSON.parse" => /JSON#parse/,
  "json_body" => /json_body/,
  "Parameters" => /ActionController::Parameters#/,
  "route parameters" => /RouteParameters/,
  "cookies" => /Cookies/,
  "session" => /Metal#session/,
  "JSON column" => /JSON column/,
  "Rails.cache" => /Rails\.cache/,
  "Current.user" => /Current\.user/
}.freeze

WIRE = /JSON#parse|json_body|ActionController::Parameters#|RouteParameters|Cookies|Metal#session|JSON column/

def count(rows, re)
  rows.count { |row| row[5] =~ re }
end

puts "places\t#{rows.size}"
FAMILIES.each { |name, re| puts "#{count(rows, re)}\t#{name}" }
puts "#{count(rows, WIRE)}\twire union, cache left out"
puts "#{count(rows, /#{WIRE}|Rails\.cache/)}\twire union and cache"
puts "#{rows.count { |row| row[2].include?("controllers") && row[1].start_with?("V ") }}\tV under app/controllers"
puts "#{rows.count { |row| row[2].include?("controllers") && row[1].start_with?("V ") && row[4] == "library" }}\tthose whose cause is library"
puts "#{rows.count { |row| row[4] == "library" }}\tlibrary cause"
puts "#{rows.count { |row| row[4] == "rule" }}\trule cause"

roots = Hash.new(0)
rows.each { |row| roots[row[5]] += 1 if row[5] =~ /JSON#parse/ }
puts "JSON.parse roots:"
roots.sort_by { |_, n| -n }.each { |what_file, n| puts "  #{n}\t#{what_file}" }

campfire_archive = rows.count { |row| row[0] == "campfire" && row[2] == "app/models/import/archive.rb" && row[3] == "35" }
puts "#{campfire_archive}\tcampfire places first lost at import/archive.rb:35"
