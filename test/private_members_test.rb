# frozen_string_literal: true
# A shipped contract's type of a library's private def, as a controller's
# cookies, which a controller's own cookies takes away from the views that
# send cookies to it.
require_relative "test_helper"

class PrivateMembersTest < Minitest::Test
  JARS = <<~APP
    class JarsController < ActionController::Base
      def names
        cookies
      end

      private

      def cookies
        {}
      end
    end
  APP

  def test_a_controllers_cookies_take_the_contract_type
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      config = File.join(dir, "config/application.rb")
      File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "app/controllers/crumbs_controller.rb"), <<~APP)
        class CrumbsController < ActionController::Base
          def names
            cookies
          end
        end
      APP
      read = lambda do
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        %w[action_controller/cookies crumbs_controller action_controller/base/helper_methods].to_h { [_1, File.read(File.join(dir, "sig/sigfactory/#{_1}.rbs"))] }
      end
      on = read.()
      assert_match(/private def cookies: \(\) -> ::ActionDispatch::Cookies::CookieJar$/, on.fetch("action_controller/cookies"))
      assert_match(/def names: .* -> ::ActionDispatch::Cookies::CookieJar$/, on.fetch("crumbs_controller"))
      assert_match(/def cookies: .* -> ::ActionDispatch::Cookies::CookieJar$/, on.fetch("action_controller/base/helper_methods"))

      # A controller of the app with its own cookies answers ahead of the
      # library's, so a view, which sends cookies to its controller, gets
      # no type from the contract.
      File.write(File.join(dir, "app/controllers/jars_controller.rb"), JARS)
      refute_match(/CookieJar/, read.().fetch("action_controller/base/helper_methods"))
    end
  end
end
