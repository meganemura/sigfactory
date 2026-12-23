# Run with bundle exec ruby -Itest PATH. Set MIRROR=1 to supply the lazy caller's source for analysis only.
require "test_helper"
require "open3"

class LateDispatcher < Minitest::Test
  def test_one_boot_two_paths
    Dir.mktmpdir do |lib|
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
        File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = true" }
        lazy = File.join(lib, "late.rb")
        entry = File.join(lib, "entry.rb")
        source = "module LiveDispatcher; def self.build(obj, host) = obj.class.pick(host, :allocate); end"
        File.write(lazy, source)
        File.write(entry, <<~SRC)
          module LiveDispatcher
            def self.run(obj, host)
              require_relative "late"
              build(obj, host)
            end
          end
        SRC
        Probe.write(root, "config/initializers/dispatcher.rb", "require #{entry.inspect}")
        Probe.write(root, "tools/entry_text.rb", File.read(entry))
        Probe.write(root, "tools/late_text.rb", source) if ENV["MIRROR"] == "1"
        Probe.write(root, "app/models/parcel_box.rb", <<~SRC)
          class ParcelBox
            def initialize
              @weight = 1
            end
            def weight = @weight
            def grams = weight
            def bump = grams.succ
          end
        SRC
        Probe.write(root, "app/models/factory_probe.rb", <<~SRC)
          class FactoryProbe
            def self.pick(host, side) = host.public_send(side)
            def read(later)
              return FactoryProbe.pick(ParcelBox, :new) unless later
              LiveDispatcher.run(self, ParcelBox)
            end
          end
        SRC
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        rbs = File.read(File.join(root, "sig/sigfactory/parcel_box.rbs"))
        puts rbs
        script = <<~SRC
          require "./config/environment"
          Rails.application.eager_load!
          abort unless LiveDispatcher.method(:run).source_location.first == #{entry.inspect}
          abort if $LOADED_FEATURES.include?(#{lazy.inspect}) || LiveDispatcher.respond_to?(:build)
          factory = FactoryProbe.new
          p factory.read(false).bump
          abort if $LOADED_FEATURES.include?(#{lazy.inspect})
          box = factory.read(true)
          abort unless LiveDispatcher.method(:build).source_location.first == #{lazy.inspect}
          abort unless box.weight.nil? && box.grams.nil?
          begin
            box.bump
            abort
          rescue NoMethodError => e
            raise unless e.name == :succ && e.receiver.nil?
            puts "nil.succ"
          end
        SRC
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
        assert ok.success?, err
        p out.lines.last(2).map(&:strip)
        assert_equal ["2","nil.succ"], out.lines.last(2).map(&:strip)
        status, output, errors = Shop.sigfactory(root, "check", "--no-baseline", "app/models/parcel_box.rb")
        assert_includes [0,1], status, errors
        puts output
        if ENV["MIRROR"] == "add"
          Probe.write(root, "tools/late_text.rb", source)
          status, output, errors = Shop.sigfactory(root, "check", "--no-baseline", "app/models/parcel_box.rb")
          assert_includes [0,1], status, errors
          rbs = File.read(File.join(root, "sig/sigfactory/parcel_box.rbs"))
          puts "After adding the caller", rbs, output
          assert_match(/def grams: .*nil/, rbs)
        end
        refute_match(/(?:@weight: |def (?:weight|grams): .* -> )::Integer$/, rbs)
        assert_match(/parcel_box\.rb:7:.*succ/, output) if rbs.match?(/def grams: .*nil/)
      end
    end
  end
end
