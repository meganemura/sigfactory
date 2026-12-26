# frozen_string_literal: true

require "test_helper"

# The refusals of a nil that the lines above the read rule out.
class SettledLocalsTest < Minitest::Test
  # The place of the read is written as «name».
  def settled?(text, message = nil, exposed: false)
    at = text.index("«") or raise "no place"
    plain = text.delete("«»")
    line = text[0...at].count("\n") + 1
    column = at - (text[0...at].rindex("\n") || -1) - 1
    message ||= plain[at..].start_with?("tip") ? "Cannot pass a value of type `nil` as an argument of type `::String`" : "Type `nil` does not have method `x`"
    row = Sigfactory::Diagnostic.new(path: "a.rb", line:, column:, severity: "error", id: "Ruby::NoMethod", message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::SettledLocals.new(->(name, owner) { name == "total=" && owner != "Bill" }, exposed: -> { exposed }) { plain }.settled?(row)
  end

  def test_a_trace_in_another_file_can_expose_the_checked_parameter
    source = <<~RUBY
      class Probe
        def self.const_missing(name)
          $saved.local_variable_set(:raw, nil)
          const_set(name, self)
        end
        def self.take(value) = value
        def self.get(raw)
          raise TypeError unless NilClass === raw || String === raw
          Absent.take(raw) if raw
        end
      end
    RUBY
    trace = <<~RUBY
      watch = TracePoint.new(:call) { |ev| $saved = ev.binding if ev.method_id == :get && ev.self == Probe }
      watch.enable { Probe.get("hello") }
    RUBY
    message = "Cannot pass a value of type `(::NilClass | ::String)` as an argument of type `::String`"
    row = Sigfactory::Diagnostic.new(path: "lib/probe.rb", line: 9, column: 16, severity: "error", id: "Ruby::ArgumentTypeMismatch", message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    facts = Struct.new(:models, :binding_writer, :block_binding_writer).new([], nil, nil)
    [nil, "lib/driver.rb", "driver.rb"].each do |path|
      Dir.mktmpdir do |root|
        FileUtils.mkdir_p(File.join(root, "lib"))
        File.write(File.join(root, row.path), path ? source : source.sub("$saved.local_variable_set(:raw, nil)", "nil"))
        File.write(File.join(root, path), trace) if path
        reader = Sigfactory::CLI.new(root: root).send(:settled_locals, facts)
        assert_equal path.nil?, reader.settled?(row), path.to_s
      end
    end
  end

  def test_nil_class_in_a_tested_string_argument
    message = "Cannot pass a value of type `(::NilClass | ::String)` as an argument of type `::String`"
    prefix = "def parse(raw)\n  raise TypeError unless NilClass === raw || String === raw\n"
    ["JSON.parse(«raw») if raw", "if raw; accept(«raw»); end"].each do |body|
      [message, message.sub("type `::String`", "type `::string`"), message.sub("::NilClass | ::String", "::String | ::NilClass")].each do |reported|
        assert settled?("#{prefix}#{body}\nend", reported)
        refute settled?("#{prefix}#{body}\nend", reported, exposed: true)
      end
    end
    ["$b = send(:binding); Absent.take(«raw») if raw",
     "$b = __send__('binding'); Absent.take(«raw») if raw",
     "$b = method(:binding).call; Absent.take(«raw») if raw",
     "$b = send(key); Absent.take(«raw») if raw",
     "$b = capture; Absent.take(«raw») if raw",
     "save { }; Absent.take(«raw») if raw",
     "@update = -> { raw = nil }; Reader.parse(«raw») if raw",
     "save { raw, other = pair }; Reader.parse(«raw») if raw",
     "save(binding); Reader.parse(«raw») if raw",
     "accept(«raw»)", "accept(«raw») unless raw", "accept(«raw») if other",
     "if raw; raw = nil; accept(«raw»); end", "accept(raw = nil, «raw») if raw",
     "(raw = nil).accept(«raw») if raw", "run { accept(«raw») } if raw",
     "if raw; before; accept(«raw»); end", "if !raw; accept(«raw»); end",
     "if raw; accept(other, «raw»); end", "accept(«raw») if raw.nil?",
     "if raw; lambda { |raw| accept(«raw») }; end", "unless raw; accept(«raw»); end",
     "if raw; 1; else; accept(«raw»); end"].each do |body|
      refute settled?("#{prefix}#{body}\nend", message), body
    end
    refute settled?("def get(raw, retained = send(:binding)); Absent.take(«raw») if raw; end", message)
    refute settled?("def get(raw); send(:binding); Absent.take(«raw») if raw; end", message)
    refute settled?("def get(raw); raise unless send(:binding) || String === raw; Absent.take(«raw») if raw; end", message)
    refute settled?("#{prefix}accept(«raw») if raw\nend", message.sub("type `::String`", "type `::Integer`"))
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
     "tags = nil\ntags = pick while go\ntags.«size»\n", "tags = nil\nuntil tags\n  break if go\n  tags = pick\nend\ntags.«size»\n", "tags = nil\ntags = pick while tags\ntags.«size»\n", "tags = nil\ntags = pick while tags&.nil?\ntags.«size»\n", "tags = nil\ntags = pick while tags&.!\ntags.«size»\n",
     "tags = nil\ntags.«size»\n"].each { refute settled?(_1), _1 }
    refute settled?("tags = nil\nrun do\n  tags ||= 1\n  tags.«size»\nend\n", "Type `::Tag` does not have method `size`")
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
