require "test_helper"
require "open3"
class DeprecationCheck < Minitest::Test
  def test_reflection
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/application.rb"),"a") do |file|
        file.puts "\nRails.application.configure do\n  config.active_support.deprecation = :raise\nend"
      end
      script = 'require "./config/environment"; Rails.application.eager_load!; puts "booted #{Rails.version}"'
      out,err,status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert status.success?,err
      puts out
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0,code,msg+err
    end
  end
end
