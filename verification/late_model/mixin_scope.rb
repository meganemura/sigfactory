# frozen_string_literal: true

# bundle exec ruby -Itest PATH -n /mixin_scope/
# The last check measures precision separately from the safety assertions.
require_relative "load_edit"

class LoadEditTest
  def test_mixin_scope
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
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
        abort unless [Coupon, GiftCoupon, Comment].all? { |model| model.count.is_a?(Integer) }
        Installer.run
        [Coupon, GiftCoupon].each do |model|
          abort unless model.method(:count).owner == Installer::LocalCount && model.count == "local"
        end
        abort unless Comment.count.is_a?(Integer)
      SRC
      _, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      rows = snapshot(root)
      p rows
      %w[Coupon GiftCoupon].each do |model|
        assert_equal [["untyped"], "checked", ["not_eligible"], false], rows.fetch(model), "Safety of #{model}"
      end
      assert_equal [["::Integer"], "verified", [], true], rows.fetch("Comment"), "Precision of unrelated Comment"
    end
  end
end
