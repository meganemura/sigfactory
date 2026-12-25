# frozen_string_literal: true

require_relative "test_helper"
require "open3"
require "tmpdir"

class OpenTypeTest < Minitest::Test
  # Each type with whether it is read as untyped, and whether it is a hint.
  CASES = {
    "untyped" => [true, false], "untyped?" => [true, false], "nil | untyped" => [true, false],
    "_May_need_label | untyped" => [true, true], "untyped | _May_need_label" => [true, true],
    "(_May_need_label | untyped)?" => [true, true], "_May_need_label | nil | untyped" => [true, true],
    "_May_need_label" => [false, false], "_May_need_label?" => [false, false],
    "Array[untyped]" => [false, false], "top | untyped" => [false, false], "top" => [false, false], "[untyped, untyped]" => [false, false]
  }.freeze

  def test_what_a_reader_of_signatures_calls_untyped
    CASES.each do |text, expected|
      type = RBS::Parser.parse_type(text)
      assert_equal expected, [Sigfactory::OpenType.untyped?(type), Sigfactory::OpenType.hint?(type)], text
    end
  end

  # What the counts call untyped rests on this: both checkers refuse nothing
  # there, and refuse a call on each other type of the table.
  def test_the_checkers_refuse_no_call_on_what_counts_as_untyped
    Dir.mktmpdir do |root|
      signatures = ["interface _May_need_label\n  def label: () -> untyped\nend\n"]
      CASES.each_key.with_index do |type, index|
        File.write("#{root}/desk#{index}.rb", <<~RUBY)
          class Desk#{index}
            def initialize(person) = @person = person
            def ask(person) = person.zork
            def give(person) = person
            def held = @person.zork
          end
          desk = Desk#{index}.new(nil)
          desk.ask(1)
          desk.give(nil).zork
          desk.give(1) + 1
        RUBY
        signatures << <<~RBS
          class Desk#{index}
            @person: #{type}
            def initialize: ((#{type}) person) -> void
            def ask: ((#{type}) person) -> untyped
            def give: (untyped person) -> (#{type})
            def held: () -> untyped
          end
        RBS
      end
      File.write("#{root}/desk.rbs", signatures.join)
      File.write("#{root}/Steepfile", "target :app do\n  check \"*.rb\"\n  signature \"desk.rbs\"\nend\n")
      expected = CASES.values.each_index.reject { CASES.values[_1].first }
      %w[steep scarp].each do |checker|
        out, = Open3.capture2e(checker, "check", chdir: root)
        refused = out.scan(/^desk(\d+)\.rb:/).flatten.map(&:to_i).uniq.sort
        assert_equal expected, refused, "#{checker}\n#{out}"
      end
    end
  end
end
