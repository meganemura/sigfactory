# frozen_string_literal: true

require "test_helper"

# The names that the block of a factory's attribute reads.
class FactoryNamesTest < Minitest::Test
  TEXT = <<~RUBY
    FactoryBot.define do
      factory :order do
        association(:customer)
        sequence(:number) { |n| "A" + n.to_s }
        transient { gift { nil } }
        note { gift&.message }
        buyer { customer }
        label { number }
        misspelled { custommer }
        others { wrapping }

        trait :wrapped do
          transient do
            wrapping { nil }
          end
          paper { wrapping }
          from { gift }
        end

        initialize_with { note.upcase }
        after(:build) { create_list }
      end

      factory :parcel do
        size { gift }
        given { note(1) }
      end
    end
  RUBY

  def answered(owner = "Evaluator")
    TEXT.lines.each_with_index.flat_map do |line, at|
      line.enum_for(:scan, /\w+/).map { $~ }.filter_map do |word|
        row = Sigfactory::Diagnostic.new(path: "a.rb", line: at + 1, column: word.begin(0), severity: "error", id: "Ruby::NoMethod", message: "Type `::FactoryBot::#{owner}` does not have method `#{word}`",
                                         model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
        "#{at + 1} #{word}" if Sigfactory::FactoryNames.new { TEXT }.answered?(row)
      end
    end
  end

  def test_a_name_that_a_definition_around_it_declares
    assert_equal ["6 gift", "7 customer", "8 number", "16 wrapping", "17 gift", "20 note"], answered
    assert_equal answered, answered("Decorator::AttributeHash")
    assert_empty answered("SyntaxRunner")
  end
end
