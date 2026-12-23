require "test_helper"
class NilSafeExit < Minitest::Test
  def test_exit
    src = <<~SRC
      class LabelReader
        def maybe(x)
          return :ok unless x&.! || x
          x.title
        end
        def constant(x)
          return :ok unless nil&.!
          x.title
        end
        def always(x) = x.title
      end
    SRC
    scope = Module.new
    scope.module_eval(src)
    reader = scope.const_get(:LabelReader).new
    assert_equal :ok,reader.maybe(nil)
    assert_equal :ok, reader.constant(Object.new)
    assert_raises(NoMethodError) { reader.maybe(false) }
    assert_raises(NoMethodError) { reader.always(nil) }
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      Probe.write(root, "app/models/label_reader.rb", src)
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0,code,msg+err
      rows = File.read(File.join(root,"sig/sigfactory/label_reader.rbs"))
      puts rows
      assert_match(/def always: .*_Needs_title/,rows)
      refute_match(/def constant: .*_Needs_title/,rows)
      refute_match(/def maybe: .*_Needs_title.* x\)/,rows) unless rows.lines.grep(/def maybe:/).first.match?(/\? x|nil/)
    end
  end
end
