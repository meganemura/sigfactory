# frozen_string_literal: true

# Run ruby PATH before bin/probe -j 2 PATH. Each variant must run alone
# because a single unknown definer can invalidate the whole project.
# SIGFACTORY_KEY_CASE: positional, keyword, control, each, each_pair, to_h.
variant = ENV.fetch("SIGFACTORY_KEY_CASE", "positional")
iterator = %w[each each_pair to_h].include?(variant)
extra = {
  "positional" => ", ignored = names[:define_method] = true",
  "keyword" => ", ignored: (names[:define_method] = true)",
  "control" => ""
}.fetch(iterator ? "control" : variant)
source = <<~RB
  class Box
    def title = "ok"
    def label = title
  end
  class Helper
    def install = swap({to_s: 1})
    def swap(names#{extra})
      #{iterator ? "other = names.#{variant} { |k, v| [k, v] }; other[:define_method] = true" : ""}
      kept = names.to_h { |key, _| [key, Module.instance_method(key)] }
      kept.each { |key, original| original.bind_call(Box, :title) { 1 } if key == :define_method }
    end
  end
RB
SHOP = { "write" => { "app/models/box.rb" => source } }.freeze
expected = %w[control to_h].include?(variant) ? "ok" : 1
CASES = [[variant, nil, expected.inspect, "Box#label"]].freeze

if $PROGRAM_NAME == __FILE__
  eval(source)
  abort unless Box.new.label == "ok"
  Helper.new.install
  actual = Box.new.label
  abort "#{variant}: #{actual.inspect}" unless actual == expected
  puts "#{variant}: #{actual.inspect}"
end
