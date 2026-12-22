# frozen_string_literal: true
require "test_helper"
require "open3"
# Run with bundle exec ruby -Itest PATH. Each method runs on both flag values.
# Count only findings on the failing .succ line, not earlier nil predicates.
class ExitReplay < Minitest::Test
  def test_exits
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/order.rb"
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" } if ENV["INFER"] == "1"
      cases = {
        conditional: ["self.coupon_id = nil", "return 0 if gift_wrap"],
        elsif_arm: ["if gift_wrap", "  self.coupon_id = nil", "elsif coupon_id.nil?", "  return 0", "end"],
        nested_exit: ["if gift_wrap", "  self.coupon_id = nil", "  return 0 if coupon_id", "end"],
        reassign: ["self.coupon_id = nil", "return 0 unless self.coupon_id = 1", "self.coupon_id = nil"],
        short: ["self.coupon_id = nil", "gift_wrap && (return 0 unless coupon_id)"],
        exception: ["begin", "  self.coupon_id = nil", "  raise ArgumentError", "rescue ArgumentError", "  return 0 if gift_wrap", "end"],
        delayed: ["self.coupon_id = nil", "later = -> { return 0 unless coupon_id }"],
        local_exit: ["self.coupon_id = nil", "1.times { next unless coupon_id }"],
        ensure_read: ["begin", "  self.coupon_id = nil", "  return 0", "ensure"],
        safe: ["self.coupon_id = nil", "return 0 unless coupon_id"],
        kept: ["return 0 if gift_wrap"]
      }
      file = File.join(root, path)
      ends = {}
      lines = File.readlines(file) + ["class Order\n"]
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
      assert_equal [0, :failed, :failed, 2, :failed, 2, :failed, :failed, 0, :failed, 0, :failed, :failed, :failed, :failed, :failed, :failed, :failed, 0, 0, 0, 2].inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      rows = File.readlines(File.join(root, "sig/sigfactory/order.rbs")).grep(/def probe_/)
      puts rows
      flags = report.lines.filter_map { |l| ends[l.split(":")[1].to_i] if l.start_with?("#{path}:") && l.include?("[error]") }.uniq
      p flags
      assert_equal cases.keys - %i[safe kept], flags, log
    end
  end
end
