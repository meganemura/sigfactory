# frozen_string_literal: true

require "minitest/autorun"
require_relative "method_inputs"

class MethodInputsTest < Minitest::Test
  def test_dependency_order_and_invalidation
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      path = "#{root}/app/sample.rb"
      scan = VerifiedChanges::MethodInputs.new
      source = <<~CODE
        class Sample
          def run(xs)
            text = wrapper(xs)
            deliver(1, text)
            deliver(self.normalize(xs))
            text = nil
            deliver(text)
          end

          def wrapper(xs)
            return normalize(xs)
          end

          def normalize(xs)
            if xs.empty?
              " x ".strip
            else
              xs.join
            end
          end
        end
      CODE
      File.write(path, source)
      report = scan.report(root)
      assert_equal 2, report[:methods]
      assert_equal 1, report[:reused_returns]
      assert_equal [1, 0], report[:sites].map { _1[:position] }
      File.write(path, source.sub("xs.join", "nil"))
      changed = scan.report(root)
      assert_equal ["String?", "String?"], changed[:summaries].map { _1[:type] }
      assert_equal ["String?", "String?"], changed[:sites].map { _1[:type] }
      File.write(path, source.sub("xs.join", "unknown_result"))
      changed = scan.report(root)
      assert_empty changed[:summaries]
      assert_empty changed[:sites]
    end
  end

  def test_ambiguous_recursive_and_early_returns
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/sample.rb", <<~CODE)
        class Sample
          def a = b
          def b = a
          def maybe(xs)
            return nil if xs.empty?
            xs.join
          end
          def duplicate(xs) = xs.join
          def duplicate(xs) = nil
          def run(xs)
            deliver(a, maybe(xs), duplicate(xs), other.normalize(xs))
          end
        end
        class Other
          def normalize(xs) = xs.join
        end
      CODE
      report = VerifiedChanges::MethodInputs.new.report(root)
      assert_equal 2, report[:methods]
      assert_equal [[1, "String?"]], report[:sites].map { _1.values_at(:position, :type) }
    end
  end
end
