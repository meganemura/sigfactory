# frozen_string_literal: true

# Writes lib/sigfactory/ruby_places.json from what RBS declares and what
# the methods did on each Ruby:
#   ruby verification/library_places/rows.rb candidates.json rows-4.0.json rows-4.1.json > lib/sigfactory/ruby_places.json
# A row is written where every value that came back from the place, on every
# Ruby, is of the type the row says. RBS often declares less than a method
# takes ("::Time.at" takes an object that answers to_int), so a conversion
# that values which came back answer is added to the type. That makes the
# row weaker and never false. What is outside still drops the row.

require "json"
require_relative "samples"

# The conversions of Ruby, by the interface that RBS has for each.
CONVERSIONS = {
  "to_str" => "::_ToStr", "to_int" => "::_ToInt", "to_path" => "::_ToPath", "to_io" => "::_ToIO", "to_ary" => "::_ToAry[untyped]", "to_hash" => "::_ToHash[untyped, untyped]",
  "to_f" => "::_ToF", "to_r" => "::_ToR", "to_proc" => "::_ToProc"
}.freeze

# Where any value is fine. That each sample came back shows no more than
# that nothing raised, so each is here for a reason that its C code gives:
# the value is only compared with `==`, `eql?`, and `hash`, or turned into
# text with to_s, which every object answers, and it is neither kept nor
# given back. A method that runs the `==` of what a list holds is not here,
# since an app may write one that asks for more.
ANY = {
  "::Hash" => %w[#key? #has_key? #include? #member? #except],
  "::String" => %w[#== #=== #eql?], "::Symbol" => %w[#== #===], "::Integer" => %w[#== #===], "::Float" => %w[#eql?], "::Regexp" => %w[#== #=== #eql?], "::Range" => %w[#== #eql?],
  "::NilClass" => %w[#===], "::TrueClass" => %w[#===], "::Kernel" => %w[#puts #print], "::IO" => %w[#puts #print #write #<<]
}.flat_map { |owner, names| names.map { ["#{owner}#{_1}", 0] } }.push(["::IO.write", 1], ["::IO.binwrite", 1]).freeze

# Where no row holds, though the samples gave one. What the last argument of
# ioctl must be hangs on the command: `io.ioctl(0x5451, 1)` takes a number,
# true, false, and nil as they are, and the samples try commands that fail
# with each of these.
NONE = [["::IO#ioctl", 1]].freeze

VALUES = Samples::VALUES.transform_values(&:call).freeze

def of?(part, value)
  return value.inspect == part["literal"] if part["literal"]
  return Object.const_get(part["class"]) === value if part["class"]
  return part["answers"].all? { value.respond_to?(_1) } if part["answers"]

  value.inspect == part["type"] && [nil, true, false].include?(value)
end

# The one method that all of the values answer and that no other sample of
# the type lacks, since a name says the same as `::String | ::_ToStr` and
# is what a body that calls it would ask.
def name_for(values, type)
  [*CONVERSIONS.keys, "coerce"].find do |name|
    values.all? { _1.respond_to?(name) } && (type.nil? || VALUES.each_value.all? { |value| type.call(value) == value.respond_to?(name) })
  end
end

# Whether a class holds every value of the other part, which may be one
# value: `0` among Integers. A type starts with the name of a class or an
# interface, by which its readers know it from the name of a method.
def within?(part, other)
  return false unless other["class"]
  return Object.const_get(other["class"]) === Integer(part["literal"], exception: false) if part["literal"]

  part["class"] && part["class"] != other["class"] && Object.const_get(part["class"]) < Object.const_get(other["class"])
end

def row_for(method, place, parts, back, all)
  return { method:, place:, asks: [], passes: [], any: true } if ANY.include?([method, place]) && all
  return if back.empty?

  passes = { "nil" => nil, "false" => false }.select { |name, _| back.include?(name) }.keys
  values = (back - %w[nil false]).map { VALUES.fetch(_1) }
  return if values.empty? || parts.nil?

  parts = parts.reject { %w[nil false].include?(_1["type"]) }
  added = CONVERSIONS.filter_map do |name, type|
    { "type" => type, "answers" => [name] } if values.any? { |value| parts.none? { of?(_1, value) } && value.respond_to?(name) }
  end
  # An object with that conversion alone has to come back too.
  added = added.select { |part| back.include?("only #{part["answers"].first}") }
  added << { "type" => "::Array[untyped]", "class" => "::Array" } if values.any? { |value| Array === value && parts.none? { of?(_1, value) } }
  whole = parts + added
  type = ->(value) { whole.any? { of?(_1, value) } }
  fits = values.all?(&type)
  name = name_for(values, fits ? type : nil)
  # What a plain object is of asks for nothing.
  return if name.nil? && (!fits || type.call(VALUES.fetch("object")))
  return { method:, place:, asks: [name], passes:, any: false } if name

  # A class that another part holds says nothing beside it.
  kept = whole.reject { |part| (whole - [part]).any? { |other| within?(part, other) } }
  { method:, place:, asks: [kept.map { _1["type"] }.uniq.sort.join(" | ")], passes:, any: false }
end

candidates = JSON.parse(File.read(ARGV.fetch(0))).group_by { _1["name"] }
runs = ARGV.drop(1).map { JSON.parse(File.read(_1)) }
rows = runs.map { |run| run["rows"].to_h { [[_1["method"], _1["place"]], _1] } }
written = (rows.map(&:keys).reduce(:&) - NONE).flat_map do |method, place|
  types = candidates.fetch(method).flat_map { _1["calls"] }.filter_map { |call| [call[place]] if place < call.size }.map(&:first)
  parts = types.any?(&:nil?) ? nil : types.flatten.uniq
  seen = rows.map { _1.fetch([method, place])["shapes"] }
  row = ->(shapes) do
    ways = seen.flat_map { _1.values_at(*shapes) }
    row_for(method, place, parts, ways.flat_map { _1["back"] }.uniq, ways.all? { _1["all"] })
  end
  # One row for every shape of the call, else one for each group of shapes
  # that ask the same: `5.upto(value)` with no block reads no argument.
  shapes = seen.map(&:keys).reduce(:&).sort
  whole = row.call(shapes)
  next [whole.merge(shapes:)] if whole

  shapes.group_by { row.call([_1]) }.filter_map { |found, those| found&.merge(shapes: those) }
end
missing = ANY - written.select { _1[:any] }.map { _1.values_at(:method, :place) }
warn "not every sample came back: #{missing.map { _1.join("/") }.join(", ")}" unless missing.empty?
warn "#{written.count { _1[:any] }} places take any value, #{written.count { !_1[:any] }} ask for something"
puts "{\"rubies\": #{runs.map { _1["ruby"] }.to_json}, \"places\": [", written.sort_by { [_1[:method], _1[:place]] }.map { "  #{_1.to_json}" }.join(",\n"), "]}"
