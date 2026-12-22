# frozen_string_literal: true

# Run from the target checkout with bundle exec ruby -Itest PATH.
# This rejects the observed narrow types only. Withdrawal is allowed.
require "test_helper"
require "open3"
class InsideSelect < Minitest::Test
  def test_receiver
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" }
      path = "app/models/order.rb"
      File.open(File.join(root, path), "a") { |io| io.puts <<~SRC

        class Order
          def inside_id = id
          def inside_time = created_at
          def inside_via = inside_id
          def self.outside_id = select(:status).first!.inside_id
        end
      SRC
      }
      script = <<~SRC
        require "./config/environment"
        db = ActiveRecord::Base.connection
        abort unless db.adapter_name == "SQLite" && File.realpath(db.pool.db_config.database).start_with?(Dir.pwd + "/")
        db.transaction do
          db.execute("INSERT INTO customers (id, name, created_at, updated_at) VALUES (1, 'Sam', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
          db.execute("INSERT INTO orders (customer_id, created_at, updated_at) VALUES (1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
          full = Order.first!
          raise unless full.inside_id.is_a?(Order::Id) && full.inside_time.is_a?(ActiveSupport::TimeWithZone)
          thin = Order.select("status, NULL AS created_at").first!
          p [thin.inside_id, thin.inside_time, thin.inside_via, Order.outside_id]
          raise ActiveRecord::Rollback
        end
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      puts out
      assert_equal "[nil, nil, nil, nil]", out.lines.last.strip
      status, msg, log = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, msg + log
      lines = File.readlines(File.join(root, "sig/sigfactory/order.rbs")).grep(/^ +def (self\.)?(inside_|outside_)/)
      puts lines
      assert_equal 4, lines.length
      assert_empty lines.grep(/ -> ::(Order::Id|ActiveSupport::TimeWithZone)$/)
    end
  end
end
