# frozen_string_literal: true
require "test_helper"
require "open3"
class RecheckReplay < Minitest::Test
  def test_helpers
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/order.rb"
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" } if ENV["INFER"] == "1"
      cases = {
        second: ["self.coupon_id = nil", "return 0 unless coupon_id", "coupon_id.succ"],
        predicate: ["self.coupon_id = nil", "return 0 if coupon_id.nil?", "coupon_id.succ"],
        saved: ["value = coupon_id", "self.coupon_id = nil", "value.succ"],
        captured: ["self.coupon_id = nil", "value = coupon_id", "return 0 unless value", "value.succ"],
        twice: ["self.coupon_id = 2", "return 0 unless coupon_id", "self.coupon_id = nil", "coupon_id.succ"],
        stale: ["self.coupon_id = nil", "coupon_id.succ"],
        again: ["self.coupon_id = nil", "return if coupon_id.nil?", "coupon_id.succ"],
        fallback: ["self.coupon_id = nil", "coupon_id || 'gone'"]
      }
      file = File.join(root, path)
      ends = {}
      lines = File.readlines(file) + ["class Order\n"]
      cases.each do |name, body|
        lines << "  def probe_#{name}\n" << "    return 0 unless coupon_id\n"
        body.each { |expr| lines << "    #{expr}\n" }
        ends[lines.length] = name
        lines << "  end\n"
      end
      File.write(file, lines.join + "end\n")
      script = <<~SRC
        require "./config/environment"
        p #{cases.keys.inspect}.map { |name|
          begin
            Order.new(coupon_id: 1).public_send("probe_" + name.to_s)
          rescue NoMethodError => e
            raise unless e.name == :succ && e.receiver.nil?
            :failed
          end
        }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal [0, 0, 2, 0, :failed, :failed, nil, "gone"].inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      rows = File.readlines(File.join(root, "sig/sigfactory/order.rbs")).grep(/def probe_/)
      puts rows
      flags = report.lines.filter_map { |l| ends[l.split(":")[1].to_i] }
      p flags
      assert_equal [:twice, :stale], flags - [:fallback], log
      fallback = rows.find { _1.include?("def probe_fallback:") } || flunk("missing fallback RBS")
      refute fallback.strip.end_with?("-> ::Integer"), fallback
    end
  end
end
