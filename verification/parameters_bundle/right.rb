# frozen_string_literal: true

# One copy of the shop a set of right uses, each of which runs: whatever
# `check` says of one is a false line, and the `wrong` calls show that the
# rule stands there. SHOP=<copy of the shop> ruby right.rb NAME writes it.
require "fileutils"
BOX = "class Tin\n  def caption = \"a\"\nend\n"
LATE = "class Late < StandardError\nend\n"
KLASS = ->(name, body, given, rest = "") { ["app/models/#{name.downcase}.rb", "class #{name}\n#{rest}  def go(x)\n    #{body}\n  end\n\n  def self.run = new.go(#{given})\nend\n"] }
RESCUE = "x.caption\n  rescue Late\n    nil"
WRONG = ["app/models/ra_wrong.rb", "class RaWrong\n  def one = Ra.new.go(5)\nend\n"]
SETS = {
  "rescue" => [KLASS.("Ra", RESCUE, "Tin.new"), KLASS.("Rb", RESCUE, "SimpleDelegator.new(Tin.new)"), KLASS.("Rc", "x.first.to_s\n  rescue KeyError\n    nil", "[]"), KLASS.("Rd", RESCUE, "Class.new(Tin).new"), WRONG],
  "ghost" => [KLASS.("Ra", RESCUE, "Ghost.new"), ["app/models/ghost.rb", "class Ghost\n  def method_missing(name, *) = raise(Late)\n  def respond_to_missing?(*) = true\nend\n"], WRONG],
  "hash" => [KLASS.("Ra", "RATES[x]", "Object.new", "  RATES = { \"a\" => 1 }.freeze\n\n"), KLASS.("Rb", "RATES.fetch(x, nil)", "Order", "  RATES = { \"a\" => 1 }.freeze\n\n"), KLASS.("Rc", "RATES.key?(x)", "nil", "  RATES = { \"a\" => 1 }.freeze\n\n"), KLASS.("Rd", "ROWS[x]", "[1, :a]", "  ROWS = %w[a b].index_by(&:to_sym).freeze\n\n"), ["app/models/ra_wrong.rb", "class RaWrong\n  def one = Ra.new.go(BasicObject.new)\nend\n"]],
  "stored" => [KLASS.("Ra", "@x = x\n    @x.caption", "Tin.new", "  def other = @x = \"\"\n\n"), KLASS.("Rb", "@x = x\n    @x.caption", "SimpleDelegator.new(Tin.new)", "  def other = @x = \"\"\n\n"), WRONG]
}.freeze
name = ARGV.fetch(0)
app = "/tmp/right-#{name}"
system("cp", "-a", ENV.fetch("SHOP"), app) unless File.exist?(app)
[["app/models/tin.rb", BOX], ["app/models/late.rb", LATE], ["config/sigfactory.rb", "Sigfactory.infer_types = true\n"], *SETS.fetch(name)].each { |path, text| File.write("#{app}/#{path}", text) }
File.write("#{app}/run.rb", SETS.fetch(name).map { File.basename(_1.first, ".rb").capitalize }.grep(/\AR.\z/).map { "p [:#{_1}, (#{_1}.run rescue $!)]\n" }.join)
