# frozen_string_literal: true

# An iterator that runs its block on another object, given its name in a way
# that no def spells: the call in its block then reaches the public giveN.
RUNS = "class RunN\n  def initialize(k) = @k = k\nWAY\nend\n"
WAYS = {
  "a def (control, untyped)" => "  def each(&b) = @k.instance_exec(&b)",
  "a computed definer" => "  %w[each].each { |name| define_method(name) { |&b| @k.instance_exec(&b) } }",
  "def_delegator" => "  extend Forwardable\n  def_delegator :itself, :over, :each\n  def over(&b) = @k.instance_exec(&b)",
  "delegate" => "  delegate :each, to: :inner\n  def inner = Class.new { def initialize(k) = @k = k\n    alias_method :each, :then\n    def then = 1 }.new(@k)",
  "method_missing" => "  def method_missing(name, &b) = @k.instance_exec(&b)\n  def respond_to_missing?(*) = true",
  "a def on the object" => "  def self.made(k) = new(k).tap { |one| one.define_singleton_method(\"ea\" \"ch\") { |&b| k.instance_exec(&b) } }"
}
N = ->(text, n) { text.gsub("RunN", "Run#{n}") }
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => WAYS.each_with_index.flat_map { |(_, way), i| n = i + 1
  [["app/models/desk#{n}.rb", "class Desk#{n}\n  def self.run = give#{n}(\"a\")\n  def self.give#{n}(text) = text.to_s + \"b\"\nend\n"],
   ["app/models/run#{n}.rb", N.(RUNS.sub("WAY", way), n)],
   ["app/models/go#{n}.rb", "class Go#{n}\n  def self.go = Run#{n}.#{n == 6 ? "made" : "new"}(Desk#{n}).each { give#{n}(7) }\n  def self.give#{n}(x) = x\nend\n"]] }.to_h }.freeze
pick = ENV["ONLY"]&.to_i
SHOP["write"].select! { |p, _| p.match?(/\D#{pick}\.rb/) } if pick && !SHOP["write"].frozen?
CASES = WAYS.keys.each_with_index.map { |name, i| [name, nil, ":odd", "Desk#{i + 1}#self.give#{i + 1}(text)"] }.select { |c| pick.nil? || c.last.include?("Desk#{pick}#") }.freeze
