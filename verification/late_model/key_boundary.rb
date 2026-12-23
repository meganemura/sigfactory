require "test_helper"
require "open3"

require_relative "key_evidence"

class KeyBoundary < Minitest::Test
  include KeyEvidence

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
      puts msg
      assert_equal 0, code, msg + err
      sig = File.read(File.join(root, "sig/sigfactory/key_reader.rbs"))
      expected_types = {literal: expected.class, passed: expected.class, control: Symbol, clean: Symbol}
      assert_key_evidence(sig, expected_types)
    end
  end

  def test_argument_evidence
    sig = <<~RBS
      class ::KeyReader
        private def consume: ((::Symbol | ::String) value) -> untyped
        def consume_other: (::Symbol value) -> ::Symbol
      end
    RBS
    both = [String, Symbol]
    slots = {[:consume, 0] => both, [:consume, 1] => both, [:consume_other, 0] => both}
    assert_equal({[:consume, 0] => :exact, [:consume, 1] => :missing,
                  [:consume_other, 0] => [:unexpected, "::Symbol"]}, classify(sig, slots))
  end

  def test_evidence_shape
    sig = <<~RBS
      class ::KeyReader
        private def passed: (**untyped rest) -> ::String
        def literal: () -> ::Symbol
        def clean: () -> untyped
        def multi: () -> ::String | (::String) -> ::String
        def self.control: () -> ::Symbol
      end
    RBS
    expected = {passed: String, literal: String, clean: Symbol, multi: String, control: Symbol}
    assert_equal({passed: :exact, literal: [:unexpected, "::Symbol"], clean: :untyped,
                  multi: :ambiguous, control: :missing}, classify(sig, expected))
  end
end
