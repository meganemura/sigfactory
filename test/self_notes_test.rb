# frozen_string_literal: true

require "test_helper"
require "sigfactory/checker/self_notes"

# A local that holds `self` keeps its class in a block that runs on another
# object.
class SelfNotesTest < Minitest::Test
  # Bodies of a def of Slip, each with whether Ruby runs it. `zed` is a
  # method of Slip, and `pred` one that nothing here has.
  BODIES = {
    "Bag.new.instance_eval { me.zed }" => true,
    "Bag.new.instance_exec(1) { |_| me.zed }" => true,
    "Bag.class_eval { me.zed }" => true,
    "Bag.define_method(:a) { me.zed }\nBag.new.public_send(:a)" => true,
    "Class.new { me.zed }" => true,
    "Class.new(Bag) { define_method(:c) { me.zed } }.new.c" => true,
    "Struct.new(:a) { me.zed }" => true,
    "Data.define(:a) do |*|\n  me.zed\nend" => true,
    "Bag.new.instance_eval do\n  me.zed\n  [1].each { me.zed }\nend\nme" => true,
    "Bag.new.instance_eval { Bag.new.keep(me).zed }" => true,
    "[1].each { me.zed }\nme" => true,
    "Bag.new.instance_eval { me.pred }" => false,
    "Bag.new.instance_eval do\n  me.pred\nend\nme" => false,
    "Bag.new.instance_eval { zed }" => false
  }.freeze

  def test_right_code_is_not_refused_and_wrong_code_is
    names = BODIES.keys.each_index.map { "go#{_1}" }
    defs = names.zip(BODIES.keys).flat_map do |name, body|
      ["", "self."].map { |on| "  def #{on}#{name}\n    me = self\n#{body.gsub(/^/, "    ")}\n  end\n" }
    end
    ruby = "class Slip\n  def zed = 1\n  def self.zed = 1\n#{defs.join}end\nclass Bag\n  def keep(one) = one\nend\n"
    rbs = "class Bag\n  def keep: [A] (A) -> A\nend\nclass Slip\n  def zed: () -> Integer\n  def self.zed: () -> Integer\n#{names.map { "  def #{_1}: () -> untyped\n  def self.#{_1}: () -> untyped\n" }.join}end\n"
    space = Module.new.tap { _1.module_eval(ruby) }
    slip = space.const_get(:Slip)
    [slip.new, slip].each { |one| assert_equal(BODIES.values, names.map { |name| runs?(one, name) }) }

    lines = ruby.lines
    refused = refused(ruby, rbs)
    opens = lines.each_index.select { lines[_1].start_with?("  def ") && lines[_1].include?("go") }.map { _1 + 1 }
    said = opens.map { |from| refused.none? { _1.between?(from, (opens.find { |at| at > from } || lines.size) - 1) } }
    assert_equal BODIES.values.flat_map { [_1, _1] }, said
  end

  # Where the note goes, and where none does. A note is wider than `self`,
  # so a def that hands the local on keeps the word.
  NOTED = {
    "module Tea\n  def go # @type self: ::Slip\n    me = self # kept\n    run { me.zed }\n    1\n  end\nend\n" => nil,
    "module Tea\n  def go # @type self: ::Slip\n    # kept\n    me = self\n    run { me.zed }\n    1\n  end\nend\n" => [4, "me: ::Slip"],
    "class Slip\n  def go\n    me = self\n    run { me.zed }\n    1\n  end\nend\n" => [3, "me: ::Slip"],
    "class Slip\n  def self.go\n    me = self\n    run { me.zed }\n    1\n  end\nend\n" => [3, "me: singleton(::Slip)"],
    "class Slip\n  class << self\n    def go\n      me = self\n      run { me.zed }\n      1\n    end\n  end\nend\n" => [4, "me: singleton(::Slip)"],
    "module Tea\n  class Slip\n    def go\n      me = self\n      run { me.zed }\n      1\n    end\n  end\nend\n" => [4, "me: ::Tea::Slip"],
    "module Tea\n  def go # @type self: ::Slip & ::Tea\n    me = self\n    run { me.zed }\n    1\n  end\nend\n" => [3, "me: ::Slip & ::Tea"],
    "class Slip\n  def go\n    me = self\n    Bag.class_eval do |one|\n      keep(me)\n    end\n    me\n  end\nend\n" => [4, "me: ::Slip"],
    "class Slip\n  def go\n    me = self\n    Bag.class_eval { keep(me) }\n    me\n  end\nend\n" => nil,
    "class Slip\n  def go\n    me = self\n    run { me.zed }\n  end\nend\n" => [3, "me: ::Slip"],
    "class << Bag\n  def go # @type self: ::Slip\n    me = self\n    run { me.zed }\n    1\n  end\nend\n" => nil,
    "class Slip\n  def go\n    me = self\n    run { return me.zed }\n    1\n  end\nend\n" => [3, "me: ::Slip"],
    "class Slip\n  def go\n    me = self\n    run { keep(me) }\n    1\n  end\nend\n" => nil,
    "class Slip\n  def go\n    me = self\n    me.zed\n    1\n  end\nend\n" => nil,
    "class Slip\n  def go\n    me = self\n    me = nil if odd\n    run { me.zed }\n    1\n  end\nend\n" => nil,
    "class Slip\n  def go\n    me = self\n    run { |me| me.zed }\n    1\n  end\nend\n" => nil,
    "class Slip\n  def go\n    me = self # kept\n    run { me.zed }\n    1\n  end\nend\n" => nil,
    "class Slip\n  def go\n    run do # @type self: ::Bag\n      1\n    end\n    me = self\n    run { me.zed }\n    1\n  end\nend\n" => nil,
    "class Slip\n  run do\n    def go\n      me = self\n      run { me.zed }\n      1\n    end\n  end\nend\n" => nil,
    "module Tea\n  def go\n    me = self\n    run { me.zed }\n    1\n  end\nend\n" => nil,
    "class Unsaid\n  def go\n    me = self\n    run { me.zed }\n    1\n  end\nend\n" => nil,
    "class << Slip\n  def go\n    me = self\n    run { me.zed }\n    1\n  end\nend\n" => nil
  }.freeze

  def test_where_a_note_goes
    NOTED.each do |text, (line, note)|
      assert Prism.parse_success?(text), text
      expected = text.lines.each_with_index.map { |each, at| at + 1 == line ? "#{each.chomp} # @type var #{note}\n" : each }.join
      asked = [] #: Array[String]
      given = Sigfactory::SelfNotes.noted(text, ->(name) { asked << name; "::#{name[/<self:(.+)>/, 1]}" unless name.match?(/Unsaid|signed/) })
      assert_equal expected, given
      assert_empty asked.grep(/unnamed|module/)
    end
  end

  def test_the_same_source_can_gain_and_lose_a_self_type
    text = "# #{"." * 210}\nclass Slip\n  def go\n    me = self\n    run { me.zed }\n    1\n  end\nend\n"
    known = { "<self:Slip>" => "::Slip" }.to_proc
    assert_same text, Sigfactory::SelfNotes.noted(text, ->(_) {})
    assert_equal text.sub("= self", "= self # @type var me: ::Slip"), Sigfactory::SelfNotes.noted(text, known)
    text.sub!("class Slip", "class Other")
    assert_same text, Sigfactory::SelfNotes.noted(text, known)
  end

  # A def that a signature of the app's own declares may have to return
  # `self`, and `done = me.itself` is the class with a note for the def. So
  # the note stands on the line of the block, or nowhere.
  def test_a_signed_def_takes_no_note_for_the_whole_def
    signed = { "<self:Slip>" => "::Slip", "<signed:Slip#go>" => "Slip" }.to_proc
    kept = "    done = me.itself\n    done\n  end\nend\n"
    block = "class Slip\n  def go\n    me = self\n    Bag.class_eval do\n      me.zed\n    end\n#{kept}"
    assert_equal block.sub("class_eval do\n", "class_eval do # @type var me: ::Slip\n"), Sigfactory::SelfNotes.noted(block, signed)
    line = "class Slip\n  def go\n    me = self\n    Bag.class_eval { me.zed }\n#{kept}"
    assert_equal line, Sigfactory::SelfNotes.noted(line, signed)
    assert_equal line.sub("= self\n", "= self # @type var me: ::Slip\n"), Sigfactory::SelfNotes.noted(line, { "<self:Slip>" => "::Slip" }.to_proc)
  end

  # A def that no signature of the app's own declares has none that asks for
  # `self`, so a value it returns may be the class.
  def test_a_def_with_no_signature_takes_the_note_for_its_last_statement
    text = "class Slip\n  def self.go\n    me = self\n    return me.zed if odd\n    run { me.zed }\n  end\nend\n"
    noted = text.sub("= self\n", "= self # @type var me: singleton(::Slip)\n")
    assert_equal noted, Sigfactory::SelfNotes.noted(text, { "<self:Slip>" => "::Slip" }.to_proc)
    assert_equal text, Sigfactory::SelfNotes.noted(text, { "<self:Slip>" => "::Slip", "<signed:Slip.go>" => "Slip" }.to_proc)
  end

  private

  def runs?(on, name)
    on.public_send(name)
    true
  rescue NameError
    false
  end

  def refused(ruby, rbs)
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p([File.join(dir, "lib"), File.join(dir, "sig")])
      File.write(File.join(dir, "Steepfile"), "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      File.write(File.join(dir, "lib/slip.rb"), ruby)
      File.write(File.join(dir, "sig/slip.rbs"), rbs)
      project = Sigfactory::Project.open(dir)
      project.implementing(->(_) { false }, ->(_) {}, ->(name) { "::Slip" if name == "<self:Slip>" })
      project.diagnostics(["lib/slip.rb"]).map { _1.first.line }
    end
  end
end
