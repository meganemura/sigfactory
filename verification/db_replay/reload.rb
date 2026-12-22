# frozen_string_literal: true

require "test_helper"
require "open3"

class ReloadReplay < Minitest::Test
  def test_persisted
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.check_db = true" }
      path = "db/migrate/20990101000000_reload_check.rb"
      Probe.write(root, path, <<~'SRC')
        class ReloadCheck < ActiveRecord::Migration[8.1]
          def up
            old = Order.first!
            add_column :orders, :tracker, :string, null: false, default: "new"
            Order.reset_column_information
            p [:old, old.has_attribute?(:tracker), old.tracker]
            p [:full, Order.find(old.id).tracker]
            p [:reloaded, old.reload.tracker]
            partial = Order.select(:id).find(old.id)
            p [:partial, partial.has_attribute?(:tracker)]
            partial.tracker
            partial.trackr
          end
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        require "./#{path}"
        db = ActiveRecord::Base.connection
        abort unless db.adapter_name == "SQLite" && File.realpath(db.pool.db_config.database).start_with?(Dir.pwd + "/")
        db.transaction do
          db.execute("INSERT INTO customers (id, name, created_at, updated_at) VALUES (1, 'Sam', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
          db.execute("INSERT INTO orders (customer_id, created_at, updated_at) VALUES (1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
          begin
            ReloadCheck.new.up
          rescue ActiveModel::MissingAttributeError => e
            raise unless e.message.include?("tracker") && e.backtrace.any? { |line| line.include?("#{path}:11:") }
            p [:missing, db.column_exists?(:orders, :tracker)]
          end
          raise ActiveRecord::Rollback
        end
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      puts out
      expected = [[:old, false, nil], [:full, "new"], [:reloaded, "new"], [:partial, false], [:missing, true]]
      assert_equal expected.map(&:inspect), out.lines.last(expected.size).map(&:strip)
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      [12, 11].each { |line| assert report.lines.any? { _1.start_with?("#{path}:#{line}:") }, log }
    end
  end
end
