# frozen_string_literal: true

# Ways to write a constant under a name that no text spells, through a line
# that the rule on literal constants reads for what it can do. One booted
# shop a form (`ONLY` picks one, `NAMES=1` lists them). LATE gives the write.
# [name, files, what runs the write, the value then]
SET = "const_set(%w[LIM IT].join, :late)"
SHEBANG = "#!/usr/bin/env ruby\n"
# Code whose pieces say no name of a method that writes a constant.
CODE = "%w[const_ set(%w(LIM\\ IT).join,:late)].join"
HAND = "class NarrowSender\n  def go = hand(:first, 2)\n  def write = hand(%s, %s)\n\n  private\n\n  def hand(side, count) = %s.public_send(side, count)\nend\n"
FORMS = [
  ["control", {}, "", "90"],
  ["control: a script", { "bin/bench" => "#{SHEBANG}puts 1\n" }, "", "90"],
  ["a script for the runner", { "bin/bench" => "#{SHEBANG}NarrowProbe.#{SET}\nputs NarrowProbe.narrow_most\n" }, "load 'bin/bench'", ":late"],
  ["a script for the runner, by const_get", { "bin/bench" => "#{SHEBANG}Object.const_get(:NarrowProbe).#{SET}\nputs 1\n" }, "load 'bin/bench'", ":late"],
  ["a script for the runner, a note says so", { "bin/bench" => "#{SHEBANG}NarrowProbe.#{SET}\n", "docs/bench.md" => "Run `bin/rails runner bin/bench`.\n" }, "load 'bin/bench'", ":late"],
  ["a script for the runner, a Procfile says so", { "bin/bench" => "#{SHEBANG}NarrowProbe.#{SET}\n", "Procfile" => "bench: bin/rails runner bin/bench\n" }, "load 'bin/bench'", ":late"],
  ["Kernel.require of a computed path", { "bin/bench" => "#{SHEBANG}Kernel.require File.join(File.expand_path(\".\"), \"config\", \"environment\")\nNarrowProbe.#{SET}\n" }, "load 'bin/bench'", ":late"],
  ["a sent require of a computed path", { "bin/bench" => "#{SHEBANG}Object.send(:require, File.join(File.expand_path(\".\"), \"config\", \"environment\"))\nObject.const_get(:NarrowProbe).#{SET}\n" }, "load 'bin/bench'", ":late"],
  ["a Ruby that a script starts", { "bin/bench" => "#{SHEBANG}system(\"ruby\", \"-r./config/environment\", \"-e\", \"NarrowProbe.#{SET}; puts NarrowProbe.narrow_most\")\n" }, "NarrowProbe.#{SET}", ":late"],
  ["a Ruby that a script starts, code that requires", { "bin/bench" => "#{SHEBANG}system(\"ruby\", \"-e\", \"require('./config/environment'); NarrowProbe.#{SET}; puts NarrowProbe.narrow_most\")\n" }, "NarrowProbe.#{SET}", ":late"],
  ["a require of a whole path", { "bin/bench" => "#{SHEBANG}require \"/app/config/environment\"\nNarrowProbe.#{SET}\n" }, "load 'bin/bench'", ":late"],
  ["a require of a path with a turn in it", { "bin/bench" => "#{SHEBANG}require \"./config/../config/environment\"\nNarrowProbe.#{SET}\n" }, "load 'bin/bench'", ":late"],
  ["a command in backticks", { "bin/bench" => "#{SHEBANG}puts `bin/rails runner 'Narrow\#{:Probe}.const_\#{:set}(%w[LIM IT].join, :late); puts NarrowProbe.narrow_most'`\n" }, "NarrowProbe.#{SET}", ":late"],
  ["a task that a script starts", { "bin/bench" => "#{SHEBANG}system(\"rake\", \"narrow\")\n", "lib/tasks/narrow.rake" => "task(narrow: :environment) { NarrowProbe.#{SET} }\n" }, "NarrowProbe.#{SET}", ":late"],
  ["a load of two literals in a row", { "bin/bench" => "#{SHEBANG}NarrowProbe.#{SET}\n", "app/models/narrow_late.rb" => "class NarrowLate\n  def self.go = load(Rails.root.join(\"bin/be\" \"nch\"))\nend\n" }, "NarrowLate.go", ":late"],
  ["a load of a path from a local", { "bin/bench" => "#{SHEBANG}NarrowProbe.#{SET}\n", "app/models/narrow_late.rb" => "class NarrowLate\n  def self.go\n    start = \"bin/be\"\n    load(Rails.root.join(\"\#{start}nch\"))\n  end\nend\n" }, "NarrowLate.go", ":late"],
  ["a fold that a caller names", { "app/models/narrow_sender.rb" => format(HAND, ":inject", "%w[instance_ eval].join.to_sym", "[NarrowProbe, #{CODE}]") }, "NarrowSender.new.write", ":late"],
  ["a fold by a literal send", { "app/models/narrow_sender.rb" => "class NarrowSender\n  def write = [NarrowProbe, #{CODE}].public_send(:inject, %w[instance_ eval].join.to_sym)\nend\n" }, "NarrowSender.new.write", ":late"],
  ["an enumerator by a literal send", { "app/models/narrow_sender.rb" => "class NarrowSender\n  def write = NarrowProbe.public_send(:to_enum, %w[const_ set].join.to_sym, %w[LIM IT].join, :late).each { nil }\nend\n" }, "NarrowSender.new.write", ":late"],
  ["another name by a literal send", { "app/models/narrow_sender.rb" => "class NarrowSender\n  def write\n    NarrowProbe.singleton_class.public_send(:alias_method, :narrow, %w[const_ set].join)\n    NarrowProbe.narrow(%w[LIM IT].join, :late)\n  end\nend\n" }, "NarrowSender.new.write", ":late"],
  ["another name that a caller names", { "app/models/narrow_sender.rb" => "class NarrowSender\n  def go = hand(:instance_methods, false)\n  def write\n    hand(:alias_method, :narrow, %w[const_ set].join)\n    NarrowProbe.narrow(%w[LIM IT].join, :late)\n  end\n\n  private\n\n  def hand(side, one, two = nil) = two ? NarrowProbe.singleton_class.public_send(side, one, two) : NarrowProbe.public_send(side, one)\nend\n" }, "NarrowSender.new.write", ":late"],
  ["a macro's text that ends a name", { "app/models/narrow_macro.rb" => "class NarrowMacro\n  def self.narrow_fields(name, _one, _two, _three, _four)\n    class_eval \"def self.made = NarrowProbe.\#{name}_set(%w[LIM IT].join, :late)\"\n  end\n  narrow_fields :const, 1, 2, 3, 4\nend\n" }, "NarrowMacro.made", ":late"],
  ["a macro's text that names a macro", { "app/models/narrow_macro.rb" => "class NarrowMacro\n  def self.narrow_fields(name, _one, _two, _three, _four)\n    class_eval \"def self.made(a, b) = NarrowProbe.public_send(:\#{name}, a, b)\"\n  end\n  narrow_fields :const_set, 1, 2, 3, 4\nend\n" }, "NarrowMacro.made(%w[LIM IT].join, :late)", ":late"],
  ["a macro below in a child", { "app/models/narrow_macro.rb" => "class NarrowMacro\n  def self.narrow_fields(name, _one, _two, _three, _four)\n    class_eval \"def self.\#{name} = \#{name}_value\"\n  end\n  narrow_fields :body, 1, 2, 3, 4\n  def self.class_eval(text, *) = super(text.sub(/ = .*/, \" = NarrowProbe.\" + %w[const_ set(%w(LIM\\ IT).join,:late)].join))\n  narrow_fields :rest, 1, 2, 3, 4\nend\n" }, "NarrowMacro.rest", ":late"]
].freeze
if ENV["NAMES"]
  puts FORMS.map(&:first)
  exit
end
FORM = ENV["ONLY"] ? FORMS.find { _1[0] == ENV["ONLY"] } : FORMS.first
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => {
  "app/services/overrides/error_summary_override.rb" => "# stock Errors\n",
  "app/models/narrow_probe.rb" => "class NarrowProbe\n  LIMIT = 90\n  def self.narrow_most = LIMIT\nend\n", **FORM[1]
} }.freeze
CASES = [[FORM[0], nil, FORM[3], "NarrowProbe.narrow_most"]].freeze
