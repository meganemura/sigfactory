# frozen_string_literal: true

# Run from the candidate checkout with SIGFACTORY_CHECKER=scarp bundle
# exec ruby -Itest /path/to/yield.rb. Each case needs its own application.
# A writer in a different class can otherwise mask the unsafe narrowing.
require "test_helper"
require "digest"

class YieldWrites < Minitest::Test
  {
    attribute: ["attr :mark, true", "self.mark = nil"],
    removal: ["alias clear remove_instance_variable", "clear(:@mark)"]
  }.each do |label, (writer, change)|
    define_method("test_#{label}") do
      source = <<~SRC
        class Reads
          #{writer}
          def track
            @mark = "x"
            yield
            @mark.upcase
          end
          def before = @mark
          def run
            track { #{change} }
          end
        end
      SRC
      scope = Module.new
      scope.module_eval(source)
      error = assert_raises(NoMethodError) { scope.const_get(:Reads).new.run }
      assert_equal :upcase, error.name
      assert_nil error.receiver

      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
        File.write(File.join(root, Sigfactory::Init::CONFIG), "\nSigfactory.types_from_bodies = true\n", mode: "a")
        path = "app/models/reads.rb"
        Probe.write(root, path, source)
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        signature = File.read(File.join(root, "sig/sigfactory/reads.rbs"))
        puts [label, Digest::SHA256.hexdigest(signature)].join(" ")
        assert_includes signature, "@mark: ::String | nil", "Reassess the fixture if inference changed"
        status, out, err = Shop.sigfactory(root, "check")
        assert_includes [0, 1], status, out + err
        line = source.lines.index { _1.include?("@mark.upcase") } + 1
        diagnostics = out.lines.grep(/\A#{Regexp.escape(path)}:#{line}:/)
        assert diagnostics.any? { _1.include?("upcase") && _1.include?("nil") }, out + err
      end
    end
  end
end
