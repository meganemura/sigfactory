require "test_helper"

class TupleUnion < Minitest::Test
  def test_tuple_arms
    Dir.mktmpdir do |root|
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      source = <<~'SRC'
        class Sample
          def nullable(flag)
            pair = flag ? 7.divmod(2) : nil
            return nil unless pair
            pair.public_send(:fill, :changed)
            pair[0]
          end
          def reversed(flag)
            pair = flag ? nil : 7.divmod(2)
            return nil unless pair
            pair.public_send(:fill, :changed)
            pair[0]
          end
          def mixed(flag)
            pair = flag ? 7.divmod(2) : "a:b".partition(":")
            other = pair
            other.send(:[]=, 0, :changed)
            pair[0]
          end
          def stable(flag)
            pair = flag ? 7.divmod(2) : nil
            return nil unless pair
            pair[0]
          end
        end
      SRC
      ivar = ENV["IVAR"] == "1"
      source = source.gsub(/\bpair\b/, "@pair") if ivar
      path = "lib/sample.rb"
      Probe.write(root, path, source)
      scope = Module.new
      scope.module_eval(source)
      obj = scope.const_get(:Sample).new
      assert_nil obj.nullable(false)
      assert_nil obj.reversed(true)
      assert_equal :changed, obj.nullable(true)
      assert_equal :changed, obj.reversed(false)
      assert_equal :changed, obj.mixed(true)
      assert_equal :changed, obj.mixed(false)
      assert_equal [:changed, ":", "b"], obj.instance_variable_get(:@pair) if ivar
      assert_equal 3, obj.stable(true)
      assert_nil obj.stable(false)
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n") unless ENV["DEFAULT"]
      code, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, out + err
      text = File.read(File.join(root, "sig/sigfactory/sample.rbs"))
      puts text
      if ENV["TRACE"]
        project = Sigfactory::Project.open(root)
        project.reading([])
        p project.local_writes([path]).select { _1.name == "pair" }.map { [_1.line, _1.type] }
      end
      returns = text.scan(/def (\w+): .* -> (.*)$/).to_h
      assert_equal %w[mixed nullable reversed stable], returns.keys.sort
      if ivar
        declaration = text.lines.find { _1.include?("@pair:") }
        assert !declaration || declaration.match?(/untyped|::Symbol/), declaration.to_s
      elsif !ENV["DEFAULT"]
        assert_equal "(::Integer | nil)", returns.fetch("stable")
      end
      %w[nullable reversed mixed].each do |name|
        type = returns.fetch(name)
        assert type == "untyped" || type.include?("::Symbol"), [name, type].inspect
        assert_includes type, "nil" unless name == "mixed" || type == "untyped"
      end
    end
  end
end
