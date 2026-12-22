# frozen_string_literal: true
require "test_helper"
require "open3"
class HelperReplay < Minitest::Test
  def test_helpers
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/order.rb"
      variants = {
        literal: "other.note = nil",
        local: "v = nil; other.note = v",
        call: "other.note = missing_value",
        invoked: "f = -> { other.note = nil }; f.call",
        assigned: "(f = -> { other.note = nil }).call",
        stored: "@callback = -> { other.note = nil }; invoke_callback",
        passed: "invoke_given(f = -> { other.note = nil })",
        thread: "Thread.new { other.note = nil }.join",
        idle: "f = -> { other.note = nil }; nil",
        string: 'other.note = "ok"'
      }
      file = File.join(root, path)
      before = File.read(file).lines.size
      File.open(file, "a") do |io|
        io.puts "class Order", "  def missing_value = nil", "  def invoke_callback = @callback.call", "  def invoke_given(cb) = cb.call"
        variants.each do |name, body|
          io.puts "  def clear_#{name}(other); #{body}; end"
          io.puts "  def check_#{name}; if note; clear_#{name}(self); note.upcase; end; end"
        end
        io.puts "end"
      end
      script = <<~SRC
        require "./config/environment"
        p #{variants.keys.inspect}.map { |name|
          begin
            Order.new(note: "x").public_send("check_" + name.to_s)
          rescue NoMethodError => e
            raise unless e.receiver.nil? && e.name == :upcase
            :failed
          end
        }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal ([:failed] * 8 + ["X", "OK"]).inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      flags = variants.keys.each_with_index.select { |_, i| report.include?("#{path}:#{before + 6 + 2*i}:") }.map(&:first)
      assert_equal variants.keys.first(8), flags, log
    end
  end
end
