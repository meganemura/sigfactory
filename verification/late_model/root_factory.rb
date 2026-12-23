# Run each FORM separately, with the same Shop vendor exclusion as named-prepends.
require "test_helper"
require "open3"

class RootFactory < Minitest::Test
  def test_instance_method
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      vendor = File.join(root, "vendor/tracking/tracking.rb")
      File.write(vendor, File.readlines(vendor).grep_v(/on_load\(:action_mailer\)/).join)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      form = ENV.fetch("FORM","override")
      raise unless %w[override control].include?(form)
      Probe.write(root,"app/models/marker.rb", <<~SRC)
        module Marker
          def stamp_value = "changed"
        end
      SRC
      Probe.write(root,"app/models/stamp.rb", <<~SRC)
        module Stamp
          def unrelated = 0
        end
      SRC
      Probe.write(root,"app/models/tally.rb", <<~SRC)
        class Tally
          module Factory
            def new(...) = ::Stamp
          end
          def stamp_value = 7
          def self.install(host)
            #{"::Class.singleton_class.prepend(Factory)" if form == "override"}
            ::Class.new.include(::Marker)
            host.prepend ::Stamp
          end
          def read = stamp_value
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        p Tally.new.read
        Tally.install(Tally)
        p Tally.new.method(:stamp_value).owner
        p Tally.new.read
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert ok.success?, err
      puts out
      assert_equal "7", out.lines[-3].strip
      stable = form == "control"
      assert_equal stable ? "Tally" : "Marker", out.lines[-2].strip
      assert_equal stable ? "7" : '"changed"', out.lines.last.strip
      code, msg, err = Shop.sigfactory(root,"rbs")
      assert_equal 0, code, msg + err
      rows = File.readlines(File.join(root,"sig/sigfactory/tally.rbs")).grep(/def (stamp_value|read):/)
      puts rows
      assert_equal 2, rows.size
      rows.each do |row|
        result = row.split(" -> ").last.strip
        if stable
          assert_includes ["untyped", "::Integer"], result
        else
          assert_includes ["untyped", "::Integer | ::String", "::String | ::Integer"], result
        end
      end
    end
  end
end
