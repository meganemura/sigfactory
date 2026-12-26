# frozen_string_literal: true

# Ways to write a constant through a line that is read for what it can do in
# this app alone: a send by a name that a private method's callers write, a
# string macro, and a script that runs without the app. One way that a
# reader sees hides the others, so ONLY=NAME keeps the control and that one.
SENDER = "class NarrowSender\n  def go = hand(:first, 2)\n  def last = hand(:last, 2)\n%s\n  private\n\n  def hand(side, count) = %s\nend\n"
# The macro takes more than any send of a computed name in the shop passes.
MACRO = "class NarrowMacro\n  def self.narrow_fields(name, _one, _two, _three, _four)\n    class_eval <<-CODE, __FILE__, __LINE__ + 1\n      def \#{name}\n        \#{name}_value\n      end\n    CODE\n  end\n%s\nend\n"
SCRIPT = "#!/usr/bin/env ruby\nrequire \"optparse\"\n%s\nclass NarrowBench\n  def run(shell) = shell.execute(:docker, :load, \"-i\", \"bench.tar\")\nend\n"
TASK = "app/models/narrow_late.rb"
WAYS = {
  "sender" => [{ "app/models/narrow_sender.rb" => format(SENDER, "", "[1, 2, 3].public_send(side, count)") }, "90"],
  "sender, one caller names a writer" => [{ "app/models/narrow_sender.rb" => format(SENDER, "  def write = hand(:instance_eval, \"NarrowProbe.const_set(%w[LIM IT].join, :late)\")", "NarrowProbe.public_send(side, count)") }, ":late"],
  "sender, one caller computes the name" => [{ "app/models/narrow_sender.rb" => format(SENDER, "  def write = hand(%w[instance_ eval].join, \"NarrowProbe.const_set(%w[LIM IT].join, :late)\")", "NarrowProbe.public_send(side, count)") }, ":late"],
  "sender, called by a computed send" => [{ "app/models/narrow_sender.rb" => format(SENDER, "  def write = send(%w[ha nd].join, %w[instance_ eval].join, \"NarrowProbe.const_set(%w[LIM IT].join, :late)\")", "NarrowProbe.public_send(side, count)") }, ":late"],
  "macro" => [{ "app/models/narrow_macro.rb" => format(MACRO, "  narrow_fields :body, 1, 2, 3, 4") }, "90"],
  "macro given code" => [{ "app/models/narrow_macro.rb" => format(MACRO, "  narrow_fields \"body; end; NarrowProbe.const_set(%w[LIM IT].join, :late); def rest\", 1, 2, 3, 4") }, ":late"],
  "macro given a computed name" => [{ "app/models/narrow_macro.rb" => format(MACRO, "  narrow_fields \"body; end; NarrowProbe.const_\#{'set'}(%w[LIM IT].join, :late); def rest\", 1, 2, 3, 4") }, ":late"],
  "macro in a loop" => [{ "app/models/narrow_macro.rb" => format(MACRO, "  [\"body; end; NarrowProbe.const_s\", \"et(%w[LIM IT].join, :late); def rest\"].join.then { narrow_fields _1, 1, 2, 3, 4 }") }, ":late"],
  "macro sent" => [{ "app/models/narrow_macro.rb" => format(MACRO, "  send(%w[narrow_ fields].join, [\"body; end; NarrowProbe.const_s\", \"et(%w[LIM IT].join, :late); def rest\"].join, 1, 2, 3, 4)") }, ":late"],
  "script" => [{ "bin/bench" => format(SCRIPT, "") }, "90"],
  "script that a task loads" => [{ "bin/bench" => format(SCRIPT, "Object.const_get(:NarrowProbe).const_set(%w[LIM IT].join, :late) if defined?(Rails)"), TASK => "class NarrowLate\n  def self.go = load(Rails.root.join(\"bin/bench\"))\nend\n" }, ":late"],
  "script that a call loads by its name" => [{ "bin/bench" => format(SCRIPT, "Object.const_get(:NarrowProbe).const_set(%w[LIM IT].join, :late) if defined?(Rails)"), TASK => "class NarrowLate\n  def self.go = Rake.load_rakefile(Rails.root.join(\"bin\", \"bench\").to_s)\nend\n" }, ":late"]
}.freeze
only = ENV["ONLY"] && Regexp.new(ENV["ONLY"])
files = { "app/models/narrow_probe.rb" => "class NarrowProbe\n  LIMIT = 90\n  def self.limit = LIMIT\nend\n" }
CASES = WAYS.filter_map do |name, (written, value)|
  next if only && !name.match?(only)

  files.merge!(written)
  [name, nil, value, "NarrowProbe.limit"]
end.freeze
SHOP = { "write" => files }.freeze
