# CHECK_EVIDENCE=1 stops after the rename and checks the per-method report.
require "test_helper"
require "open3"

class LocalRails < Minitest::Test
  def test_rename
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = true" }
      producer = File.join(root, "app/models/order.rb")
      consumer = "app/models/label_view.rb"
      Probe.write(root, consumer, <<~SRC)
        class LabelView
          def item = Order.new.labels.fetch(3)
          def upper = item.upcase
        end
      SRC
      original = File.read(producer)
      observed = []
      names = ENV["CHECK_EVIDENCE"] ? %w[count 個数] : %w[count 個数 count]
      names.each_with_index do |name, i|
        File.write(producer, original + <<~SRC)
          class Order
            def labels
              #{name} = 0; a = "abc".chars
              a.send(:push, 7)
              a
            end
          end
        SRC
        script = <<~'SRC'
          require "./config/environment"
          view = LabelView.new
          abort unless view.item == 7
          begin
            view.upper
            abort "expected an error"
          rescue NoMethodError => e
            raise unless e.name == :upcase && e.receiver == 7
          end
        SRC
        output, status = Open3.capture2e(Shop::UNBUNDLED, RbConfig.ruby, "-e", script, chdir: root, unsetenv_others: true)
        assert status.success?, output
        if i.zero? || ENV["FULL"]
          code, msg, err = Shop.sigfactory(root, "rbs")
          assert_equal 0, code, msg + err
        end
        code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", consumer)
        assert_includes [0, 1], code, err
        signatures = %w[order label_view].flat_map do |file|
          File.readlines(File.join(root, "sig/sigfactory/#{file}.rbs")).grep(/def (labels|item|upper):/).map(&:strip)
        end
        p [name, signatures, msg, err]
        assert_equal 3, signatures.size
        if i == 1 && ENV["CHECK_EVIDENCE"]
          path = File.join(root, "verified-methods.json")
          _, errors, ok = Open3.capture3(RbConfig.ruby, "-Ilib", "verification/metrics/verified_rbs.rb", "--methods", path, root)
          assert ok.success?, errors
          report = JSON.parse(File.read(path))
          assert_equal `git rev-parse HEAD`.strip, report.fetch("revision")
          assert report.fetch("measured")
          %w[Order#labels LabelView#item LabelView#upper].each do |key|
            row = report.fetch("methods").find { _1["key"] == key }
            refute_nil row, key
            p row.values_at("key", "status", "unmet")
            refute_equal "verified", row.fetch("status") if signatures.any? { |sig| sig.match?(/def item: .* -> ::String$/) }
          end
        end
        observed << signatures
      end
      assert_equal observed.first, observed.last unless ENV["CHECK_EVIDENCE"]
      assert_equal observed.first, observed[1]
      refute_match(/def item: .* -> ::String$/, observed.flatten.join("\n"))
    end
  end
end
