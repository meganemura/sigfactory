require "test_helper"
require "sigfactory/needs"

# Process-local counterfactual only. No change to the gem checkout.
if ENV["READ_ELSE"] == "1"
  reading = Sigfactory::Needs::Reading
  nodes = reading.const_get(:STILL)
  reading.send(:remove_const, :STILL)
  reading.const_set(:STILL, (nodes | [Prism::ElseNode]).freeze)
end

class AlternateReads < Minitest::Test
  def test_alternatives
    form = ENV.fetch("FORM", "multi")
    assignment = {
      "multi" => "x, = [self]",
      "pattern" => "[self] => [x]",
      "default" => "x ||= self",
      "control" => ""
    }.fetch(form)
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = true" }
      path = "app/models/reading.rb"
      source = <<~SRC
        class Reading
          def title = :ok
          def left(x) = x.title
          def right(x)
            #{assignment}
            x.title
          end
          def relay(x, flag) = flag ? left(x) : right(x)
          def read = relay(nil, false)
        end
      SRC
      Probe.write(root, path, source)
      scope = Module.new
      scope.module_eval(source)
      obj = scope.const_get(:Reading).new
      assert_equal :title, assert_raises(NoMethodError) { obj.relay(nil, true) }.name
      if form == "control"
        assert_equal :title, assert_raises(NoMethodError) { obj.read }.name
      else
        assert_equal :ok, obj.read
      end
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      text = File.read(File.join(root, "sig/sigfactory/reading.rbs"))
      puts text
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts msg
      assert_includes [0, 1], code, err
      if form == "control" && ENV["READ_ELSE"] == "1" && ENV["SIGFACTORY_INTERFACES"] == "1"
        assert_match(/def relay: .*_Needs_title/, text)
        assert_match(/reading\.rb:9:/, msg)
      end
      unless form == "control"
        refute_match(/reading\.rb:9:/, msg)
        if form == "default"
          assert_match(/def relay: \((?:untyped|\(::Sigfactory::_Needs_title \| false\)\?) x,/, text)
        else
          refute_match(/def relay: .*_Needs_title/, text)
        end
      end
    end
  end
end
