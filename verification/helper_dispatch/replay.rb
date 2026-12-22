# frozen_string_literal: true

# Run from a candidate checkout with bundle exec ruby -Itest /path/to/replay.rb.
# Set SIGFACTORY_CHECKER to steep or scarp. Each case gets a fresh Rails app.
require "test_helper"
require "open3"

class HelperDispatchTest < Minitest::Test
  HELPER = "app/helpers/money_helper.rb"
  SOURCE = <<~RUBY
    module MoneyHelper
      def hidden_label(value)
        content_tag(:b, "x")
      end
      def explicit_label
        content_tag(:b, "x")
      end
    end
  RUBY
  CALLS = {
    bound: %q{def total = method(:instance_eval).call("hidden\x5flabel(1)")},
    forwarded: %q{def total = public_send(:instance_eval, "hidden\x5flabel(1)")},
    interpolation: 'def total(name = %w[hidden label].join("_")) = instance_eval(%Q[#{name}(1)])',
    escape: 'def total = instance_eval("hidden\\x5flabel(1)")'
  }.freeze
  BOOT = <<~'RUBY'
    require_relative "config/environment"
    mailer = ReceiptMailer.new
    [:total, :show_label].each do |name|
      begin
        mailer.public_send(name)
        abort "expected missing content_tag"
      rescue NoMethodError => error
        raise unless error.name == :content_tag && error.receiver.equal?(mailer)
        puts error.backtrace_locations.find { |loc| loc.path.end_with?("/money_helper.rb") }.lineno
      end
    end
  RUBY

  CALLS.each do |kind, call|
    define_method("test_#{kind}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        Probe.write(root, HELPER, SOURCE)
        path = File.join(root, "app/mailers/receipt_mailer.rb")
        code = File.read(path)
        insert = ["include MoneyHelper", call, "def show_label = explicit_label"]
        File.write(path, code.sub("  include OrderMention\n") { |at| at + insert.map { "  #{_1}\n" }.join })
        out, err, ok = Bundler.with_unbundled_env do
          Open3.capture3(RbConfig.ruby, "-e", BOOT, chdir: root)
        end
        assert ok.success?, err
        assert_equal %w[3 6], out.lines.last(2).map(&:strip)
        status, report, log = Shop.sigfactory(root, "check", "--no-baseline", HELPER)
        assert_equal 1, status, report + log
        [6, 3].each do |line|
          assert report.lines.any? { _1.start_with?("#{HELPER}:#{line}:") && _1.include?("content_tag") }, report
        end
      end
    end
  end
end
