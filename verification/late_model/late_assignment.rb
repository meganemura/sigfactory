# frozen_string_literal: true

# From the checkout under test with REV=$(git rev-parse HEAD) bundle exec ruby -Itest PATH.
# Compare declarations on disk with a fresh base writer. Runtime examples check the trusted inputs separately.
require "test_helper"
require "open3"
require "json"

class LateAssignment < Minitest::Test
  def test_assignment
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      Probe.write(root, "app/models/installer.rb", <<~SRC)
        class Installer
          def self.run
            Order.belongs_to(:customer, class_name: "Coupon", optional: true)
            Order.attribute(:note, :integer)
          end
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        before = Order.new(customer: Customer.new, remark: "7")
        puts [before.customer.class, before.note.class, before.remark.class].map(&:name).join(",")
        Installer.run
        after = Order.new
        after.assign_attributes(customer: Coupon.new, remark: "7")
        puts [after.customer.class, after.note.class, after.remark.class].map(&:name).join(",")
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal ["Customer,String,String", "Coupon,Integer,Integer"], out.lines.last(2).map(&:strip)
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      file = File.read(File.join(root, "sig/sigfactory/order.rbs"))
      compare = <<~'SRC'
        require_relative "verification/metrics/verified_rbs"
        root = ARGV.fetch(0)
        keys = %w[Order#assign_attributes Order#update Order#update! Order#update_columns]
        disk = VerifiedGeneration.definitions({order: File.read(File.join(root, "sig/sigfactory/order.rbs"))}, keys)
        fresh = VerifiedGeneration.definitions(VerifiedRbs.base_writer(root).files, keys)
        abort "missing or different signatures" unless disk == fresh && keys.all? { |k| disk.fetch(k).size == 1 }
        puts disk.transform_values { |defs| defs.first.size }.inspect
      SRC
      result, err, ok = Open3.capture3(RbConfig.ruby, "-Ilib", "-e", compare, root)
      assert ok.success?, err
      puts result
      assignments = file.lines.grep(/def (assign_attributes|update|update!):/)
      assert_equal 3, assignments.size
      stale = assignments.reject { |line| %w[note remark customer].all? { |key| line.include?("?#{key}: untyped") } }

      path = File.join(root, "verified-methods.json")
      _, err, ok = Open3.capture3(RbConfig.ruby, "-Ilib", "verification/metrics/verified_rbs.rb", "--methods", path, root)
      assert ok.success?, err
      doc = JSON.parse(File.read(path))
      assert_equal ENV.fetch("REV"), doc.fetch("revision")
      assert doc.fetch("measured")
      rows = doc.fetch("methods").to_h { |r| [r.fetch("key"), r] }
      %w[Order#assign_attributes Order#update Order#update! Order#update_columns].each do |key|
        assert_equal "verified", rows.fetch(key).fetch("status")
      end
      assert_empty stale.map { _1.split(":").first.strip }
      doc.fetch("methods").each do |r|
        p r.values_at("key","status","unmet") if %w[Order#customer Order#note Order#remark Order#update Order#assign_attributes Order#update_columns Order.count].include?(r["key"])
      end
    end
  end
end
