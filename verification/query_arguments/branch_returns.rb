# frozen_string_literal: true
require "test_helper"
require "open3"
class BranchReturns < Minitest::Test
  def test_helpers
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/order.rb"
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" }
      cases = {
        sibling: ["if gift_wrap", "  self.coupon_id = nil", "else", "  return 0 unless coupon_id", "end"],
        reverse: ["unless gift_wrap", "  return 0 unless coupon_id", "else", "  self.coupon_id = nil", "end"],
        early: ["if gift_wrap", "  self.coupon_id = nil", "  return 0", "end"],
        recheck: ["self.coupon_id = nil if gift_wrap", "return 0 unless coupon_id"],
        stale: ["self.coupon_id = nil if gift_wrap"]
      }
      file = File.join(root, path)
      methods = cases.keys.product(%i[value fallback])
      File.open(file, "a") do |io|
        io.puts "class Order"
        methods.each do |name, kind|
          io.puts "  def probe_#{name}_#{kind}", "    return 0 unless coupon_id"
          cases.fetch(name).each { |expr| io.puts "    #{expr}" }
          io.puts(kind == :value ? "    coupon_id" : "    coupon_id || 'gone'")
          io.puts "  end"
        end
        io.puts "end"
      end
      script = <<~SRC
        require "./config/environment"
        p #{methods.inspect}.map { |name, kind|
          [true, false].map { |flag|
            Order.new(coupon_id: 1, gift_wrap: flag).public_send("probe_" + name.to_s + "_" + kind.to_s)
          }
        }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      changed = [[nil, 1], ["gone", 1]]
      assert_equal (changed * 2 + [[0, 1]] * 4 + changed).inspect, out.lines.last.strip
      status, msg, log = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, msg + log
      rows = File.readlines(File.join(root, "sig/sigfactory/order.rbs")).grep(/def probe_/)
      puts rows
      assert_equal methods.size, rows.size
      assert_empty rows.grep(/def probe_(sibling|reverse|stale)_.* -> ::Integer$/)
    end
  end
end
