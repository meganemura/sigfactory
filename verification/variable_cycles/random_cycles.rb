# frozen_string_literal: true

# Runs the rounds of random cycles of instance variables through Results of CHECKOUT, with several writes on a line, and says where they end with a
# type on a variable that a write without one reaches.
#
#   CHECKOUT=<sigfactory> bundle exec ruby random_cycles.rb [COUNT] [apart|line|owners]
require "#{ENV.fetch("CHECKOUT")}/lib/sigfactory/results"
R = Sigfactory::Results
COUNT = (ARGV[0] || 5000).to_i
SHAPE = ARGV[1] || "line"
WAITS = R.respond_to?(:waiting_rows)
PATH = "app/models/parcel.rb"
NAMES = %w[@a @b @c].freeze
# "" hands the variable on, "make" gives an Integer once it has a type, "any" never has a type, and the others are written out.
KINDS = ["", "make", "any", "::Integer", "::String"].freeze
random = Random.new(3)
found = Hash.new { |hash, key| hash[key] = [] }
COUNT.times do
  owners = SHAPE == "owners" ? ["::Up", "::Low"] : ["::Up"]
  writes = Array.new(random.rand(2..6)) do |at|
    line = SHAPE == "line" ? random.rand(1..3) : at + 1
    { name: NAMES.sample(random:), line:, read: NAMES.sample(random:), kind: KINDS.sample(random:), owner: owners.sample(random:) }
  end
  reads = writes.filter_map { [PATH, _1[:line], _1[:name], _1[:read]] if ["", "make", "any"].include?(_1[:kind]) }
  related = SHAPE == "owners" ? { "::Up" => ["::Low"], "::Low" => ["::Up"] } : {}
  up = { "::Up" => [], "::Low" => ["::Up"] }
  check = lambda do |rows|
    writes.map do |each|
      row = [each[:owner], *up.fetch(each[:owner])].filter_map { |owner| rows.find { _1.owner == owner && _1.name == each[:read] } }.first
      type = { "" => row&.type || "untyped", "make" => row&.type ? "::Integer" : "untyped", "any" => "untyped" }.fetch(each[:kind], each[:kind])
      R::Assignment.new(path: PATH, line: each[:line], owner: each[:owner], name: each[:name], type:, within: "ship", singleton: false, built: false)
    end
  end
  after = lambda do |rows, waits|
    given = check.(rows)
    before = waits ? R.waiting_rows(rows, given, reads, related) : rows
    R.variables(given, reads:, before:, related:, **(SHAPE == "owners" ? { ancestors: up } : {}))
  end
  rows = []
  plain = []
  25.times.find { (more = after.(plain, false)) == plain || !(plain = more) }
  ended = 25.times.find { (more = after.(rows, WAITS)) == rows || !(rows = more) }
  next found[:unsettled] << writes unless ended

  found[:ended] << writes
  found[:not_plain] << [writes, rows] if after.(rows, false) != rows
  # A write with no type may hand on anything, unless what it reads never gets a value.
  bad = check.(rows).find do |write|
    write.type == "untyped" && rows.any? { |row| row.name == write.name && row.type } &&
      writes.any? { _1[:name] == write.name && _1[:line] == write.line && _1[:kind] == "any" }
  end
  found[:hole] << [writes, rows] if bad
  found[:hole_by_waiting] << [writes, rows] if bad && plain.map(&:type) != rows.map(&:type)
end
puts found.transform_values(&:size).inspect
(WAITS ? found[:hole_by_waiting] : found[:hole]).min_by(4) { _1[0].size }.each { |writes, rows| puts writes.map { "  line #{_1[:line]}: #{_1[:owner]} #{_1[:name]} = #{_1[:kind].empty? ? _1[:read] : "#{_1[:kind]}(#{_1[:read]})"}" }, rows.map { "    #{_1.owner} #{_1.name}: #{_1.type || _1.reason[0, 70]}" }, "" }
