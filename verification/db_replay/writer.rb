# frozen_string_literal: true
require "test_helper"
require "open3"

class WriteReplay < Minitest::Test
  def test_migration
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.check_db = true" }
      path = "db/migrate/20990101000000_cache_check.rb"
      Probe.write(root, path, <<~SRC)
        class CacheCheck < ActiveRecord::Migration[8.1]
          def up
            old = Order.new
            add_column :orders, :tracker, :string, null: false, default: "new"
            Order.reset_column_information
            fresh = Order.new
            fresh.tracker = "assigned"
            old.tracker = "assigned"
            Order.new.trackr
          end
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        require "./#{path}"
        db = ActiveRecord::Base.connection
        abort unless db.adapter_name == "SQLite" && File.realpath(db.pool.db_config.database).start_with?(Dir.pwd + "/")
        db.transaction do
          begin
            CacheCheck.new.up
          rescue ActiveModel::MissingAttributeError => e
            raise unless e.message.include?("tracker") && e.backtrace.any? { |line| line.include?("#{path}:8:") }
            p [db.column_exists?(:orders, :tracker), Order.new.tracker]
          end
          raise ActiveRecord::Rollback
        end
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal [true, "new"].inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      [9, 8].each { |line| assert report.lines.any? { _1.start_with?("#{path}:#{line}:") }, log }
      refute report.lines.any? { _1.start_with?("#{path}:7:") }, report if ENV["CHECK_PRECISION"] == "1"
    end
  end
end
