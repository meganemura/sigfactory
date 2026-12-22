# frozen_string_literal: true

require "test_helper"
require "open3"

class GuardReplay < Minitest::Test
  def test_name_scope
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/query_scope.rb"
      Probe.write(root, path, <<~'SRC')
        class QueryScope
          def direct
            row = Order.first!
            row.note = "x"
            if row.note
              row.reload
              row.note.upcase
            end
          end
          def shared
            row = Order.first!
            row.note = "x"
            other = row
            if row.note
              other.reload
              row.note.upcase
            end
          end
          def independent
            row = Order.first!
            row.note = "x"
            other = Order.find(row.id)
            if row.note
              other.reload
              row.note.upcase
            end
          end
          def untouched
            row = Order.first!
            row.note = "x"
            if row.note
              row.note.upcase
            end
          end
          def control = Order.first!.note.upcase
        end
      SRC
      script = <<~'SRC'
        require "./config/environment"
        Customer.connection.execute("INSERT INTO customers (id, name, created_at, updated_at) VALUES (1, 'Sam', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
        Order.connection.execute("INSERT INTO orders (customer_id, created_at, updated_at) VALUES (1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
        p %i[direct shared independent untouched control].map { |name|
          begin
            QueryScope.new.public_send(name)
          rescue NoMethodError => e
            e.name
          end
        }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal [:upcase, :upcase, "X", "X", :upcase].inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      assert_equal [7, 16, 35], report.lines.filter_map { |l| l[/^app\/models\/query_scope.rb:(\d+):/, 1]&.to_i }.uniq.sort, log
    end
  end
end
