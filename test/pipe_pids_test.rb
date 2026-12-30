# frozen_string_literal: true

require "test_helper"

# The process of a pipe that IO.popen opened, which is there until another
# stream takes the pipe's place.
class PipePidsTest < Minitest::Test
  # The read is written as «out.pid».
  def given?(text)
    at = text.index("«") or raise "no place"
    line, column = text[0...at].count("\n") + 1, at - (text[0...at].rindex("\n") || -1) - 1
    Sigfactory::PipePids.edits(Prism.parse(text.delete("«»")).value).any? do |place|
      row, from = place
      piece = Sigfactory::FilteredLists.replacement(place)
      [row, from, piece] == [line, column, "(out.pid||::Kernel.raise)"]
    end
  end

  def test_a_pipe_of_popen_has_a_process
    ["IO.popen(line) { |out| Process.kill(:KILL, «out.pid») }\n", "::IO.popen(line) { |out| out.read; p «out.pid» }\n", "out = IO.popen(line)\nout.close_write\nProcess.wait(«out.pid»)\n",
     "IO.popen(line, in: IO::NULL) do |out|\n  Timeout.timeout(3) { IO.copy_stream(out, file) }\nrescue Timeout::Error\n  Process.kill(:KILL, «out.pid»)\nend\n"].each { assert given?(_1), _1 }
  end

  def test_where_the_pipe_may_be_another_stream_the_finding_stays
    ["IO.popen(line) { |out| out.reopen(file); p «out.pid» }\n", "IO.popen(line) { |out| point(out); p «out.pid» }\n", "IO.popen(line) { |out| out = file; p «out.pid» }\n", "File.open(path) { |out| p «out.pid» }\n",
     "Box.popen(line) { |out| p «out.pid» }\n", "IO.popen(line) { |a, out| p «out.pid» }\n", "out = IO.popen(line)\nout = file if go\np «out.pid»\n", "out = IO.popen(line) { |io| io.read }\np «out.pid»\n", "out = file\nIO.popen(line)\np «out.pid»\n",
     "IO.popen(line) { |out| other = out; other.reopen(file); p «out.pid» }\n", "IO.popen(line) { |out| out.send(name, file); p «out.pid» }\n"].each { refute given?(_1), _1 }
  end

  # Ruby is the measure: nothing that KEEPS lists takes the pid away.
  def test_ruby_keeps_the_process
    given = { write: ["a"], print: ["a"], puts: ["a"], printf: ["a"], "<<": ["a"], putc: ["a"], syswrite: ["a"], gets: [], each_line: [], each_char: [], each_byte: [], readlines: [], readpartial: [1], read_nonblock: [1, { exception: false }],
              write_nonblock: ["a"], sysread: [1], set_encoding: ["UTF-8"], "sync=": [true], wait_readable: [0] }
    # The tests of a pipe that is read only are left out: they ask, and change nothing.
    (Sigfactory::PipePids::KEEPS - %i[close ready? wait_writable]).each do |name|
      IO.popen("cat", "r+") do |out|
        out << "ab\n"
        out.flush
        out.close_write if %i[each_line each_char each_byte readlines read eof? eof].include?(name)
        *arguments, last = given.fetch(name, [])
        last.is_a?(Hash) ? out.public_send(name, *arguments, **last) : out.public_send(name, *arguments, *last)
        assert_kind_of Integer, out.pid, name unless out.closed?
      end
    end
  end

  def test_check_keeps_a_misspelled_call_and_a_pipe_of_another_kind
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/poster.rb"), <<~RUBY)
        class Poster
          def draw(line, file)
            IO.popen(line) do |out|
              IO.copy_stream(out, file)
            rescue IOError
              Process.kill(:KILL, out.pid)
              Process.kill(:KILL, out.pdi)
              Process.kill(:KILL, $stdin.pid)
            end
          end

          # The number that the pid is known to be makes a hash of numbers,
          # which refuses the status. That says nothing of the status itself.
          def row(line)
            out = IO.popen(line)
            row = { pid: out.pid }
            Process.wait(out.pid)
            row[:code] = $?.exitstatus
            row[:code] = $?.exitstatsu
            row
          end

          # Here the hash of numbers is made on a line that is refused itself,
          # and the status in front of it stays known.
          def group(line)
            system(line)
            raise line unless $?.success?
            out = IO.popen(line, pgroup: true)
            row = { group: -out.pid }
            row[:note] = nil
            row
          end
        end
      RUBY
      # In a test, a literal behind a nil is read once the nil is ruled out.
      File.write(File.join(dir, "test/piped_test.rb"), <<~RUBY)
        require "test_helper"

        class PipedTest < ActiveSupport::TestCase
          test "a pid in a hash" do
            out = IO.popen("true")
            row = { pid: out.pid }
            row[:note] = nil
            assert_nil row[:note]
          end

          test "a literal behind a nil" do
            letters = Order.first.note.scan(/\\w/).map { |one| one.upcase }
            assert_equal %w[A B], letters
          end
        end
      RUBY
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/piped_test.rb")
      refute_match(/piped_test\.rb:1\d:/, out + err)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/poster.rb")
      assert_equal %w[7 8 19 29], out.lines.filter_map { _1[/poster\.rb:(\d+):/, 1] }, out + err
    end
  end
end
