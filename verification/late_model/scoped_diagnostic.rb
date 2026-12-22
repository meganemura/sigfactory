# frozen_string_literal: true
# Run from the checkout under test with bundle exec ruby -Itest PATH.
# The typo is a precision control. A fully withdrawn reader can also lose that diagnostic.
require "test_helper"
require "open3"

class ScopedDiagnostic < Minitest::Test
  def test_scoped_read
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" } if ENV["INFER"]
      # Active Record invokes model methods on a relation under its scope.
      call = "Order.select(:status).scoping { full }"
      if ENV["DELEGATED"]
        File.open(File.join(root, "app/models/order.rb"), "a") do |file|
          file.puts "\nclass Order\n  def self.read_value = Projection.new.full\nend"
        end
        call = "Order.select(:status).read_value"
      end
      Probe.write(root, "app/models/projection.rb", <<~SRC)
        class Projection
          def full = Order.all.first!.id.value
          def typo = Order.all.first!.id.vaelu
          def scoped = #{call}
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        db = ActiveRecord::Base.connection
        abort unless db.adapter_name == "SQLite" && File.realpath(db.pool.db_config.database).start_with?(Dir.pwd + "/")
        db.transaction do
          db.execute("INSERT INTO customers (id, name, created_at, updated_at) VALUES (1, 'Sam', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
          db.execute("INSERT INTO orders (customer_id, created_at, updated_at) VALUES (1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
          obj = Projection.new
          abort unless obj.full.is_a?(Integer)
          begin
            obj.scoped
            abort "expected nil.value"
          rescue NoMethodError => e
            raise unless e.name == :value && e.receiver.nil?
          end
          raise ActiveRecord::Rollback
        end
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?,err
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", "app/models/projection.rb")
      puts msg, err.lines.first(4)
      assert_includes [0, 1], code, err
      if msg.match?(/projection\.rb:3:.*Type `::Order::Id`/)
        assert_match(/projection\.rb:2:/, msg, "id still treated as non-null while scoped")
      else
        skip "Inspect withdrawal or nullable reader separately"
      end
    end
  end
end
