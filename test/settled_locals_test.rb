# frozen_string_literal: true

require "test_helper"

# The refusals of a nil that the lines above the read rule out.
class SettledLocalsTest < Minitest::Test
  # The place of the read is written as «name».
  def settled?(text, message = nil)
    at = text.index("«") or raise "no place"
    plain = text.delete("«»")
    line = text[0...at].count("\n") + 1
    column = at - (text[0...at].rindex("\n") || -1) - 1
    message ||= plain[at..].start_with?("tip") ? "Cannot pass a value of type `nil` as an argument of type `::String`" : "Type `nil` does not have method `x`"
    row = Sigfactory::Diagnostic.new(path: "a.rb", line:, column:, severity: "error", id: "Ruby::NoMethod", message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::SettledLocals.new(->(name, owner) { name == "total=" && owner != "Bill" }) { plain }.settled?(row)
  end

  def test_a_line_above_settles_the_local
    ["tags = nil\nnames.each do |name|\n  tags ||= Tag.none\n  tags.«or!»(name)\nend\n",
     "tip = nil\ntry do\n  tip = pick\n  look(«tip»)\nend\n",
     "tags = nil\nnames.each { |name| tags = name }\nif tags\n  join(<<~SQL.strip)\n    in \#{tags.«to_sql»}\n  SQL\nend\n",
     "tags = nil\nnames.each { |name| tags = name }\nputs(1) if names && tags && tags.«size» > 1\n",
     "tags = nil\nnames.each { |name| tags = name }\nrefute_nil tags\nputs tags.«size»\n",
     "tags = nil\nrun { tags = 1; go; [2].each { puts tags.«size» } }\n",
     "tags = nil\nOrder.transaction { tags = 1; go }\ntags.«size»\n",
     "tags = nil\nbegin\n  Timeout.timeout(5) { tags = pick }\nrescue Timeout::Error\n  go\n  return nil\nrescue KeyError\n  raise \"no\"\nend\ntags.«size»\n",
     "tags = nil\nbegin\n  tags = pick\nrescue KeyError\n  tags = []\nend\ntags.«size»\n",
     "tags = nil\nlock.synchronize do\n  if go\n    tags = 1\n  else\n    tags = 2\n  end\nend\ntags.«size»\n",
     "tags = nil\ntags = pick until tags\ntags.«size»\n", "tags = nil\nwhile tags.nil?\n  go\n  tags = pick\nend\ntags.«size»\n", "tags = nil\ntags = pick while !tags\ntags.«size»\n",
     "def a\n  tags = nil\n  run do\n    tags = 1\n    tags.«size»\n  end\nend\n\ndef b\n  tags = nil\nend\n"].each { assert settled?(_1), _1 }
  end

  # Each of these can read the nil.
  def test_a_way_that_leaves_the_nil_is_a_finding
    ["tags = nil\nnames.each { |name| tags = name }\ntags.«size»\n",
     "tags = nil\nnames.each { |name| tags = name if name.any? }\ntags.«size»\n",
     "tags = nil\nrun do\n  tags = 1 if go\n  tags.«size»\nend\n",
     "tags = nil\nnames.each { |name| tags.«size»; tags = name }\n",
     "tags = nil\nrun do\n  tags = 1\n  run { tags = nil }\n  tags.«size»\nend\n",
     "tags = nil\nrun do\n  go\n  tags = 1\nrescue\n  tags.«size»\nend\n",
     "tags = nil\nrun do\n  go && (tags = 1)\n  tags.«size»\nend\n",
     "tags = nil\nrun { tags = 1 }\nif names\n  tags.«size»\nend\n",
     "tags = nil\nrun { tags = 1 }\nif tags\n  1\nelse\n  tags.«size»\nend\n",
     "tags = nil\nrun { tags = 1 }\nif tags || names\n  tags.«size»\nend\n",
     "tags = nil\nrun { tags = 1 }\ndef tags = nil\ntags().«size»\n",
     "tags = nil\nrun { tags = 1 }\ntags.«size»\n",
     "tags = nil\nbegin\n  Timeout.timeout(5) { tags = pick }\nrescue Timeout::Error\n  go\nend\ntags.«size»\n",
     "tags = nil\nbegin\n  Timeout.timeout(5) { tags = pick if go }\nrescue Timeout::Error\n  return\nend\ntags.«size»\n",
     "tags = nil\nOrder.transaction { tags = 1 if go }\ntags.«size»\n", "tags = nil\nbox&.synchronize { tags = 1 }\ntags.«size»\n",
     "tags = nil\nOrder.transaction { go || raise(ActiveRecord::Rollback); tags = 1 }\ntags.«size»\n", "tags = nil\nOrder.transaction { next if go; tags = 1 }\ntags.«size»\n",
     "tags = nil\ntags = pick while go\ntags.«size»\n", "tags = nil\nuntil tags\n  break if go\n  tags = pick\nend\ntags.«size»\n", "tags = nil\ntags = pick while tags\ntags.«size»\n",
     "tags = nil\ntags.«size»\n"].each { refute settled?(_1), _1 }
    refute settled?("tags = nil\nrun do\n  tags ||= 1\n  tags.«size»\nend\n", "Type `::Tag` does not have method `size`")
  end

  STATUS = "Type `(::Process::Status | nil)` does not have method `success?`"

  def test_a_line_above_ran_a_process
    ["out = `git clone`\nraise unless $?.«success?»\n", "system(\"ls\")\n$?.«success?»\n",
     "lines = `ls`.lines.map(&:chomp)\n$?.«success?»\n", "raise \"no\" unless system(\"ls\")\n$?.«success?»\n", "system(\"ls\") || go\n$?.«success?»\n",
     "def a\n  Process.waitpid(pid)\n  out.close\n  if $?.«success?»\n    1\n  end\nend\n"].each { assert settled?(_1, STATUS), _1 }
    ["go || system(\"ls\")\n$?.«success?»\n", "list.each { `ls` }\n$?.«success?»\n"].each { refute settled?(_1, STATUS), _1 }
    ["raise unless $?.«success?»\n", "`ls` if go\n$?.«success?»\n", "Process.wait(pid, Process::WNOHANG)\n$?.«success?»\n", "box.system(1)\n$?.«success?»\n",
     "def system(*) = nil\nsystem(1)\n$?.«success?»\n", "`ls`\ndef a = $?.«success?»\n", "begin\n  `ls`\nrescue\n  $?.«success?»\nend\n"].each { refute settled?(_1, STATUS), _1 }
  end

  READER = "Type `(::String | nil)` does not have method `<<`"

  def test_a_line_above_wrote_the_attribute
    ["note.body = \"a\"\nnote.body «<<» \"b\"\n", "note.body = \"a \#{1}\" \\n  \"b\"\nif go\n  note.body «<<» \"b\"\nend\n",
     "note.body = \"a\" + more\nnote.body «<<» \"b\"\n",
     "if go\n  note.body = \"a\"\nelsif stay\n  note.body = \"b\"\n  note.body << \"c\" if go\nelse\n  return\nend\nnote.body «<<» \"b\"\n",
     "note.body = \"a\"\nnote.body << \"b\"\nnote.title = \"c\"\nputs note.title\nnote.body «<<» \"b\"\n"].each { assert settled?("note = Note.new\n#{_1}", READER), _1 }
    assert settled?("note = Bill.new\nnote.total = \"a\"\nnote.total «<<» \"b\"\n", READER)
    refute settled?("note = Bill.new\nnote = Note.new\nnote.total = \"a\"\nnote.total «<<» \"b\"\n", READER)
    ["note.body «<<» \"b\"\n", "note.body = text\nnote.body «<<» \"b\"\n", "note.body = \"a\" if go\nnote.body «<<» \"b\"\n", "note.body = \"a\"\nnote.reload\nnote.body «<<» \"b\"\n",
     "if go\n  note.body = \"a\"\nend\nnote.body «<<» \"b\"\n", "if go\n  note.body = \"a\"\nelse\n  puts 1\nend\nnote.body «<<» \"b\"\n",
     "if go\n  note.body = \"a\"\n  clear(note)\nelse\n  return\nend\nnote.body «<<» \"b\"\n",
     "note.body = \"a\"\nnote.title = 1\nnote.titel\nnote.body «<<» \"b\"\n", "note.body = \"a\"\nputs note.total\nnote.body «<<» \"b\"\n", "note.body = \"a\"\nclear(note)\nnote.body «<<» \"b\"\n", "note.body = \"a\"\nnote = Note.new\nnote.body «<<» \"b\"\n", "note.body = \"a\"\nnote.total = 1\nnote.body «<<» \"b\"\n",
     "note.body = \"a\"\nnote.body = nil\nnote.body «<<» \"b\"\n", "other.body = \"a\"\nnote.body «<<» \"b\"\n", "note.title = \"a\"\nnote.body «<<» \"b\"\n",
     "note.total = \"a\"\nnote.total «<<» \"b\"\n"].each { refute settled?("note = Note.new\nother = Note.new\n#{_1}", READER), _1 }
  end
end
