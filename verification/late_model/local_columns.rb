require "test_helper"

class LocalColumns < Minitest::Test
  def test_mutated_chars
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      source = +"class Sample\n"
      # In the five-kana case, the character column of a equals the byte column of b.
      prefixes = ['"a";', '"あ";', '"🍎";', 'count = 0;', '個数 = 0;',
                  ':aaaaa; b = +"x";', ':あああああ; b = +"x";', ':ああああ; b = +"x";']
      prefixes.each_with_index do |label, i|
        source << <<~SRC
          def list#{i}
            #{label} a = "abc".chars
            #{i < 3 ? "a.send(:push, 7)" : "a.public_send(:[]=, 3, 7)"}
            a
          end
          def fixed#{i}
            #{label} a = "abc".chars
            #{"b.send(:replace, 'y')" if label.include?("b =")}
            a
          end
          def item#{i} = list#{i}.fetch(3)
          def read#{i} = list#{i}.fetch(3).upcase
        SRC
      end
      source << "end\n"
      path = "lib/sample.rb"
      File.write(File.join(root, path), source)
      scope = Module.new
      scope.module_eval(source)
      obj = scope.const_get(:Sample).new
      prefixes.size.times do |i|
        assert_equal ["a", "b", "c", 7], obj.public_send("list#{i}")
        assert_equal %w[a b c], obj.public_send("fixed#{i}")
        assert_equal 7, obj.public_send("item#{i}")
        error = assert_raises(NoMethodError) { obj.public_send("read#{i}") }
        assert_equal :upcase, error.name
        assert_equal %w[a b c], obj.public_send("fixed#{i}")
        assert_equal 7, error.receiver
      end
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n") unless ENV["DEFAULT"]
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      text = File.read(File.join(root, "sig/sigfactory/sample.rbs"))
      puts text
      status, out, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts out, err
      assert_includes [0, 1], status
      refute_match(/def item\d: .* -> ::String$/, text)
      refute_match(/def list\d: .* -> ::Array\[::String\]/, text)
      assert_equal prefixes.size, text.scan(/def fixed\d: .* -> ::Array\[::String\]/).size unless ENV["DEFAULT"]
    end
  end
end
