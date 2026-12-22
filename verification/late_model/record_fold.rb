# frozen_string_literal: true

require "test_helper"
require "open3"

class LateRecordHost < Minitest::Test
  {
    coerced: %q{[Other.new, Order::Printable].reduce([])},
    captured: %q{[Other.new, Order::Printable].method(:reduce).call("extend")},
    direct: %q{[Other.new, Order::Printable].reduce("extend")},
    object: "Other.new.extend(Order::Printable)",
    ignored: %q{[Order::Printable].reduce(Other.new, "extend") { nil }},
    absent: %q{[Other.new, Order::Printable].reduce("extend", &nil)},
    keywords: %q{[Other.new, Order::Printable].reduce("extend", **{})},
    symbol: %q{[Order::Printable].inject(Other.new, :extend) { nil }}
  }.each do |mode, make|
    define_method("test_#{mode}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
        dest = "Other"
        Probe.write(root, "app/models/other.rb", <<~SRC)
          #{"class Array; def to_str = 'extend'; end" if mode == :coerced}
          class #{dest}#{" < ApplicationRecord" if mode == :model}
            def note = "foreign"
            def status = "paid"
          end
          class Other
            def self.run
              row = (#{make})
              [row.note, row.heading, row.method(:note).owner.name]
            end
          end
        SRC
        script = 'require_relative "config/environment"; Rails.application.eager_load!; p Other.run'
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        assert_equal ["foreign", "paid foreign", dest].inspect, out.lines.last.strip
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        text = File.read(File.join(root, "sig/sigfactory/order.rbs"))
        listed = text.include?("%a{implemented_by: ::Order}\ninterface ::Order::_Record")
        p [mode, out.lines.last.strip, listed]
        # Simulate a rename following just the Order interface and host.
        path = File.join(root, "app/models/order/printable.rb")
        File.write(path, File.read(path).sub('#{note}', '#{renamed_note}'))
        renamed = <<~SRC
          require_relative "config/environment"
          Rails.application.eager_load!
          Order.define_method(:renamed_note) { note }
          raise unless Order.new(status: "paid", note: "local").heading == "paid local"
          begin
            Other.run
          rescue NameError => e
            p e.name
          end
        SRC
        after, error, success = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", renamed, chdir: root) }
        assert success.success?, error
        assert_equal ":renamed_note", after.lines.last.strip
        refute listed
      end
    end
  end
end
