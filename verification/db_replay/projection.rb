# frozen_string_literal: true

require "test_helper"
require "open3"

class ProjectionReplay < Minitest::Test
  def test_persisted
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" } if ENV["INFER"] == "1"
      path = "app/services/projected_order.rb"
      Probe.write(root, path, <<~'SRC')
        class ProjectedOrder
          def ordinary = Order.first!.status
          def projected = Order.select("id, NULL AS status").first!.status
          def unknown = Order.select("id, 'other' AS status").first!.status
          def stamp = Order.select("id, NULL AS created_at").first!.created_at
          def identity = Order.select("NULL AS id").first!.id
          def direct = Order.select("id, NULL AS created_at").first!.created_at.year
          def omitted = Order.select(:status).first!.id
          def typo = Order.first!.created_at.yeear
          def full = Order.first!.id
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        db = ActiveRecord::Base.connection
        abort unless db.adapter_name == "SQLite" && File.realpath(db.pool.db_config.database).start_with?(Dir.pwd + "/")
        db.transaction do
          db.execute("INSERT INTO customers (id, name, created_at, updated_at) VALUES (1, 'Sam', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
          db.execute("INSERT INTO orders (customer_id, created_at, updated_at) VALUES (1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
          obj = ProjectedOrder.new
          raise unless obj.full.is_a?(Order::Id)
          begin
            obj.direct
            raise "expected a nil receiver"
          rescue NoMethodError => e
            raise unless e.name == :year && e.receiver.nil?
          end
          p [obj.ordinary, obj.projected, obj.unknown, obj.stamp, obj.identity, obj.omitted]
          raise ActiveRecord::Rollback
        end
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      puts out
      assert_equal ["pending", nil, nil, nil, nil, nil].inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report, log.lines.last(3)
      assert_includes report, "#{path}:9:"
      lines = File.readlines(File.join(root, "sig/sigfactory/projected_order.rbs"))
      reads = %w[stamp identity omitted].map { |name| lines.find { |l| l.include?("def #{name}:") } || flunk(name) }
      puts reads
      assert_empty reads.grep(/ -> ::(Order::Id|ActiveSupport::TimeWithZone)$/)
    end
  end
end
