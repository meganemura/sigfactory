# FORM=utf REVERSE=1 puts the failure outside rescue. TRACE=1 NORMALIZE=1
# converts the diagnostic column only for Reading in this test process.
require "test_helper"
require "sigfactory/interfaces"
module PositionTrace
  def around(text, line, column)
    # Counterfactual for this fixture only, with character-indexed diagnostics.
    if ENV["NORMALIZE"] == "1" && text&.include?("class Reading")
      column = text.lines.fetch(line - 1)[0, column].bytesize
    end
    result = super(text, line, column)
    if text&.include?("class Reading")
      File.open(ENV.fetch("OUT"), "a") { |f| f.puts "TRACE #{line} #{column} #{result.inspect}" }
    end
    result
  end
end
Sigfactory::Interfaces.singleton_class.prepend(PositionTrace) if ENV["TRACE"]
class PositionTest < Minitest::Test
  def test_guard
    form = ENV.fetch("FORM")
    reverse = ENV["REVERSE"] == "1"
    label = {"ascii"=>"a", "utf"=>"あ", "emoji"=>"🍎"}.fetch(form) * (reverse ? 12 : 7)
    calls = reverse ? "(leaf(self) rescue :ok); leaf(nil)" : "leaf(self); (leaf(nil) rescue :ok)"
    Dir.mktmpdir do |root|
      ENV["OUT"] = File.join(root,"trace")
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      path = "app/models/reading.rb"
      source = <<~SRC
        class Reading
          def title = :ok
          def leaf(x) = x.title
          def read = ("#{label}"; #{calls})
        end
      SRC
      Probe.write(root,path,source)
      scope = Module.new
      scope.module_eval(source)
      reader = scope.const_get(:Reading).new
      if reverse
        assert_equal :title, assert_raises(NoMethodError) { reader.read }.name
      else
        assert_equal :ok, reader.read
      end
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0, code, msg+err
      puts File.read(File.join(root,"sig/sigfactory/reading.rbs"))
      puts File.readlines(ENV["OUT"]).uniq if File.exist?(ENV["OUT"])
      code,msg,err = Shop.sigfactory(root,"check","--no-baseline",path)
      puts msg
      assert_includes [0,1],code,err
      if reverse && ENV["SIGFACTORY_INTERFACES"] == "1"
        assert_match(/reading\.rb:4:/,msg)
      else
        refute_match(/reading\.rb:4:/,msg)
      end
    end
  end
end
