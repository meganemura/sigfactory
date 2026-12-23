# Run FORM=external, visible, direct, class, method and control separately with bundle exec ruby -Itest PATH.
require "test_helper"
require "open3"

class IndirectCaller < Minitest::Test
  def test_instance_method
    Dir.mktmpdir do |lib|
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
        File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
        vendor = File.join(root, "vendor/tracking/tracking.rb")
        File.write(vendor, File.readlines(vendor).grep_v(/on_load\(:action_mailer\)/).join)
        form = ENV.fetch("FORM","external")
        call = {
          "external"=>"LiveDispatcher.run(Page.new, Tally)",
          "visible"=>"LiveDispatcher.run(Page.new, Tally)",
          "class"=>"Page.new.class.public_send(%w[pi ck].join,Tally,:prepend)",
          "method"=>"Page.new.class.method(%w[pi ck].join).call(Tally,:prepend)",
          "control"=>"nil",
          "direct"=>"Page.pick(Tally,:prepend)"
        }.fetch(form)
        external = "module LiveDispatcher; def self.run(obj, host) = obj.class.pick(host, :prepend); end"
        if ENV["NESTED"] == "1"
          external = external.sub("obj.class.pick(host,", "obj.class.send(:public_send, :pick, host,")
        end
        if ENV["UNIQUE"] == "1"
          external = external.gsub("pick", "dispatch_marker_for")
          call = call.gsub("pick", "dispatch_marker_for").gsub("%w[pi ck]", "%w[dispatch_marker _for]")
        end
        if form == "external"
          path = File.join(lib,"dispatcher.rb")
          File.write(path, external)
          Probe.write(root,"config/initializers/dispatcher.rb","require #{path.inspect}")
        elsif form == "visible"
          Probe.write(root,"app/models/live_dispatcher.rb", external)
        end
        Probe.write(root,"app/models/page.rb", <<~SRC)
          class Page
            def self.#{ENV["UNIQUE"] == "1" ? "dispatch_marker_for" : "pick"}(host, side)
              host.public_send(side, Marker)
            end
          end
        SRC
        Probe.write(root,"app/models/marker.rb", <<~SRC)
          module Marker
            def stamp_value = "changed"
          end
        SRC
        Probe.write(root,"app/models/tally.rb", <<~SRC)
          class Tally
            def stamp_value = 7
            def self.install
              Page.#{ENV["UNIQUE"] == "1" ? "dispatch_marker_for" : "pick"}(Tally, :equal?)
              #{call}
            end
            def read = stamp_value
          end
        SRC
        script = <<~SRC
          require "./config/environment"
          Rails.application.eager_load!
          p Tally.new.read
          Tally.install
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
end
