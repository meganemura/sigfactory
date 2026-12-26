# frozen_string_literal: true

require "test_helper"

# `OpenStruct.new` takes any keywords. Each refusal that goes has one beside
# it that stays.
class OpenStructsTest < Minitest::Test
  # Each call, with whether it stays refused.
  CALLS = {
    "OpenStruct.new(id: 1)" => false,
    "::OpenStruct.new(id: 1, paid?: true)" => false,
    "OpenStruct.new(1)" => true,
    "OpenStruct.new(id: Order.first!.nmae)" => true,
    "OpenStruct.new(id: 1).totl" => true,
    "OpenStruct.new(id: 1).id" => false,
    "OpenStruct.new(id: 1).id(2)" => true,
    "OpenStruct.new(id: 1).then { |one| one.kind = 2 }" => false,
    "OpenStruct.nwe(id: 1)" => true,
    "Object.new(id: 1)" => true,
    "OpenStruct.new(id: Object.new(id: 1))" => true
  }.freeze

  def test_the_keywords_of_an_open_struct_are_refused_nowhere
    text = "class Holder\n  def run\n#{CALLS.keys.map { "    #{_1}\n" }.join}  end\nend\n"
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/holder.rb"), text)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/holder.rb")
      refused = out.lines.filter_map { Integer($1) if _1 =~ /\Aapp\/models\/holder\.rb:(\d+):/ }.uniq
      assert_equal CALLS, CALLS.keys.each_with_index.to_h { |call, index| [call, refused.include?(index + 3)] }, out + err
    end
  end

  def taken?(code, texts = {}, id: "Ruby::UnexpectedKeywordArgument", at: code.index("id:"))
    diagnostic = Sigfactory::Diagnostic.new(path: "a.rb", line: 1, column: at, severity: "error", id: id, message: "Unexpected keyword argument",
                                            model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
    Sigfactory::OpenStructs.new(-> { { "a.rb" => code, **texts } }) { code }.taken?(diagnostic)
  end

  def test_only_keywords_with_their_names_written_out_count
    assert taken?("OpenStruct.new(id: 1)")
    assert taken?("OpenStruct.new(total: 1, id: 1)")
    refute taken?("OpenStruct.new(id: 1)", id: "Ruby::NoMethod")
    ["OpenStruct.new(1, id: 1)", "OpenStruct.new(**given, id: 1)", "Paper::OpenStruct.new(id: 1)", "Other.new(id: 1)", "OpenStruct.make(id: 1)", "OpenStruct.new(note: Other.new(id: 1))"].each { |code| refute taken?(code), code }
  end

  def answered?(code, texts = {}, at: code.rindex(".") + 1)
    diagnostic = Sigfactory::Diagnostic.new(path: "a.rb", line: 1, column: at, severity: "error", id: "Ruby::NoMethod", message: "Type `::OpenStruct` does not have method `x`",
                                            model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
    Sigfactory::OpenStructs.new(-> { { "a.rb" => code, **texts } }) { code }.answered?(diagnostic)
  end

  # Ruby gives nil for a name it does not hold, so no error would show a
  # misspelled one.
  def test_a_name_that_the_app_gives_to_no_open_struct_stays_refused
    label = "OpenStruct.new(name: 1)"
    assert answered?("#{label}.name")
    assert answered?("#{label}.name?")
    assert answered?("label.size", { "b.rb" => "OpenStruct.new({ \"size\" => 1 })" })
    assert answered?("label.size", { "b.rb" => "label.size = 2" })
    ["OpenStruct.new(row)", "OpenStruct.new(**row)", "OpenStruct.new(kind => 1)"].each { |text| assert answered?("label.size", { "b.rb" => text }), text }
    ["#{label}.naem", "#{label}.name(1)", "#{label}.name(&block)"].each { |code| refute answered?(code), code }
    refute answered?("#{label}.name", { "b.rb" => "class OpenStruct\n  undef_method :method_missing\nend" })
  end

  def test_an_open_struct_of_the_app_keeps_the_refusal
    ["class OpenStruct\n  def initialize(total:) = super()\nend", "OpenStruct = Struct.new(:total)", "module Paper\n  class OpenStruct\n  end\nend", "OpenStruct.define_singleton_method(:new) { |total| total }",
     "kind = OpenStruct\ndef kind.new(total) = total", "Object.const_set(:OpenStruct, Class.new)", "def swap(kind, name) = kind.define_method(name) { |total| total }",
     "def swap(kind) = kind.define_singleton_method(:new) { |total| total }"].each { |text| refute taken?("OpenStruct.new(id: 1)", { "b.rb" => text }), text }
    ["class Order\n  def initialize(total:) = @total = total\nend", "OpenStruct.new(total: 1)", "class Order\n  def self.new(total) = super\nend"].each { |text| assert taken?("OpenStruct.new(id: 1)", { "b.rb" => text }), text }
  end
end
