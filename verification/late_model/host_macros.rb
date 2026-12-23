# Run each FORM separately, with the same Shop vendor exclusion as named-prepends.
require "test_helper"
require "open3"

class HostMacros < Minitest::Test
  def test_instance_method
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      vendor = File.join(root, "vendor/tracking/tracking.rb")
      File.write(vendor, File.readlines(vendor).grep_v(/on_load\(:action_mailer\)/).join)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      form = ENV.fetch("FORM","late")
      body = {
        "delegate"=>'delegate :value, to: :stamp, prefix: true',
        "forward"=>'extend Forwardable; def_delegator :stamp, :value, :stamp_value',
        "attr"=>'attr_reader :stamp_value',
        "control"=>"def unrelated = 0",
        "direct"=>'def stamp_value = "changed"',
        "mixed"=>"include ::Marker",
        "late"=>"def self.attach = include(::Marker)",
        "hook"=>"def self.prepended(host) = host.prepend(::Marker)"
      }.fetch(form)
      Probe.write(root,"app/models/marker.rb", <<~SRC)
        module Marker
          def stamp_value = "changed"
        end
      SRC
      Probe.write(root,"app/models/stamp.rb", <<~SRC)
        module Stamp
          #{body}
        end
      SRC
      Probe.write(root,"app/models/tally.rb", <<~SRC)
        class Tally
          def stamp = self
          def value = "changed"
          def stamp_value = 7
          def self.install(host)
            host.prepend ::Stamp
          end
          def read = stamp_value
        end
      SRC
      script = <<~SRC
        require "./config/environment"
        Rails.application.eager_load!
        p Tally.new.read
        #{"Stamp.attach" if form == "late"}
        Tally.install(Tally)
        p Tally.new.method(:stamp_value).owner
        p Tally.new.read
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
      assert ok.success?, err
      puts out
      assert_equal "7", out.lines[-3].strip
      stable = form == "control"
      assert_equal stable ? "Tally" : (%w[direct delegate forward attr].include?(form) ? "Stamp" : "Marker"), out.lines[-2].strip
      assert_equal stable ? "7" : (form == "attr" ? "nil" : '"changed"'), out.lines.last.strip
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
