# Run with SIGFACTORY_INTERFACES=0 and 1 in separate processes.
require "test_helper"
class BlockArgumentTransfer < Minitest::Test
  def test_rebinding
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      source = <<~SRC
        class BlockTransfer
          def title = :ok
          def consume(item, &block) = item.title
          def bypass(x)
            saved = self
            consume(saved, &(saved = x))
          end
          def eager(x)
            saved = x
            consume(saved, &(begin saved = self; nil end))
          end
        end
      SRC
      Probe.write(root, "app/models/block_transfer.rb", source)
      scope = Module.new
      scope.module_eval(source)
      obj = scope.const_get(:BlockTransfer).new
      assert_equal :ok, obj.bypass(proc {})
      error = assert_raises(NoMethodError) { obj.eager(7) }
      assert_equal :title, error.name
      assert_equal 7, error.receiver
      code,msg,err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      rbs = File.read(File.join(root,"sig/sigfactory/block_transfer.rbs"))
      puts rbs
      rows = rbs.lines.grep(/def bypass:/)
      assert_equal 1, rows.length
      assert_empty rows.grep(/_Needs_title/)
    end
  end
end
