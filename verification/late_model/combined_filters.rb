# frozen_string_literal: true
require "test_helper"
require "open3"

class CombinedReplay < Minitest::Test
  def test_migration
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = "db/migrate/20990101000000_cache_check.rb"
      Probe.write(root, path, <<~SRC)
        require "rspec/mocks"
        class CacheCheck < ActiveRecord::Migration[8.1]
          def up
            Order.column_names
            add_column :orders, :tracker, :string
            Order.new.tracker
          end
          module RSpec
          end
          def known = ::RSpec::Mocks.space
          def shadow = RSpec::Mocks.space
          def hit = Order.joins("JOIN customers ON customers.id = orders.customer_id").pluck(customers: [:email])
          def miss = Order.joins("JOIN coupons ON coupons.id = orders.coupon_id").pluck(customers: [:email])
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        require "./#{path}"
        db = ActiveRecord::Base.connection
        abort unless db.adapter_name == "SQLite" && File.realpath(db.pool.db_config.database).start_with?(Dir.pwd + "/")
        check = CacheCheck.new
        check.known
        check.hit
        begin
          check.shadow
          abort
        rescue NameError => e
          abort unless e.name == :Mocks && e.receiver == CacheCheck::RSpec
        end
        begin
          check.miss
          abort
        rescue ActiveRecord::StatementInvalid => e
          abort unless e.message.include?("customers.email")
        end
        db.transaction do
          begin
            CacheCheck.new.up
          rescue NoMethodError => e
            p [e.name, db.column_exists?(:orders, :tracker), Order.column_names.include?("tracker")]
            Order.reset_column_information
            p Order.new.tracker
          end
          raise ActiveRecord::Rollback
        end
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal ["[:tracker, true, false]", "nil"], out.lines.last(2).map(&:strip)
      status, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      assert_equal 1, status, log
      puts report
      [6, 11, 13].each { |line| assert report.lines.any? { _1.start_with?("#{path}:#{line}:") }, log }
      [10, 12].each { |line| refute report.lines.any? { _1.start_with?("#{path}:#{line}:") }, log }
    end
  end
end
