require "test_helper"
require "open3"

class KeyFlow < Minitest::Test
  def test_key_transfer
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = #{ENV["INFER"] != "false"}" }
      Probe.write(root, "app/models/key_reader.rb", <<~SRC)
        class KeyReader
          def key(**rest) = rest.keys.fetch(0)
          def through(**rest) = consume(rest.keys.fetch(0))
          def literal = [key(**{"x" => 1}), through(**{"x" => 1})]
          def control = [key(x: 1), through(x: 1), known(:x)]
          private
          def consume(value) = value
          def known(value) = value
        end
      SRC
      script = 'require "./config/environment"; r = KeyReader.new; puts(r.literal == ["x","x"] && r.control == [:x,:x,:x])'
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal "true", out.lines.last.strip
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      sig = File.read(File.join(root, "sig/sigfactory/key_reader.rbs"))
      puts sig
      unsafe = sig.lines.grep(/def (?:key|through|consume): .*-> ::Symbol$|def consume: \(::Symbol value\)|def literal: .*-> ::Array\[::Symbol\]$/)
      assert_empty unsafe, "String key reaches both the return and private argument"
    end
  end
end
