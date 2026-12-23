require "test_helper"

class TupleWrites < Minitest::Test
  def test_divmod
    Dir.mktmpdir do |root|
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      source = <<~'SRC'
        class Sample
          def stable
            pair = 7.divmod(2)
            pair[0]
          end
          def direct
            pair = 7.divmod(2)
            pair.send(:[]=, 0, "abc")
            pair[0]
          end
          def shared
            pair = 7.divmod(2)
            other = pair
            other.public_send(:fill, "abc")
            pair[0]
          end
          def indirect(x)
            pair = 7.divmod(2)
            other = pair
            other[0] = x
            pair[0]
          end
          def ascii(x)
            "a"; pair = 7.divmod(2)
            pair[0] = x
            pair[0]
          end
          def utf(x)
            "あ"; pair = 7.divmod(2)
            pair[0] = x
            pair[0]
          end
          def size = shared.length
        end
      SRC
      if ENV["NESTED"] == "1"
        source = source.sub("pair.send(:[]=", "pair.send(:send, :[]=")
                       .sub("other.public_send(:fill", "other.send(:__send__, :fill")
      end
      path = "lib/sample.rb"
      Probe.write(root, path, source)
      scope = Module.new
      scope.module_eval(source)
      obj = scope.const_get(:Sample).new
      assert_equal 3, obj.stable
      assert_equal "abc", obj.direct
      assert_equal "abc", obj.shared
      assert_equal 3, obj.size
      %i[indirect ascii utf].each { |name| assert_equal "abc", obj.public_send(name, "abc") }
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n") unless ENV["DEFAULT"]
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      text = File.read(File.join(root, "sig/sigfactory/sample.rbs"))
      puts text
      status, out, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts out, err
      assert_includes [0, 1], status
      assert_match(/def stable: .* -> ::Integer$/, text) unless ENV["DEFAULT"]
      refute_match(/def (direct|shared|indirect|ascii|utf): .* -> ::Integer$/, text)
      refute_match(/sample\.rb:\d+:.*length/, out)
    end
  end
end
