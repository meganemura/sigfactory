# frozen_string_literal: true
require "test_helper"
require "open3"
class ForeignKeyReplay < Minitest::Test
  def test_helpers
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/order.rb"
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" } if ENV["INFER"] == "1"
      actions = {direct: "self.coupon = Coupon.new", handed: "replace_coupon(self)", cleared: "self.coupon = nil", id_only: "self.coupon_id = nil", saved: "self.coupon = Coupon.first!", untouched: "self.note = 'ok'"}
      file = File.join(root, path)
      before = File.readlines(file).size
      File.open(file, "a") do |io|
        io.puts "class Order", "  def replace_coupon(other) = other.coupon = Coupon.new"
        actions.each do |name, action|
          io.puts "  def key_#{name}\n    return 0 unless coupon_id\n    #{action}\n    coupon_id\n  end"
          io.puts "  def use_#{name}; return 0 unless coupon_id; #{action}; coupon_id.succ; end"
        end
        io.puts "end"
      end
      script = <<~SRC
        require "./config/environment"
        Coupon.create!(id: 1, code: "ONE", percent: 10)
        p #{actions.keys.inspect}.map { |name|
          value = Order.new(coupon_id: 1).public_send("key_" + name.to_s)
          begin
            [value, Order.new(coupon_id: 1).public_send("use_" + name.to_s)]
          rescue NoMethodError => e
            raise unless e.name == :succ && e.receiver.nil?
            [value, :failed]
          end
        }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal ([[nil, :failed]] * 4 + [[1, 2]] * 2).inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      rows = File.readlines(File.join(root, "sig/sigfactory/order.rbs")).grep(/def key_/)
      puts rows
      flags = actions.keys.each_with_index.select { |_, i| report.include?("#{path}:#{before + 8 + 6*i}:") }.map(&:first)
      p flags
      assert_empty rows.grep(/def key_(direct|handed|cleared|id_only):.* -> ::Integer$/)
      assert_empty actions.keys.first(4) - flags, log
    end
  end
end
