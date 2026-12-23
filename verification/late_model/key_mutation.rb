require "test_helper"
require "open3"

require_relative "key_evidence"

class KeyMutation < Minitest::Test
  include KeyEvidence

  def test_key_transfer
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = #{ENV["INFER"] != "false"}" }
      Probe.write(root, "app/models/key_reader.rb", <<~SRC)
        class KeyReader
          def literal = [local(x: 1), shared(x: 1), passed(x: 1)]
          def control = clean(x: 1)
          private
          def clean(**rest) = rest.keys.fetch(0)
          def local(**rest)
            rest.transform_keys!(&:to_s)
            rest.keys.fetch(0)
          end
          def shared(**rest)
            other = rest
            other.transform_keys!(&:to_s)
            rest.keys.fetch(0)
          end
          def passed(**rest)
            rewrite(rest)
            rest.keys.fetch(0)
          end
          def rewrite(hash) = hash.transform_keys!(&:to_s)
        end
      SRC
      script = 'require "./config/environment"; r = KeyReader.new; puts(r.literal == ["x","x","x"] && r.control == :x)'
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal "true", out.lines.last.strip
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      sig = File.read(File.join(root, "sig/sigfactory/key_reader.rbs"))
      puts sig
      assert_key_evidence(sig, {local: String, shared: String, passed: String, literal: "Array[::String]",
                                control: Symbol, clean: Symbol})
    end
  end
end
