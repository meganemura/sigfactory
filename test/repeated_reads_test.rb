# frozen_string_literal: true

require "test_helper"
require "prism"
require "sigfactory/repeated_reads"

# RepeatedReads names the defs that read a value again where something
# between the two reads may change it, with no checker and no file. Here host
# is a pure reader, `[]` one of a Hash, size a method of a String, and any
# other call reached a method of the texts.
class RepeatedReadsTest < Minitest::Test
  PATH = "lib/box.rb"
  REACHED = { host: "::Address#host", port: "::Address#port", "[]": "::Hash#[]", size: "::String#size", raise: "::Kernel#raise" }.freeze
  PURE = Set["::Address#host", "::Address#port", "::Hash#[]"].freeze

  def calls(text)
    found = []
    pending = [Prism.parse(text).value]
    while (node = pending.pop)
      if node.is_a?(Prism::CallNode)
        found << Sigfactory::Parameters::Call.new(path: PATH, line: node.location.start_line, name: node.name.to_s, kind: "typed", receiver: nil, receiver_type: nil,
                                                  reached: [REACHED.fetch(node.name, "::Box##{node.name}")], arguments: [], keywords: {}, spread: nil)
      end
      pending.concat(node.compact_child_nodes)
    end
    found
  end

  def reasons(body, others = "")
    text = "def go(uri, held, key)\n#{body.join("\n")}\nend\n#{others}"
    Sigfactory::RepeatedReads.of({ PATH => text }, calls(text), PURE).values.map(&:why)
  end

  def test_a_call_between_two_reads_may_change_the_value
    assert_equal ["it reads `uri.host` again at line 4, and the call clear on line 3 may change it"], reasons(["return unless uri.host", "clear(other)", "uri.host"])
    [["return unless uri.host", "other.host = nil", "uri.host"], ["return unless uri.host", "other.port += 1", "uri.host"],
     ["return unless uri.host", "yield", "uri.host"], ["return unless uri.host", "super", "uri.host"],
     ["return unless uri.host", "uri = other", "uri.host"], ["uri.host && clear && uri.host"],
     ["return unless @uri.host", "@uri = 1", "@uri.host"], ["return unless uri.host.port", "clear", "uri.host.port"],
     ["return unless HOME.host", "clear", "HOME.host"], ["return unless uri&.host", "clear", "uri.host"],
     ["uri.host ||= 1", "clear", "uri.host"], ["held[:a] ||= 1", "clear", "held[:a]"],
     ["return unless held[:a]", "other[:a] = nil", "held[:a]"], ["return unless held['a']", "clear", 'held["a"]'],
     ["return unless held[key]", "key = 1", "held[key]"], ["return unless held[[key, 1]]", "clear", "held[[key, 1]]"],
     ["return unless uri.host", "list.each(&:clear)", "uri.host"], ["return unless uri.host", "uri.host.size(&step)", "uri.host"],
     ["(clear; uri.host) if uri.host"]].each { assert_equal 1, reasons(_1).size, _1.inspect }
  end

  def test_a_retry_runs_its_own_begin_again_and_nothing_else
    apart = ["begin", "clear", "rescue", "retry", "end", "return unless uri.host", "uri.host"]
    assert_empty reasons(apart)
    assert_equal 1, reasons(["begin", "return unless uri.host", "uri.host", "clear", "rescue", "retry", "end"]).size
    assert_equal 1, reasons(["return unless uri.host", "begin", "uri.host", "clear", "rescue", "retry", "end"]).size
    assert_equal 1, reasons(["return unless uri.host", "uri.host", "clear", "rescue", "retry"]).size
    assert_empty reasons(["begin", "clear", "rescue", "begin", "clear", "rescue", "retry", "end", "end", "return unless uri.host", "uri.host"])
  end

  # The value goes to a writer that takes nil too, and nobody takes the value
  # of the statement.
  def test_a_read_that_only_a_writer_of_a_uri_gets_has_no_type_to_be_wrong_about
    found = lambda do |line, reached = "::URI::Generic#scheme="|
      text = "def go(uri, other)\nreturn unless uri.host\nclear\n#{line}\nnil\nend\n"
      rows = calls(text).map { _1.name == "scheme=" ? _1.with(reached: [reached]) : _1 }
      Sigfactory::RepeatedReads.of({ PATH => text }, rows, PURE).size
    end
    assert_equal 0, found.call("other.scheme = uri.host")
    [["other.scheme = uri.host", "::Box#scheme="], ["kept = (other.scheme = uri.host)"], ["return(other.scheme = uri.host)"], ["other.scheme = [uri.host]"],
     ["uri.host.scheme = other"]].each { assert_equal 1, found.call(*_1), _1.inspect }
  end

  # The checker refuses `uri.path.downcase` where the path may be nil, and says
  # of the call what its receiver is and no method.
  def test_a_call_refused_on_a_value_or_nil_changes_nothing
    reasons = lambda do |line, type|
      text = "def go(uri)\nreturn unless uri.host\n#{line}\nuri.host\nend\n"
      rows = calls(text).map { _1.name.start_with?("cut") ? _1.with(reached: [], receiver_type: type) : _1 }
      Sigfactory::RepeatedReads.of({ PATH => text }, rows, PURE).size
    end
    ["(::String | nil)", "::String | nil", "nil"].each { assert_equal 0, reasons.call("uri.port.cut", _1), _1 }
    assert_equal 0, reasons.call("uri.port.cut('/', 1)", "(::String | nil)")
    [["uri.port.cut", "(::Box | nil)"], ["uri.port.cut", nil], ["uri.port.cut", "untyped"], ["uri.port.cut(uri)", "(::String | nil)"]].each { assert_equal 1, reasons.call(*_1), _1.inspect }
  end

  def test_a_body_that_runs_again_or_later_follows_the_nodes_after_it
    [["return unless uri.host", "while true", "uri.host", "clear", "end"], ["return unless uri.host", "read = -> { uri.host }", "clear", "read"],
     ["begin", "return unless uri.host", "uri.host", "clear", "rescue", "retry", "end"]].each { assert_equal 1, reasons(_1).size, _1.inspect }
    assert_empty reasons(["uri = clear", "return unless uri.host", "3.times { uri.host }"].then { |a, b, _| [a, b, "while true", "uri.host", "end"] })
  end

  # A call runs after the test in its arguments and before the block it takes.
  def test_a_call_around_one_of_the_reads_may_change_the_value
    [["clear(uri, uri.host || (return 1))", "uri.host"], ["clear((return 1 unless uri.host))", "uri.host"], ["clear { return unless uri.host }", "uri.host"],
     ["return unless uri.host", "clear { uri.host }"], ["clear(uri.host || (return 1)) { uri.host }"], ["uri = (return unless uri.host; other)", "uri.host"]].each { assert_equal 1, reasons(_1).size, _1.inspect }
    [["clear(uri.host)", "uri.host"], ["return unless uri.host", "clear(uri.host)"], ["uri.host.size", "uri.host"]].each { assert_empty reasons(_1), _1.inspect }
  end

  # The checker learns of a value where a condition asks it, and nowhere
  # else: a read before that tells the next one nothing.
  def test_only_a_read_that_a_condition_asks_tells_the_next_one
    [["puts uri.host", "clear", "uri.host"], ["name = uri.host", "clear", "uri.host"], ["uri.host", "clear", "uri.host"], ["return if [uri.host]", "clear", "uri.host"],
     ["return if clear(uri.host)", "clear", "uri.host"], ["return if \"\#{uri.host}\"", "clear", "uri.host"], ["return if list.any? { uri.host }", "clear", "uri.host"],
     ["return if key ? 1 : (uri.host; 2)", "clear", "uri.host"]].each { assert_empty reasons(_1), _1.inspect }
    [["return if (name = uri.host)", "clear", "uri.host"], ["return if uri.host.nil?", "clear", "uri.host"], ["return if uri.host == 1", "clear", "uri.host"], ["return if String === uri.host", "clear", "uri.host"],
     ["return if (key; uri.host)", "clear", "uri.host"], ["return if key && uri.host", "clear", "uri.host"], ["case uri.host", "when 1 then return", "end", "clear", "uri.host"],
     ["case", "when uri.host then 1", "else return", "end", "clear", "uri.host"], ["uri.host => 1", "clear", "uri.host"], ["return unless uri.host in 1", "clear", "uri.host"],
     ["return if (key ? uri.host : 1)", "clear", "uri.host"], ["return if !uri.host", "clear", "uri.host"], ["return if uri.host.other", "clear", "uri.host"],
     ["return unless uri.host&.size", "clear", "uri.host"]].each { assert_equal 1, reasons(_1).size, _1.inspect }
  end

  def test_a_value_written_where_there_was_none_stands_after_the_write
    assert_empty reasons(["if key", "held[key] ||= []", "held[key]", "end"])
    assert_empty reasons(["if key", "uri.host ||= 1", "uri.host", "end"])
    assert_equal 1, reasons(["if key", "held[key] ||= []", "clear", "held[key]", "end"]).size
  end

  def test_a_writer_of_rubys_library_changes_its_own_reader_alone
    reached = REACHED.merge(host: "::URI::Generic#host", path: "::URI::Generic#path", "path=": "::URI::Generic#path=", userinfo: "::URI::Generic#userinfo")
    pure = Set["::URI::Generic#host", "::URI::Generic#path"]
    why = lambda do |*body|
      text = "def go(uri)\n#{body.join("\n")}\nend\n"
      Sigfactory::RepeatedReads.of({ PATH => text }, calls(text).map { |call| call.with(reached: [reached.fetch(call.name.to_sym, "::Box##{call.name}")]) }, pure).size
    end
    assert_equal 0, why.("return unless uri.host && uri.userinfo", "uri.path = 1", "uri.host")
    assert_equal 1, why.("return unless uri.path", "uri.path = 1", "uri.path")
    assert_equal 1, why.("return unless uri.host", "uri.other = 1", "uri.host")
  end

  def test_a_raise_of_the_projects_own_may_return
    body = ["return unless uri.host", "if held", "clear", "raise 'x'", "end", "uri.host"]
    assert_empty reasons(body)
    ["def raise(*) = 1\n", "alias raise itself\n", "define_method(:raise) { 1 }\n"].each { assert_equal 1, reasons(body, _1).size, _1 }
  end

  def test_a_read_stands_where_nothing_between_changes_an_object
    [["return unless uri.host", "uri.host"], ["return unless uri.host", "uri.port", "uri.host.size", "held[:a]", "uri.host"],
     ["return unless uri.host", "uri.host", "clear"], ["clear", "return unless uri.host", "uri.host"],
     ["return unless uri.host", "clear", "uri.port"], ["return unless held[:a]", "clear", "held[:b]"],
     ["if uri.host", "clear", "else", "uri.host", "end"], ["return unless uri.host", "raise 'x' if uri.host.nil?", "uri.host"],
     ["host = uri.host", "clear", "host"], ["uri.host if uri.host"]].each { assert_empty reasons(_1), _1.inspect }
  end

  def test_a_name_that_changes_nothing_may_do_so_where_the_texts_define_it
    body = ["return unless uri.host", "uri.host.size", "uri.present?", "uri.host"]
    assert_empty reasons(body)
    assert_equal 1, reasons(body, "def present? = clear\n").size
    assert_equal 1, reasons(body, "def size = clear\n").size
  end

  # `text.size` changes no object, but where a text gives String a size.
  def test_a_name_that_a_text_gives_a_method_in_another_way_than_a_def
    body = ["return unless uri.host", "uri.host.size", "uri.host"]
    ["define_method(:size) { clear }", "alias size clear", "alias_method :size, :clear", "delegate :size, to: :host", "define_method(\"si\#{1}\") { clear }", "class_eval \"def size = clear\"", "%w[size].each { |name| define_method(name) { clear } }"].each do |other|
      assert_equal 1, reasons(body, "class Other\n#{other}\nend\n").size, other
    end
    ["attr_reader :size", "define_method(:other) { clear }", "alias other size", "prepend Other", "note(:size)"].each { |other| assert_empty reasons(body, "class Other\n#{other}\nend\n"), other }
  end

  # Ruby calls these on the object with no call written.
  def test_a_node_that_makes_ruby_ask_an_object_may_change_the_value
    { "to_s" => ["\"a\#{held}\"", ":\"a\#{held}\"", "puts(held)", "\"a\".size(held)", "$held = held"], "===" => ["case 1\nwhen held then 1\nend", "case held\nin 1 then 1\nelse 2\nend"], "hash" => ["{ held => 1 }"], "<=>" => ["(held..held)"],
      "==" => ["held != 1"], "empty?" => ["held.present?"], "const_missing" => ["Other"], "other" => ["a, b = held", "[*held]", "note = { **held }", "for a in held do end"] }.each do |name, lines|
      lines.each do |line|
        body = ["return unless uri.host", line, "uri.host"]
        assert_equal 1, reasons(body, "def #{name} = clear\n").size, line
        assert_empty reasons(body), line unless name == "other"
      end
    end
    ["\"a\#{1}\"", "a, b = 1, held", "[*[1]]", "case held\nwhen 1, String then 1\nend", "{ a: held }", "(1..2)", "puts(\"a\")", "1 != held.size"].each { |line| assert_empty reasons(["return unless uri.host", line, "uri.host"], "def to_s = clear\ndef === = clear\ndef hash = clear\n"), line }
  end

  def test_the_lines_that_carry_a_value_out_of_the_def
    text = "def go(uri)\n  return unless uri.host\n  clear\n  @host = uri.host\nend\n\ndef other = clear\n"
    assert_equal [[[PATH, 1], Set[2, 3, 4]]], Sigfactory::RepeatedReads.of({ PATH => text }, calls(text), PURE).map { [_1, _2.lines] }
  end

  # A def whose type comes and goes with the types around it settles.
  def test_a_def_withheld_a_second_time_stays_withheld
    rounds = Sigfactory::RepeatedReads::Rounds.new
    row = Sigfactory::RepeatedReads::Found.new(why: "x", lines: Set[1])
    one = { [PATH, 1] => row }
    assert_equal [one, {}, one, one, one], [one, {}, one, {}, {}].map { rounds.add(_1) }
    assert_equal one.merge([PATH, 2] => row), rounds.add({ [PATH, 2] => row })
    assert_equal one, rounds.add({})
  end
end
