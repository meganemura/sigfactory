# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "case_returns"

class CaseReturnsTest < Minitest::Test
  SOURCE = <<~SOURCE
    class Ticket
      def badge
        case priority
        when "high" then "red"
        when "low" then "green"
        else ""
        end
      end
    end
  SOURCE

  def scan(source)
    CaseReturns.scan("app/ticket.rb" => source)
  end

  def test_generic_key_and_empty_string
    found = scan(SOURCE).fetch("Ticket#badge")
    assert_equal %w[red green], found[:arms]
    assert_equal "", found[:fallback]
    assert_equal ["Flag#label"], scan(SOURCE.sub("Ticket", "Flag").sub("badge", "label")).keys
  end

  def test_incomplete_cases_and_nonlocal_exits_stay_out
    ['else ""', '"red"', 'case priority', 'def badge', 'when "low"'].zip(
      ["", "42", "case (return 42 if flag)", "def badge(x)", "when (return 1 if flag)"]
    ).each do |from, to|
      assert_empty scan(SOURCE.sub(from, to))
    end
    assert_empty scan(SOURCE + SOURCE)
    assert_empty scan(SOURCE.sub('"green"', 'yield; "green"'))
  end

  def test_only_one_complete_stable_definition
    key = "Ticket#badge"
    row = { "owner" => "::Ticket", "name" => "badge", "singleton" => false, "type" => "::String" }
    rounds = { "equal" => true, "methods" => [[row], [row]] }
    trace = { "rounds" => rounds }
    signature = ["() ?{ (?) -> untyped } -> ::String"]
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      Dir.mkdir("#{dir}/.sigfactory")
      File.write("#{dir}/app/ticket.rb", SOURCE)
      File.write("#{dir}/.sigfactory/results.json", JSON.generate(methods: [row]))
      assert_equal [key], CaseReturns.candidates(dir, trace, key => [signature]).keys
      assert_raises(RuntimeError) { CaseReturns.candidates(dir, trace, key => [signature, signature]) }
      assert_raises(RuntimeError) { CaseReturns.candidates(dir, trace, key => [["() -> ::String"]]) }
      rounds["methods"].first[0] = row.merge("type" => "::Integer")
      assert_empty CaseReturns.candidates(dir, trace, key => [signature])
    end
  end
end
