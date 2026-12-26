# frozen_string_literal: true

require "test_helper"
require "hegel"

# A group that MatchValues reads as always there has a value in every match,
# whatever the pattern and the text are, and where it has one, it is never
# shorter than MatchedSizes says.
class MatchValuesPropertyTest < Minitest::Test
  include Hegel::Syntax::Methods

  ATOMS = ["a", "b", "\\(", "[(|]", "[^a]", ".", "\\|"].freeze
  OPENS = ["(", "(", "(?:", "(?=", "(?!", "(?>"].freeze
  # Ruby's own matcher runs out of memory on some brackets that may match
  # nothing without end, so only an atom gets a `*`.
  TIMES = ["", "", "", "?", "{0,2}", "{1,2}", "??"].freeze

  def pattern(tc, depth)
    sides = Array.new(tc.draw(integers(min_value: 1, max_value: 2))) do
      Array.new(tc.draw(integers(min_value: 0, max_value: 2))) do
        one = depth.positive? && tc.draw(booleans) ? "#{tc.draw(sampled_from(OPENS))}#{pattern(tc, depth - 1)})" : "#{tc.draw(sampled_from(ATOMS))}#{tc.draw(sampled_from(["", "", "*", "+"]))}"
        one.end_with?("*", "+") ? one : "#{one}#{tc.draw(sampled_from(TIMES))}"
      end.join
    end
    sides.join("|")
  end

  def test_a_group_read_as_always_there_is_in_every_match
    Hegel.test(test_cases: 1000) do |tc|
      source = pattern(tc, 3)
      regexp = begin
        $VERBOSE, was = nil, $VERBOSE
        Regexp.new(source)
      rescue RegexpError
        nil
      ensure
        $VERBOSE = was
      end
      next unless regexp

      text = Array.new(tc.draw(integers(min_value: 0, max_value: 5))) { tc.draw(sampled_from(["a", "b", "(", "|"])) }.join
      found = regexp.match(text) or next
      (1..found.size - 1).each do |number|
        if (size = found[number]&.size)
          assert_operator size, :>=, Sigfactory::MatchedSizes.least(source, number), "group #{number} of #{source} on #{text.inspect}"
        end
        next unless Sigfactory::MatchValues.always?(source, number)

        refute_nil found[number], "group #{number} of #{source} on #{text.inspect}"
      end
    end
  end
end
