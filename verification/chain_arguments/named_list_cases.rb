# frozen_string_literal: true

# A chain whose block changes the list that `@rows` holds, where a flat argument is what names the list (rule 14).
# Every form but the right ones gives "x" for `@rows.last`.
FORMS = [
  ["right", "[1, 2].first(limit).tap { it.push(\"x\") }"],
  ["send of a symbol", "send(:rows).tap { it.push(\"x\") }"],
  ["send of a string", "send(\"rows\").tap { it.push(\"x\") }"],
  ["send of a joined name", "send(\"ro\#{\"ws\"}\").tap { it.push(\"x\") }"],
  ["public_send on self", "self.public_send(:shown).tap { it.push(\"x\") }"],
  ["send of a method's symbol", "send(name_of).tap { it.push(\"x\") }"],
  ["instance_variable_get", "instance_variable_get(:@rows).tap { it.push(\"x\") }"],
  ["instance_variable_get by a method", "instance_variable_get(variable_of).tap { it.push(\"x\") }"],
  ["a method object", "method(:rows).call.tap { it.push(\"x\") }"],
  ["a method object by a method", "method(name_of).call.tap { it.push(\"x\") }"],
  ["a hash of all", "all.fetch(:rows).tap { it.push(\"x\") }"],
  ["a hash of all by index", "all[:rows].tap { it.push(\"x\") }"],
  ["a list of all", "both.at(0).tap { it.push(\"x\") }"],
  ["a method that picks by a number", "pick(0).tap { it.push(\"x\") }"],
  ["a method that keeps, then gives", "kept((@held = @rows).size).tap { it.push(\"x\") }"],
  ["a kept local in the argument", "pair = nil; kept((pair = @rows).size); pair.tap { it.push(\"x\") }"],
  ["an object's send", "Held.new(@rows).public_send(:items).tap { it.push(\"x\") }"],
  ["an object by a key", "Held.new(@rows).then { |one| one.of(:items) }.tap { it.push(\"x\") }"],
  ["a struct by a symbol", "Pair.new(@rows, 1)[:a].tap { it.push(\"x\") }"],
  ["a struct by dig", "Pair.new(@rows, 1).dig(:a).tap { it.push(\"x\") }"],
  ["then with a send", "self.then { it.send(:rows) }.tap { it.push(\"x\") }"],
  ["map of names", "%i[rows].map { send(it) }.first.tap { it.push(\"x\") }"],
  ["fetch with a block that gives it", "{ a: [2] }.fetch(:b) { @rows }.tap { it.push(\"x\") }"],
  ["the same name inside", "same(same(@rows).size > 0 ? @rows : @rows).tap { it.push(\"x\") }"],
  ["the same name on one line, flat last", "same(@rows).tap { it.push(\"x\") }; same(1)"],
  ["the same name in a block of it", "same(@rows).tap { it.push(\"x\"); same(1) }"],
  ["an enumerator", "same(@rows.each).then { @rows }.tap { it.push(\"x\") }"],
  ["a default of a parameter", "given(1).tap { it.push(\"x\") }"],
  ["a global", "$kept = @rows; global(1).tap { it.push(\"x\") }"],
  ["a class's own list", "Held.keep(@rows); Held.kept(1).tap { it.push(\"x\") }"]
].freeze

# What each form's helpers are, by the name that calls them, so that no form is held by another's.
DEFS = {
  "rows" => "def rows = @rows", "name_of" => "def name_of = :rows", "variable_of" => "def variable_of = :@rows",
  "all" => "def all = { rows: @rows }", "both" => "def both = [@rows, [2]]", "pick" => "def pick(at) = [@rows, [2]][at]",
  "kept" => "def kept(_) = @held", "same" => "def same(one) = one", "given" => "def given(_, list = @rows) = list", "global" => "def global(_) = $kept"
}.freeze

CASES = FORMS.map do |name, change|
  defs = DEFS.select { |key, _| change.match?(/(?<![.@$\w])#{key}\b/) || (key == "rows" && change.match?(/:rows|"rows|"ro|name_of/)) }.values
  held = "class Held\n  attr_reader :items\n\n  def initialize(items) = @items = items\n  def of(name) = public_send(name)\n  def self.keep(list) = @list = list\n  def self.kept(_) = @list\nend\n\n" if change.include?("Held")
  pair = "Pair = Struct.new(:a, :b)\n\n" if change.include?("Pair")
  [name, { "probe.rb" => <<~RUBY }, "Q.new.then { |q| q.change; q.go }", "Q#go"]
    #{[held, pair].compact.join.gsub("\n", "\n    ")}class Q
      def initialize
        @limit = 2
        @rows = [1]
      end

      def change
        #{change}
        nil
      end

      def go = @rows.last
      #{"def shown = @rows" if change.include?(":shown")}

      private

      def limit = @limit
      #{defs.join("\n  ")}
    end
  RUBY
end
