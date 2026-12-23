require "test_helper"
require "open3"
class RequiredFile < Minitest::Test
  def test_return
    Dir.mktmpdir do |root|
      path = ENV.fetch("HELPER", "support/helper.rb")
      rel = File.path(path).delete_suffix(".rb")
      files = {
        "shop.gemspec" => "Gem::Specification.new { |s| s.name = 'shop'; s.files = ['lib/shop.rb', '#{path}'] }",
        "config/sigfactory.rb" => "Sigfactory.infer_types = true",
        "Steepfile" => "target :lib do\n signature 'sig'\n check 'lib'\n ignore 'lib/helper.rb'\nend\n",
        "lib/shop.rb" => "class Shop\n  def total = count\n  def count = 1\nend\nrequire_relative '../#{rel}'\n",
        path => "class Shop\n  def count = 'one'\nend\n"
      }
      files.each { |k,v| FileUtils.mkdir_p(File.dirname(File.join(root,k))); File.write(File.join(root,k),v) }
      out,err,s = Open3.capture3(RbConfig.ruby,"-r./lib/shop","-e","p Shop.new.total",chdir:root)
      assert s.success?,err
      assert_equal '"one"',out.strip
      code,_,err = Shop.sigfactory(root,"rbs")
      assert_equal 0,code,err
      sig = Dir.glob("#{root}/sig/**/*.rbs").flat_map { File.readlines(_1) }.grep(/def total:/)
      p [path,out,sig]
      refute_empty sig
      refute_match(/-> ::Integer/,sig.join)
    end
  end
end
