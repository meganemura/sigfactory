# frozen_string_literal: true

require "minitest/autorun"
require_relative "method_inputs"

class FallbackInputsTest < Minitest::Test
  def test_reuse_and_invalidation
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      path = "#{root}/app/sample.rb"
      source = <<~CODE
        class Sample
          def label(flag) = possible(flag) || default_label
          def nested(flag) = nil || possible(flag) || default_label
          def possible(flag) = flag ? "yes" : nil
          def default_label = "no"
          def unknown(flag) = flag || default_label
          def changed(flag)
            x = possible(flag)
            x || (x = unknown(flag))
            x
          end
        end
      CODE
      scan = VerifiedChanges::MethodInputs.new
      ["String", "String?", nil].zip(['"no"', "nil", "opaque"]).each do |expected, rhs|
        File.write(path, source.sub('"no"', rhs))
        types = scan.report(root)[:summaries].to_h { |s| [s[:key].last, s[:type]] }
        %i[label nested].each do |key|
          expected ? assert_equal(expected, types[key]) : refute(types.key?(key))
        end
        refute types.key?(:unknown)
        refute types.key?(:changed)
      end
    end
  end
end

require_relative "fallback_literals"

class FallbackLiteralsTest < Minitest::Test
  def test_unknown_left
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/sample.rb", <<~'CODE')
        x || false
        x || nil
        x || unknown
        x || 0
        x || ""
        x || "#{y}"
        x || true
      CODE
      report = VerifiedChanges::FallbackLiterals.check(root)
      assert_equal 7, report[:total]
      assert_equal 4, report[:positive]
    end
  end
end
