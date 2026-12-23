# Run FORM=dots, named, direct or next in separate processes.
require "test_helper"
class ForwardedExit < Minitest::Test
  def test_forwarded_exit
    form = ENV.fetch("FORM","dots")
    forward = form == "named" ? "&block" : "..."
    call = form == "direct" ? "leaf" : "relay"
    exit_kind = form == "next" ? "next" : "break"
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      path = "app/models/reading.rb"
      source = <<~SRC
        class Reading
          def leaf(x)
            yield
            x.title
          end
          def relay(x, #{forward}) = leaf(x, #{forward})
          def read(value = nil) = #{call}(#{ENV.fetch("ARG","nil")}) { #{exit_kind} :ok }
        end
      SRC
      Probe.write(root,path,source)
      scope = Module.new
      scope.module_eval(source)
      reader = scope.const_get(:Reading).new
      if form == "next"
        e = assert_raises(NoMethodError) { reader.read }
        assert_equal :title, e.name
      else
        assert_equal :ok, reader.read
      end
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0, code, msg+err
      p JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))).fetch("interfaces", []).select { _1["owner"] == "::Reading" }
      puts File.read(File.join(root,"sig/sigfactory/reading.rbs"))
      code,msg,err = Shop.sigfactory(root,"check","--no-baseline",path)
      puts msg
      assert_includes [0,1],code,err
      refute_match(/reading\.rb:7:/,msg) unless form == "next"
    end
  end
end
