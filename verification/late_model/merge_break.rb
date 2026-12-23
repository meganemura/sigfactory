require "test_helper"
require "open3"
class MergeBreak < Minitest::Test
  def test_order
    forms = %w[merge merge! update].flat_map do |m|
      [%q{h = {id: 1, status: "padi"}.METHOD({id: 2}) { break({status: "paid"}) }; Order.new(h)}, %q{h = {id: 1, status: "paid"}.METHOD({id: 2}) { break({status: "padi"}) }; Order.new(h)}, %q{h = {id: 1, status: "padi"}.METHOD({id: 2}) { 3 }; Order.new(h)}].map { _1.sub("METHOD",m) }
    end
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = "app/models/holder.rb"
      Probe.write(root,path,"class Holder\n"+forms.each_with_index.map { |code,i| "  def self.call#{i}(text) = (#{code})\n" }.join+"end\n")
      script = 'require "./config/environment"; puts JSON.generate((0...9).select { |i| begin; Holder.public_send("call#{i}", "abc"); false; rescue ArgumentError => e; raise unless e.message.include?("padi"); true; end })'
      out,err,status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert status.success?,err
      actual = JSON.parse(out.lines.last)
      assert_equal [1,2,4,5,7,8],actual
      code,msg,err = Shop.sigfactory(root,"check","--no-baseline",path)
      puts msg
      assert_includes [0,1],code,err
      warned = msg.scan(/holder\.rb:(\d+):\d+: \[error\]/).flatten.map { _1.to_i - 2 }.uniq
      p actual: actual, warned: warned
      assert_equal actual,warned.sort
    end
  end
end
