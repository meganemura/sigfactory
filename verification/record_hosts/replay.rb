# frozen_string_literal: true

require "test_helper"
require "open3"

class LateRecordHost < Minitest::Test
  {
    object: ["Other.new.extend(Order::Printable)"],
    reduce: ["[Other.new, Order::Printable].reduce(:extend)"],
    model: ["Coupon.send(:include, Order::Printable); Coupon.new"],
    alias_keyword: ["Other.new.attach(Order::Printable)", "alias attach extend"],
    watched: ["Other.new.send(Order::Printable)", "alias send extend"],
    composed: ["Other.new.relay(:attach, Order::Printable)", "alias attach extend; alias relay send"],
    alias_method: ["Other.new.attach(Order::Printable)", "alias_method :attach, :extend"]
  }.each do |mode, (make, setup)|
    define_method("test_#{mode}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
        dest = mode == :model ? "Coupon" : "Other"
        Probe.write(root, "app/models/other.rb", <<~SRC)
          class #{dest}#{" < ApplicationRecord" if mode == :model}
            def note = "foreign"
            def status = "paid"
          end
          class Other
            #{setup}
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
