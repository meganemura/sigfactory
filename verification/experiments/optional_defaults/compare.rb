# frozen_string_literal: true

require "open3"

model = File.read(File.join(__dir__, "Defaults.lean")) + <<~LEAN
  open Defaults
  inductive Value where
    | number | lower | upper

  def label : Value → String
    | .number => "1"
    | .lower => "tea"
    | .upper => "TEA"

  def up : Init Value
    | .number => none
    | _ => some .upper

  def steps : List (Init Value) := [fun _ => some .lower, up, fun _ => some .number]

  #eval show IO Unit from do
    for start in [Value.number, Value.lower] do
      for a in [false, true] do
        for b in [false, true] do
          for c in [false, true] do
            IO.println (((run steps [a, b, c] start).map label).getD "failed")
LEAN
log, status = Open3.capture2e("lean", "--stdin", stdin_data: model, chdir: File.expand_path("../../lean", __dir__))
abort log unless status.success?
expected = log.lines.map(&:strip)
abort log unless expected.size == 16

def keywords(value, a: (value = "tea"), b: (value = value.upcase), c: (value = 1))
  value
end

def positional(value, a = (value = "tea"), b = (value = value.upcase), c = (value = 1))
  value
end

def observe
  yield.to_s
rescue NoMethodError => error
  raise unless error.name == :upcase && error.receiver == 1

  "failed"
end

checked = 0
[1, "tea"].product([false, true], [false, true], [false, true]).each do |start, *mask|
  want = expected.shift
  supplied = %i[a b c].zip(mask).filter_map { |key, given| key if given }
  [nil, false, "other"].each do |argument|
    options = supplied.to_h { |key| [key, argument] }
    got = observe { keywords(start, **options) }
    abort "keywords #{[start, options, want, got].inspect}" unless got == want
    checked += 1

    next unless mask == mask.sort_by { |given| given ? 0 : 1 }

    args = Array.new(supplied.size, argument)
    got = observe { positional(start, *args) }
    abort "positional #{[start, args, want, got].inspect}" unless got == want
    checked += 1
  end
end
puts "#{checked} calls matched"
