# frozen_string_literal: true

# From the target checkout run bundle exec ruby -Itest PATH -n /dispatch_pair/.
# Compare the method row, not the report header or the total verified count.
require_relative "count"

class MixerAliasTest
  def test_dispatch_pair
    clean, changed = ["nil", "[::GiftCoupon, LocalCount].reduce(:extend)"].map do |operation|
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        Probe.write(root, "app/models/installer.rb", <<~SRC)
          class Installer
            module LocalCount
              def count = "local"
            end
            def self.run = #{operation}
          end
        SRC
        generate(root, <<~SRC)
          require "./config/environment"
          Rails.application.eager_load!
          before = GiftCoupon.method(:count).owner
          abort unless GiftCoupon.count.is_a?(Integer)
          Installer.run
          abort unless Comment.count.is_a?(Integer)
          if #{operation == "nil"}
            abort unless GiftCoupon.method(:count).owner == before && GiftCoupon.count.is_a?(Integer)
          else
            abort unless GiftCoupon.method(:count).owner == Installer::LocalCount && GiftCoupon.count == "local"
          end
        SRC
        path = File.join(root, "pair.json")
        _, err, ok = Open3.capture3(RbConfig.ruby, "-Ilib", "verification/metrics/verified_rbs.rb", "--methods", path, root)
        assert ok.success?, err
        report = JSON.parse(File.read(path))
        assert_equal true, report.fetch("measured")
        rows = report.fetch("methods").select { _1.fetch("key") == "GiftCoupon.count" }
        assert_equal 1, rows.size
        [returns(root, "gift_coupon", [:count], :singleton), rows.first]
      end
    end
    p same_row: clean.last == changed.last, statuses: [clean, changed].map { _1.last.fetch("status") }
    assert_equal [["::Integer"]], clean.first
    assert_equal "verified", clean.last.fetch("status")
    refute_nil clean.last.fetch("evidence")
    refute_equal "verified", changed.last.fetch("status")
    assert_nil changed.last.fetch("evidence")
    assert_equal [["untyped"]], changed.first
  end
end
