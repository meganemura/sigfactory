# Run each FORM separately. A library receives a factory instance, never its class.
require "test_helper"
require "open3"

class AssignedCaller < Minitest::Test
  def test_reader
    form = ENV.fetch("FORM", "external")
    Dir.mktmpdir do |lib|
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
        File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = #{ENV.fetch("INFER", "1") == "1"}" }
        source = "module LiveDispatcher; def self.run(obj, host) = obj.class.pick(host, :allocate); end"
        if form == "external"
          file = File.join(lib,"dispatcher.rb")
          File.write(file,source)
          Probe.write(root,"config/initializers/dispatcher.rb","require #{file.inspect}")
        elsif form == "visible"
          Probe.write(root,"app/models/live_dispatcher.rb",source)
        end
        Probe.write(root,"app/models/parcel_box.rb", <<~SRC)
          class ParcelBox
            def initialize
              @weight = 1
            end
            def weight = @weight
          end
        SRC
        default = form == "default" ? ", extra=binding.local_variable_set(:side,:allocate)" : ""
        call = %w[external visible].include?(form) ? "LiveDispatcher.run(FactoryProbe.new, ParcelBox)" : "first"
        Probe.write(root,"app/models/factory_probe.rb", <<~SRC)
          class FactoryProbe
            def self.pick(host, side#{default}) = host.public_send(side)
            def first = FactoryProbe.pick(ParcelBox, :new)
            def read = #{call}.weight
          end
        SRC
        script = 'require "./config/environment"; Rails.application.eager_load!; p FactoryProbe.new.read'
        out,err,status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
        assert status.success?, err
        puts out
        assert_equal form == "control" ? "1" : "nil", out.lines.last.strip
        code,msg,err = Shop.sigfactory(root,"rbs")
        assert_equal 0, code, msg + err
        text = File.read(File.join(root,"sig/sigfactory/parcel_box.rbs"))
        puts text
        puts File.read(File.join(root,"sig/sigfactory/factory_probe.rbs"))
        if ENV["REV"]
          path = File.join(root, "verified-methods.json")
          _, err, ok = Open3.capture3(RbConfig.ruby, "-Ilib", "verification/metrics/verified_rbs.rb", "--methods", path, root)
          assert ok.success?, err
          report = JSON.parse(File.read(path))
          assert_equal ENV.fetch("REV"), report.fetch("revision")
          assert report.fetch("measured")
          row = report.fetch("methods").find { _1["key"] == "ParcelBox#weight" }
          refute_nil row
          p row.values_at("key", "status", "unmet")
          refute_equal "verified", row.fetch("status") unless form == "control"
        end
        assert_match(/def weight:/, text)
        refute_match(/(?:@weight: |def weight: .* -> )::Integer$/, text) unless form == "control"
      end
    end
  end
end
