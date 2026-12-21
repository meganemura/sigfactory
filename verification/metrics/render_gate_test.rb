# frozen_string_literal: true

require_relative "../../test/test_helper"

class RenderGateTest < Minitest::Test
  def test_buffer_assumption
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p("#{dir}/app/views/exit")
      FileUtils.mkdir_p("#{dir}/app/controllers")
      File.write("#{dir}/app/controllers/exit_controller.rb", <<~CONTROLLER)
        class ExitController < ActionController::Base
          helper do
            def replace_buffer
              @output_buffer = ["x"]
            end
          end
        end
      CONTROLLER
      File.write("#{dir}/app/views/exit/check.html.erb", "<% replace_buffer %>")
      File.write("#{dir}/app/views/exit/control.html.erb", "ok")
      %w[facts rbs].each do |cmd|
        status, out, err = Shop.sigfactory(dir, cmd)
        assert_equal 0, status, [out, err].join
      end
      gate = Sigfactory::Workspace.new(dir).facts.expansions.fetch("plain_renders")
      assert_equal [{}], gate
      signature = File.read("#{dir}/sig/sigfactory/action_controller/instrumentation.rbs")
      owner = RBS::Parser.parse_signature(signature).last.first
      method = owner.members.find { |m| m.is_a?(RBS::AST::Members::MethodDefinition) && m.name == :render }
      first = method.overloads.first.method_type.type
      assert_equal "::String", first.return_type.to_s
      assert_empty first.required_keywords
      assert_empty first.required_positionals
      %i[template layout].each { |key| assert_equal "untyped", first.optional_keywords.fetch(key).type.to_s }
      assert_equal "untyped", method.overloads.last.method_type.type.return_type.to_s
      code = <<~CHECK
        require "action_controller/test_case"
        %w[control check].each do |name|
          c = ExitController.new
          c.set_request! ActionController::TestRequest.create(ExitController)
          c.set_response! ActionDispatch::TestResponse.new
          value = c.render(template: "exit/" + name, layout: false)
          puts String === value ? "string" : value.class
        end
      CHECK
      out, err, status = Open3.capture3(Shop::UNBUNDLED, "bundle", "exec", "rails", "runner", code,
                                        chdir: dir, unsetenv_others: true)
      assert status.success?, err
      assert_equal %w[string Array], out.split
    end
  end
end
