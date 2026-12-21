# frozen_string_literal: true

require "test_helper"
require "sigfactory/reflect"

class AttachmentReaderTest < Minitest::Test
  ONE = "ActiveStorage::Attached::One"
  ROW = { "model" => "Order", "accessor" => "receipt", "definition" => ONE }.freeze

  def test_memo_table_writes_and_aliases_withdraw_the_reader
    previous = ENV["SIGFACTORY_ATTACHMENT_READERS"]
    ENV["SIGFACTORY_ATTACHMENT_READERS"] = "1"
    facts = Shop.facts.with(expansions: { "attachment_readers" => [ROW] })
    Dir.mktmpdir do |dir|
      workspace = Sigfactory::Workspace.new(dir)
      read = -> { workspace.with_checked(facts, ["sample.rb"], Shop.declarations).expansions["attachment_readers"] }
      [
        "record.instance_variable_get(key)[:receipt] = 1", "record.send(:instance_variable_get, key).clear",
        "record.public_send(:instance_variable_set, key, {})",
        "@active_storage_attached[:receipt] = 1", "keep(@active_storage_attached)",
        'instance_variable_set("@active_storage_\x61ttached", {})',
        "record.instance_variable_set(key, value)", "attr_accessor :active_storage_attached"
      ].each do |text|
        Probe.write(dir, "sample.rb", text)
        assert_empty read.call, text
      end
      Probe.write(dir, "sample.rb", "def label = instance_variable_get(:@label)")
      assert_equal [ROW], read.call
      Probe.write(dir, "config/initializers/patch.rb", "alias_cache = @active_storage_attached")
      assert_empty read.call
    end
  ensure
    ENV["SIGFACTORY_ATTACHMENT_READERS"] = previous
  end

  FORWARDS = [{ "method" => "blob", "shape" => "zero" }, { "method" => "preview", "shape" => "one" },
              { "method" => "open", "shape" => "open" }].freeze

  def test_forwarding_evidence_fits_the_boot_expansion_schema
    fields = Sigfactory::Reflect::EXPANSION_FILLS.fetch("attachment_forwards")
    forms = Sigfactory::Reflect::EXPANSION_FORMS
    (FORWARDS + [{ "method" => "video?", "shape" => "zero" }]).each do |row|
      assert_equal fields, row.keys.sort
      row.each { |key, text| assert_match forms.fetch(key), text }
    end
    refute_match forms.fetch("method"), "preview: () -> String"
    refute_match forms.fetch("shape"), "unknown"
  end

  def test_only_public_unshadowed_targets_with_known_parameters
    one = Class.new do
      def method_missing(*) = nil
      private def audio? = false
    end
    attachment = Class.new do
      def method_missing(*) = nil
      def blob = nil
      def preview(transformations) = transformations
      def variant(required, extra) = extra
      private def filename = nil
    end
    blob = Class.new do
      def filename = nil
      def audio? = false
      def open(tmpdir: nil, &block) = block
      private def video? = false
    end
    assert_equal FORWARDS, Sigfactory::Reflect::Attachments.forward_shapes(one, attachment, blob)
    assert_empty Sigfactory::Reflect::Attachments.forward_shapes(Class.new(one), attachment, blob)
    one.class_eval { private def open = nil }
    refute_includes Sigfactory::Reflect::Attachments.forward_shapes(one, attachment, blob), FORWARDS.last
  end

  def render(rows, proxy: true, forwards: FORWARDS)
    facts = Shop.facts
    outside = facts.outside.dup
    if proxy
      space = outside.find { _1.library.nil? }.namespace.with(name: ONE, kind: "class", superclass: nil, includes: [], extends: [],
                                                             prepends: [], defined_methods: [], generated_methods: [])
      outside << Sigfactory::Facts::Outside.new(library: nil, namespace: space)
    end
    models = facts.models.map { _1.name == "Order" ? _1.with(accessors: _1.accessors + ["receipt"]) : _1 }
    updated = facts.with(models: models, outside: outside, expansions: (facts.expansions || {}).merge("attachment_readers" => rows, "attachment_forwards" => forwards))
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
    assert_includes one, "def preview: (untyped) -> untyped"
    assert_includes one, "def open: (?tmpdir: untyped) { (untyped) -> untyped } -> untyped"
    refute_includes render([ROW], forwards: []).fetch("active_storage/attached/one.rbs"), "def blob:"
    [order, one].each { RBS::Parser.parse_signature(_1) }
    [[], [ROW.merge("model" => "Other")], [ROW.merge("definition" => "Other")], [ROW, ROW], [ROW, ROW.merge("definition" => "Other")]].each do |rows|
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
