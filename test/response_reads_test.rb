# frozen_string_literal: true

require "test_helper"
require "sigfactory/response_reads"

class ResponseReadsTest < Minitest::Test
  Rules = Sigfactory::ResponseReads

  def reads(text, verbs: Rules::VERBS, other: nil)
    calls = Sigfactory::Trees.nodes(Prism.parse(text).value).grep(Prism::CallNode).map do |node|
      owner = other == node.name ? "::Other" : Rules::RUNNER
      loc = node.location
      { "method_name" => node.name.to_s,
        "start" => { "line" => loc.start_line, "column" => loc.start_character_column },
        "end" => { "line" => loc.end_line, "column" => loc.end_character_column },
        "receiver_type" => "self", "self_type" => "::CartTest", "kind" => "typed", "method_decls" => ["#{owner}##{node.name}"] }
    end
    yield calls if block_given?
    Rules.new(verbs, calls).reads(text).map { _1.location.start_character_column }
  end

  def test_a_guard_keeps_the_positions_of_the_original_calls
    text = "get(\n  '/日本')\nassert_equal '本', response.body\n"
    reads(text) do |calls|
      move = Rules.new([:get], calls).moves(text).fetch(0)
      assert_equal 2, move.line
      assert_equal "  '/日本')".length, move.column
      assert_equal 8, move.local.bytesize
      written = Rules.written(text, [move])
      assert Prism.parse(written).success?
      assert_equal text.lines.size, written.lines.size
      assert_equal "assert_equal '本', #{move.local}.body\n", written.lines.last
      nodes = Sigfactory::Trees.nodes(Prism.parse(written).value).grep(Prism::CallNode)
      moved = nodes.find { _1.name == :response }.location
      before = calls.find { _1["method_name"] == "response" }
      synthetic = before.merge("start" => { "line" => moved.start_line, "column" => moved.start_character_column },
                               "end" => { "line" => moved.end_line, "column" => moved.end_character_column })
      assert_equal before, move.original(synthetic)
      assert_equal calls, calls.map { move.original(_1) }
      %w[raise ===].each do |name|
        assert_nil move.original(synthetic.merge("method_name" => name))
      end
    end
  end

  def test_the_inserted_local_needs_an_unused_name_and_a_complete_request_line
    ["get('/'); response.body", "get('/') # later\nresponse.body",
     "get('/');\nresponse.body", "get(<<~PATH)\n  /\nPATH\nresponse.body",
     "get('/')\nresponse.body\n_r000002 = 1"].each do |text|
      reads(text) { |calls| assert_empty Rules.new([:get], calls).moves(text), text }
    end
  end

  def test_response_must_be_the_next_send
    Rules::VERBS.each do |verb|
      ["response.body", "body = response.body", "assert_equal 200, response.status",
       "expect(response.body).to eq(1)", 'assert_equal "日本", response.body'].each do |statement|
        text = "#{verb}('/')\n#{statement}"
        assert_equal [statement.index("response")], reads(text), text
      end
    end
  end

  def test_a_reset_or_unexamined_expression_may_change_the_session
    ["reset!; response.body", "remove!; response.body", "if ready; response.body; end",
     "assert_equal expected(), response.body", "send(:remove!); response.body",
     "later { response.body }", "assert_equal reset!, response.body",
     "assert_equal READY, response.body", 'assert_equal "#{reset!}", response.body',
     "other.response.body", "self.response.body", "assert_response :ok; response.body",
     "response().body", "response(*args).body"].each do |read|
      assert_empty reads("get('/'); #{read}"), read
    end
    ["other.get('/')", "get('/') if ready", "get('/') rescue nil", "get('/') { reset! }",
     "get('/') && reset!", "if ready; get('/'); end", "assert_nothing_raised { get('/') }"].each do |request|
      assert_empty reads("#{request}; response.body"), request
    end
  end

  def test_only_calls_the_checker_can_identify
    text = "get('/'); response.body"
    assert_empty(reads(text) { |calls| calls.first["self_type"] = "::OtherTest" })
    assert_empty(reads(text) { |calls| calls.each { _1.delete("self_type") } })
    assert_empty(reads(text) { |calls| calls.each { _1["self_type"] = "untyped" } })
    assert_empty(reads(text) { |calls| calls.first["receiver_type"] = "::OtherTest" })
    assert_empty reads(text, verbs: [])
    assert_empty reads(text, verbs: [:post])
    assert_empty reads(text, other: :get)
    assert_empty reads(text, other: :response)
    assert_empty(reads(text) { |calls| calls.concat(calls.dup) })
    assert_empty(reads(text) { |calls| calls.each { _1["kind"] = "error" } })
    assert_empty(reads(text) { |calls| calls.each { _1["end"]["column"] += 1 } })
  end
end
