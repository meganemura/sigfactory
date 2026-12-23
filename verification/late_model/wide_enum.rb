require "test_helper"
require "open3"
class WideEnum < Minitest::Test
  def test_order
    forms = [
      'Order.new(status: "padi")',
      'h = {status: "padi"}; Order.new(h)',
      'h = {status: "paid"}; Order.new(h)',
      'h = {status: "padi"}.merge(status: "paid"); Order.new(h)',
      'h = {status: "paid"}.merge(status: "padi"); Order.new(h)',
      'h = {status: "padi"}.reverse_merge(status: "paid"); Order.new(h)',
      'h = {status: "paid"}.reverse_merge(status: "padi"); Order.new(h)'
    ]
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = "app/models/holder.rb"
      Probe.write(root,path,"class Holder\n"+forms.each_with_index.map { |code,i| "  def self.call#{i}(text) = (#{code})\n" }.join+"end\n")
      script = 'require "./config/environment"; puts JSON.generate((0..6).select { |i| begin; Holder.public_send("call#{i}", "abc"); false; rescue ArgumentError => e; raise unless e.message.include?("padi"); true; end })'
      out,err,status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert status.success?,err
      actual = JSON.parse(out.lines.last)
      assert_equal [0,1,4,5],actual
      code,msg,err = Shop.sigfactory(root,"check","--no-baseline",path)
      puts msg
      assert_includes [0,1],code,err
      warned = msg.scan(/holder\.rb:(\d+):\d+: \[error\]/).flatten.map { _1.to_i - 2 }.uniq
      p actual: actual, warned: warned
      assert_equal actual,warned.sort
    end
  end
end
