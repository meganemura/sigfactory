# frozen_string_literal: true

require "minitest/autorun"
require_relative "return_gaps"

class EarlyExitTest < Minitest::Test
  def test_exits_and_continuations
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p("#{root}/app/controllers")
      File.write("#{root}/app/controllers/demo.rb", <<~'CODE')
        class Demo
          def nested(a, b)
            if a
              return "first" unless b
              x = "second"
            else
              return "third"
            end
            x
          end

          def reuse_nested(a, b) = nested(a, b)

          def stopped(a)
            if a
              return "left"
            else
              return "right"
            end
            nil
          end

          def choose(n)
            case n
            when 1 then return "one"
            when 2 then "two"
            else "other"
            end
          end

          def controller(flag)
            return redirect_to("/") if flag
            redirect_to(root_path)
          end

          def fallthrough(flag)
            return "ok" if flag
          end

          def mixed(flag)
            return "ok" if flag
            redirect_to("/")
          end

          def overwrite(flag)
            x = "ok"
            if flag
              return x
            else
              x = nil
            end
            x
          end

          def hidden(xs)
            xs.each { return nil }
            "ok"
          end

          def anonymous(flag)
            return if flag
            "ok"
          end

          def no_default(n)
            case n
            when 1 then return "one"
            end
          end
        end
      CODE
      result = VerifiedChanges::ReturnGaps.new.inventory(root, control: true)
      assert_equal 0, result[:before].fetch(:proved, 0)
      proved = result[:rows].select { _1[:type] }.to_h { [_1[:name], _1[:type]] }
      assert_equal({ nested: "String", reuse_nested: "String", stopped: "String",
                     choose: "String", controller: "Integer" }, proved)
      assert_equal 11, result[:after].values.sum
    end
  end

  def test_lean_rejects_uncovered_path
    code = <<~LEAN
      import EarlyExit
      open MethodInput EarlyExit
      def invalid := checkedAs .text (close (fork (leave (text 1)) pass) (by decide))
    LEAN
    err = assert_raises(RuntimeError) { Constructor.verify(code, models: VerifiedChanges::MethodInputs::MODELS) }
    assert_includes err.message, "false"
  end
end
