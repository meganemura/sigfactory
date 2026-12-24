# frozen_string_literal: true

# The name `prepend` as a word (compared, an option of a library's method) and
# a `load` that a method of its class answers say nothing of the app's other
# methods. Each case but a control runs a module in ahead of Q#get by such a
# name, or a file with a def of it by such a load.
PLAIN = "class Q\n  def get = 1\nend\n"
LOUD = "module Loud\n  def get = \"x\"\nend\n"
RUNS = "Late.go; Q.new.get"

late = ->(body, before = "") { "#{PLAIN}#{LOUD}#{before}class Late\n  def self.go = #{body}\nend\n" }
FILE = "(require \"tempfile\"; Tempfile.create([\"q\", \".rb\"]) { |file| file.write(\"class Q; def get = %q(x); end\"); file.flush; Late.new.go(file.path) }; Q.new.get)"
loads = ->(body, before = "") { "#{PLAIN}#{before}class Late#{" < Base" if before.include?("class Base")}\n#{body}end\n" }
CASES = [
  ["control compared", late.call("\"prepend\" == Q.name"), RUNS],
  ["control an option of a library", late.call("Struct.new(:how, keyword_init: true).new(how: :prepend)"), RUNS],
  ["control a load of its own", loads.call("  def go(path) = load(path)\n\n  def load(path) = path\n"), FILE],
  ["send", late.call("Q.send(:prepend, Loud)"), RUNS],
  ["__send__ of a string", late.call("Q.__send__(\"prepend\", Loud)"), RUNS],
  ["public_send on a local", late.call("(kind = Q) && kind.public_send(:prepend, Loud)"), RUNS],
  ["send of prepend_features", late.call("Loud.send(:prepend_features, Q)"), RUNS],
  ["send with a splat", late.call("Q.send(:prepend, *[Loud])"), RUNS],
  ["send of the name and the module in one list", late.call("Q.send(*[:prepend, Loud])"), RUNS],
  ["send to each", late.call("[Q].each { |kind| kind.send(:prepend, Loud) }"), RUNS],
  ["the name that a comparison gives on", late.call("Q.send((\"prepend\" == \"a\") ? :include : :prepend, Loud)"), RUNS],
  ["an option of its own method, sent", late.call("mix(Q, how: :prepend)", "def mix(kind, how:) = kind.send(how, Loud)\n"), RUNS],
  ["an option of its own method, folded", late.call("Mix.on(Q, how: :prepend)", "class Mix\n  def self.on(kind, how:) = [kind, Loud].inject(how)\nend\n"), RUNS],
  ["an option of its own class", late.call("Mix.new(how: :prepend).on(Q)", "class Mix\n  def initialize(how:)\n    @how = how\n  end\n\n  def on(kind) = [kind, Loud].inject(@how)\nend\n"), RUNS],
  ["an option in a rest", late.call("Mix.on(Q, how: :prepend)", "class Mix\n  def self.on(kind, **options) = kind.public_send(options[:how], Loud)\nend\n"), RUNS],
  ["an option in a struct of the app", late.call("Mix.new(how: :prepend).then { |mix| Q.send(mix.how, Loud) }", "Mix = Struct.new(:how, keyword_init: true)\n"), RUNS],
  ["a list the name is in", late.call("%w[prepend].each { |how| Q.send(how, Loud) }"), RUNS],
  ["a load of Kernel's", loads.call("  def go(path) = load(path)\n"), FILE],
  ["a load of its own that runs super", loads.call("  def go(path) = load(path)\n\n  def load(path) = super\n"), FILE],
  ["a load of its own that is Kernel's by name", loads.call("  def go(path) = load(path)\n\n  def load(path) = Kernel.load(path)\n"), FILE],
  ["a load of its own on the class", loads.call("  def go(path) = load(path)\n\n  def self.load(path) = path\n"), FILE],
  ["a load on another object", loads.call("  def go(path) = Object.new.instance_exec { load(path) }\n\n  def load(path) = path\n"), FILE],
  ["a load of its own that is removed", loads.call("  def go(path) = load(path)\n\n  def load(path) = path\n  remove_method :load\n"), FILE],
  ["a load of its own that is removed by a list", loads.call("  def go(path) = load(path)\n\n  def load(path) = path\n  %i[load].each { |name| remove_method name }\n"), FILE],
  ["a load of its own that is Kernel's again", loads.call("  def go(path) = load(path)\n\n  def load(path) = path\n  define_method(:load, Kernel.instance_method(:load))\n"), FILE],
  ["a load of its own that another name replaces", loads.call("  def go(path) = load(path)\n\n  alias kept load\n  def load(path) = path\n  alias load kept\n"), FILE],
  ["a load of a module ahead", loads.call("  def go(path) = load(path)\n\n  def load(path) = path\n  prepend Ahead\n", "module Ahead\n  def load(path) = Kernel.load(path)\nend\n"), FILE],
  ["a load of a superclass that runs super", loads.call("  def go(path) = load(path)\n", "class Base\n  def load(path) = super\nend\n"), FILE]
].freeze
