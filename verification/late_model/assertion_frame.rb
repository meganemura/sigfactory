require "test_helper"
class AssertionFrame < Minitest::Test
  def test_caller
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, Sigfactory::Init::CONFIG), "a") { _1.puts "\nSigfactory.infer_types = true" }
      Probe.write(dir, "app/models/crate.rb", <<~'SRC')
        require "minitest"
        require "active_support/testing/assertions"
        class Crate
          include Minitest::Assertions
          include ActiveSupport::Testing::Assertions
          def assertions = 0
          def assertions=(n)
          end
          def check(callback)
            name = "binding.eval('x = :ok')"
            assert_no_changes("callback.#{name}") { nil }
          end
        end
      SRC
      Probe.write(dir, "app/models/pallet.rb", <<~'SRC')
        class Pallet
          def size
            x = 1
            Crate.new.check(proc { x })
            x
          end
        end
      SRC
      script = 'require "./config/environment"; puts Pallet.new.size.inspect'
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: dir) }
      assert ok.success?, err
      assert_equal ":ok", out.lines.last.strip
      code, msg, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, code, msg + err
      row = File.readlines(File.join(dir, "sig/sigfactory/pallet.rbs")).grep(/def size:/).fetch(0)
      puts row
      refute_includes row, "Integer"
    end
  end
end
