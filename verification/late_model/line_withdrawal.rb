# Run LAYOUT=inline and LAYOUT=split in separate processes.
# CASE=paired_union exercises a real failure in bad. TRACE=path records provisional diagnostics.
require "test_helper"
require "sigfactory/interfaces"

module ReadingWithdrawalTrace
  def refuted(rows, lines, **kwargs)
    result = super
    File.open(ENV.fetch("TRACE"), "a") do |file|
      lines.each { |l| file.puts [l.line, l.column, l.message].inspect if l.path.end_with?("reading.rb") }
      result.each { |r, why| file.puts [r.key, why].inspect if r.key.include?("Reading") }
    end
    result
  end
end
Sigfactory::Interfaces.singleton_class.prepend(ReadingWithdrawalTrace) if ENV["TRACE"]

class LineWithdrawal < Minitest::Test
  def test_calls
    same = ENV["CASE"] == "same_name"
    paired = same || ENV["CASE"] == "paired_union"
    first = same ? "Reading.right" : "left"
    gap = ENV.fetch("LAYOUT", "inline") == "split" ? "\n" : " "
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = true" }
      path = "app/models/reading.rb"
      source = <<~SRC
        class Reading
          def title = :ok
          def #{same ? "self.right" : "left"}(x) = x.title
          def right(x)
            #{"x ||= self" unless paired}
            x.title
          end
          def relay(x, flag) = (#{paired ? "#{first}(flag ? nil : self)" : "left(x) if flag"};#{gap}right(#{paired ? "self" : "x"}))
          def read = relay(nil, false)
          #{"def bad = right(nil)" if paired}
        end
      SRC
      Probe.write(root, path, source)
      scope = Module.new
      scope.module_eval(source)
      obj = scope.const_get(:Reading).new
      assert_equal :ok, obj.read
      assert_equal :title, assert_raises(NoMethodError) { obj.relay(nil, true) }.name
      assert_equal :title, assert_raises(NoMethodError) { obj.bad }.name if paired
      code, msg, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, msg + err
      text = File.read(File.join(root, "sig/sigfactory/reading.rbs"))
      puts text
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts msg
      assert_includes [0, 1], code, err
      refute_includes msg, "reading.rb:#{source.lines.size - 2}:"
      if paired && ENV["SIGFACTORY_INTERFACES"] == "1"
        assert_includes msg, "reading.rb:#{source.lines.size - 1}:"
        assert_match(/def right: .*_Needs_title/, text)
      end
    end
  end
end
