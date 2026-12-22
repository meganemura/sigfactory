# frozen_string_literal: true

# From a candidate checkout, bundle exec ruby -Itest /path/to/sibling.rb
# Set REPLAY_LEAN=1 to check a fresh verified-methods report too.
require "json"
require "test_helper"
require "open3"
require "rbs"

class CheckedSiblingTest < Minitest::Test
  def returns(root, model, names, kind)
    path = File.join(root, "sig/sigfactory", model + ".rbs")
    decl = RBS::Parser.parse_signature(File.read(path)).last.first
    names.map do |name|
      member = decl.members.grep(RBS::AST::Members::MethodDefinition).find { _1.name == name && _1.kind == kind }
      member&.overloads&.map { _1.method_type.type.return_type.to_s }&.uniq
    end
  end

  def test_unlisted_sibling
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      code, out, err = Shop.sigfactory(root, "checked", "exports")
      assert_equal 0, code, out + err
      Probe.write(root, "exports/extra.rb", 'GiftCoupon.define_singleton_method(:count) { "local" }')
      Probe.write(root, "app/models/installer.rb", <<~SRC)
        class Installer
          def self.run
            require_relative "../../exports/extra"
          end
        end
      SRC
      check_installer(root)
    end
  end

  def test_loaded_old_copy
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      src = File.join(root, "app/models/coupon.rb")
      original = File.read(src)
      File.open(src, "a") do |f|
        f.puts <<~RUBY
          class Coupon
            def self.install_old_count
              ::GiftCoupon.define_singleton_method(:count) { "local" }
            end
          end
        RUBY
      end
      code, out, err = Shop.sigfactory(root, "checked", "exports")
      assert_equal 0, code, out + err
      File.write(src, original)
      copied = "noted/app/models/coupon.rb"
      manifest = JSON.parse(File.read(File.join(root, "exports/templates.json")))
      assert_includes manifest.fetch("noted").map { _1.fetch("text") }, copied
      Probe.write(root, "app/models/installer.rb", <<~SRC)
        class Installer
          def self.run
            require_relative "../../exports/#{copied}"
            Coupon.install_old_count
          end
        end
      SRC
      check_installer(root)
    end
  end

  def test_literal_load
    generated_load('require_relative "../../tmp/generated/special_count"')
  end

  def test_glob_load
    generated_load('Dir[Rails.root.join("tmp/generated/*.rb")].each { |file| require file }')
  end

  def generated_load(statement)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      Probe.write(root, "tmp/generated/special_count.rb", 'GiftCoupon.define_singleton_method(:count) { "local" }')
      Probe.write(root, "app/models/installer.rb", <<~SRC)
        class Installer
          def self.run
            #{statement}
          end
        end
      SRC
      check_installer(root)
    end
  end

  def check_installer(root)
    generate(root, <<~SRC)
      require "./config/environment"
      Rails.application.eager_load!
      abort unless GiftCoupon.count.is_a?(Integer)
      Installer.run
      abort unless GiftCoupon.count == "local" && Comment.count.is_a?(Integer)
    SRC
    observed = returns(root, "gift_coupon", [:count], :singleton)
    p observed
    check_report(root) if ENV["REPLAY_LEAN"] == "1"
    assert_equal [["untyped"]], observed
  end

  def check_report(root)
    path = File.join(root, "verified-methods.json")
    FileUtils.rm_f(path)
    _, errors, status = Open3.capture3(RbConfig.ruby, "-Ilib", "verification/metrics/verified_rbs.rb",
                                      "--methods", path, root)
    assert status.success?, errors
    report = JSON.parse(File.read(path))
    assert_equal true, report.fetch("measured")
    rows = report.fetch("methods").group_by { _1.fetch("key") }
    status_of = lambda do |key|
      entries = rows.fetch(key)
      assert_equal 1, entries.size, key
      row = entries.first
      [row.fetch("status"), row.fetch("unmet"), !row.fetch("evidence").nil?]
    end
    assert_equal ["checked", ["not_eligible"], false], status_of.call("GiftCoupon.count"),
                 "Safety: the replaced method must lose evidence"
    assert_equal ["verified", [], true], status_of.call("Comment.count"),
                 "Precision: the unrelated receiver lost evidence"
  end

  def generate(root, script)
    _, errors, status = Bundler.with_unbundled_env { Open3.capture3("bundle", "exec", "ruby", "-e", script, chdir: root) }
    assert status.success?, errors
    FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
    code, _, err = Shop.sigfactory(root, "rbs")
    assert_equal 0, code, err
  end
end
