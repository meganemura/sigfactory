# frozen_string_literal: true
require "test_helper"
require "open3"
class AssociationReplay < Minitest::Test
  def test_helpers
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/order.rb"
      variants = {missing: "other.coupon_id = 999", unsaved: "other.coupon = Coupon.new", cleared: "other.coupon_id = nil", same: "other.coupon_id = 1"}
      file = File.join(root, path)
      before = File.read(file).lines.size
      File.open(file, "a") do |io|
        io.puts "class Order", "  def missing_value = nil"
        variants.each do |name, body|
          io.puts "  def clear_#{name}(other); #{body}; end"
          read = name == :unsaved ? "coupon_id" : "coupon"
          call = name == :unsaved ? "succ" : "orders"
          io.puts "  def check_#{name}; if #{read}; clear_#{name}(self); #{read}.#{call}; :ok; end; end"
        end
        io.puts "end"
      end
      script = <<~SRC
        require "./config/environment"
        Coupon.create!(id: 1, code: "ONE", percent: 10)
        raise if Coupon.exists?(999)
        p #{variants.keys.inspect}.map { |name|
          begin
            Order.new(coupon_id: 1).public_send("check_" + name.to_s)
          rescue NoMethodError => e
            raise unless e.receiver.nil? && %i[orders succ].include?(e.name)
            :failed
          end
        }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal ([:failed] * 3 + [:ok]).inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      flags = variants.keys.each_with_index.select { |_, i| report.include?("#{path}:#{before + 4 + 2*i}:") }.map(&:first)
      assert_equal variants.keys.first(3), flags, log
    end
  end
end
