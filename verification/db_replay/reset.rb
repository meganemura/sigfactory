# frozen_string_literal: true

require "test_helper"
require "open3"

class ResetReplay < Minitest::Test
  def test_cache_boundaries
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      script = <<~'SRC'
        require "./config/environment"
        db = ActiveRecord::Base.connection
        abort unless db.adapter_name == "SQLite" && File.realpath(db.pool.db_config.database).start_with?(Dir.pwd + "/")
        def read(record)
          record.tracker
        rescue ActiveModel::MissingAttributeError
          :missing_attribute
        rescue NoMethodError => e
          raise unless e.name == :tracker
          :no_method
        end
        db.transaction do
          Order.reset_column_information
          before = Order.new
          db.add_column :orders, :tracker, :string, null: false, default: "new"
          abort unless db.column_exists?(:orders, :tracker)
          after = Order.new
          p [:warm, read(before), read(after)]
          Order.reset_column_information
          fresh = Order.new
          p [:reset, read(before), read(after), read(fresh)]
          begin
            before.tracker = "assigned"
          rescue ActiveModel::MissingAttributeError
            p [:write, :missing_attribute]
          end
          fresh.tracker = "assigned"
          p [:fresh_write, read(fresh)]
          Order.ignored_columns += ["tracker"]
          Order.reset_column_information
          p [:ignored, read(Order.new), db.column_exists?(:orders, :tracker)]
          raise ActiveRecord::Rollback
        end
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      expected = [[:warm, :no_method, :no_method], [:reset, nil, nil, "new"],
                  [:write, :missing_attribute], [:fresh_write, "assigned"], [:ignored, :no_method, true]]
      assert_equal expected.map(&:inspect), out.lines.last(expected.size).map(&:strip)
    end
  end
end
