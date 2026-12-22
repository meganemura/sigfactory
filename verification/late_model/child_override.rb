# frozen_string_literal: true

# Run from the target checkout: bundle exec ruby -Itest PATH -n /child_override/
require_relative "load_edit"

class LoadEditTest
  %w[42 super].each do |body|
    define_method("test_child_override_#{body}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        Probe.write(root, "app/models/gift_coupon.rb", <<~SRC)
          class GiftCoupon < Coupon
            def self.count = #{body}
          end
        SRC
        Probe.write(root, "app/models/installer.rb", <<~SRC)
          class Installer
            module LocalCount
              def count = "local"
            end
            def self.run = Coupon.extend(LocalCount)
          end
        SRC
        script = <<~SRC
          require "./config/environment"
          Rails.application.eager_load!
          # Exercise the existing dispatch observer with a sample, not a proof.
          require #{File.expand_path("../experiments/method_ast/dispatch_cache", __dir__).inspect}
          cache = DispatchCache.new(GiftCoupon, :count)
          first = cache.check { |method| method.call.is_a?(Integer) }
          before = GiftCoupon.method(:count)
          abort unless before.owner == GiftCoupon.singleton_class && before.call.is_a?(Integer)
          original = before.super_method.owner
          Installer.run
          after = GiftCoupon.method(:count)
          abort unless after.owner == before.owner
          abort unless original != Installer::LocalCount && after.super_method.owner == Installer::LocalCount
          abort unless Coupon.count == "local" && Comment.count.is_a?(Integer)
          second = cache.check { |method| method.call.is_a?(Integer) }
          puts JSON.generate([first, second, original.name, after.super_method.owner.name, after.call])
        SRC
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-rjson", "-e", script, chdir: root) }
        assert ok.success?, err
        observed = JSON.parse(out.lines.last)
        p [body, observed]
        assert_equal(body == "super" ? "local" : 42, observed.last)
        assert_equal ["checked", "reused"], observed.first(2) if body == "42"
        refute_equal "reused", observed[1] if body == "super"
        FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        rows = snapshot(root)
        p [body, observed, rows]
        assert_equal [["untyped"], "checked", ["not_eligible"], false], rows.fetch("Coupon")
        if body == "super"
          assert_equal [["untyped"], "checked", ["not_eligible"], false], rows.fetch("GiftCoupon")
        end
      end
    end
  end
end
