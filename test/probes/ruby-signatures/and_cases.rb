# frozen_string_literal: true

# Both checkers read `&` on a value that is true or false as false alone.
bodies = ["3.odd? & true", "3.odd?.&(true)", "[1].include?(1) & [2].include?(2)", "(self != nil) & true", "(3.odd? || nil) & true",
          "ok = true; ok &= 3.odd?; ok", "[3.odd? & true, 1].first", "{ a: 3.odd? & true }", "@seen = 3.odd? & true; @seen",
          "kept(3.odd? & true)", "(3.odd? & 5.odd?) ? 1 : nil", "return 'none' unless 3.odd? & 5.odd?; 1",
          "3.odd? ^ false", "2.odd? | true", "nil & true", "2.odd? & true"]
source = "class Both\n#{bodies.map.with_index { |text, i| "  def read#{i}; #{text}; end\n" }.join}  private def kept(value) = value\nend\n"
CASES = bodies.map.with_index { |text, i| [text, source, "Both.new.read#{i}", "Both#read#{i}"] }.freeze
