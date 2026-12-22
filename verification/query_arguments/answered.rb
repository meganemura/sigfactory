# frozen_string_literal: true

require "test_helper"
require "open3"

class AnsweredReplay < Minitest::Test
  def test_name_scope
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      if ENV["TYPED_BOUNDARY"] == "1"
        # Synthetic signatures isolate whether the filter drops otherwise visible findings.
        Probe.write(root, "sig/projection_boundary.rbs", <<~RBS)
          class Order
            def reload: () -> self
          end
          class Order::ActiveRecord_AssociationRelation
            def reselect: (:id) -> self
          end
          class Order::ActiveRecord_Relation
            def reselect: (:id) -> self
          end
        RBS
      end
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/query_scope.rb"
      Probe.write(root, path, <<~'SRC')
        class QueryScope
          class Row < SimpleDelegator; end
          def projected = Order.select("orders.*, 3 AS bonus_count").first!.bonus_count
          def ordinary = Order.first!.bonus_count
          def unrelated = Customer.first!.bonus_count
          def delegated = Row.new(Order.first!).totl
          def control = Order.first!.totl
          def comment = Order.select("orders.* /* 3 AS bonus_count */").first!.bonus_count
          def replaced = Order.select("orders.*, 3 AS bonus_count").reselect(:id).first!.bonus_count
          def refreshed = Order.select("orders.*, 3 AS bonus_count").first!.reload.bonus_count
          def joined = Order.where(id: 1).first!.bonus_count
          def subquery = Order.select("orders.*, (SELECT 3 AS bonus_count) AS actual_count").first!.bonus_count
          def quoted = Order.select("orders.*, '3 AS bonus_count' AS actual_count").first!.bonus_count
          def removed = Order.select("orders.*, 3 AS bonus_count").unscope(:select).first!.bonus_count
        end
      SRC
      script = <<~'SRC'
        require "./config/environment"
        Customer.connection.execute("INSERT INTO customers (id, name, created_at, updated_at) VALUES (1, 'Sam', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
        Order.connection.execute("INSERT INTO orders (customer_id, created_at, updated_at) VALUES (1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
        p %i[projected ordinary unrelated delegated control comment replaced refreshed joined subquery quoted removed].map { |name|
          begin
            QueryScope.new.public_send(name)
          rescue NoMethodError => e
            e.name
          end
        }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal [3, :bonus_count, :bonus_count, :totl, :totl, :bonus_count, :bonus_count, :bonus_count, :bonus_count, :bonus_count, :bonus_count, :bonus_count].inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      assert_equal [4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14], report.lines.filter_map { |l| l[/^app\/models\/query_scope.rb:(\d+):/, 1]&.to_i }.uniq.sort, log
    end
  end
end
