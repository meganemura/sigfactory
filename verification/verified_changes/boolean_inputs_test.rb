# frozen_string_literal: true

require "minitest/autorun"
require_relative "method_inputs"

class BooleanInputsTest < Minitest::Test
  def test_nullable_and_fallback_paths
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/sample.rb", <<~CODE)
        class Sample
          def flag(x) = x ? true : false
          def maybe(x) = x ? false : nil
          def label(x) = maybe(x) || "missing"
          def nested(x) = label(x) || nil
          def opaque(x) = x ? true : unknown
          def mixed(x)
            return "ok" if x
            false
          end
        end
      CODE
      result = VerifiedChanges::MethodInputs.new.report(root)
      types = result[:summaries].to_h { |s| [s[:key].last, s[:type]] }
      assert_equal "bool", types[:flag]
      assert_equal "bool?", types[:maybe]
      assert_equal "String | bool", types[:label]
      assert_equal "(String | bool)?", types[:nested]
      assert_equal "String | bool", types[:mixed]
      refute types.key?(:opaque)
    end
  end
end
