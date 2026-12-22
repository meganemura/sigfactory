# OWNER=ActionDispatch::IntegrationTest bundle exec ruby -Itest PATH
# Controls: ActiveSupport::TestCase and Minitest::Test.
require "test_helper"
class RouteReplay < Minitest::Test
  def test_route
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.check_tests = true" }
      owner = ENV.fetch("OWNER")
      path = "test/routed_test.rb"
      Probe.write(root,path, <<~SRC)
        class #{owner}
          def order_path(id) = id
        end
        class ATest < ActionDispatch::IntegrationTest
          test("a") { order_path(3).even? }
          test("b") { main_app.nmae }
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        require "action_dispatch/testing/integration"
        require "./test/routed_test"
        x = ATest.new("test_a")
        p x.method(:order_path).owner
        abort unless x.order_path(3) == 3
        x.test_a
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      puts out
      assert ok.success?,err
      _, out, err = Shop.sigfactory(root,"check","--no-baseline",path)
      puts out
      refute_match(/does not have method .even/,out)
      assert_includes out,"nmae"
    end
  end
end
