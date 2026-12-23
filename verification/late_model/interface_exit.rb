require "test_helper"
class InterfaceExit < Minitest::Test
  def test_exit
    form = ENV.fetch("FORM")
    decl = { "alias" => "alias raise allowed", "direct" => "def raise = :ok", "macro" => "define_method(:raise) { :ok }", "plain" => "" }.fetch(form)
    src = <<~SRC
      class LabelReader
        def allowed = :ok
        #{decl}
        def flag = true
        def maybe(x)
          if flag
            raise
          else
            x.title
          end
        end
        def always(x) = x.title
        #{"def run = maybe(nil)" if ENV["CALLER"] == "1"}
      end
    SRC
    scope = Module.new
    scope.module_eval(src)
    reader = scope.const_get(:LabelReader).new
    if form == "plain"
      assert_raises(RuntimeError) { reader.maybe(nil) }
    else
      assert_equal :ok, reader.maybe(nil)
    end
    assert_raises(NoMethodError) { reader.always(nil) }
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      Probe.write(root, "app/models/label_reader.rb", src)
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0,code,msg+err
      rows = File.read(File.join(root,"sig/sigfactory/label_reader.rbs"))
      puts rows
      if ENV["CALLER"] == "1"
        status, out, stderr = Shop.sigfactory(root,"check","--no-baseline","app/models/label_reader.rb")
        assert_includes [0,1],status,stderr
        puts out
      end
      assert_match(/def always: .*_Needs_title/,rows)
      refute_match(/def maybe: .*_Needs_title/,rows) unless form == "plain"
    end
  end
end
