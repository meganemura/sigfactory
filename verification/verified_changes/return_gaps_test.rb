# frozen_string_literal: true

require "minitest/autorun"
require_relative "return_gaps"

class ReturnGapsTest < Minitest::Test
  def test_inventory_and_partial_contracts
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p("#{root}/app/controllers")
      File.write("#{root}/app/controllers/demo.rb", <<~'CODE')
        def outside = "top"
        class Demo
          def initial(xs) = xs.join
          def literal = "hello"
          def greeting(name) = "hello #{name}"
          def show = redirect_to(root_path, notice: "ok")
          def via = show
          def explicit = redirect_to("/", status: status)
          def unknown = redirect_to(params)
          def spread(opts) = redirect_to("/", **opts)
          def conflict(flag) = flag ? show : literal
          def same(flag) = flag ? greeting("a") : literal
          def duplicate = "a"
          def duplicate = "b"
          def empty; end
          def early(flag)
            return nil if flag
            "late"
          end
        end
      CODE
      report = VerifiedChanges::ReturnGaps.new.inventory(root)
      assert_equal 15, report[:definitions]
      assert_equal 1, report[:before][:proved]
      assert_equal 6, report[:after][:proved]
      assert_equal({ "Integer" => 2, "String" => 4 }, report[:types])
      assert_equal 2, report[:after][:duplicate_definition]
      assert_equal 3, report[:after][:redirect_preconditions]
      assert_equal 1, report[:after][:unresolved_branch]
      assert_equal 1, report[:after][:early_exit]
      assert_equal report[:definitions], report[:after].values.sum
    end
  end
end
