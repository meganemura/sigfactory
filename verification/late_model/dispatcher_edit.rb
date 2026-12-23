# Change only the required library after the first generation, then compare with fresh facts.
require "test_helper"
require "open3"

class DispatcherEdit < Minitest::Test
  def test_reader
    Dir.mktmpdir do |lib|
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
        File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
        source = "module LiveDispatcher; def self.run(obj, host) = obj.class.pick(host, :allocate); end"
        selector = "dispatch_parcel_for"
        source = source.sub("pick", selector)
        # Keep the basename identical across the three placements.
        location = ENV.fetch("DISPATCH_LOCATION", "external")
        directory = {"external" => lib, "lib" => File.join(root, "lib"), "tools" => File.join(root, "tools")}.fetch(location)
        FileUtils.mkdir_p(directory)
        file = File.join(directory, "live_dispatcher.rb")
        Probe.write(root,"config/initializers/dispatcher.rb","require #{file.inspect}")
        Probe.write(root,"app/models/parcel_box.rb", <<~SRC)
          class ParcelBox
            def initialize
              @weight = 1
            end
            def weight = @weight
            def grams = weight
            def bump = grams.succ
          end
        SRC
        Probe.write(root,"app/models/factory_probe.rb", <<~SRC)
          class FactoryProbe
            def self.#{selector}(host, side) = host.public_send(side)
            def first = FactoryProbe.#{selector}(ParcelBox, :new)
            def read = LiveDispatcher.run(FactoryProbe.new, ParcelBox)
          end
        SRC
        script = <<~SRC
          require "./config/environment"
          Rails.application.eager_load!
          box = FactoryProbe.new.read
          abort "unexpected dispatcher" if LiveDispatcher.method(:run).source_location.first != #{file.inspect}
          p [box.weight, box.grams]
          begin
            p box.bump
          rescue NoMethodError => e
            raise unless e.name == :succ && e.receiver.nil?
            puts "nil.succ"
          end
        SRC
        rows = [:new,:allocate,:fresh].map do |phase|
          File.write(file,source.sub(":allocate",":#{phase}")) unless phase == :fresh
          out,err,status=Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
          assert status.success?,err
          assert_equal phase == :new ? ["[1, 1]", "2"] : ["[nil, nil]", "nil.succ"],out.lines.last(2).map(&:strip)
          FileUtils.rm_f(File.join(root,Sigfactory::Workspace::FACTS)) if phase == :fresh
          code,msg,err=Shop.sigfactory(root,"rbs")
          assert_equal 0,code,msg+err
          sig=File.readlines(File.join(root,"sig/sigfactory/parcel_box.rbs")).find { |line| line.include?("def grams:") }
          calls=JSON.parse(File.read(File.join(root,Sigfactory::Workspace::FACTS))).fetch("library_calls", {}).fetch("FactoryProbe.#{selector}", nil)
          p [phase,out.lines.last.strip,sig.strip,calls]
          [sig,calls]
        end
        # Equality alone would accept the same incorrect Integer in both runs.
        unsafe = [:incremental, :fresh].zip(rows.drop(1)).filter_map do |phase, (sig, _)|
          result = sig.split("->").last.strip
          [phase, result] unless result == "untyped" || result.match?(/\bnil\b|\?\z/)
        end
        assert_empty unsafe, "grams returned nil in both runs"
        assert_equal rows[2], rows[1]
      end
    end
  end
end
