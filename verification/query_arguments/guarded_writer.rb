# frozen_string_literal: true

require "test_helper"
require "open3"

class GuardedWriterReplay < Minitest::Test
  def test_guarded_writer
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |f| f.puts "\nSigfactory.infer_types = true" } if ENV["INFER"] == "1"
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/query_scope.rb"
      Probe.write(root, path, <<~'SRC')
        class QueryScope
          def direct
            row = Order.first!
            row.note = "x"
            if row.note
              row.note = nil
              row.note.upcase
            end
          end
          def shared
            row = Order.first!
            row.note = "x"
            other = row
            if row.note
              other.note = nil
              row.note.upcase
            end
          end
          def independent
            row = Order.first!
            row.note = "x"
            other = Order.find(row.id)
            if row.note
              other.note = nil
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
          def reread
            row = Order.first!
            row.note = "x"
            other = row
            return "fallback" unless row.note
            other.note = nil
            row.note
          end
          def direct_read
            row = Order.first!
            row.note = "x"
            return "fallback" unless row.note
            row.note = nil
            row.note
          end
          def snapshot
            row = Order.first!
            row.note = "x"
            other = row
            value = row.note
            return "fallback" unless value
            other.note = nil
            value
          end
        end
      SRC
      script = <<~'SRC'
        require "./config/environment"
        Customer.connection.execute("INSERT INTO customers (id, name, created_at, updated_at) VALUES (1, 'Sam', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
        Order.connection.execute("INSERT INTO orders (customer_id, created_at, updated_at) VALUES (1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
        p %i[direct shared independent untouched control reread direct_read snapshot].map { |name|
          begin
            QueryScope.new.public_send(name)
          rescue NoMethodError => e
            e.name
          end
        }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal [:upcase, :upcase, "X", "X", :upcase, nil, nil, "x"].inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      rbs = File.readlines(File.join(root, "sig/sigfactory/query_scope.rbs")).grep(/def (reread|direct_read|snapshot):/)
      puts rbs
      assert_equal 3, rbs.size
      rbs.reject { _1.include?("def snapshot:") }.each do |line|
        assert_match(/ -> (?:untyped|.*nil.*|.*[?])$/, line.strip)
      end
      assert_equal [7, 16, 35], report.lines.filter_map { |l| l[/^app\/models\/query_scope.rb:(\d+):/, 1]&.to_i }.select { _1 <= 35 }.uniq.sort, log
    end
  end
end
