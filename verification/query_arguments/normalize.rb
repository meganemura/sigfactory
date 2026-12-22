# frozen_string_literal: true
require "test_helper"
require "open3"
class NormalizeReplay < Minitest::Test
  def test_helpers
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/order.rb"
      variants = {empty: %q{other.note = ""}, blank: %q{other.note = " "}, cleared: "other.note = nil", valid: %q{other.note = "ok"}}
      file = File.join(root, path)
      before = File.read(file).lines.size
      File.open(file, "a") do |io|
        io.puts "class Order", "  normalizes :note, with: ->(text) { text.presence }"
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
      assert_equal ([:failed] * 3 + ["OK"]).inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      flags = variants.keys.each_with_index.select { |_, i| report.include?("#{path}:#{before + 4 + 2*i}:") }.map(&:first)
      assert_equal variants.keys.first(3), flags, log
    end
  end
end
