# frozen_string_literal: true

require "test_helper"

# The reads of $? that a process ran before, on every way to them.
class ChildStatusTest < Minitest::Test
  # The place of the read is written as «$?».
  def given?(text)
    at = text.index("«") or raise "no place"
    line, column = text[0...at].count("\n") + 1, at - (text[0...at].rindex("\n") || -1) - 1
    Sigfactory::ChildStatus.edits(Prism.parse(text.delete("«»")).value).any? do |place|
      row, from = place
      piece = Sigfactory::FilteredLists.replacement(place)
      [row, from, piece] == [line, column, "("]
    end
  end

  def test_a_line_above_ran_a_process
    ["out = `git clone`\nraise unless «$?».success?\n", "system(\"ls\")\n«$?».success?\n", "lines = `ls`.lines.map(&:chomp)\n«$?».success?\n", "raise \"no\" unless system(\"ls\")\n«$?».success?\n",
     "system(\"ls\") || go\n«$?».success?\n", "def a\n  Process.waitpid(pid)\n  out.close\n  if «$?».success?\n    1\n  end\nend\n", "system(\"ls\") or exit(«$?».exitstatus)\n", "`ls`\nstatus = «$?»\n",
     "`ls`.then { |out| «$?».success? ? out : 1 }\n", "`ls`.tap { «$?».success? }\n", "IO.popen(\"ls\") { |io| io.read }\n«$?».success?\n", "IO.popen(args, &:read)\n«$?».success?\n", "Dir.chdir(\"a\") { system(\"ls\") }\n«$?».success?\n",
     "if go\n  `ls`\nelse\n  system(\"ls\")\nend\n«$?».success?\n", "if go\n  `ls`\nelse\n  return\nend\n«$?».success?\n", "`ls`\nlist.each { «$?».success? }\n", "begin\n  go\nensure\n  `ls`\nend\n«$?».success?\n",
     "def sh(command) = system(command)\ndef a\n  sh(\"ls\")\n  «$?».success?\nend\n", "`ls`\n«Process.last_status».success?\n", "begin\n  `ls`\nrescue Errno::ENOENT\n  abort \"no\"\nend\n«$?».success?\n"].each { assert given?(_1), _1 }
  end

  # Timeout runs the block once, in the thread that calls it, or raises.
  def test_a_process_that_ran_in_time
    ["Timeout.timeout(5) { Process.wait(pid) }\n«$?».success?\n", "::Timeout.timeout(5, Late) do |sec|\n  `ls`\nend\n«$?».success?\n",
     "begin\n  Timeout.timeout(5) { Process.wait(pid) }\n  pid = nil\nrescue Timeout::Error\n  raise Late\nensure\n  close\nend\nraise Bad unless «$?».success?\n"].each { assert given?(_1), _1 }
    ["Timeout.timeout(5) { Process.wait(pid) if pid }\n«$?».success?\n", "Timeout.timeout(5) { next if go; `ls` }\n«$?».success?\n", "Later.timeout(5) { `ls` }\n«$?».success?\n", "timeout(5) { `ls` }\n«$?».success?\n",
     "Timeout.timeout(5, &block)\n«$?».success?\n", "begin\n  Timeout.timeout(5) { Process.wait(pid) }\nrescue Timeout::Error\n  log\nend\n«$?».success?\n"].each { refute given?(_1), _1 }
    require "timeout"
    assert(Timeout.timeout(5) { Thread.current }.equal?(Thread.current))
  end

  def test_a_way_with_no_process_is_a_finding
    ["go || system(\"ls\")\n«$?».success?\n", "list.each { `ls` }\n«$?».success?\n", "raise unless «$?».success?\n", "`ls` if go\n«$?».success?\n", "Process.wait(pid, Process::WNOHANG)\n«$?».success?\n",
     "box.system(1)\n«$?».success?\n", "def system(*) = nil\nsystem(1)\n«$?».success?\n", "`ls`\ndef a = «$?».success?\n", "begin\n  `ls`\nrescue\n  «$?».success?\nend\n", "`ls`\nThread.new { «$?».success? }\n",
     "`ls`\npool.post { «$?».success? }\n", "box&.add(`ls`)\n«$?».success?\n", "@a ||= `ls`\n«$?».success?\n", "defined?(`ls`)\n«$?».success?\n", "sh(\"ls\")\n«$?».success?\n", "Open3.capture2e(\"ls\")\n«$?».success?\n",
     "def sh(command)\n  return if command.empty?\n  system(command)\nend\nsh(\"ls\")\n«$?».success?\n", "Dir.chdir(\"a\") { next if go; `ls` }\n«$?».success?\n", "def `(command) = command\n`ls`\n«$?».success?\n",
     "case go\nwhen 1 then `ls`\nend\n«$?».success?\n", "io = IO.popen(\"ls\")\n«$?».success?\n", "IO.popen(\"ls\", &block)\n«$?».success?\n"].each { refute given?(_1), _1 }
    assert_empty Sigfactory::ChildStatus.edits(Prism.parse("`ls`\nputs \"\#$?\"\n").value)
  end

  # Ruby is the measure: a read taken for one with a status finds one on
  # every way that a run takes to it.
  FORMS = ["`true`", "go(%d)", "`true` if go(%d)", "go(%d) || system(\"true\")", "system(\"true\") && go(%d)", "[1].each { `true` }", "@a%d ||= `true`", "1.tap { `true` }", "1.tap { next if go(%d); `true` }",
           "(go(%d) ? `true` : system(\"true\"))", "(raise \"a\" if go(%d); `true`) rescue 1", "begin; raise \"a\" if go(%d); ensure; `true`; end rescue 1", "case go(%d); when true then `true`; end",
           "case go(%d); when true then `true`; else run; end", "run", "maybe(%d)", "`true` while go(%d) && (@n += 1) < 2", "return if go(%d)", "begin; `true`; end while go(%d) && (@n += 1) < 2",
           "nil&.then { `true` }", "(go(%d) and return) or `true`"].freeze

  RUNNER = <<~RUBY
    def run = system("true")
    def maybe(at)
      return if go(at)
      system("true")
    end
    def go(at) = @ways[at]
  RUBY

  def test_ruby_finds_a_status_at_each_such_read
    taken = 0
    FORMS.product(FORMS).each do |first, second|
      body = "#{format(first, 0)}\n#{format(second, 1)}\n"
      next unless given?("#{RUNNER}def walk\n#{body}«$?».pid\nend\n")

      taken += 1
      one = Object.new
      one.instance_eval("#{RUNNER}def walk\n#{body}@seen = $?.nil?\nend\n", __FILE__, __LINE__)
      [true, false].product([true, false]).each do |ways|
        one.instance_exec { @ways, @n, @seen, @a0, @a1 = ways, 0, false, nil, nil }
        Thread.new { one.walk }.join
        refute one.instance_variable_get(:@seen), "#{body}#{ways}"
      end
    end
    assert_operator taken, :>, 200
  end
end
