require "test_helper"

class EnsureCaller < Minitest::Test
  def test_exit
    action = ENV.fetch("EXIT", "return")
    suppress = !%w[normal helper_normal].include?(action)
    ending = {"helper" => "finish", "helper_normal" => "finish", "return" => "return :ok", "normal" => ":ok", "bare" => "throw :done, :ok", "qualified" => "Kernel.throw :done, :ok"}.fetch(action)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = true" }
      path = "app/models/reading.rb"
      source = <<~SRC
        class Reading
          def leaf(x) = x.title
          def relay(x)
            leaf(x)
          ensure
            #{ending}
          end
          def read = #{%w[bare qualified helper helper_normal].include?(action) ? "catch(:done) { relay(nil) }" : "relay(nil)"}
          #{"def finish = " + (action == "helper" ? "throw :done, :ok" : ":ok") if action.start_with?("helper")}
        end
      SRC
      Probe.write(root, path, source)
      scope = Module.new
      scope.module_eval(source)
      obj = scope.const_get(:Reading).new
      if suppress
        assert_equal :ok, obj.read
      else
        assert_equal :title, assert_raises(NoMethodError) { obj.read }.name
      end
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      puts File.read(File.join(root, "sig/sigfactory/reading.rbs"))
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts msg
      assert_includes [0, 1], code, err
      refute_match(/reading\.rb:8:/, msg) if suppress
    end
  end
end
