# Run each FORM separately. A library receives a factory instance, never its class.
require "test_helper"
require "open3"

class AssignedConsumer < Minitest::Test
  def test_reader
    form = ENV.fetch("FORM", "external")
    Dir.mktmpdir do |lib|
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
        File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = #{ENV.fetch("INFER", "1") == "1"}" }
        source = "module LiveDispatcher; def self.run(obj, host) = obj.class.pick(host, :allocate); end"
        selector = ENV["UNIQUE"] == "1" ? "dispatch_parcel_for" : "pick"
        source = source.sub("pick", selector)
        source = source.sub("obj.class.#{selector}(host,", "obj.class.send(:public_send, :#{selector}, host,") if ENV["NESTED"] == "1"
        case ENV["SPELL"]
        when "path", "parallel", "single", "set"
          source = source.sub("obj.class.send(:public_send, :dispatch_parcel_for,", "obj.class.public_send(NAME,")
          write = {"set" => "const_set(:NAME, :dispatch_parcel_for)", "path" => "LiveDispatcher::NAME = :dispatch_parcel_for", "parallel" => "NAME, X = :dispatch_parcel_for, 1", "single" => "NAME = :dispatch_parcel_for"}.fetch(ENV["SPELL"])
          source << "; module LiveDispatcher; #{write}; end"
        when "selector"
          source = source.sub("obj.class.send(:public_send, :dispatch_parcel_for,", "(name = :dispatch_parcel_for; obj.class.public_send(name,").sub(":allocate);", ":allocate));")
        when "multi"
          source = source.sub(":dispatch_parcel_for") { %q{:"dispatch_parcel_\u{66 6f 72}"} }
        when "escaped"
          source = source.sub(":dispatch_parcel_for") { %q{:"dispatch_parcel_\x66or"} }
        when "local"
          source = source.sub("obj.class.send(:public_send,", "(op = :public_send; obj.class.send(op,").sub(":allocate);", ":allocate));")
        end
        # Mirror only the text for the scanner. Runtime continues to require the external file.
        if %w[mirror normal].include?(form)
          source = source.sub(":allocate", ":new") if form == "normal"
          Probe.write(root, "tools/dispatcher_copy.rb", source)
        end
        if %w[external mirror normal].include?(form)
          file = File.join(lib,"dispatcher.rb")
          if %w[0 1].include?(ENV["SPLIT"]) && ENV["SPELL"] == "single" && ENV["UNIQUE"] == "1" && ENV["NESTED"] == "1"
            body, write = source.split("; module LiveDispatcher; ",2)
            sibling = File.join(lib,"selector.rb")
            if ENV["SPLIT"] == "0"
              body = source
              write = "end"
            end
            File.write(sibling, "module LiveDispatcher; #{write}")
            source = "require_relative \"selector\"; #{body}"
          end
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
            def grams = weight
            def bump = grams.succ
          end
        SRC
        default = form == "default" ? ", extra=binding.local_variable_set(:side,:allocate)" : ""
        call = %w[external visible mirror normal].include?(form) ? "LiveDispatcher.run(FactoryProbe.new, ParcelBox)" : "first"
        Probe.write(root,"app/models/factory_probe.rb", <<~SRC)
          class FactoryProbe
            def self.#{selector}(host, side#{default}) = host.public_send(side)
            def first = FactoryProbe.#{selector}(ParcelBox, :new)
            def read = #{call}
          end
        SRC
        script = <<~SRC
          require "./config/environment"
          Rails.application.eager_load!
          box = FactoryProbe.new.read
          abort "mirror was loaded" if $LOADED_FEATURES.any? { _1.end_with?("/tools/dispatcher_copy.rb") }
          abort "unexpected dispatcher" if %w[mirror normal].include?("#{form}") && LiveDispatcher.method(:run).source_location.first != #{file.inspect}
          p [box.weight, box.grams]
          begin
            p box.bump
          rescue NoMethodError => e
            raise unless e.name == :succ && e.receiver.nil?
            puts "nil.succ"
          end
        SRC
        out,err,status = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
        assert status.success?, err
        puts out
        assert_equal %w[control normal].include?(form) ? ["[1, 1]", "2"] : ["[nil, nil]", "nil.succ"], out.lines.last(2).map(&:strip)
        code,msg,err = Shop.sigfactory(root,"rbs")
        assert_equal 0, code, msg + err
        text = File.read(File.join(root,"sig/sigfactory/parcel_box.rbs"))
        puts text
        puts File.read(File.join(root,"sig/sigfactory/factory_probe.rbs"))
        status, output, errors = Shop.sigfactory(root,"check","--no-baseline","app/models/parcel_box.rb")
        puts output
        assert_includes [0,1], status, errors
        actual = output.lines.grep(/parcel_box\.rb:7:/)
        if %w[control normal].include?(form)
          assert_match(/def grams: .* -> ::Integer$/, text) if form == "normal"
          assert_empty actual
        else
          assert_match(/def grams: .* -> .*nil/, text) if form == "mirror"
          refute_match(/(?:@weight: |def (?:weight|grams): .* -> )::Integer$/, text)
          refute_empty actual if text.lines.grep(/def grams:.*nil/).any?
        end
      end
    end
  end
end
