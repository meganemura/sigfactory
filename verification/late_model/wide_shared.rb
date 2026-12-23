require "test_helper"
require "open3"
class WideShared < Minitest::Test
  def test_order
    forms = [
      'h = { nmae: text }; k = h; k.delete(:nmae); Customer.new(h)',
      'h = { name: text }; k = h; k[:nmae] = text; Customer.new(h)',
      'h = { nmae: text }; k = h; h.delete(:nmae); Customer.new(k)',
      'h = { name: text }; k = h; h[:nmae] = text; Customer.new(k)',
      'h = { nmae: text }; k = h.dup; k.delete(:nmae); Customer.new(h)',
      'h = { name: text }; k = h.dup; k[:nmae] = text; Customer.new(h)',
      'h = { nmae: text }; h.delete(:nmae); Customer.new(h)'
    ]
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = "app/models/holder.rb"
      Probe.write(root,path,"class Holder\n"+forms.each_with_index.map { |code,i| "  def self.call#{i}(text) = (#{code})\n" }.join+"end\n")
      script = 'require "./config/environment"; puts JSON.generate((0..6).select { |i| begin; Holder.public_send("call#{i}", "abc"); false; rescue ActiveModel::UnknownAttributeError; true; end })'
      out,err,status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert status.success?,err
      actual = JSON.parse(out.lines.last)
      assert_equal [1,3,4],actual
      code,msg,err = Shop.sigfactory(root,"check","--no-baseline",path)
      puts msg
      assert_includes [0,1],code,err
      warned = msg.scan(/holder\.rb:(\d+):.*(?:no column nmae|compatible overloading)/).flatten.map { _1.to_i - 2 }.uniq
      p actual: actual, warned: warned
      assert_equal actual,warned.sort
    end
  end
end
