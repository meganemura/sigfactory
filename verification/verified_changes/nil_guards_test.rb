# frozen_string_literal: true

require "minitest/autorun"
require_relative "nil_guards"

class NilGuardsTest < Minitest::Test
  def test_checked_uses
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/sample.rb", <<~'CODE')
        class Sample
          def maybe(flag)
            "text" if flag
          end
          def live(flag)
            x = maybe(flag)
            return if x.nil?
            y = 1
            x.upcase
            x = nil
            x.downcase
          end
          def stale(x)
            return if x.nil?
            x = nil if rand
            x.strip
          end
          def joined(x)
            count = 0 if x.nil?
            show(x)
          end
          def opposite(x)
            x.nil? && show(x)
          end
          def short
            x = request.referrer
            x = "/" if x.nil? || x.empty?
            show(x)
          end
          def negated(x)
            !x.nil? && x.size
          end
          def arms(x)
            if x.nil?
              show(x)
            else
              show(x)
            end
          end
          def captured(x)
            cb = -> { x = nil }
            return if x.nil?
            cb.call
            x.upcase
          end
          def parent(rows)
            rows.map { |r| r.split(",") }.group_by { |_, label| child(label) }
          end
          def child(label)
            return "" if label.nil?
            label.strip
          end
        end
      CODE
      report = VerifiedChanges::NilGuards.new.check(root)
      by_name = report[:details].to_h { [_1[:method], _1] }
      assert_equal :summary, by_name[:live][:source]
      assert_equal :string, by_name[:live][:outcome]
      assert_equal 1, by_name[:live][:reads].size
      assert_equal :header, by_name[:short][:source]
      assert_equal 1, by_name[:short][:reads].size
      assert_equal :split, by_name[:child][:source]
      assert_equal :string, by_name[:child][:outcome]
      %i[negated arms].each { |key| assert_equal :non_nil, by_name[key][:outcome] }
      %i[stale joined opposite captured].each { |key| assert_empty by_name[key][:reads] }
    end
  end

  def test_lean_refuses_a_changed_slot
    code = <<~LEAN
      import NilGuard
      def stale := NilGuard.narrow ⟨false, false, 0, [1, 0]⟩ (by decide)
    LEAN
    error = assert_raises(RuntimeError) do
      Constructor.verify(code, models: VerifiedChanges::MethodInputs::MODELS + ["NilGuard"])
    end
    assert_includes error.message, "false"
  end
end
