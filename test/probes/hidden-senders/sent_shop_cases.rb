# frozen_string_literal: true

# Ways to reach a private method by a name that no caller in the text writes:
# each runs `define_method(:size, -> { :odd })` through one whose callers all
# write a harmless name. One way that a reader sees hides the others, so
# ONLY=NAME keeps the control and that one. Run with Ruby alone, this file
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
  "public again by __send__" => "part = 'd_zz'\n    hand(ShelfZZ.new, ARGS, &:\"refuse\#{part}\")",
  "an alias of send" => "part = 'd_zz'\n    ShelfZZ.new.go_on(\"refuse\#{part}\", ARGS)",
  "an alias_method of send" => "part = 'd_zz'\n    ShelfZZ.new.go_on(\"refuse\#{part}\", ARGS)",
  "a delegator of send" => "part = 'd_zz'\n    ShelfZZ.new.go_on(\"refuse\#{part}\", ARGS)",
  "a delegate of send" => "part = 'd_zz'\n    ShelfZZ.new.go_on(\"refuse\#{part}\", ARGS)",
  "a define_method of send" => "part = 'd_zz'\n    ShelfZZ.new.go_on(\"refuse\#{part}\", ARGS)",
  "a delegate of send, called as it is" => "part = 'd_zz'\n    ShelfZZ.new.go_send(\"refuse\#{part}\", ARGS)",
  "an alias of an alias of send" => "part = 'd_zz'\n    ShelfZZ.new.go_on(\"refuse\#{part}\", ARGS)",
  "an alias of method" => "part = 'd_zz'\n    ShelfZZ.new.go_on(\"refuse\#{part}\").call(ARGS)",
  "an alias of __send__ by a computed name" => "part = 'd_zz'\n    ShelfZZ.new.go_on(\"refuse\#{part}\", ARGS)",
  "an alias of public on its class" => "part = 'd_zz'\n    ShelfZZ.open_up(:\"refuse\#{part}\")\n    ShelfZZ.new.refused_zz(ARGS)",
  "an alias of instance_method" => "part = 'd_zz'\n    ShelfZZ.pick(:\"refuse\#{part}\").bind_call(ShelfZZ.new, ARGS)",
  "an alias of tap that hands send" => "part = 'd_zz'\n    ShelfZZ.new.go_on(:send, \"refuse\#{part}\", ARGS)",
  "an alias of send in Kernel" => "part = 'd_zz'\n    ShelfZZ.new.go_on(\"refuse\#{part}\", ARGS)"
}.freeze
LEVEL = {
  "public again by send" => "send(:public)", "public again by __send__" => "__send__(:public)",
  "an alias of send" => "alias go_on send",
  "an alias_method of send" => "alias_method :go_on, :send",
  "a delegator of send" => "extend Forwardable\n  def_delegator :itself, :send, :go_on\n  public :go_on",
  "a delegate of send" => "delegate :send, to: :itself, prefix: :go_on\n  alias go_on go_on_send\n  public :go_on",
  "a define_method of send" => "define_method(:go_on, instance_method(:send))\n  public :go_on",
  "a delegate of send, called as it is" => "delegate :send, to: :itself, prefix: :go\n  public :go_send",
  "an alias of an alias of send" => "alias go_a send\n  alias go_on go_a",
  "an alias of method" => "alias go_on method",
  "an alias of __send__ by a computed name" => "alias_method :\"go_\#{'on'}\", :__send__",
  "an alias of public on its class" => "class << self\n    alias open_up public\n    public :open_up\n  end",
  "an alias of instance_method" => "class << self\n    alias pick instance_method\n  end",
  "an alias of tap that hands send" => "alias go_on public_send",
  "an alias of send in Kernel" => "::Kernel.module_eval { alias_method :go_on, :send }"
}.freeze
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
