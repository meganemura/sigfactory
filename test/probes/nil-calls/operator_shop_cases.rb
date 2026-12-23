# frozen_string_literal: true

# An operator on a value that may be nil takes the type that the other class
# gives: nil has no `>`, `+`, or `[]`, so such a call raises. An operator
# that something gives nil stays untyped.
SHOP = {
  "write" => {
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    # No boot runs this file, and nothing says when code may.
    "script/nil_operators.rb" => "class NilClass\n  def %(other) = :odd\nend\nNilClass.define_method(:<<) { |other| :odd }\n",
    "app/models/nil_sum.rb" => <<~RUBY
      class NilSum
        def count(on) = on == 1 ? 3 : nil
        def names(on) = on == 1 ? ["a", "b"] : nil
        def mixed(on) = on == 1 ? 3 : (on == 2 ? "b" : nil)
        def greater = count(1) > 2
        def not_greater = (count(2) > 2 rescue "raised")
        def added = count(1) + 1.5
        def added_to(other) = count(1) + other
        def counted
          number = count(1)
          number += 1.5
          number
        end
        def halved
          number = count(1)
          number /= 2.0 while number > 1
          number
        end
        def first_name = names(1)[0]
        def no_name = names(1)[9]
        def two_names = names(1)[0, 2]
        def name_at(place) = names(1)[place]
        def twice = mixed(2) * 2
        def largest = [count(1), 1].max { |a, b| a <=> b }
        def rest = count(1) % 2
        def rest_of_nil = count(2) % 2
        def shifted = count(2) << 1
      end
    RUBY
  }
}.freeze

# The value of a run, as sigfactory's process has no class of the app's.
CASES = [
  *{ "greater" => "true", "not_greater" => '"raised"', "added" => "4.5", "counted" => "4.5", "halved" => "0.75",
     "first_name" => '"a"', "no_name" => "nil", "two_names" => '["a", "b"]', "twice" => '"bb"', "largest" => "3", "rest" => "1",
     "added_to" => "4r", "name_at" => '["a", "b"]',
     # What the script gives nil, once something runs it.
     "rest_of_nil" => ":odd", "shifted" => ":odd" }.map { |name, value| [name, nil, value, "NilSum##{name}"] }
].freeze
