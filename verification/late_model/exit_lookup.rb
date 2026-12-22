# frozen_string_literal: true
require "test_helper"
require "open3"
# Run with bundle exec ruby -Itest PATH. Each method runs on both flag values.
# Count only findings on the failing .succ line, not earlier nil predicates.
# Set BASELINE_ONLY=1 to require only the three sites diagnosed on e89572a9.
class ExitLookupReplay < Minitest::Test
  def test_exits
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/order.rb"
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" } if ENV["INFER"] == "1"
      cases = {
        shadow: ["if gift_wrap", "  self.coupon_id = nil", "  raise 'no exit'", "end"],
        implicit: ["if gift_wrap", "  self.coupon_id = nil", "  raise", "end"],
        ignored: ["self.coupon_id = nil if gift_wrap", "if coupon_id", "  0", "end"],
        question: ["self.coupon_id = nil if gift_wrap", "0 if coupon_id.nil?"],
        fallback: ["self.coupon_id = nil if gift_wrap", "coupon_id || 0"],
        unchanged: ["self.coupon_id = nil if gift_wrap"],
        safe: ["self.coupon_id = nil if gift_wrap", "return 0 unless coupon_id"],
        kept: ["return 0 if gift_wrap"]
      }
      file = File.join(root, path)
      ends = {}
      lines = File.readlines(file) + ["class Order\n", "  def raise(*) = nil\n"]
      cases.each do |name, body|
        lines << "  def probe_#{name}\n" << "    return 0 unless coupon_id\n"
        body.each { |expr| lines << "    #{expr}\n" }
        lines << "    coupon_id.succ\n"
        ends[lines.length] = name
        lines << "    end\n" if name == :ensure_read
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
      puts out
      assert_equal ([:failed, 2] * 6 + [0, 2, 0, 2]).inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      rows = File.readlines(File.join(root, "sig/sigfactory/order.rbs")).grep(/def probe_/)
      puts rows
      flags = report.lines.filter_map { |l| ends[l.split(":")[1].to_i] if l.start_with?("#{path}:") && l.include?("[error]") }.uniq
      p flags
      if ENV["BASELINE_ONLY"] == "1"
        assert_empty %i[shadow implicit unchanged] - flags, log
        assert_empty flags & %i[safe kept], log
      else
        assert_equal cases.keys - %i[safe kept], flags, log
      end
    end
  end
end
