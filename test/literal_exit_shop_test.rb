# frozen_string_literal: true
# A discarded overload choice cannot change a subsequent unconditional
# result. A local that escapes the choice holds what any of them gives.
require_relative "test_helper"

class LiteralExitShopTest < Minitest::Test
  def test_independent_literal
    checker = ENV["SIGFACTORY_CHECKER"]
    skip unless Sigfactory::ScarpProject.available?
    ENV["SIGFACTORY_CHECKER"] = "scarp"
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "app/controllers/messages_controller.rb"), <<~'APP')
        class MessagesController < ActionController::Base
          def render_to_body(*)
            ["x"]
          end

          def label
            count = Integer("1", exception: params[:strict])
            "inbox/#{count}"
          end

          def fixed
            Integer("1", exception: params[:strict])
            "fixed"
          end

          def earlier(value)
            Integer("1", exception: params[:strict])
            return value if params[:other]
            "fixed"
          end

          def ordinal
            Integer("1", exception: params[:strict])
            42
          end

          def fraction
            Integer("1", exception: params[:strict])
            0.5
          end

          def marker
            Integer("1", exception: params[:strict])
            :ready
          end

          def publish
            count = Integer("1", exception: params[:strict])
            redirect_to "/inbox/#{count}"
          end

          def preview
            count = Integer("1", exception: params[:strict])
            render "inbox/#{count}"
          end

          def count
            value = Integer("1", exception: params[:strict])
            value
          end

          def rejected(value)
            count = Integer("1", exception: params[:strict])
            return value if params[:other]
            redirect_to "/inbox/#{count}"
          end

          private

          def _extract_redirect_to_status(*)
            "302"
          end
        end
      APP
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, out + err
      text = File.read(File.join(dir, "sig/sigfactory/messages_controller.rbs"))
      %w[earlier rejected preview publish].each { |name| assert_match(/def #{name}: .* -> untyped$/, text) }
      { label: "String", fixed: "String", ordinal: "Integer", fraction: "Float", marker: "Symbol", count: "Integer\\?" }.each do |name, type|
        assert_match(/def #{name}: .* -> ::#{type}$/, text)
      end
    end
  ensure
    ENV["SIGFACTORY_CHECKER"] = checker
  end
end
