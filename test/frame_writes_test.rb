# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/frame_writes"

# Which texts of an app may write a local by its name, and which defs then
# hold a local that the checkers type from its writes alone.
class FrameWritesTest < Minitest::Test
  def test_later_reads_of_lists_that_an_assertion_changes
    scan = lambda do |source, name|
      text = "def get; #{name} = [1]; #{source}; #{name}.last; end\ndef other; x = 1; x; end"
      Sigfactory::FrameWrites.scan(text, nil).defs.keys
    end
    %w[items @items].product(["<< 1", ".push(1)", ".replace([1])", "[0] = 1", ".concat([1])"], %w[assert_no_difference assert_no_changes]).each do |name, change, assertion|
      call = "#{assertion}('#{name}#{change}; 0') {}"
      assert_equal [1], scan.call(call, name), call
      assert_empty scan.call(call, "other"), call
      assert_empty scan.call("#{assertion}('#{name}.size') {}", name)
    end
    %w[items @items].product(%w[send public_send __send__], [":push, 1", ":concat, [1]", '"replace", [1]', ":send, :push, 1", "name, 1"]).each do |name, dispatch, args|
      # A computed name can also reach a frame writer in another method.
      expected = args == "name, 1" ? [1, 2] : [1]
      assert_equal expected, scan.call("assert_no_difference('((#{name})).#{dispatch}(#{args}); 0') {}", name).sort
      assert_empty scan.call("assert_no_difference('(#{name}).#{dispatch}(:size); 0') {}", name)
    end
    %w[items @items].product(%w[method public_method], [".call(1)", ".(1)", "[1]", ".to_proc.call(1)", ".to_proc.yield(1)"]).each do |name, take, invoke|
      assert_equal [1], scan.call("assert_no_difference('#{name}.#{take}(:push)#{invoke}; 0') {}", name)
      assert_empty scan.call("assert_no_difference('#{name}.#{take}(:size).call; 0') {}", name)
    end
    %w[items @items].product(["itself", "tap {}", "method(:itself).call", "public_method(:itself).()", "method(:to_a).to_proc.call"]).each do |name, via|
      assert_equal [1], scan.call("assert_no_difference('#{name}.#{via}.push(1); 0') {}", name)
      assert_empty scan.call("assert_no_difference('#{name}.#{via}.size; 0') {}", name)
    end
    %w[items @items].each do |name|
      ["true ? #{name} : []", "false ? [] : #{name}", "#{name} || []", "true && #{name}", "if true; #{name}; end"].each do |choice|
        assert_equal [1], scan.call("assert_no_difference('(#{choice}).push(1); 0') {}", name)
        assert_empty scan.call("assert_no_difference('(#{choice}).size; 0') {}", name)
      end
    end
    %w[items @items].product(["NAME.tap { |v| v.OP }", "NAME.then { _1.OP }", "[NAME].each { |v| v.OP }",
                             "NAME.yield_self { it.OP }", "[NAME].each { |v| v.tap { |w| w.OP } }"]).each do |name, template|
      route = template.sub("NAME", name)
      ["push(1)", "public_send(:push, 1)", "method(:push).call(1)"].each do |op|
        line = "assert_no_difference('#{route.sub("OP", op)}; 0') {}"
        assert_equal [1], scan.call(line, name), line
        assert_empty scan.call(line, "spare"), line
      end
      assert_empty scan.call("assert_no_difference('#{route.sub("OP", "size")}; 0') {}", name)
    end
    %w[items @items].product(%w[tap then], ["->(v) { v.OP }", "proc { |v| v.OP }", "lambda { |v| v.OP }",
                                         "Proc.new { |v| v.OP }", "proc { _1.OP }"]).each do |name, call, via|
      expression = "#{name}.#{call}(&#{via})"
      assert_equal [1], scan.call("assert_no_difference('#{expression.sub("OP", "push(1)")}; 0') {}", name), expression
      assert_empty scan.call("assert_no_difference('#{expression.sub("OP", "size")}; 0') {}", name), expression
    end
    assert_equal [1], scan.call("assert_no_difference('@items = [1]; 0') {}", "@items")
  end

  ONE = "def a\n  x = 1\n  take(x)\n  x\nend\n"

  # An assertion runs its string also where the text calls it by a send, a
  # method object, an alias, or a def of its own.
  def test_an_assertion_under_another_name_may_write_a_local
    ["send(:assert_difference, \"x = 'q'\") { x }", "method(:assert_changes).call(\"x = 'q'\") { x }", "alias_method :differs, :assert_no_difference", "alias differs assert_difference",
     "public_send(kind, \"x = 'q'\") { x }", "send(\"assert_\#{kind}\", [\"0\", \"x = 'q'\"]) { x }", "def assert_difference(count) = super(\"x = 'q'\", count)"].each do |text|
      assert_equal "app/models/a.rb:1", anywhere(text), text
    end
    ["send(:assert_equal, \"x = 'q'\", 1)", "public_send(kind, \"Box.count\") { x }", "public_send(\"\#{kind}_path\", \"x = 1\")", "def assert_difference(count) = count"].each { |text| assert_nil anywhere(text), text }
  end

  def anywhere(text, unread = [], numbers: false) = Sigfactory::FrameWrites.anywhere({ "app/models/a.rb" => text }, unread, numbers:)&.label

  def scan(text, place = nil) = Sigfactory::FrameWrites.scan(text, place)

  def test_a_name_that_leads_to_a_binding_counts_wherever_it_stands
    [
      "blk.binding.local_variable_set(:x, 1)", "blk.binding", "blk&.binding", "binding", "Kernel.binding", "fill(binding)", "blk.send(:binding)",
      "blk.public_send('binding')", "%i[binding].each { blk.send(_1) }", "frames.map(&:binding)", "alias frame binding", "blk.method(:binding)",
      "{ binding: 1 }.each_key { blk.send(_1) }", "frame.local_variable_set(:x, 1)", "frame.send(:local_variable_set, :x, 1)",
      "set_trace_func(tracer)", "Thread.current.add_trace_func(tracer)", "assert_difference(\"Box.class_eval('x = 1')\") { x }", "ObjectSpace.each_object(Binding) { fill(_1) }", "blk.instance_eval('binding')",
      "run('blk.binding.eval(code)')", "run(\"\#{name}.binding\")", "method(:eval)", "binding.eval(code)"
    ].each { |text| assert_equal "app/models/a.rb:1", anywhere(text), text }
  end

  def test_a_text_that_names_none_does_not_count
    [
      "x = 1", "yield", "blk.call", "raise 'no key binding'", "test('stops DNS rebinding') { }", "execute(sql, bindings)", "book.bind(1)",
      "# blk.binding.local_variable_set(:x, 1)"
    ].each { |text| assert_nil anywhere(text), text }
  end

  def test_a_binding_that_is_only_read_where_it_is_made_does_not_count
    assert_nil anywhere("binding.local_variable_get(:class)")
    assert_nil anywhere("blk.binding.receiver")
    assert_nil anywhere("blk.binding.source_location")
    assert_equal "app/models/a.rb:1", anywhere("frame = binding; frame.local_variable_get(:x)")
  end

  # Active Support runs the string in the frame of the assertion's block.
  def test_a_string_handed_to_an_assertion_counts_where_it_may_write
    assert_equal "app/models/a.rb:1", anywhere("assert_difference('x = Box.count') { x }")
    assert_equal "app/models/a.rb:1", anywhere("assert_changes(code) { x }")
    assert_equal "app/models/a.rb:1", anywhere("assert_difference(['Box.count', 'x += 1']) { x }")
    ["assert_difference('Box.count', 1) { x }", "assert_no_changes(-> { x }) { x }", "assert_difference({ 'Box.count' => 1 }) { x }"].each { |text| assert_nil anywhere(text), text }
  end

  # The assertion's block is written out, so the string runs in a frame of
  # this text and no other text loses a type.
  def test_a_string_with_a_number_in_it_counts_in_the_text_of_its_assertion_alone
    ["assert_difference(\"Box.find(\#{box.id}).count\", 1) { x }", "assert_changes([\"Box.find(\#{1}).count\", 'Box.count']) { x }",
     "assert_no_difference({ \"x = \#{box.id}\" => 1 }) { x }"].each do |call|
      assert_nil anywhere(call, numbers: true), call
      found = Sigfactory::FrameWrites.scan("class BoxTest\n  def one = 1\n  def two(x) = take(x)\n  test(\"it\") do\n    x = 1\n    #{call}\n    take(x)\n  end\nend\n", nil)
      assert_equal [3], found.defs.keys, call
      assert_equal [3, 4, 6, 7], found.lines.to_a.sort, call
    end
    assert_equal "app/models/a.rb:1", anywhere("assert_difference(\"Box.find(\#{box.id}).count\", 1) { x }")
  end

  # What is put into the string is code, and may ask a Proc for its binding.
  def test_a_string_with_any_other_value_in_it_counts_everywhere
    ["\"callback.\#{name}\"", "\"\#{name}.binding\"", "\"\#{blk.binding}\"", "\"\#{box.id(1)}\"", "\"\#{box.id { 1 }}\"", "\"\#{id}\"", "\"\#{name; box.id}\"", "\"\#{box.id}\#{name}\"",
     "\"\#@name.count\"", "[\"\#{box.id}\", code]", "{ **codes, \"\#{box.id}\" => 1 }",
     "\"callback.\\x62inding.eval('x = \#{1}')\"", "\"callback.bind\\\ning.eval('x = \#{1}')\"", "\"callback.send('bind' + 'ing').eval('x = \#{1}')\"", "\"\#{1} +\""].each do |code|
      assert_equal "app/models/a.rb:1", anywhere("assert_difference(#{code}) { x }", numbers: true), code
    end
    assert_equal "app/models/a.rb:1", anywhere("assert_difference(\"Box.find(\#{box.id}).count\", &blk)", numbers: true)
    # The id of a record that is not saved is nil and joins what stands around it.
    ["callback.bind\#{box.id}ing.eval('x = 2')", "call.bi\#{box.id}nd\#{box.id}ing.eval('x = 2')", "a.eval('x = 2')" + "\#{box.id}" * 7].each { |code| assert_equal "app/models/a.rb:1", anywhere("assert_difference(\"#{code}\") { x }", numbers: true), code }
    assert_nil anywhere("assert_difference(\"box.bind\#{1}ing.eval('x = 2')\") { x }")
  end

  # The shop has models whose key is an object of its own, which alone say no.
  def numbered = Shop.facts.models.select { |model| model.attributes.any? { _1.name == model.primary_key && _1.type.end_with?("Integer") } }

  def numbers?(text, models: numbered)
    texts = { "app/models/a.rb" => text }
    Sigfactory::FrameWrites.numbers?(texts, models, Sigfactory::Redefined.definitions(texts))
  end

  def test_an_id_is_a_number_unless_something_may_give_another
    ["class Box\n  def size = 1\nend\n", "Point = Struct.new(:x)\n", "Box.where(id: 1)\n", "box.stubs(:size)\n", "box.stub(:rows, -> { [{ \"id\" => \"a\" }] })\n", "double(Box, size: 1)\n"].each { |text| assert numbers?(text), text }
    ["class Box\n  def id = 'a'\nend\n", "class Box\n  attr_accessor :id\nend\n", "class Box\n  def method_missing(name) = name\nend\n", "class Box\n  define_method(name) { 'a' }\nend\n",
     "Point = Struct.new(:id)\n", "Point = Struct.new(*NAMES)\n", "Data.define(:x, :id)\n", "OpenStruct.new(id: code)\n", "OpenStruct.new(**codes)\n", "box.stubs(:id)\n", "double(id: 'a')\n", "box.stub(name, 1)\n", "double(name => 1)\n", "allow(box).to receive_message_chain(\"rows.id\")\n", "OpenStruct.new(codes)\n"].each { |text| refute numbers?(text), text }
    refute numbers?("", models: [])
    # A text Prism refuses, such as a template no handler compiled.
    assert numbers?("<p>Data the reader expects</p>\n")
    refute numbers?("<% Point = Struct.new(:id) %>\n")
    refute numbers?("<% def id = 'a' %>\n")
    refute numbers?("", models: Shop.facts.models)
  end

  def test_two_names_the_text_does_not_spell_can_give_a_binding_and_write_through_it
    assert_nil anywhere("blk.public_send(name)")
    assert_nil anywhere("frame.public_send(name, :x, 1)")
    assert_equal "app/models/a.rb:1 and app/models/a.rb:2", anywhere("frame = blk.public_send(name)\nframe.public_send(other, :x, 1)\n")
    assert_equal "app/models/a.rb:1 and app/models/a.rb:1", anywhere("blk.method(name)")
    assert_equal "app/models/a.rb:1 and app/models/a.rb:1", anywhere("blk.public_send(*names).public_send(name)")
  end

  def test_a_computed_name_with_a_text_that_no_such_name_has_does_not_count
    assert_nil anywhere("a.send(\"old_\#{key}\")\na.send(\"\#{key}=\", 1)\n")
    refute_nil anywhere("a.send(\"\#{key}ing\")\na.send(\"local_\#{key}\", :x, 1)\n")
  end

  # `row.send(name + "=", nil)`, where each caller writes a string.
  def test_a_name_with_a_text_behind_it_that_every_caller_writes
    of = ->(line = "row.send(name + \"=\", nil)", call = "clear(rows, \"size\")", more = "", unread = []) do
      Sigfactory::FrameWrites.anywhere({ "a.rb" => "box.send(kind)\n", "b.rake" => "def clear(rows, name)\n  rows.each { |row| #{line} }\nend\n#{call}\n", "c.rb" => more }, unread)&.label
    end
    assert_nil of.()
    assert_nil of.("row.public_send(name + '=', nil)", "clear(rows, \"a\#{b}\")\nclear([], \"x\")", "box.send(kind, late: 1)\n[1].inject(:+)\nclear(1, \"y\") { late }\n")
    assert_nil of.("row.send(name + \"=\", nil)", "clear(rows, \"size\")", "class Shelf\n  def +(other) = Shelf.new\nend\n")
    ["row.send(name + other, nil)", "row.send(name + \"et\", nil)", "row.send(name + \"\", nil)", "row.send(name, nil)", "row.send(row + \"=\", nil)", "row.send(name.+(\"=\", 1), nil)", "name = late; row.send(name + \"=\", nil)"].each { assert of.(_1), _1 }
    ["clear(rows, late)", "clear(rows, :size)", "clear(*rows)", "clear(*rows, \"size\")", "clear(rows)", "send(:clear, rows, late)", "method(:clear).call(rows, late)", "send(kind, rows, late)", "send(kind, *rows)", "method(kind).call(rows, late)", "alias other clear", "clear(1, \"y\", &late)",
     "eval(\"clear(rows, late)\")"].each { assert of.("row.send(name + \"=\", nil)", "clear(rows, \"size\")\n#{_1}"), _1 }
    ["String.define_method(late) { |x| late }\n", "module Shelf\n  def +(other) = :binding\nend\n", "class Shelf\n  included { def +(other) = :binding }\nend\n", "Shelf = String\nclass Shelf\n  def +(other) = :binding\nend\n", "class Object\n  def +(other) = :binding\nend\n", "def +(other) = :binding\n", "class String\n  alias + late\nend\n", "String.define_method(:+) { |x| late }\n", "class Low\n  def clear(rows, name) = super(rows, late)\nend\n"].each { assert of.("row.send(name + \"=\", nil)", "clear(rows, \"size\")", _1), _1 }
    assert of.("row.send(name + \"=\", nil)", "clear(rows, \"size\")", "", ["clear(rows, late)\n<%"])
    # Where no text calls the def, or Ruby itself may, the texts show no caller.
    assert of.("row.send(name + \"=\", nil)", "")
    %w[initialize method_missing []= coerce].each do |word|
      text = "class Row\n  def #{word}(rows, name)\n    rows.each { |row| row.send(name + \"=\", nil) }\n  end\nend\nRow.new.#{word}([], \"size\")\n"
      assert Sigfactory::FrameWrites.anywhere({ "a.rb" => "box.send(kind)\n", "b.rb" => text }), word
    end
  end

  def test_a_text_that_prism_refuses_is_searched_for_the_names
    assert_equal "app/models/a.rb", anywhere("%p= fill(blk.binding)\n- if\n")
    assert_nil anywhere("#!/bin/sh\neval \"$(tool env)\" )\n")
    assert_equal "a template with no Ruby read of it", anywhere("x = 1", ["%p= fill(blk.binding)"])
    assert_nil anywhere("x = 1", ["%p Two sheets in one binding"])
  end

  def test_a_place_marks_every_def_that_reads_a_local_and_the_carriers_around_the_reads
    found = scan("#{ONE}def b = 1\ndef c\n  x = 1\n  nil\nend\n", "app/models/b.rb:3")
    assert_equal({ 1 => "a local of the method at line 1 may be written by its name (app/models/b.rb:3), which the checker does not see" }, found.defs)
    assert_equal [3], found.lines.to_a
  end

  def test_with_no_place_no_def_is_marked
    assert_empty scan(ONE).defs
  end

  def test_a_parameter_a_bare_super_and_an_operator_write_read_a_local
    place = "app/models/b.rb:3"
    assert_equal [1, 2, 6], scan("def a(x) = x\ndef b(x)\n  super\nend\n\ndef c(x)\n  @y = (x ||= 1)\nend\n", place).defs.keys.sort
    assert_equal [3, 7], scan("def a(x) = x\ndef b(x)\n  super\nend\n\ndef c(x)\n  @y = (x ||= 1)\nend\n", place).lines.sort
  end

  def test_a_def_in_a_def_has_a_frame_of_its_own
    assert_equal [2], scan("def a\n  def b(x) = x\n  1\nend\n", "app/models/b.rb:3").defs.keys
  end

  def test_a_string_that_runs_in_a_def_marks_that_def_alone
    %w[eval instance_eval self.class.class_eval Box.module_eval].each do |call|
      found = scan("def a\n  x = 1\n  #{call}(\"x = 's'\")\n  x\nend\n\n#{ONE}")
      assert_equal [1], found.defs.keys, call
      assert_match(/a string or a computed name at line 3/, found.defs.fetch(1))
      assert_equal [1], scan("def a\n  x = 1\n  #{call}(code)\n  x\nend\n").defs.keys, call
      assert_empty scan("def a\n  x = 1\n  #{call}(\"def b = 1\")\n  x\nend\n").defs, call
    end
  end

  def test_a_send_by_a_computed_name_with_an_argument_may_run_a_string_in_its_def
    assert_equal [1], scan("def a(x) = box.public_send(name, x)\n").defs.keys
    assert_empty scan("def a(x) = x.public_send(name)\n").defs
    assert_empty scan("def a(x) = box.public_send(\"\#{name}=\", x)\n").defs
  end

  # Ruby is the judge of which frames a computed name reaches: one def below
  # writes a local through Kernel#binding or a block's Proc, and in KEPT no
  # name that the caller picks does.
  REACHED = {
    "a call by the name" => "x = 1\nsend(name).local_variable_set(:x, 2)\nx",
    "a block" => "x = 1\nproc { }.public_send(name).local_variable_set(:x, 2)\nx",
    "a lambda" => "x = 1\n-> { }.then(&pass(name))\nx",
    "a block that a method keeps" => "x = 1\nkeep(name) { }\nx",
    "a for loop" => "x = 1\nfor _ in each_kept(name) do end\nx"
  }.freeze #: Hash[String, String]

  def test_a_computed_name_writes_the_locals_of_a_frame_with_the_call_or_a_block_alone
    place = Sigfactory::FrameWrites.anywhere({ "a.rb" => "box.send(name)\nbox.send(name, 1, 2)\n" })
    assert place.blocks
    REACHED.each do |what, body|
      text = "def run(name)\n#{body}\nend\n"
      assert_equal 2, ruby(text).run(:binding), what
      assert_equal [1], scan(text, place).defs.keys, what
    end
    kept = "def run(name)\n  x = 1\n  hold(name)\n  x\nend\n"
    assert_equal 1, ruby(kept).run(:binding)
    assert_empty scan(kept, place).defs
    assert_equal [1], scan("let(:x) { |y| y }\n", place).defs.keys
  end

  # What gives a Binding of a frame with neither.
  def test_a_trace_and_a_second_name_of_binding_reach_every_frame
    ["TracePoint.trace(:line) { |at| seen << at }", "alias_method :late, name", "alias_method(*names)", "Order.send(:alias_method, :late, name)", "Order.method(:alias_method).call(:late, name)", "Order.instance_method(:define_method).bind_call(Order, :late, body)", "body = instance_method(name)\ndefine_method(:late, body)", "define_method(:late, instance_method(name))", "define_method(name, body(name))",
     "define_method(:late, &method(name))"].each do |line|
      place = Sigfactory::FrameWrites.anywhere({ "a.rb" => "box.send(name)\nbox.send(name, 1, 2)\n", "b.rb" => "#{line}\n" })
      refute place.blocks, line
      assert_equal [1], scan(ONE, place).defs.keys, line
    end
    ["alias_method :late, :early", "define_method(name) { 1 }", "define_method(:late, -> { 1 })", "body = -> { 1 }\ndefine_method(:late, body)", "Order.send(:total)"].each do |line|
      assert Sigfactory::FrameWrites.anywhere({ "a.rb" => "box.send(name)\nbox.send(name, 1, 2)\n", "b.rb" => "#{line}\n" }).blocks, line
    end
  end

  # Ruby refuses the one Hash that keywords make as a name, code, or a Proc.
  def test_a_send_with_keywords_alone_writes_no_local
    assert_nil anywhere("box.send(name)\nbox.send(name, **rest)\nbox.send(name, size: 1)\n")
    refute_nil anywhere("box.send(name)\nbox.send(name, 1, size: 1)\n")
    refute_nil anywhere("box.send(*names)\nbox.send(name, 1)\n")
    [-> { send(:eval, code: 1) }, -> { binding.send(:local_variable_set, x: 1) }, -> { send(:set_trace_func, x: 1) }, -> { binding.send(:eval, x: 1) }, -> { send(:instance_eval, x: 1) }].each do |call|
      assert_raises(TypeError, ArgumentError, &call)
    end
  end

  # GivenNames says which names a local holds, by the offset of its read.
  def test_a_send_by_a_name_that_every_caller_shows_is_read_by_that_name
    text = "def a(name, x) = box.public_send(name, x)\ndef b = send(step)\n"
    known = ->(names) { { "app/models/a.rb" => [text, { text.index("(name, x)\ndef b") + 1 => names }] } }
    given = ->(names, &block) { Sigfactory::GivenNames.knowing(Sigfactory::GivenNames::Known.new(sent: known.(names), libraries: Set.new), &block) }
    assert_equal "app/models/a.rb:2 and app/models/a.rb:1", anywhere(text)
    assert_nil(given.(%w[load read]) { anywhere(text) })
    assert_equal("app/models/a.rb:2 and app/models/a.rb:1", given.(%w[load local_variable_set]) { anywhere(text) })
    assert_empty Sigfactory::FrameWrites.scan(text, nil, known.(%w[load])["app/models/a.rb"][1]).defs
    assert_equal [1], Sigfactory::FrameWrites.scan(text, nil, known.(%w[load eval])["app/models/a.rb"][1]).defs.keys
  end

  # A library writes a local through the Binding of a block it takes. Ruby
  # runs each def, and says whether the block reached the def's frame.
  def test_a_string_of_code_may_hold_a_block_that_a_library_takes
    library = Sigfactory::FrameWrites::Place.new(label: "a library", blocks: true)
    { 'eval("reach { 1 }")' => true, 'eval("take(-> { 1 })")' => true, 'instance_eval("reach { 1 }")' => true, 'Kernel.eval("$box.reach { 1 }")' => true,
      'singleton_class.class_eval("$box.reach { 1 }")' => true, "reach { 1 }" => true, "take(1)" => false, "instance_eval(&:hash)" => false }.each do |line, held|
      text = "def total\n  size = 1\n  #{line}\n  size\nend\n"
      $box = box = Object.new # rubocop:disable Style/GlobalVars
      box.instance_eval(<<~CODE)
        def write(kept) = kept.binding.then { |frame| frame.local_variable_set(:size, nil) if frame.local_variable_defined?(:size) }
        def reach(&kept) = write(kept)
        def take(kept) = (write(kept) if kept.is_a?(Proc))
        #{text}
      CODE
      assert_equal held, box.total.nil?, line
      assert_equal held, Sigfactory::FrameWrites.scan(text, library).defs.any?, line
    end
  end

  def test_the_block_of_a_memoized_helper_is_a_method
    text = "RSpec.describe Box do\n  let(:a) do\n    x = 1\n    x\n  end\n  let(:b) { 1 }\n  subject { |x = 1| x }\nend\n"
    assert_equal [2, 7], scan(text, "app/models/b.rb:3").defs.keys.sort
    assert_empty scan(text).defs
  end

  private

  # An object with the def, and with what the bodies of REACHED call.
  def ruby(text)
    Object.new.tap do |box|
      box.instance_eval(<<~CODE)
        def pass(name) = ->(value) { value.public_send(name).local_variable_set(:x, 2) }
        def keep(name, &kept) = kept.public_send(name).local_variable_set(:x, 2)
        def hold(name) = send(name).local_variable_set(:x, 2)
        def each_kept(name) = Object.new.tap { |list| list.define_singleton_method(:each) { |&kept| kept.public_send(name).local_variable_set(:x, 2) } }
        #{text}
      CODE
    end
  end

  # `devise_mailer.send(notification, self)` hands a record on: `binding`
  # takes none, and a write by a name takes it for no name.
  def test_the_line_of_devise_is_no_way_to_a_binding
    line = "devise_mailer.send(notification, self, *args)"
    text = "class A\n  def asked(status) = public_send(status)\n  def notify(notification, *args) = #{line}\nend\n"
    known = ->(offset) { Sigfactory::GivenNames::NONE.with(mailed: { "app/models/a.rb" => [text, { offset => ["LetterMailer"] }] }) }
    assert_equal "app/models/a.rb:2 and app/models/a.rb:3", anywhere(text)
    Sigfactory::GivenNames.knowing(known.(text.index(line))) { assert_nil anywhere(text) }
    Sigfactory::GivenNames.knowing(known.(text.index("public_send"))) { refute_nil anywhere(text.sub("(status)\n", "(status, 1)\n")) }
  end
end
