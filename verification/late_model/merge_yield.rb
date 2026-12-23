require "test_helper"
require "open3"
class MergeYield < Minitest::Test
  def test_order
    forms = %w[merge merge! update].flat_map do |method|
      [["paid","padi","old"],["padi","paid","old"],["paid","padi","fresh"],["padi","paid","fresh"]].map do |left,right,result|
        %Q{h = {status: "#{left}"}.#{method}({status: "#{right}"}) { |key,old,fresh| #{result} }; Order.new(h)}
      end
    end
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = "app/models/holder.rb"
      Probe.write(root,path,"class Holder\n"+forms.each_with_index.map { |code,i| "  def self.call#{i}(text) = (#{code})\n" }.join+"end\n")
      script = 'require "./config/environment"; puts JSON.generate((0...12).select { |i| begin; Holder.public_send("call#{i}", "abc"); false; rescue ArgumentError => e; raise unless e.message.include?("padi"); true; end })'
      out,err,status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert status.success?,err
      actual = JSON.parse(out.lines.last)
      assert_equal [1,2,5,6,9,10],actual
      code,msg,err = Shop.sigfactory(root,"check","--no-baseline",path)
      puts msg
      assert_includes [0,1],code,err
      warned = msg.scan(/holder\.rb:(\d+):\d+: \[error\]/).flatten.map { _1.to_i - 2 }.uniq
      p actual: actual, warned: warned
      assert_equal actual,warned.sort
    end
  end
end
