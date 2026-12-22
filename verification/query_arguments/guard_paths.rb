# frozen_string_literal: true
require "test_helper"
require "open3"
class DominanceReplay < Minitest::Test
  def test_helpers
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/order.rb"
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" } if ENV["INFER"] == "1"
      cases = {
        sibling: ["if gift_wrap", "  self.coupon_id = nil", "else", "  return 0 unless coupon_id", "end", "coupon_id.succ"],
        reverse: ["unless gift_wrap", "  return 0 unless coupon_id", "else", "  self.coupon_id = nil", "end", "coupon_id.succ"],
        early: ["if gift_wrap", "  self.coupon_id = nil", "  return 0", "end", "coupon_id.succ"],
        recheck: ["self.coupon_id = nil if gift_wrap", "return 0 unless coupon_id", "coupon_id.succ"],
        stale: ["self.coupon_id = nil if gift_wrap", "coupon_id.succ"]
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
        p #{cases.keys.inspect}.product([true, false]).map { |name, flag|
          begin
            Order.new(coupon_id: 1, gift_wrap: flag).public_send("probe_" + name.to_s)
          rescue NoMethodError => e
            raise unless e.name == :succ && e.receiver.nil?
            :failed
          end
        }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal [:failed, 2, :failed, 2, 0, 2, 0, 2, :failed, 2].inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      rows = File.readlines(File.join(root, "sig/sigfactory/order.rbs")).grep(/def probe_/)
      puts rows
      flags = report.lines.filter_map { |l| ends[l.split(":")[1].to_i] }
      p flags
      assert_equal [:sibling, :reverse, :stale], flags, log
    end
  end
end
