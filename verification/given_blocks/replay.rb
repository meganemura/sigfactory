# frozen_string_literal: true

# Run from the candidate checkout with both scarp and steep.
# SIGFACTORY_CHECKER=scarp bundle exec ruby -Itest /absolute/path/to/replay.rb
# Separate temporary gems keep one computed send from masking a lookup failure.
require "test_helper"
require "open3"
require "json"

class GivenBlockReplay < Minitest::Test
  # Each compound assignment reads keep without a block before it can
  # invoke the writer. An ordinary assignment is the negative control.
  { or_write: "||=", and_write: "&&=", operator_write: "+=", write_only: "=" }.each do |label, operator|
    define_method("test_#{label}") do
      replay(<<~RUBY, ["Lock.new.keep { 1 }", "Lock.new.update"], operator == "=" ? "1" : "ThreadError")
        class Lock
          def keep=(value)
            value
          end

          def update
            self.keep #{operator} 1
          end
        end
      RUBY
    end
  end

  LOCK = <<~RUBY
    class Lock
      def keep(&block)
        Mutex.new.synchronize(&block)
      end
    end
  RUBY

  def test_override
    replay(<<~RUBY, ["Caller.new.run"], "ThreadError")
      class Caller
        def method(name) = nil
        def run = Lock.new.keep(&method(:work))
      end
    RUBY
  end

  def test_computed_send
    replay("", ["Lock.new.keep { 1 }", 'Lock.new.public_send("ke" + "ep")'], "ThreadError")
  end

  def test_bare
    replay("", ["Lock.new.keep"], "ThreadError")
  end

  def test_literal
    replay("", ["Lock.new.keep { 1 }"], "1")
  end

  private

  def replay(extra, calls, expected)
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "lib"))
      File.write(File.join(dir, "crate.gemspec"), <<~RUBY)
        Gem::Specification.new do |s|
          s.name = "crate"
          s.version = "0.1.0"
          s.summary = "An invented gem"
          s.authors = ["Nobody"]
          s.files = []
        end
      RUBY
      File.write(File.join(dir, "lib/lock.rb"), LOCK + extra)
      File.write(File.join(dir, "lib/use.rb"), calls.join("\n") + "\n")
      script = <<~RUBY
        require_relative "lib/lock"
        begin
          p (begin
            #{calls.join("\n")}
          end)
        rescue ThreadError => e
          raise unless e.backtrace.first.include?("synchronize")
          p e.class
        end
      RUBY
      out, err, status = Open3.capture3(RbConfig.ruby, "-e", script, chdir: dir)
      assert status.success?, err
      assert_equal expected, out.strip
      %w[init rbs].each do |cmd|
        code, msg, error = Shop.sigfactory(dir, cmd)
        assert_equal 0, code, msg + error
      end
      signatures = Dir.glob(File.join(dir, "**/*.rbs")).flat_map { |f| File.readlines(f).grep(/def keep:/) }
      assert_equal 1, signatures.size
      assert_match(/def keep: \(\) \?\{/, signatures.first)
      code, output, error = Shop.sigfactory(dir, "check", "--json", "--no-baseline")
      assert_includes [0, 1], code, error
      rows = output.lines.map { |line| JSON.parse(line) }
      warned = rows.any? do |row|
        row["path"] == "lib/lock.rb" && row["line"] == 3 && row["id"] == "Ruby::BlockTypeMismatch"
      end
      puts "#{name} #{signatures.first.strip} runtime=#{expected} warned=#{warned}"
      assert warned, rows.inspect if expected == "ThreadError"
      refute warned if expected == "1" && ENV["STRICT_REDUCTION"] == "1"
    end
  end
end
