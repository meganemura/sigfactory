# frozen_string_literal: true

require_relative "test_helper"

# The constants an app sets at the top outside the one its file's name
# says: Zeitwerk does not expect them, yet the booted app has them. The
# checker called each unknown, although the code that names them runs.
class TopConstantsTest < Minitest::Test
  PROBE = <<~RUBY
    class Probe
      def run
        raise CouponExpired if COUPON_LIMIT > LIMIT_FROM_SIG
        SHOP_BUILD.size
      rescue NoSuchError
        nil
      end
    end
  RUBY

  def test_a_class_or_a_value_set_at_the_top_by_the_app_is_declared
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      coupon = File.join(dir, "app/models/coupon.rb")
      File.write(coupon, "class CouponExpired < StandardError; end\n\nCOUPON_LIMIT = 3\nLIMIT_FROM_SIG = 2\n\n#{File.read(coupon)}")
      File.write(File.join(dir, "config/initializers/build.rb"), "SHOP_BUILD = ENV.fetch(\"BUILD\", \"local\")\n")
      File.write(File.join(dir, "app/models/probe.rb"), PROBE)
      File.write(File.join(dir, "sig/limits.rbs"), "LIMIT_FROM_SIG: Integer\n")
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["app/models/probe.rb:5:9: [warning] Cannot find the declaration of constant: `NoSuchError`\n"],
                   out.lines.grep(/probe\.rb|coupon\.rb/), out

      assert_equal "class ::CouponExpired < ::StandardError\nend\n", File.read(File.join(dir, "sig/sigfactory/coupon_expired.rbs")).lines.drop(1).join
      assert_equal "::COUPON_LIMIT: untyped\n::SHOP_BUILD: untyped\n", File.read(File.join(dir, "sig/sigfactory/_constants.rbs")).lines.drop(1).join
    end
  end

  # A gem that sets a constant by a name no text of the gem holds. It sits
  # beside the app, since code below the app's root is the app's own.
  SHELF = {
    "shelf.gemspec" => <<~RUBY,
      Gem::Specification.new { |s| s.name = "shelf"; s.version = "1.0.0"; s.summary = "A stand-in"; s.authors = ["none"]; s.files = Dir["lib/**/*.rb"] }
    RUBY
    "lib/shelf.rb" => <<~RUBY,
      module Shelf
        def self.keep(name, value) = Object.const_set(name, value)
      end
      Shelf.keep("Sett" + "ings", { "limit" => 3 })
      Shelf.keep("Unnamed", 1)
    RUBY
  }.freeze

  READER = <<~RUBY
    class Reader
      def run
        Settings["limit"]
        ::Settings.size
        Setings["limit"]
        Order::Settings
        APP_PATH
      end
    end
  RUBY

  def test_a_value_that_a_gem_sets_while_the_app_boots_is_declared
    Dir.mktmpdir do |parent|
      dir = File.join(parent, "shop")
      Dir.mkdir(dir)
      Shop.copy(dir, database: true)
      SHELF.each do |path, text|
        full = File.join(parent, "shelf", path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, text)
      end
      File.write(File.join(dir, "Gemfile"), "\ngem \"shelf\", path: \"../shelf\"\n", mode: "a")
      lock = File.join(dir, "Gemfile.lock")
      File.write(lock, "PATH\n  remote: ../shelf\n  specs:\n    shelf (1.0.0)\n\n#{File.read(lock)}".sub("\nDEPENDENCIES\n", "\nDEPENDENCIES\n  shelf!\n").sub("\nCHECKSUMS\n", "\nCHECKSUMS\n  shelf (1.0.0)\n"))
      File.write(File.join(dir, "app/models/reader.rb"), READER)
      # Nothing loads this file, and its class has the name of the gem's value.
      File.write(File.join(dir, "test/unnamed.rb"), "class Unnamed\n  def size = 1\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["5 `Setings`", "6 `Settings`", "7 `APP_PATH`"], out.scan(/reader\.rb:(\d+):.*constant: (`.*`)/).map { _1.join(" ") }, out + err
      assert_equal "::Settings: untyped\n", File.read(File.join(dir, "sig/sigfactory/_constants.rbs")).lines.drop(1).join
    end
  end
end
