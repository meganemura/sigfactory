# frozen_string_literal: true

require "minitest/autorun"
require_relative "method_inputs"

class AssignmentInputsTest < Minitest::Test
  def test_assignment_syntax_and_dispatch
    receiver = Object.new
    def receiver.[]=(_key, _value)
      :other
    end
    assert_equal "x", (receiver[0] = "x")
    assert_equal :other, receiver.[]=(0, "x")
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/sample.rb", <<~CODE)
        class Sample
          def value = "ok"
          def setter(obj) = obj.label = value
          def index(obj) = obj[:key] = "x"
          def explicit(obj) = obj.[]=(:key, "x")
          def safe(obj) = obj&.label = true
          def field = @flag = false
          def read = @flag
          def opaque = @flag = unknown
          def updated(obj)
            x = value
            obj[x = unknown] = x
          end
        end
      CODE
      report = VerifiedChanges::MethodInputs.new.report(root)
      types = report[:summaries].to_h { |s| [s[:key].last, s[:type]] }
      assert_equal({ value: "String", setter: "String", index: "String", field: "bool" }, types)
      assert_equal [:label=], report[:sites].map { _1[:callee] }
    end
  end
end
