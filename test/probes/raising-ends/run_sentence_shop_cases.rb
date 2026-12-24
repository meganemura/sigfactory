# frozen_string_literal: true

# A string that a text runs mixes in what a method gives, and the raise of a
# Thread returns nil once the thread has ended.
SHOP = {
  "write" => {
    "app/models/rt_plain.rb" => "module RtPlain\n  def rtplain(flag = false) = flag ? \"a\" : raise(ArgumentError, \"x\")\nend\n",
    "app/models/rt_user.rb" => "class RtUser\n  include RtPlain\nend\n",
    "lib/rt_text.rb" => "module RtText\n  SAID = \"include rtplain_module\"\n  def self.run = Thread.class_eval(\"\#{SAID}; self\")\nend\nclass Thread\n  def self.rtplain_module = RtPlain\nend\n"
  }
}.freeze
CASES = [
  ["RT1 a sentence that is run", nil, "load(\"lib/rt_text.rb\"); RtText.run; Thread.new {}.tap(&:join).rtplain", "RtPlain#rtplain"]
].freeze
