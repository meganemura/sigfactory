require "test_helper"
require "open3"
class SigModuleProbe < Minitest::Test
  def test_included_interface
    Dir.mktmpdir do |root|
      Shop.copy(root,database:true)
      path = "app/models/crate.rb"
      Probe.write(root,path,"class Crate\n  def weight = 1\n  def test = self.mass\nend\n")
      Probe.write(root,"sig/crate.rbs","interface _Mass\n  def mass: () -> Integer\nend\nclass Crate\n  module Reading\n    def weight: () -> Integer\n    include _Mass\n  end\n  include Reading\nend\n")
      script='require "./config/environment"; begin; Crate.new.test; rescue NoMethodError => e; p e.name; end'
      out,err,ok=Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert ok.success?,err
      assert_equal ":mass",out.lines.last.strip
      code,msg,err=Shop.sigfactory(root,"rbs")
      assert_equal 0,code,msg+err
      puts msg,err.lines.first(3)
      code,msg,err=Shop.sigfactory(root,"check","--no-baseline")
      puts msg.lines.grep(/crate|Crate|mass|Reading/),err.lines.first(3)
      assert_includes [0,1],code
      assert_match(%r{sig/crate\.rbs|app/models/crate\.rb},msg)
    end
  end
end
