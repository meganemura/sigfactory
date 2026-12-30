# frozen_string_literal: true

# report.rb PLAN TALLIES_PREFIX [--places FILE]: joins what the run saw with
# every place of the app and prints how many kept their type. The totals name
# no code; FILE gets one line a place, which stays private for a real app.
require "json"

plan_path, prefix, flag, list = ARGV
plan = JSON.parse(File.read(plan_path))
seen = {}
tests = 0
missing = Hash.new(0)
trouble = Hash.new(0)
Dir["#{prefix}.*.json"].each do |path|
  part = JSON.parse(File.read(path))
  tests += part["tests"]
  part["missing"].each { |key, count| missing[key] += count }
  part["trouble"].each { |key, count| trouble[key] += count }
  part["rows"].each do |id, row|
    all = seen[id] ||= { "yes" => 0, "part" => 0, "left" => 0, "raised" => 0, "unset" => 0, "tests" => {}, "members" => {}, "no" => {} }
    %w[yes part left raised unset].each { all[_1] += row[_1] }
    %w[tests members].each { all[_1].merge!(row[_1]) }
    row["no"].each do |shape, broke|
      sum = all["no"][shape] ||= { "count" => 0, "fake" => broke["fake"], "at" => [] }
      sum["count"] += broke["count"]
      sum["assigned"] = sum["assigned"].to_i + broke["assigned"].to_i
      sum["at"] = (sum["at"] + broke["at"]).first(8)
    end
  end
end

# broke: a real value was not of the type. fake: only objects of the tests' own were not.
# held: values came and each was of the type. partly: each was, as far as it could be asked.
# open: a value came that settles nothing (a nil that may be a default, a call left by a raise).
# unreached: no value came, so nothing is known.
VERDICTS = %w[held partly broke fake open unreached].freeze
verdict = lambda do |row|
  next "unreached" unless row
  next row["no"].values.all? { _1["fake"] } ? "fake" : "broke" unless row["no"].empty?
  next "partly" if row["part"].positive?
  # What settles nothing leaves a place open beside what held.
  next(row["left"].positive? ? "partly" : "held") if row["yes"].positive?

  (row["left"] + row["raised"]).positive? ? "open" : "unreached"
end

counts = Hash.new { |all, key| all[key] = Hash.new(0) }
wide = Hash.new(0)
lines = plan["places"].filter_map do |place|
  row = seen[place["id"]]
  said = verdict.(row)
  if place["beside"]
    next if said == "unreached"

    counts[["beside", place["kind"]]][said] += 1
  else
    counts[[place["by"], place["kind"]]][said] += 1
    counts[[place["id"][/\A\w+/], place["kind"]]][said] += 1
  end
  # The members of a union that no value was of. The run may not have tried
  # them, so this says "maybe too wide" and never "wrong".
  shape = place["shape"] || (place["overloads"]&.size == 1 ? place["overloads"][0]["result"] : nil)
  never = []
  if row && place["kind"] == "typed" && shape&.first == "or" && row["members"].any?
    never = shape[1].each_with_index.reject { |_, at| row["members"][at.to_s] }.map { |type, _| type[1].is_a?(String) ? type[1] : type[0] }
    wide["#{place["by"]} #{never == ["nil"] ? "only nil" : "a class"}"] += 1 unless never.empty? || place["beside"]
  end
  [said, place["by"], place["kind"], place["id"], place["type"], row&.values_at("yes", "part", "left")&.join("/"), never.join(" "),
   (row && row["no"].map { |shape, broke| "#{shape} x#{broke["count"]}#{" fake" if broke["fake"]} #{broke["at"].first(2).map { |at| at.join(" < ") }.join(" ;; ")}" }.join(" || "))].join("\t")
end

puts "tests run: #{tests}; calls of defs that are no place: #{missing.values.sum} (#{missing.size} defs); trouble: #{trouble.values.sum}"
trouble.first(5).each { |text, count| puts "  #{count} #{text}" }
lost = Dir["#{prefix}.*.open"].size
puts "#{lost} processes ended without a tally: what they saw is missing here" if lost.positive?
puts format("%-24s%s%8s", "", VERDICTS.map { format("%10s", _1) }.join, "all")
counts.sort_by { |key, _| [%w[derived hand].index(key[0]) || 5, key.to_s] }.each do |key, row|
  puts format("%-24s%s%8d", key.join(" "), VERDICTS.map { format("%10d", row[_1]) }.join, row.values.sum)
end
puts "typed places with a member of the union that never came: #{wide.sort.to_h}"
unset = plan["places"].count { |place| place["kind"] == "typed" && seen.dig(place["id"], "unset").to_i.positive? }
puts "typed variables without nil that some object had not set when a method of it ran: #{unset}"
# The readers of columns and associations, each type written for one. assigned:
# only a nil that code gave a record, and that no row holds, was not of the type.
made = Hash.new { |all, key| all[key] = Hash.new(0) }
lines += plan.fetch("models", []).map do |place|
  row = seen[place["id"]]
  said = verdict.(row)
  said = "assigned" if said == "broke" && row["no"].values.all? { _1["fake"] || _1["assigned"] == _1["count"] }
  made[[place["group"], place["kind"], place["state"] || "any record"]][said] += 1
  [said, place["by"], place["kind"], place["id"], place["type"], row&.values_at("yes", "part", "left")&.join("/"), "",
   (row && row["no"].map { |shape, broke| "#{shape} x#{broke["count"]} #{broke["at"].first(2).map { |at| at.join(" < ") }.join(" ;; ")}" }.join(" || "))].join("\t")
end
unless made.empty?
  verdicts = VERDICTS.dup.insert(4, "assigned")
  puts format("%-32s%s%8s", "columns and associations", verdicts.map { format("%10s", _1) }.join, "all")
  made.sort.each { |key, row| puts format("%-32s%s%8d", key.join(" "), verdicts.map { format("%10d", row[_1]) }.join, row.values.sum) }
end
# What the expressions of the templates gave, by the kind of the type and of
# the node. With no type there, a value says only that the place was reached.
shown = Hash.new { |all, key| all[key] = Hash.new(0) }
lines += plan.fetch("values", []).map do |place|
  row = seen[place["id"]]
  said = verdict.(row)
  said = "reached" if place["kind"] == "untyped" && said != "unreached"
  shown[["all", place["kind"]]][said] += 1
  shown[[place["node"], place["kind"]]][said] += 1
  [said, "template", place["kind"], "#{place["at"]} #{place["code"]}", place["type"], row&.values_at("yes", "part", "left")&.join("/"), "",
   (row && row["no"].map { |shape, broke| "#{shape} x#{broke["count"]}#{" fake" if broke["fake"]} #{broke["at"].first(2).map { |at| at.join(" < ") }.join(" ;; ")}" }.join(" || "))].join("\t")
end
unless shown.empty?
  verdicts = VERDICTS + ["reached"]
  puts format("%-34s%s%8s", "values in templates", verdicts.map { format("%10s", _1) }.join, "all")
  shown.sort.each { |key, row| puts format("%-34s%s%8d", key.join(" "), verdicts.map { format("%10d", row[_1]) }.join, row.values.sum) }
end
if flag == "--places"
  File.write(list, "#{lines.sort.join("\n")}\n")
  File.write("#{list}.missing", missing.sort_by { -_2 }.map { "#{_2}\t#{_1}\n" }.join)
end
