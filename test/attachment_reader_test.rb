# frozen_string_literal: true

require "test_helper"

class AttachmentReaderTest < Minitest::Test
  ONE = "ActiveStorage::Attached::One"
  ROW = { "model" => "Order", "accessor" => "receipt", "definition" => ONE }.freeze

  def render(rows, proxy: true)
    facts = Shop.facts
    outside = facts.outside.dup
    if proxy
      space = outside.find { _1.library.nil? }.namespace.with(name: ONE, kind: "class", superclass: nil, includes: [], extends: [],
                                                             prepends: [], defined_methods: [], generated_methods: [])
      outside << Sigfactory::Facts::Outside.new(library: nil, namespace: space)
    end
    models = facts.models.map { _1.name == "Order" ? _1.with(accessors: _1.accessors + ["receipt"]) : _1 }
    updated = facts.with(models: models, outside: outside, expansions: (facts.expansions || {}).merge("attachment_readers" => rows))
    Sigfactory::Signatures.of(updated, Shop.declarations, Shop.outlines)
  end

  def test_only_an_observed_reader_of_the_named_model_gets_the_proxy
    before = ENV["SIGFACTORY_ATTACHMENT_READERS"]
    ENV["SIGFACTORY_ATTACHMENT_READERS"] = "1"
    output = render([ROW])
    order = output.fetch("order.rbs")
    assert_includes order, "def receipt: () -> ::ActiveStorage::Attached::One"
    assert_includes order, "def receipt=: (untyped) -> untyped"
    one = output.fetch("active_storage/attached/one.rbs")
    assert_includes one, "def blob: () -> untyped"
    [order, one].each { RBS::Parser.parse_signature(_1) }
    [[], [ROW.merge("model" => "Other")], [ROW.merge("definition" => "Other")], [ROW, ROW]].each do |rows|
      assert_includes render(rows).fetch("order.rbs"), "def receipt: () -> untyped"
    end
    assert_includes render([ROW], proxy: false).fetch("order.rbs"), "def receipt: () -> untyped"
    ENV["SIGFACTORY_ATTACHMENT_READERS"] = "0"
    assert_includes render([ROW]).fetch("order.rbs"), "def receipt: () -> untyped"
    assert_includes Sigfactory::Workspace::KEYED_SWITCHES, "SIGFACTORY_ATTACHMENT_READERS"
  ensure
    ENV["SIGFACTORY_ATTACHMENT_READERS"] = before
  end
end
