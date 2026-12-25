# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/doubts/nil_readers"

# Which readers of Ruby's own classes may give a nil that their signature does
# not say. The probes of test/probes/ruby-signatures hold each to Ruby.
class NilReadersTest < Minitest::Test
  ADDRESS = "::Net::HTTP#address"

  def call(name, reached, type: nil, arguments: [], spread: nil, kind: "typed")
    Sigfactory::Parameters::Call.new(path: "box.rb", line: 2, name:, kind:, receiver: nil, receiver_type: type, reached: [reached].compact, arguments: arguments.map { ["value", _1] }, keywords: {}, spread:)
  end

  def kept(*calls, parents: {}, written: Set.new)
    Sigfactory::NilReaders.of(calls, Sigfactory::Receivers.hierarchy(parents:, modules: Set.new, mixins: {}), written) - Sigfactory::NilReaders::UNSET
  end

  def test_what_an_object_was_built_with
    ["untyped", "nil", "(nil | ::String)", "::String?"].each { |type| assert_includes kept(call("new", "::Net::HTTP.new", arguments: [type])), ADDRESS, type }
    assert_includes kept(call("new", "::Net::HTTP.new", spread: "untyped")), ADDRESS
    assert_empty kept(call("new", "::Net::HTTP.new", arguments: ["::String", "::Array[untyped]"]))
    assert_empty kept(call("<<", "::StringIO#<<", arguments: ["untyped"]))
    refute_includes kept(call("new", "::StringIO.new", arguments: ["untyped"])), ADDRESS
  end

  def test_a_call_that_the_checker_refuses
    assert_includes kept(call("new", nil, type: "singleton(::Net::HTTP)", arguments: ["nil"], kind: "error")), ADDRESS
    assert_includes kept(call("new", nil, type: "singleton(::Own)", arguments: ["nil"], kind: "error"), parents: { "Own" => "Net::HTTP" }), ADDRESS
    assert_empty kept(call("new", nil, type: "singleton(::Shop)", arguments: ["nil"], kind: "error"))
  end

  def test_what_no_call_of_the_checker_says
    assert_includes kept(parents: { "Own" => "Mid", "Mid" => "StringIO" }), "::StringIO#string"
    assert_empty kept(parents: { "Own" => "Shop" })
    assert_includes kept(call("public_send", "::Kernel#public_send", type: "::Net::HTTP")), "::Net::HTTP#read_timeout"
    assert_equal Set["::Net::HTTP#read_timeout"], kept(written: Set["read_timeout"])
  end

  def test_the_writers_that_the_checkers_do_not_list
    texts = ["http.read_timeout, http.open_timeout = 1, 2\n", "for http.address in names\nend\n", "http.write_timeout &&= time\nhttp.port = 80\n"]
    assert_equal Set["read_timeout", "open_timeout", "address", "write_timeout"], Sigfactory::NilReaders.written(texts)
  end

  def test_what_a_call_gives
    readers = Set[ADDRESS]
    why = ->(*given, **more) { Sigfactory::NilReaders.why(call(*given, **more), readers) }
    assert_equal "nil until something sets it, or the nil that its object was given", why.("address", ADDRESS, type: "::Net::HTTP")
    assert_equal "what `&:name` reads of its object", why.("map", "::Array#map", type: "::Array[::Net::HTTP]")
    assert_equal "what `&:name` reads of its object", why.("then", "::Kernel#then", type: "::Net::HTTP")
    assert_nil why.("new", "::Net::HTTP.new", type: "singleton(::Net::HTTP)")
    assert_nil why.("port", "::Net::HTTP#port", type: "::Net::HTTP")
    assert_nil why.("map", "::Array#map", type: "::Array[singleton(::Net::HTTP)]")
    assert_equal "the nil it was given", why.("yaml_tag", "::Object.yaml_tag", arguments: ["untyped"])
    assert_nil why.("yaml_tag", "::Object.yaml_tag", arguments: ["::String"])
  end
end
