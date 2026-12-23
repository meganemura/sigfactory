require "test_helper"

class HandedColumns < Minitest::Test
  def test_handed
    Dir.mktmpdir do |root|
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      # Stand-in for a generic library, with a matching Ruby implementation below.
      Probe.write(root, "sig/cell.rbs", <<~RBS)
        class Cell[A]
          def self.new: [T] (T) -> Cell[T]
          def put: (A) -> void
          def get: () -> A
        end
      RBS
      scope = Module.new
      scope.module_eval(<<~SRC)
        class Cell
          def initialize(value) = @value = value
          def put(value) = @value = value
          def get = @value
        end
      SRC
      source = +"class Sample\n"
      %w[a あ 🍎].each_with_index do |label, i|
        source << <<~SRC
          def cell#{i}(x)
            "#{label}"; h = Cell.new(1)
            h.put(x)
            h.get
          end
          def safe#{i}
            "#{label}"; h = Cell.new(1)
            h.get
          end
          def fallback#{i}(x)
            "#{label}"; h = {"k"=>1}.dup
            h.default = x
            h["v"]
          end
        SRC
      end
      source << "end\n"
      Probe.write(root, "lib/sample.rb", source)
      scope.module_eval(source)
      obj = scope.const_get(:Sample).new
      3.times do |i|
        assert_equal "other", obj.public_send("cell#{i}", "other")
        assert_equal "other", obj.public_send("fallback#{i}", "other")
        assert_equal 1, obj.public_send("safe#{i}")
      end
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      text = File.read(File.join(root, "sig/sigfactory/sample.rbs"))
      puts text
      assert_equal 3, text.scan(/def safe\d: .* -> ::Integer$/).size
      refute_match(/def (cell|fallback)\d: .* -> (?:\()?::Integer/, text)
    end
  end
end
