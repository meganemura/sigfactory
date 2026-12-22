# frozen_string_literal: true

# SIGFACTORY_LEDGER=1 LEDGER_DIR=<existing scratch directory> bundle exec ruby -Itest PATH
# Run LedgerMain on slice.tsv with sig:::Order::_Record#note and on synthetic.tsv with stable:read1.
require "json"
require "test_helper"
require "open3"

class ForwardReplay < Minitest::Test
  def test_guarded_writer
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |f| f.puts "\nSigfactory.infer_types = true" }
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/query_scope.rb"
      Probe.write(root, path, <<~'SRC')
        class QueryScope
          def reread
            row = Order.first!
            row.note = "x"
            other = row
            return "fallback" unless row.note
            other.note = nil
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
          def forward = reread
          def outer = forward
          def use = outer.upcase
          def saved = snapshot
          def safe = saved.upcase
          def typo = saved.upcaze
        end
      SRC
      script = <<~'SRC'
        require "./config/environment"
        Customer.connection.execute("INSERT INTO customers (id, name, created_at, updated_at) VALUES (1, 'Sam', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
        Order.connection.execute("INSERT INTO orders (customer_id, created_at, updated_at) VALUES (1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
        p %i[reread forward outer use snapshot saved safe typo].map { |name|
          begin
            QueryScope.new.public_send(name)
          rescue NoMethodError => e
            e.name
          end
        }
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal [nil, nil, nil, :upcase, "x", "x", "X", :upcaze].inspect, out.lines.last.strip
      _, report, log = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts report
      rbs = File.readlines(File.join(root, "sig/sigfactory/query_scope.rbs")).grep(/def /)
      puts rbs
      ledger = File.join(root, ".sigfactory/ledger.tsv")
      if ENV["LEDGER_DIR"]
        lines = File.readlines(ledger)
        header = lines.shift
        rows = lines.grep(/^m:::QueryScope#/).reject { |l| l.start_with?("m:::QueryScope#typo\t") }
        assert_equal 7, rows.size
        File.write(File.join(ENV.fetch("LEDGER_DIR"), "slice.tsv"), header + rows.join)
        # Counterfactual premise only. The current extractor does not produce it.
        synthetic = rows.map do |line|
          next line unless line.start_with?("m:::QueryScope#reread\t")
          fields = line.split("\t", -1)
          fields[2] = JSON.generate(["stable:read1"] + JSON.parse(fields[2]))
          fields.join("\t")
        end
        File.write(File.join(ENV.fetch("LEDGER_DIR"), "synthetic.tsv"), header + synthetic.join)
      end
      unsafe = rbs.grep(/def (reread|forward|outer):.* -> ::String$/)
      assert_empty unsafe
    end
  end
end
