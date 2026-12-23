# Run with SIGFACTORY_INTERFACES=0 and 1 in separate processes.
require "test_helper"
class OmittedFrame < Minitest::Test
  def test_rebinding
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      source = <<~SRC
        class Sample
          def title = :ok
          def direct(item, other=(item=self)) = item.title
          def target(item, fallback=binding.local_variable_set(:item,self)) = item.title
          def plain(x) = direct(x)
          def omitted(x) = target(x)
          def supplied(x) = target(x,0)
        end
      SRC
      Probe.write(root, "app/models/sample.rb", source)
      scope = Module.new
      scope.module_eval(source)
      obj = scope.const_get(:Sample).new
      assert_equal :ok, obj.plain(7)
      assert_equal :ok, obj.omitted(7)
      error = assert_raises(NoMethodError) { obj.supplied(7) }
      assert_equal :title, error.name
      assert_equal 7, error.receiver
      code,msg,err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      rbs = File.read(File.join(root,"sig/sigfactory/sample.rbs"))
      puts rbs
      rows = rbs.lines.grep(/def (plain|omitted|target|direct):/)
      assert_equal 4, rows.length
      assert_empty rows.grep(/_Needs_title/)
    end
  end
end
