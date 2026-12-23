# frozen_string_literal: true

# The ways of hidden_callers.rb that no other reader sees, in a booted app:
# each runs `define_method(:size, -> { :odd })` through a private method
# whose callers in the text all write a harmless name. In the form of
# bin/probe. `ruby shop_cases.rb` runs the same files with Ruby alone and
# prints what each card's size is then.
WAYS = {
  "control" => "ShelfZZ.new.go",
  "send of send" => "ShelfZZ.new.send(:send, \"refuse\#{'d_zz'}\", ARGS)",
  "public_send of send" => "part = 'd_zz'\n    ShelfZZ.new.public_send(:send, \"refuse\#{part}\", ARGS)",
  "send of method" => "part = 'd_zz'\n    ShelfZZ.new.send(:method, \"refuse\#{part}\").call(ARGS)",
  "try of send" => "part = 'd_zz'\n    ShelfZZ.new.try(:send, \"refuse\#{part}\", ARGS)",
  "strings beside each other" => "ShelfZZ.new.public_send(:send, 'refuse' 'd_zz', ARGS)",
  "send of enum_for" => "ShelfZZ.new.send(:enum_for, %w[refuse d_zz].join, ARGS).to_a",
  "& of a computed send" => "hand(ShelfZZ.new, %w[refuse d_zz].join, ARGS, &%w[se nd].join.to_sym)",
  "public again by send" => "part = 'd_zz'\n    hand(ShelfZZ.new, ARGS, &:\"refuse\#{part}\")",
  "public again by __send__" => "part = 'd_zz'\n    hand(ShelfZZ.new, ARGS, &:\"refuse\#{part}\")"
}.freeze
LEVEL = { "public again by send" => "send(:public)", "public again by __send__" => "__send__(:public)" }.freeze
only = ENV["ONLY"] && Regexp.new(ENV["ONLY"])
files = {}
rows = WAYS.each_with_index.filter_map do |(name, code), at|
  next if only && name != "control" && !name.match?(only)

  tag = ("a".ord + at).chr * 2
  fill = ->(text) { text.gsub("ZZ", tag.capitalize).gsub("zz", tag).gsub("ARGS", "%w[define_ method].join.to_sym, :size, -> { :odd }") }
  files[fill.("app/models/card_zz.rb")] = fill.("class CardZZ\n  def size = 1\nend\n")
  files[fill.("app/models/shelf_zz.rb")] = fill.("class ShelfZZ\n  def go\n    refused_zz(:first, :size, nil)\n    refused_zz(:last, :size, nil)\n  end\n\n  private\n\n  #{LEVEL[name]}\n  def refused_zz(side, name, value)\n    CardZZ.public_send(side, name, value)\n  end\nend\n")
  files[fill.("app/models/late_zz.rb")] = fill.("class LateZZ\n  def go\n    #{code}\n  end\n\n  def hand(*all) = yield(*all)\nend\n")
  [name, nil, name == "control" ? "1" : ":odd", fill.("CardZZ#size")]
end
tracking = File.expand_path("test/fixture/shop/vendor/tracking/tracking.rb", ENV.fetch("SIGFACTORY", Dir.pwd))
SHOP = { "write" => files.merge("vendor/tracking/tracking.rb" => File.readlines(tracking).grep_v(/on_load\(:action_mailer\)/).join) }.freeze
CASES = rows.freeze
if $PROGRAM_NAME == __FILE__
  require "active_support/all"
  files.each_value { eval(_1) } # rubocop:disable Security/Eval
  rows.each do |name, _, _, target|
    tag = target[/Card(\w+)/, 1]
    said = begin Object.const_get("Late#{tag}").new.go rescue $!.class end
    puts "#{name}: #{Object.const_get("Card#{tag}").new.size.inspect} #{said if said.is_a?(Class)}"
  end
end
