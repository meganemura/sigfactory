# frozen_string_literal: true

require "minitest/autorun"
require_relative "method_inputs"

class NullableUsesTest < Minitest::Test
  def test_nil_exits_union_and_caller
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p("#{root}/app/controllers")
      File.write("#{root}/app/controllers/sample.rb", <<~CODE)
        class Sample
          def fallback(x)
            return unless x
            x.strip
          end
          def color(x)
            case x
            when 1 then "blue"
            end
          end
          def empty; end
          def absent = nil
          def use(x)
            text = fallback(x)
            deliver(1, text)
            deliver(first: 1, second: color(x))
            text
          end
          def mixed(x) = x ? "ok" : redirect_to("/")
          def triple(x)
            return nil unless x
            mixed(x)
          end
          def unknown(x) = x ? "ok" : mysterious()
          def local(x)
            text = nil
            text = "yes" if x
            text
          end
          def no_else(x)
            "hi" if x
          end
        end
      CODE
      report = VerifiedChanges::MethodInputs.new.report(root)
      types = report[:summaries].to_h { [_1[:key].last, _1[:type]] }
      assert_equal({ fallback: "String?", color: "String?", empty: "nil", absent: "nil",
                     use: "String?", mixed: "String | Integer", triple: "(String | Integer)?",
                     local: "String?", no_else: "String?" }, types)
      assert_equal [[1, "String?"]], report[:sites].map { _1.values_at(:position, :type) }
      keywords = report[:nullable_uses].select { _1[:use] == :keyword_value }
      assert_equal [["second", "String?"]], keywords.map { _1.values_at(:keyword, :type) }
    end
  end

  def test_lean_rejects_dropping_nil
    code = <<~LEAN
      import MethodInput
      open MethodInput
      def wrong := widen .text nilResult (by decide)
    LEAN
    err = assert_raises(RuntimeError) { Constructor.verify(code, models: VerifiedChanges::MethodInputs::MODELS) }
    assert_includes err.message, "false"
  end
end
