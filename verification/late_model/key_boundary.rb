require "test_helper"
require "open3"

class KeyBoundary < Minitest::Test
  def test_key_transfer
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = #{ENV["INFER"] != "false"}" }
      operation, expected = {
        "same" => ["rewrite(rest.to_h); rest.keys.fetch(0)", "x"],
        "copy" => ["rewrite(rest.dup); rest.keys.fetch(0)", :x],
        "before" => ["keys = rest.keys; rewrite(rest); keys.fetch(0)", :x],
        "after" => ["rewrite(rest); keys = rest.keys; keys.fetch(0)", "x"],
        "forward" => ["rewrite_keywords(**rest); rest.keys.fetch(0)", :x]
      }.fetch(ENV.fetch("OP", "same"))
      Probe.write(root, "app/models/key_reader.rb", <<~SRC)
        class KeyReader
          def literal = passed(x: 1)
          def control = clean(x: 1)
          private
          def clean(**rest) = rest.keys.fetch(0)
          def passed(**rest)
            #{operation}
          end
          public def rewrite_keywords(**args) = rewrite(args)
          public def rewrite(hash) = hash.transform_keys! { |k| k.to_s }
        end
      SRC
      script = 'require "./config/environment"; r = KeyReader.new; puts(r.literal == ' + expected.inspect + ' && r.control == :x)'
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal "true", out.lines.last.strip
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", "app/models/key_reader.rb")
      puts msg; assert_equal 0, code, msg + err
      sig = File.read(File.join(root, "sig/sigfactory/key_reader.rbs"))
      puts sig
      if expected == :x
        refute_match(/def (?:literal|passed): .*-> ::String$/, sig)
        next
      end
      unsafe = sig.lines.grep(/def (?:literal|passed): .*-> ::Symbol$/)
      assert_empty unsafe, "symbol-only calls can still yield string keys after mutation"
    end
  end
end
