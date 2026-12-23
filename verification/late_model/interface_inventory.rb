# SIGFACTORY_INTERFACES=0 or 1, COUNTERS points to the checkout with #766.
require "test_helper"
require "open3"

class InterfaceInventory < Minitest::Test
  def test_counts
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = true" }
      path = "app/models/reader_sample.rb"
      Probe.write(root, path, <<~SRC)
        class ReaderSample
          def visible(x) = x.title
          def identity(x) = x
          private
          def hidden(x) = x.title
        end
      SRC
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      script = <<~'SRC'
        require "json"
        require "./verification/targets/declaration_coverage"
        require "./verification/targets/slots"
        root, path = ARGV
        data = JSON.parse(File.read(File.join(root, ".sigfactory/results.json")))
        rbs = File.read(File.join(root, "sig/sigfactory/reader_sample.rbs"))
        puts rbs
        rows = Slots.slots(data).select { _1.kind == "parameters" && _1.owner.delete_prefix("::") == "ReaderSample" }
        p rows.map { [_1.method, _1.name, _1.typed, _1.interface] }
        inventory = DeclarationCoverage.new(path => File.read(File.join(root, path)))
        p params = inventory.measure([rbs]).fetch(:parameters)
        n = ENV["SIGFACTORY_INTERFACES"] == "1" ? 1 : 0
        abort unless params.values_at(:typed, :interface, :total) == [0, 2*n, 3]
        abort unless rows.map(&:method) == ["hidden"] && rows.none?(&:typed) && rows.count(&:interface) == n
      SRC
      out, error, status = Open3.capture3(RbConfig.ruby,"-e",script,root,path,chdir: ENV.fetch("COUNTERS"))
      puts out
      assert status.success?, error
    end
  end
end
