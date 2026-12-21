# frozen_string_literal: true

require "minitest/autorun"
require_relative "argument_origins"

class ArgumentOriginsTest < Minitest::Test
  SOURCE = <<~RUBY
    class A
      def run(xs)
        xs.each { |x| pass(x) }
      end
      def pass(y)
        take(y)
      end
      def take(z)
        pass(z)
      end
    end
  RUBY

  def call(line, expression, name)
    column = SOURCE.lines[line - 1].index(expression)
    { "start" => { "line" => line, "column" => column },
      "end" => { "line" => line, "column" => column + expression.size },
      "kind" => "typed", "arguments" => [{ "type" => "untyped", "node" => "lvar" }],
      "method_decls" => ["::A##{name}"] }
  end

  def measure(first: 3, duplicate: false, changed: false)
    methods = { "pass" => "y", "take" => "z" }
    definitions = methods.map { |name, param| { "name" => name, "parameters" => [["req", param]] } }
    facts = { "namespaces" => [{ "name" => "A", "defined_methods" => definitions }] }
    rows = methods.map do |name, param|
      line = name == "pass" ? first : 6
      { "owner" => "::A", "method" => name, "parameter" => param,
        "reason" => "the value passed at app/a.rb:#{line} is untyped, so sigfactory leaves it untyped" }
    end
    calls = [call(3, "pass(x)", "pass"), call(6, "take(y)", "take"), call(9, "pass(z)", "pass")]
    calls << calls.first if duplicate
    calls.first["arguments"].first["type"] = "String" if changed
    document = { "files" => [{ "path" => "app/a.rb", "calls" => calls }] }
    texts = Object.new
    texts.define_singleton_method(:source) { |_| UntypedRoots::Source.new(SOURCE) }
    ArgumentOrigins.new(facts, document, texts).report(rows)
  end

  def test_forwarded_block
    report = measure
    assert_equal({ block: 1, parameter: 1 }, report[:direct])
    assert_equal({ block: 2 }, report[:terminal])
    assert_equal 2, report[:traced_slots]
  end

  def test_cycle
    assert_equal({ cycle: 2 }, measure(first: 9)[:terminal])
  end

  def test_inconclusive_matches
    assert_equal({ ambiguous: 2 }, measure(duplicate: true)[:terminal])
    assert_equal({ unmatched: 2 }, measure(changed: true)[:terminal])
  end
end
