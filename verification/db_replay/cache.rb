# frozen_string_literal: true
require "test_helper"
require "open3"

class CacheReplay < Minitest::Test
  def test_migration
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.check_db = true" }
      path = "db/migrate/20990101000000_cache_check.rb"
      Probe.write(root, path, <<~SRC)
        class CacheCheck < ActiveRecord::Migration[8.1]
          def up
            Order.column_names
            add_column :orders, :tracker, :string
            Order.new.tracker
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
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      [6, 5].each { |line| assert report.lines.any? { _1.start_with?("#{path}:#{line}:") }, log }
    end
  end
end
