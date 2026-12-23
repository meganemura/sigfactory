# Run with SIGFACTORY_INTERFACES=0 and 1 in separate processes.
require "test_helper"
class BlockArgumentCheck < Minitest::Test
  def test_rebinding
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
      File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
      source = <<~SRC
        class BlockTransfer
          def title = :ok
          def consume(item, &block) = item.title
          def bypass(x)
            saved = self
            consume(saved, &(saved = x))
          end
          def caller_sample = #{ENV.fetch("CALL", "bypass(nil)")}
        end
      SRC
      Probe.write(root, "app/models/block_transfer.rb", source)
      scope = Module.new
      scope.module_eval(source)
      obj = scope.const_get(:BlockTransfer).new
      if ENV["CALL"] == "consume(nil)"
        assert_raises(NoMethodError) { obj.caller_sample }
      else
        assert_equal :ok, obj.caller_sample
      end
      path = "app/models/block_transfer.rb"
      generated, _, errors = Shop.sigfactory(root, "rbs")
      assert_equal 0, generated, errors
      puts File.read(File.join(root,"sig/sigfactory/block_transfer.rbs")).lines.grep(/def (bypass|consume):/)
      code,msg,err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts msg
      assert_includes [0,1], code, err
      rbs = File.read(File.join(root,"sig/sigfactory/block_transfer.rbs"))
      puts rbs
      lines = msg.scan(/block_transfer\.rb:(\d+):/).flatten.map(&:to_i).uniq.sort
      assert_equal ENV["CALL"] == "consume(nil)" && ENV["SIGFACTORY_INTERFACES"] == "1" ? [8] : [], lines
    end
  end
end
