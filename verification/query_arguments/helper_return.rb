# frozen_string_literal: true
require "test_helper"
require "open3"
class HelperReturnReplay < Minitest::Test
  def test_helpers
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" }
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/order.rb"
      variants = {
        literal: "other.note = nil",
        local: "v = nil; other.note = v",
        call: "other.note = missing_value",
        invoked: "f = -> { other.note = nil }; f.call",
        idle: "f = -> { other.note = nil }; nil",
        string: 'other.note = "ok"'
      }
      file = File.join(root, path)
      File.open(file, "a") do |io|
        io.puts "class Order", "  def missing_value = nil"
        variants.each do |name, body|
          io.puts "  def clear_#{name}(other); #{body}; end"
          io.puts "  def check_#{name}; return 'fallback' unless note; clear_#{name}(self); note; end"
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
      assert_equal ([nil] * 4 + ["x", "ok"]).inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      rows = File.readlines(File.join(root, "sig/sigfactory/order.rbs")).grep(/def check_/)
      puts rows
      assert_equal 6, rows.size
      assert_empty rows.grep(/check_(literal|local|call|invoked):.* -> ::String$/)
    end
  end
end
