require "test_helper"
class TruthExit < Minitest::Test
  def test_truth
    form = ENV.fetch("FORM")
    decl = {"alias"=>"alias nil? yes\n  alias ! yes", "direct"=>"def nil? = true\n  def ! = true", "plain"=>""}.fetch(form)
    obj = "class Sentinel\n  def yes = true\n  #{decl}\nend\n"
    src = <<~SRC
      class LabelReader
        def maybe(x)
          return :ok if x.nil?
          x.title
        end
        def negated(x)
          return :ok if !x
          x.title
        end
        def bare(x)
          return :ok unless x
          x.title
        end
        def call_maybe = maybe(Sentinel.new)
        def call_negated = negated(Sentinel.new)
        def call_bare = bare(Sentinel.new)
      end
    SRC
    scope = Module.new
    scope.module_eval(obj+src)
    reader = scope.const_get(:LabelReader).new
    actual = %w[maybe negated bare].select do |name|
      begin
        assert_equal :ok,reader.public_send("call_"+name)
        false
      rescue NoMethodError => e
        assert_equal :title,e.name
        true
      end
    end
    p actual
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      Probe.write(root,"app/models/sentinel.rb",obj)
      path="app/models/label_reader.rb"
      Probe.write(root,path,src)
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0,code,msg+err
      puts File.read(File.join(root,"sig/sigfactory/label_reader.rbs"))
      status,out,err = Shop.sigfactory(root,"check","--no-baseline",path)
      assert_includes [0,1],status,err
      puts out
      warned = out.scan(/label_reader\.rb:(\d+):/).flatten.filter_map { src.lines[_1.to_i-1][/def call_(\w+)/,1] }.uniq
      p warned
      assert_empty warned-actual
    end
  end
end
