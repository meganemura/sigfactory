# frozen_string_literal: true
# Run on the target checkout with REV=$(git rev-parse HEAD) INFER=1 bundle exec ruby -Itest PATH.
# Omit INFER for the default control. The report checks the base writer separately.
require "test_helper"
require "json"
require "open3"

class InPlaceProjection < Minitest::Test
  def test_id
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" } if ENV["INFER"]
      operations = {full: "nil", direct: "rows = rows.select(:status)", inplace: "rows.reselect!(:status)", writer: "rows.select_values = [:status]", joined: "rows.merge!(Order.select(:status))", via_alias: "other = rows; other.reselect!(:status)"}
      # Run separately so a direct writer cannot hide a missed interprocedural write.
      operations = {full: "nil", joined: "apply(rows, Order.select(:status))"} if ENV["FORWARD"]
      source = operations.map do |key, line|
        "  def #{key}\n    rows = Order.all\n    #{line}\n    rows.first!.id\n  end"
      end
      source << "  def apply(rows, other) = rows.merge!(other)" if ENV["FORWARD"]
      Probe.write(root,"app/models/projection.rb","class Projection\n#{source.join("\n")}\nend\n")
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        db = ActiveRecord::Base.connection
        abort unless db.adapter_name == "SQLite" && File.realpath(db.pool.db_config.database).start_with?(Dir.pwd + "/")
        db.transaction do
          db.execute("INSERT INTO customers (id, name, created_at, updated_at) VALUES (1, 'Sam', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
          db.execute("INSERT INTO orders (customer_id, created_at, updated_at) VALUES (1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
          obj = Projection.new
          puts JSON.generate(#{operations.keys.inspect}.to_h { |k| [k,obj.public_send(k).class.name] })
          raise ActiveRecord::Rollback
        end
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?,err
      actual = JSON.parse(out.lines.last)
      p actual
      assert_equal "Order::Id", actual.fetch("full")
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      rows = File.readlines(File.join(root,"sig/sigfactory/projection.rbs"))
      puts rows
      misses = actual.except("full").filter_map do |key, value|
        assert_equal "NilClass", value
        result = rows.find { _1.include?("def #{key}:") }.split(" -> ").last.strip
        key unless result == "untyped" || result.match?(/nil|NilClass|\?/)
      end
      puts File.readlines(File.join(root,"sig/sigfactory/order.rbs")).grep(/def (self.all|id|first!|reselect!|select_values=):/)
      if ENV["REV"]
        path = File.join(root, "verified-methods.json")
        _, err, ok = Open3.capture3(RbConfig.ruby, "-Ilib", "verification/metrics/verified_rbs.rb", "--methods", path, root)
        assert ok.success?, err
        report = JSON.parse(File.read(path))
        assert_equal ENV.fetch("REV"), report.fetch("revision")
        assert report.fetch("measured")
        report.fetch("methods").each do |r|
          key = r.fetch("key")
          p r.values_at("key", "status", "unmet") if key.start_with?("Projection#") || %w[Order#id Order.all Order::ActiveRecord_Relation#first!].include?(key)
        end
      end
      assert_empty misses
    end
  end
end
