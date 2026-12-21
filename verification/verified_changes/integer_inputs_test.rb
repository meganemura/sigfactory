# frozen_string_literal: true

require "minitest/autorun"
require_relative "method_inputs"

class IntegerInputsTest < Minitest::Test
  def test_integer_evidence_survives_calls_and_joins
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/sample.rb", <<~CODE)
        class Sample
          def base = 0xff
          def large = 100_000_000_000_000_000_000
          def maybe(x) = x ? base : nil
          def choose(x) = maybe(x) || -1
          def zero = 0
          def float = 1.25
          def ratio = 1r
          def opaque(x) = x ? unknown : 1
          def converted(x) = x.to_i
          def predicate(x) = !x
        end
      CODE
      result = VerifiedChanges::MethodInputs.new.report(root)
      types = result[:summaries].to_h { |s| [s[:key].last, s[:type]] }
      assert_equal({ base: "Integer", large: "Integer", maybe: "Integer?",
                     choose: "Integer", zero: "Integer" }, types)
    end
  end
end
