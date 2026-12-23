require "test_helper"
require "sigfactory/interfaces"
module PositionTrace
  def around(text, line, column)
    result = super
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
    label = {"ascii"=>"a", "utf"=>"あ", "emoji"=>"🍎"}.fetch(form) * 7
    Dir.mktmpdir do |root|
      ENV["OUT"] = File.join(root,"trace")
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      path = "app/models/reading.rb"
      source = <<~SRC
        class Reading
          def title = :ok
          def leaf(x) = x.title
          def read = ("#{label}"; leaf(self); (leaf(nil) rescue :ok))
        end
      SRC
      Probe.write(root,path,source)
      scope = Module.new
      scope.module_eval(source)
      assert_equal :ok, scope.const_get(:Reading).new.read
      code,msg,err = Shop.sigfactory(root,"rbs")
      assert_equal 0, code, msg+err
      puts File.read(File.join(root,"sig/sigfactory/reading.rbs"))
      puts File.readlines(ENV["OUT"]).uniq if File.exist?(ENV["OUT"])
      code,msg,err = Shop.sigfactory(root,"check","--no-baseline",path)
      puts msg
      assert_includes [0,1],code,err
      refute_match(/reading\.rb:4:/,msg)
    end
  end
end
