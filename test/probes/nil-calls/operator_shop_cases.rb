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
        def pushed_to_nil = names(2) << "c"
      end
    RUBY
  }
}.freeze

CASES = [
  *%w[greater not_greater added counted halved first_name no_name two_names twice largest rest].map { |name| [name, nil, "NilSum.new.#{name}", "NilSum##{name}"] },
  ["added_to", nil, "NilSum.new.added_to(1r)", "NilSum#added_to"],
  ["name_at", nil, "NilSum.new.name_at(0..1)", "NilSum#name_at"],
  # What the script gives, once something runs it.
  ["rest_of_nil", nil, ":odd", "NilSum#rest_of_nil"],
  ["pushed_to_nil", nil, ":odd", "NilSum#pushed_to_nil"]
].freeze
