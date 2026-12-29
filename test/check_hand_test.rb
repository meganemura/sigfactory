# frozen_string_literal: true

# A draft checks the body and its caller without changing the saved RBS.
require "test_helper"
require "stringio"
load File.expand_path("../bin/check-hand", __dir__) unless defined?(CheckHand)

class CheckHandTest < Minitest::Test
  def test_new_numeric_reader_and_writer_can_affect_a_symbol_in_a_generated_method
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/clock.rb", <<~RUBY)
          class RailsClock
            def apply(target, value)
              target.delay = value
            end
            def key = :delay
            def initialize = @initial = :delay
            def other = :seconds
            def discard
              @key = :delay
            end
          end
        RUBY
        File.write("sig/sigfactory/clock.rbs", <<~RBS)
          class RailsClock
            def apply: (untyped, untyped) -> void
            def key: () -> Symbol
            def other: () -> Symbol
            def discard: () -> void
            @initial: Symbol
            @key: Symbol
          end
        RBS
        FileUtils.cp_r("sig", "before")
        File.write("sig/hand/timer.rbs", "class Timer\n  attr_accessor delay: Integer\nend\n")
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new, saved: "before")
        assert_includes out.string, "At risk: RailsClock#key"
        assert_includes out.string, "passed to `delay=` at app/clock.rb:3"
        refute_includes out.string, "At risk: RailsClock#other"
        refute_includes out.string, "At risk: RailsClock#discard"
        assert_includes out.string, "At risk: RailsClock @key (Symbol)"
        refute_includes out.string, "At risk: RailsClock @initial"
        FileUtils.cp_r("sig/hand/.", "before/hand")
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new, saved: "before")
        refute_includes out.string, "At risk:"
      end
    end
  end

  def test_only_nonliteral_keywords_shared_by_every_chained_call_are_at_risk
    site = Data.define(:path, :line, :keywords)
    call = Data.define(:path, :line, :kind, :reached)
    sites = [1, 2].map { site.new("use.rb", _1, { "label" => "String", "size" => "Integer" }) }
    calls = sites.map { call.new(_1.path, _1.line, "typed", ["::Parcel#print"]) }
    source = <<~RUBY
      Parcel.new(label: first, size: width).print
      Parcel.new(label: last, size: 2).print
    RUBY
    check = ->(text, rows) { CheckHand.shared_keywords(sites, { "use.rb" => text }, rows, "Parcel", "print") }
    assert_equal ["label"], check.call(source, calls)
    assert_empty check.call(source.sub(".print", ""), calls)
    assert_empty check.call(source, calls.take(1))
    assert_empty check.call(source.sub("first", '"fixed"'), calls)
  end

  def test_constructor_keyword_stores_can_lose_their_generated_readers
    source = <<~RUBY
      class Parcel
        attr_reader :label, :items, :size
        def initialize(label:, items:, size:)
          @label = label
          @items = items.sort
          @size = size
        end
      end
    RUBY
    signature = <<~RBS
      class Parcel
        def initialize: (label: String, items: Array[String], size: Integer) -> void
        @label: String
        @items: Array[String]
        @size: Integer
        def label: () -> String
        def items: () -> Array[String]
        def size: () -> Integer
      end
    RBS
    body = Sigfactory::Trees.nodes(Sigfactory::Trees.of(source).value).grep(Prism::DefNode).first
    risks = CheckHand.constructor_stores("Parcel", source, body, %w[label items], "sigfactory/parcel.rbs", signature)
    assert_equal ["Parcel @label (String)", "Parcel#initialize parameter label (String)", "Parcel#label (String)",
                  "Parcel @items (Array[String])", "Parcel#items (Array[String])"], risks
    copied = source.sub("@label = label", "copy = label; @label = copy")
    check = lambda do |text|
      ctor = Sigfactory::Trees.nodes(Sigfactory::Trees.of(text).value).grep(Prism::DefNode).first
      CheckHand.constructor_stores("Parcel", text, ctor, ["label"], "sigfactory/parcel.rbs", signature)
    end
    assert_equal risks.take(3), check.call(copied)
    assert_empty check.call(copied.sub("@label =", 'copy = "changed"; @label ='))
    assert_empty CheckHand.constructor_stores("Parcel", source, body, [], "sigfactory/parcel.rbs", signature)
  end

  def test_constructor_interface_depends_on_the_only_public_instance_method
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, ".sigfactory"))
      path = File.join(root, Sigfactory::Workspace::RESULTS)
      row = { owner: "::Parcel", method: "initialize", parameter: "label", kept: true,
              interface: "::Sigfactory::_Needs_text" }
      File.write(path, JSON.generate(parameters: [row]))
      method = Data.define(:name, :visibility, :singleton)
      public_read = method.new("print", "public", false)
      methods = [public_read, public_read.with(singleton: true), method.new("helper", "private", false)]
      space = Data.define(:defined_methods).new(methods)
      facts = Object.new
      facts.define_singleton_method(:namespace) { |name| space if name == "Parcel" }
      key = "sigfactory/parcel.rbs"
      ctor = "def initialize: (::Sigfactory::_Needs_text label) -> void"
      before = { key => "class Parcel\n  #{ctor}\n  def print: () -> untyped\nend\n" }
      after = { key => "class Parcel\n  #{ctor}\nend\n" }
      check = lambda do |name, draft = after|
        claims = Sigfactory::HandLines.claims("sig/hand.rbs" => "class Parcel\n  def #{name}: () -> String\nend\n")
        CheckHand.constructor_risks(root, facts, claims, before, draft)
      end
      assert_empty check.call("self.print")
      assert_empty check.call("helper")
      assert_empty check.call("print", {})
      warning = check.call("print").fetch(0)
      assert_includes warning, "Parcel#initialize parameter label (::Sigfactory::_Needs_text)"
      assert_includes warning, "sig/hand.rbs:2"
      methods << public_read.with(name: "another")
      assert_empty check.call("print")
      methods.pop
      File.write(path, JSON.generate(parameters: [row.merge(kept: false)]))
      assert_empty check.call("print")
    end
  end

  def test_a_handwritten_collection_can_cost_an_inferred_reader
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/bag.rb", <<~RUBY)
          class Bag
            def items = @items
            def count = items.size
            def label = count.to_s
            def ignored = (count; "ok")
            def other(bag) = bag.count.to_s
            def pass(&block) = block.call(items)
          end
        RUBY
        File.write("sig/sigfactory/bag.rbs", <<~RBS)
          class Bag
            def items: () -> untyped
            def count: () -> Integer
            def label: () -> String
            def ignored: () -> String
            def other: (Bag) -> String
            def pass: () { (Array[String]) -> void } -> void
          end
        RBS
        FileUtils.cp_r("sig", "before")
        File.write("sig/hand/bag.rbs", "class Bag\n  def items: () -> Array[String]\nend\n")
        out = StringIO.new
        err = StringIO.new
        CheckHand.run(root, out, err, saved: "before")
        assert_includes err.string, "Only one step"
        assert_includes out.string, "At risk: Bag#count (Integer)"
        assert_includes out.string, "At risk: Bag#label (String)"
        assert_includes out.string, "depends on `count`"
        assert_equal 2, out.string.scan("At risk:").size, out.string
        assert_includes out.string, "definition at app/bag.rb:3"
        assert_includes out.string, "collection returned by `items`"
        refute_includes out.string, "app/bag.rb:7 may change"
        refute_includes out.string, "At risk: Bag#items"
      end
    end
  end

  def test_only_generated_flag_overloads_are_provisional
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/gate.rb", <<~RUBY)
          class Gate
            def check(person, active)
              accept(person, active: active)
            end
          end
        RUBY
        File.write("sig/sigfactory/gate.rbs", <<~RBS)
          module Sigfactory
            interface _Needs_email
              def email: () -> String
            end
          end
          class Gate
            def check: (untyped, bool) -> bool
          end
        RBS
        overload = <<~RBS
          class Gate
            def accept: (untyped person, active: (false | nil)) -> bool
                      | (::Sigfactory::_Needs_email person, ?active: bool) -> bool
          end
        RBS
        File.write("sig/sigfactory/accept.rbs", overload)
        FileUtils.cp_r("sig", "before")
        File.write("sig/hand/gate.rbs", "class Gate\n  def check: (String?, bool) -> bool\nend\n")
        out = StringIO.new
        err = StringIO.new
        status = CheckHand.run(root, out, err, saved: "before")
        assert_equal 3, status, out.string + err.string
        assert_includes out.string, "Review ::Gate#accept"
        assert_includes err.string, "Saved overload mismatches to review after regeneration: 1"
        File.write("sig/hand/gate.rbs", "class Gate\n  def check: (String, bool) -> bool\nend\n")
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new, saved: "before"), out.string
        refute_includes out.string, "Review ::Gate#accept"
        File.write("sig/hand/gate.rbs", "class Gate\n  def check: (String?, bool) -> bool\nend\n")
        File.write("sig/hand/accept.rbs", overload)
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new, saved: "before"), out.string
        refute_includes out.string, "Review ::Gate#accept"
      end
    end
  end

  def test_moving_a_generated_file_to_the_draft_invalidates_the_snapshot
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/extra.rb", "class Extra; def label = 'ok'; end\n")
        extra = "class Extra\n  def label: () -> String\nend\n"
        File.write("sig/sigfactory/extra.rbs", "#{Sigfactory::Signatures::MARK}\n#{extra}")
        File.write("sig/sigfactory/cart.rbs", "class Cart\nend\n")
        FileUtils.cp_r("sig", "before")
        File.write("sig/hand/extra.rbs", extra)
        File.delete("sig/sigfactory/extra.rbs")
        out = StringIO.new
        assert_equal 2, CheckHand.run(root, out, StringIO.new, saved: "before")
        assert_includes out.string, "sig/sigfactory/extra.rbs: missing since the snapshot"
        File.delete("sig/sigfactory/cart.rbs")
        out = StringIO.new
        assert_equal 2, CheckHand.run(root, out, StringIO.new, saved: "before")
        assert_equal 2, out.string.lines.size
      end
    end
  end

  def test_lost_return_evidence_beyond_the_handwritten_method
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/bag.rb", "class Bag\n  def item = label\n  def label = 'tea'\nend\n")
        File.write("sig/sigfactory/bag.rbs", "class Bag\n  def item: () -> String\n  def label: () -> String\nend\n")
        FileUtils.cp_r("sig", "before")
        File.write("sig/hand/bag.rbs", "class Bag\n  def label: () -> untyped\nend\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new, saved: "before"), out.string
        assert_includes out.string, "Draft loses Bag#label"
        assert_includes out.string, "Bag#item still has a generated signature"
      end
    end
  end

  def test_only_open_keywords_in_the_unsaved_interface_follow_the_draft
    hand = { "sig/edit.rbs" => <<~RBS }
      class Bag
        def fill: (name: String, ?count: Integer, ?kind: Symbol) -> self
      end
    RBS
    generated = <<~RBS
      # 袋
      interface ::Bag::_Unsaved
        def fill: (name: untyped, ?count: untyped, ?kind: String) -> untyped
      end
      interface ::Box::_Unsaved
        def fill: (name: untyped) -> untyped
      end
    RBS
    changed = CheckHand.unsaved_keywords(generated, CheckHand.draft_keywords(hand))
    assert_equal generated.sub("name: untyped, ?count: untyped", "name: String, ?count: Integer"), changed
  end

  def test_a_changed_generated_file_is_not_a_handwritten_draft
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p("sig/sigfactory")
        File.write("Steepfile", "")
        path = "sig/sigfactory/bag.rbs"
        File.write(path, "#{Sigfactory::Signatures::MARK}\nclass Bag\nend\n")
        FileUtils.cp_r("sig", "before")
        File.write(path, "#{Sigfactory::Signatures::MARK}\nclass Bag\n  def size: () -> Integer\nend\n")
        File.write("sig/sigfactory/manual.rbs", "class Shop\nend\n")
        out = StringIO.new
        assert_equal 2, CheckHand.run(root, out, StringIO.new, saved: "before")
        assert_match(/bag.rbs:.*replace or remove/, out.string)
        assert_match(/manual.rbs:.*refuses unmarked/, out.string)
        assert_includes out.string, "sig/hand/"
      end
    end
  end

  def test_saved_signatures_exclude_existing_diagnostics_and_keep_new_ones
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/cart.rb", "class Cart\n  def existing = 1\n  def size = 2\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def existing: () -> String\n  def size: () -> Integer\nend\n")
        FileUtils.cp_r("sig", "before")
        out = StringIO.new
        messages = StringIO.new
        assert_equal 0, CheckHand.run(root, out, messages, saved: "before"), out.string
        assert_includes messages.string, "Missing or incomplete boot facts"
        assert_empty out.string
        File.write("sig/hand/cart.rbs", "class Cart\n  def size: () -> String\nend\n")
        assert_equal 1, CheckHand.run(root, out, StringIO.new, saved: "before"), out.string
        assert_includes out.string, "app/cart.rb:3:"
        refute_includes out.string, "app/cart.rb:2:"
        File.write("sig/hand/cart.rbs", "class Cart\n  def size: () -> untyped\nend\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new, saved: "before"), out.string
        assert_includes out.string, "Draft loses Cart#size (result)"
      end
    end
  end

  def test_only_a_generated_group_gets_a_note_in_the_draft
    Dir.mktmpdir do |root|
      path = "spec/parcel_spec.rb"
      text = "RSpec.describe Parcel do |group|\n  context 'nested' do\n  end\nend\n"
      assert_equal text, CheckHand.example_text(root, path, text)
      owner = Sigfactory::Specs.name(path, 1)
      file = File.join(root, "sig/sigfactory", Sigfactory::Signatures.path_of(owner))
      FileUtils.mkdir_p(File.dirname(file))
      File.write(file, "class ::Other < ::Object\nend\n")
      assert_equal text, CheckHand.example_text(root, path, text)
      File.write(file, "class ::#{owner} < ::Object\nend\n")
      expected = text.sub("|group|", "|group| # @implements ::#{owner}")
      assert_equal expected, CheckHand.example_text(root, path, text)
    end
  end

  def test_trailing_parameters_skip_instance_variables_in_the_same_draft
    path = "sig/hand/parcel.rbs"
    source = "class Parcel\n  @name: String?\n  def self.label: (?Integer, String) -> String\nend\n"
    trailing = {}
    names = CheckHand.draft_names({ path => source }, trailing)
    assert_includes names, ["::Parcel", :ivar, :@name]
    assert_equal ["::Parcel.label"], trailing.keys
  end

  def test_stub_examples_stay_inside_unconditional_groups_without_metadata
    tree = Prism.parse(<<~RUBY)
      RSpec.describe Parcel do
        before { skip if disabled? }
        before(slow: true) { skip }
        context "a customer" do
          describe "an order" do
            it("uses a label") { label }
          end
        end
        context "skipped", skip: true do
          it("never runs") { label }
        end
        context "disabled by a hook" do
          before { skip }
          it("does not read a label") { label }
        end
        before do
          it("in a hook") { label }
        end
        if enabled?
          it("conditional") { label }
        end
      end
    RUBY
    assert tree.success?
    examples = CheckHand.stub_examples(tree.value.statements.body.first)
    assert_equal ['it("uses a label") { label }'], examples.map(&:slice)
  end

  def test_stub_inputs_keep_positional_order_and_reject_uncertain_keywords
    inputs = lambda do |source|
      call = Prism.parse(source).value.statements.body.first
      CheckHand.stub_inputs(call.arguments.arguments)
    end
    assert_equal inputs.call(%q[tag('box', 16)]), inputs.call(%q[tag("box", 0x10)])
    refute_nil inputs.call("tag({key: [16], size: 2})")
    assert_equal inputs.call("tag({key: [16], size: 2})"), inputs.call("tag({size: 2, key: [0x10]})")
    refute_equal inputs.call("tag({key: 1})"), inputs.call("tag(key: 1)")
    refute_equal inputs.call("tag({key: 1})"), inputs.call('tag({"key" => 1})')
    assert_nil inputs.call("tag({16 => 1, 0x10 => 2})")
    assert_nil inputs.call("tag({key: fetch})")
    assert_nil inputs.call("tag({**options})")
    refute_nil inputs.call("tag([])")
    refute_nil inputs.call("tag(keys: [[:box, 16]])")
    assert_equal inputs.call("tag(keys: [[:box, 16]])"), inputs.call("tag(keys: [[:box, 0x10]])")
    refute_equal inputs.call("tag([1, 2])"), inputs.call("tag([2, 1])")
    refute_equal inputs.call("tag([:box])"), inputs.call("tag(['box'])")
    assert_nil inputs.call("tag([*items])")
    assert_nil inputs.call("tag(keys: [[lookup]])")
    refute_nil inputs.call("tag(1.25)")
    assert_equal inputs.call("tag(1.25)"), inputs.call("tag(1.250)")
    refute_equal inputs.call("tag(1.25)"), inputs.call("tag(1.5)")
    refute_equal inputs.call("tag(rate: 1.25)"), inputs.call("tag(rate: 1.5)")
    refute_equal inputs.call("tag(1.0)"), inputs.call("tag(1)")
    assert_nil inputs.call("tag(1e999)")
    refute_equal inputs.call("tag(false)"), inputs.call("tag(nil)")
    refute_equal inputs.call("tag(true)"), inputs.call("tag(false)")
    refute_equal inputs.call('tag("16")'), inputs.call("tag(16)")
    refute_equal inputs.call("tag(1, 2)"), inputs.call("tag(2, 1)")
    assert_nil inputs.call("tag(key: 1, key: 2)")
    assert_nil inputs.call("tag(key:)")
    assert_nil inputs.call("tag(**options)")
    assert_nil inputs.call("tag(key: lookup)")
  end

  def test_helper_predicate_must_read_the_typed_first_argument_before_any_other_call
    source = <<~RUBY
      allow_any_instance_of(Parcel).to receive(:label).and_return(nil)
      helper.caption(parcel, user)
    RUBY
    setup, call = Prism.parse(source).value.statements.body
    row = lambda do |name, type = "untyped"|
      [{ "kind" => "typed", "method_decls" => [name], "return_type" => type }]
    end
    sites = {
      [1, 0, "allow_any_instance_of"] => row.call("::RSpec::Mocks::ExampleMethods#allow_any_instance_of"),
      [1, 33, "receive"] => row.call("::RSpec::Mocks::ExampleMethods#receive"),
      [2, 0, "helper"] => row.call("::RSpec::Rails::HelperExampleGroup#helper"),
      [2, 0, "caption"] => row.call("::ParcelHelper#caption"),
      [2, 15, "parcel"] => row.call("::Sigfactory::Specs::GroupabcL1#parcel", "::Parcel"),
      [2, 23, "user"] => row.call("::Sigfactory::Specs::GroupabcL1#user", "::User")
    }
    hand = { "sig/parcel.rbs" => "class Parcel\n  def label: (User) -> String\nend\n" }
    claims = CheckHand.stub_claims(Sigfactory::HandLines.claims(hand), {})
    review = lambda do |body, rows = sites|
      lookup = lambda do |owner, method|
        next unless owner == "::ParcelHelper" && method == "caption"
        Prism.parse("def caption(item, viewer)\n#{body}\nend").value.statements.body.first
      end
      CheckHand.helper_stub_review("spec/parcel_spec.rb", setup, call, claims, rows, lookup)
    end
    direct = "item.label(viewer) ? 1 : 0"
    assert_match(/Review ::Parcel#label/, review.call(direct))
    assert_nil review.call("viewer.label(item) ? 1 : 0")
    assert_nil review.call("item.label(fetch) ? 1 : 0")
    assert_nil review.call("reset; #{direct}")
    assert_nil review.call("item.label(viewer) if viewer")
    assert_nil review.call(direct, sites.except([2, 23, "user"]))
    assert_nil review.call(direct, sites.except([2, 0, "helper"]))
    assert_nil review.call(direct, sites.merge([2, 15, "parcel"] => row.call("::Sigfactory::Specs::GroupabcL1#parcel", "::Other")))
  end

  def test_memoized_stub_owner_needs_one_typed_group_declaration
    target = Prism.parse("buyer").value.statements.body.first
    row = { "kind" => "typed", "method_decls" => ["::Sigfactory::Specs::GroupabcL1#buyer"], "return_type" => "::Customer" }
    owner = ->(*rows) { CheckHand.memoized_stub_owner(target, { [1, 0, "buyer"] => rows }) }
    assert_equal "Customer", owner.call(row)
    assert_nil owner.call(row, row)
    assert_nil owner.call(row.merge("return_type" => "untyped"))
    assert_nil owner.call(row.merge("return_type" => "(::Customer | nil)"))
    assert_nil owner.call(row.merge("method_decls" => ["::Other#buyer"]))
    assert_nil owner.call(row.merge("kind" => "untyped"))
  end

  def test_any_instance_requires_the_constructed_class_and_rspec_declaration
    hand = { "sig/parcel.rbs" => "class Parcel\n  def label: () -> String\nend\n" }
    claims = CheckHand.stub_claims(Sigfactory::HandLines.claims(hand), {})
    row = ->(name) { [{ "kind" => "typed", "method_decls" => [name] }] }
    sites = {
      [2, 0, "allow_any_instance_of"] => row.call("::RSpec::Mocks::ExampleMethods#allow_any_instance_of"),
      [2, 33, "receive"] => row.call("::RSpec::Mocks::ExampleMethods#receive"),
      [3, 0, "label"] => row.call("::Parcel#label")
    }
    review = lambda do |owner|
      source = "item = Parcel.new\nallow_any_instance_of(#{owner}).to receive(:label).and_return(nil)\nitem.label"
      local, setup, read = Prism.parse(source).value.statements.body
      CheckHand.stub_review("spec/parcel_spec.rb", setup, read, claims, sites, local, [])
    end
    assert_match(/Review ::Parcel#label/, review.call("Parcel"))
    assert_nil review.call("Vendor")
    sites.delete([2, 0, "allow_any_instance_of"])
    assert_nil review.call("Parcel")
  end

  def test_grouped_replacements_require_unique_literal_names_and_confirmed_declarations
    hand = { "sig/parcel.rbs" => "class Parcel\n  def self.label: () -> String\nend\n" }
    claims = { ["::Parcel.label", "result", nil] => Sigfactory::HandLines.claims(hand).first }
    row = ->(name) { [{ "kind" => "typed", "method_decls" => [name] }] }
    sites = {
      [1, 0, "allow"] => row.call("::RSpec::Mocks::ExampleMethods#allow"),
      [1, 17, "receive_messages"] => row.call("::RSpec::Mocks::ExampleMethods#receive_messages"),
      [2, 0, "label"] => row.call("::Parcel.label")
    }
    review = lambda do |pairs|
      source = "allow(Parcel).to receive_messages(#{pairs})\nParcel.label"
      setup, read = Prism.parse(source).value.statements.body
      CheckHand.stub_review("spec/parcel_spec.rb", setup, read, claims, sites, nil, [])
    end
    assert_match(/returns nil/, review.call('{ "label" => nil, :other => true }'))
    assert_nil review.call('"label" => nil, label: "paid"')
    assert_nil review.call("label: nil, other: compute")
    assert_nil review.call("label: nil, **rest")
    assert_nil review.call("other: nil")
    sites.delete([1, 17, "receive_messages"])
    assert_nil review.call("label: nil")
  end

  def test_an_unresolved_later_send_does_not_hide_a_confirmed_stub_result
    hand = { "sig/parcel.rbs" => "class Parcel\n  def self.label: () -> String\nend\n" }
    claims = { ["::Parcel.label", "result", nil] => Sigfactory::HandLines.claims(hand).first }
    row = ->(name) { [{ "kind" => "typed", "method_decls" => [name] }] }
    sites = {
      [1, 0, "allow"] => row.call("::RSpec::Mocks::ExampleMethods#allow"),
      [1, 17, "receive"] => row.call("::RSpec::Mocks::ExampleMethods#receive"),
      [2, 0, "label"] => row.call("::Parcel.label"),
      [4, 0, "label"] => row.call("::Parcel.label")
    }
    review = lambda do |results|
      source = "allow(Parcel).to receive(:label).and_return(#{results})\nParcel.label\nParcel.label\nParcel.label"
      setup, read, *following = Prism.parse(source).value.statements.body
      CheckHand.stub_review("spec/parcel_spec.rb", setup, read, claims, sites, nil, following)
    end
    assert_match(/returns nil before the call on line 2/, review.call('nil, "ok", "ok"'))
    assert_nil review.call('"ok", nil, "ok"')
    assert_nil review.call('"ok", "ok", nil')
  end

  def test_the_factory_result_and_the_stub_read_must_agree
    create, read = Prism.parse("create(:account)\nshopper.badge").value.statements.body
    factory = { "kind" => "typed", "method_decls" => ["::FactoryBot::Syntax::Methods#create"], "return_type" => "::Customer" }
    receiver = { "receiver_type" => "::Customer" }
    sites = { [1, 0, "create"] => [factory], [2, 0, "badge"] => [receiver] }
    assert_equal "Customer", CheckHand.stub_factory_owner(create, read, sites)
    assert_nil CheckHand.stub_factory_owner(create, read, {})
    assert_nil CheckHand.stub_factory_owner(Prism.parse("create(name)").value.statements.body.first, read, sites)
    receiver["receiver_type"] = "::Other"
    assert_nil CheckHand.stub_factory_owner(create, read, sites)
    receiver["receiver_type"] = "::Customer"
    factory["return_type"] = "untyped"
    assert_nil CheckHand.stub_factory_owner(create, read, sites)
    factory["return_type"] = "::Customer"
    factory["method_decls"] = ["::Other#create"]
    assert_nil CheckHand.stub_factory_owner(create, read, sites)
  end

  def test_a_stub_group_can_have_a_literal_type_but_no_skip_metadata
    eligible = lambda do |args|
      group = Prism.parse("RSpec.describe(#{args}) do; end").value.statements.body.first
      CheckHand.stub_group?(group)
    end
    assert eligible.call("Parcel")
    assert eligible.call("Parcel, type: :model")
    refute eligible.call("skip: true")
    refute eligible.call("*args, type: :model")
    refute eligible.call("{ skip: true }, type: :model")
    refute eligible.call("Parcel, skip: true")
    refute eligible.call("Parcel, type: :model, skip: true")
    refute eligible.call("Parcel, type: chosen")
    refute eligible.call("Parcel, **options")
  end

  def test_true_false_and_nil_match_their_own_classes
    literals = { "true" => "TrueClass", "false" => "FalseClass", "nil" => "NilClass" }
    literals.each do |source, matching|
      value = Prism.parse(source).value.statements.body.first
      literals.each_value do |draft|
        type = RBS::Parser.parse_type("::#{draft}")
        assert_equal draft != matching, CheckHand.excludes_stub?(type, CheckHand.stub_value(value), value), "#{source} against #{draft}"
      end
    end
  end

  def test_stub_records_keep_key_identity_and_tuples_keep_order
    conflicts = lambda do |source, draft|
      value = Prism.parse(source).value.statements.body.first
      CheckHand.excludes_stub?(RBS::Parser.parse_type(draft), CheckHand.stub_value(value), value)
    end
    assert conflicts.call('{"name" => "Aki"}', "{ name: String }")
    assert conflicts.call('{name: "Aki"}', '{ "name" => String }')
    refute conflicts.call('{name: "Aki", extra: 3}', "{ name: String, ?size: Integer }")
    refute conflicts.call('{1 => nil, 0x1 => "paid"}', '{ 1 => String }')
    assert conflicts.call('[1, "paid"]', "[String, Integer]")
    refute conflicts.call('[1, "paid"]', "[Integer, String]")
    refute conflicts.call('[1]', "[Integer, String] | Array[Integer]")
  end

  def test_nested_stub_results_require_fixed_keys_and_values
    parse = ->(source) { Prism.parse(source).value.statements.body.first }
    node = parse.call('{labels: [["paid"], [nil]]}')
    kind = CheckHand.stub_value(node)
    assert_equal "Hash", kind
    assert CheckHand.excludes_stub?(RBS::Parser.parse_type("{ labels: Array[Array[String]] }"), kind, node)
    refute CheckHand.excludes_stub?(RBS::Parser.parse_type("Hash[Symbol, Array[Array[String?]]]"), kind, node)
    refute CheckHand.stub_value(parse.call('[{labels: [lookup]}]'))
    refute CheckHand.stub_value(parse.call('[{labels: [*more]}]'))
    refute CheckHand.stub_value(parse.call('[{labels: {**more}}]'))
    refute CheckHand.stub_value(parse.call('[{[1] => nil}]'))
  end

  def test_unbraced_stub_hashes_need_explicit_literal_entries
    parse = ->(args) { Prism.parse("and_return(#{args})").value.statements.body.first.arguments.arguments.first }
    node = parse.call("state: nil")
    kind = CheckHand.stub_value(node)
    assert_equal "Hash", kind
    assert CheckHand.excludes_stub?(RBS::Parser.parse_type("{ state: String }"), kind, node)
    refute CheckHand.excludes_stub?(RBS::Parser.parse_type("{ state: String? }"), kind, node)
    refute CheckHand.stub_value(parse.call("state:"))
    refute CheckHand.stub_value(parse.call("state: nil, **options"))
    refute CheckHand.stub_value(parse.call("state: lookup"))
  end

  def test_only_surviving_literal_hash_entries_can_contradict_a_stub
    conflicts = lambda do |source, draft|
      value = Prism.parse(source).value.statements.body.first
      CheckHand.excludes_stub?(RBS::Parser.parse_type(draft), CheckHand.stub_value(value), value)
    end
    refute conflicts.call('{0x10 => nil, 16 => "paid"}', "Hash[Integer, String]")
    assert conflicts.call('{16 => "paid", 0x10 => nil}', "Hash[Integer, String]")
    assert conflicts.call('{state: nil, "state" => "paid"}', "Hash[Symbol | String, String]")
    refute conflicts.call('{}', "Hash[Symbol, Integer]")
    refute conflicts.call('{state: nil}', "Hash[String, Integer] | Hash[Symbol, Integer?]")
    refute CheckHand.stub_value(Prism.parse("{state: nil, **more}").value.statements.body.first)
  end

  def test_stub_array_elements_must_conflict_with_every_alternative
    value = Prism.parse('[1, nil]').value.statements.body.first
    conflicts = lambda do |draft|
      CheckHand.excludes_stub?(RBS::Parser.parse_type(draft), CheckHand.stub_value(value), value)
    end
    assert conflicts.call("Array[Integer]")
    assert conflicts.call("Array[Integer] | Array[nil]")
    refute conflicts.call("::Array[Integer?]")
    refute conflicts.call("Array[String] | Array[Integer | nil]")
    refute conflicts.call("Array[untyped]")
    refute conflicts.call("Array[Object]")
    refute CheckHand.stub_value(Prism.parse("[*items]").value.statements.body.first)
  end

  def test_one_proven_conflict_rules_out_an_intersection
    conflicts = lambda do |source, draft|
      node = Prism.parse(source).value.statements.body.first
      CheckHand.excludes_stub?(RBS::Parser.parse_type(draft), CheckHand.stub_value(node), node)
    end
    assert conflicts.call("nil", "String & _ToS")
    assert conflicts.call("42", "_ToS & String")
    refute conflicts.call("'paid'", "String & _ToS")
    refute conflicts.call("nil", "(String & _ToS)?")
    refute conflicts.call("42", "(String & _ToS) | Integer")
    refute conflicts.call("nil", "_ToS & _ToStr")
  end

  def test_numeric_replacements_accept_integer_and_float_literals
    conflicts = lambda do |source, draft|
      value = Prism.parse(source).value.statements.body.first
      CheckHand.excludes_stub?(RBS::Parser.parse_type(draft), CheckHand.stub_value(value), value)
    end
    assert conflicts.call("nil", "::Numeric")
    assert conflicts.call('"12"', "Numeric")
    refute conflicts.call("nil", "Numeric?")
    refute conflicts.call("-12", "Numeric")
    refute conflicts.call("1.25", "::Numeric")
    refute conflicts.call("nil", "Invoice::Numeric")
    refute conflicts.call('"12"', "Numeric | String")
  end

  def test_equivalent_literals_and_open_alternatives_allow_a_replacement
    [["0x10", "16"], ["'paid'", '"paid"'], [":paid", ":paid | :open"],
     ["false", "false?"], ["nil", "true?"], ["12", "untyped | 1"]].each do |source, draft|
      value = Prism.parse(source).value.statements.body.first
      refute CheckHand.excludes_stub?(RBS::Parser.parse_type(draft), CheckHand.stub_value(value), value), draft
    end
  end

  def test_mocha_draft_sources_require_test_checks_and_a_draft
    Dir.mktmpdir do |root|
      path = "test/parcel_test.rb"
      source = "Parcel.stubs(:label).returns(nil)\nParcel.label\n"
      FileUtils.mkdir_p(File.join(root, "test"))
      File.write(File.join(root, path), source)
      claims = Sigfactory::HandLines.claims("sig/parcel.rbs" => "class Parcel\n  def self.label: () -> String\nend\n")
      results = CheckHand.stub_claims(claims, {})
      assert_equal({ path => source }, CheckHand.draft_sources(root, root, nil, [path], true, results).first)
      assert_empty CheckHand.draft_sources(root, root, nil, [path], false, results).first
      assert_empty CheckHand.draft_sources(root, root, nil, [path], true, {}).first
    end
  end

  def test_a_mocha_instance_variable_requires_the_same_receiver_and_typed_read
    source = <<~RUBY
      class ParcelTest < ActiveSupport::TestCase
        test "delivery" do
          @item.stubs(:label).returns(nil)
          @item.label
        end
      end
    RUBY
    rows = [
      [2, 2, "test", "::ActiveSupport::TestCase.test"],
      [3, 4, "stubs", "::Mocha::ObjectMethods#stubs"],
      [4, 4, "label", "::Parcel#label"]
    ].map do |line, column, method, declaration|
      { "start" => { "line" => line, "column" => column }, "kind" => "typed",
        "method_name" => method, "method_decls" => [declaration] }
    end
    rows[1]["receiver_type"] = "::Parcel"
    hand = { "sig/parcel.rbs" => "class Parcel\n  def label: () -> String\nend\n" }
    claims = CheckHand.stub_claims(Sigfactory::HandLines.claims(hand), {})
    check = ->(text, sites) { CheckHand.stub_reviews("test/parcel_test.rb", text, sites, claims) }
    assert_equal 1, check.call(source, rows).size
    assert_empty check.call(source.sub("@item.label", "@other.label"), rows)
    assert_empty check.call(source, rows.map { _1.except("receiver_type") })
    assert_empty check.call(source, rows.take(2))
  end

  def test_a_mocha_replacement_read_by_the_first_statement_of_an_app_method
    source = <<~RUBY
      class ParcelTest < ActiveSupport::TestCase
        test "delivery" do
          item = reader
          item.stubs(:label).returns(nil)
          error = assert_raises(ArgumentError) { item.deliver }
        end
      end
    RUBY
    site = lambda do |line, column, method, declaration|
      { "start" => { "line" => line, "column" => column }, "kind" => "typed",
        "method_name" => method, "method_decls" => [declaration] }
    end
    calls = [
      site.call(2, 2, "test", "::ActiveSupport::TestCase.test"),
      site.call(4, 4, "stubs", "::Mocha::ObjectMethods#stubs").merge("receiver_type" => "::Parcel"),
      site.call(5, 12, "assert_raises", "::ActiveSupport::Testing::Assertions#assert_raises"),
      site.call(5, 43, "deliver", "::Parcel#deliver")
    ]
    hand = { "sig/parcel.rbs" => "class Parcel\n  def label: () -> String\nend\n" }
    claims = { ["::Parcel#label", "result", nil] => Sigfactory::HandLines.claims(hand).first }
    Dir.mktmpdir do |root|
      path = "app/parcel.rb"
      FileUtils.mkdir_p(File.join(root, "app"))
      row = Struct.new(:path, :line).new(path, 2)
      definitions = { ["::Parcel", "deliver", false] => [row] }
      inner = site.call(3, 11, "label", "::Parcel#label")
      project = Struct.new(:root).new(root)
      project.define_singleton_method(:call_files) { |_| [{ "calls" => [inner] }] }
      review = lambda do |body, text = source, prefix: "code = "|
        inner["start"]["column"] = 4 + (prefix + body).index(/(?:\w+\.)?label/)
        File.write(File.join(root, path), "class Parcel\n  def deliver\n    #{prefix}#{body}\n  end\nend\n")
        CheckHand.stub_reviews("test/parcel_test.rb", text, calls, claims) do |owner, method, name|
          CheckHand.first_stub_read?(project, definitions, owner, method, name)
        end
      end
      assert_equal 1, review.call("label").size
      assert_equal 1, review.call("self.label").size
      assert_equal 1, review.call("label", prefix: "return ").size
      assert_equal 1, review.call("label then 1 end", prefix: "if ").size
      assert_equal 1, review.call("label then 1 end", prefix: "unless ").size
      assert_empty review.call("ready? && label then 1 end", prefix: "if ")
      assert_empty review.call("ready? then label end", prefix: "unless ")
      assert_empty review.call("self.label if ready?", prefix: "return ")
      assert_empty review.call("other.label", prefix: "return ")
      assert_empty review.call("label, other", prefix: "return ")
      assert_empty review.call("label if ready?")
      assert_empty review.call("other.label")
      assert_empty review.call("label", source.sub("item.deliver", "elsewhere.deliver"))
      assert_empty review.call("label", source.sub("assert_raises", "custom_assert"))
      inner["method_decls"] = ["::Other#label"]
      assert_empty review.call("label")
      inner["method_decls"] = ["::Parcel#label"]
      definitions.values.first << row
      assert_empty review.call("label")
    end
  end

  def test_a_mocha_replacement_can_conflict_with_two_separate_drafts
    source = <<~RUBY
      class ParcelTest < ActiveSupport::TestCase
        test "render" do
          Parcel.stubs(:label).returns(nil)
          Parcel.render(Parcel.label)
        end
      end
    RUBY
    calls = [
      [2, 2, "test", "::ActiveSupport::TestCase.test"],
      [3, 4, "stubs", "::Mocha::ObjectMethods#stubs"],
      [4, 4, "render", "::Parcel.render"],
      [4, 18, "label", "::Parcel.label"]
    ].map do |line, column, name, declaration|
      { "start" => { "line" => line, "column" => column }, "method_name" => name,
        "kind" => "typed", "method_decls" => [declaration] }
    end
    review = lambda do |result, parameter, rows = calls|
      hand = { "sig/parcel.rbs" => "class Parcel\n  def self.label: () -> #{result}\n  def self.render: (#{parameter}) -> String\nend\n" }
      claims = Sigfactory::HandLines.claims(hand).to_h { |c| [["::Parcel.#{c.name}", c.kind, c.number], c] }
      CheckHand.stub_reviews("test/parcel_test.rb", source, rows, claims)
    end
    saved = source.sub("Parcel.render(Parcel.label)", "text = Parcel.label\n    Parcel.render(text)")
    shifted = calls.take(2) + [calls[3].merge("start" => { "line" => 4, "column" => 11 }),
                               calls[2].merge("start" => { "line" => 5, "column" => 4 })]
    hand = { "sig/parcel.rbs" => "class Parcel\n  def self.render: (String) -> String\nend\n" }
    targets = { ["::Parcel.render", "argument", 0] => Sigfactory::HandLines.claims(hand).find { _1.kind == "argument" } }
    check = ->(text, rows) { CheckHand.stub_reviews("test/parcel_test.rb", text, rows, targets) }
    assert_match(/:5: Review ::Parcel.render.*nil/, check.call(saved, shifted).fetch(0))
    asserted = lambda do |prefix|
      rows = shifted.take(3) + [calls[2].merge("start" => { "line" => 5, "column" => 4 + prefix.size })]
      check.call(saved.sub("Parcel.render(text)", "#{prefix}Parcel.render(text)"), rows)
    end
    assert_match(/:5: Review ::Parcel.render.*nil/, asserted.call('assert_equal "", ').fetch(0))
    assert_match(/:5: Review ::Parcel.render.*nil/, asserted.call("assert_empty ").fetch(0))
    assert_empty asserted.call("assert_equal reset, ")
    assert_empty asserted.call("assert_nil nil, ")
    assert_empty check.call(saved, shifted.take(3))
    assert_empty check.call(saved.sub("render(text)", "render(other)"), shifted)
    assert_empty check.call(saved.sub("render(text)", "render(text.to_s)"), shifted)
    overwritten = source.sub("render(Parcel.label)", 'render(value: Parcel.label, **{value: "paid"})')
    rows = calls.take(3) + [calls.last.merge("start" => { "line" => 4, "column" => 25 })]
    hand = { "sig/parcel.rbs" => "class Parcel\n  def self.label: () -> String\n  def self.render: (value: String) -> String\nend\n" }
    claims = CheckHand.stub_claims(Sigfactory::HandLines.claims(hand), {})
    notes = CheckHand.stub_reviews("test/parcel_test.rb", overwritten, rows, claims)
    assert_equal 1, notes.size
    assert_match(/:3: Review ::Parcel.label.*nil/, notes.first)
    assert_empty CheckHand.stub_reviews("test/parcel_test.rb", overwritten, rows.take(3), claims)
    assert_equal 2, review.call("String", "String").size
    assert_match(/:4: Review ::Parcel.render.*nil/, review.call("String?", "String").fetch(0))
    assert_match(/:3: Review ::Parcel.label.*nil/, review.call("String", "String?").fetch(0))
    assert_empty review.call("String?", "String?")
    assert_empty review.call("String", "String", calls.take(3))
    assert_empty review.call("String?", "String", calls.reject { _1["method_name"] == "render" })
  end

  def test_a_mocha_expectation_alone_selects_the_test_file
    Dir.mktmpdir do |root|
      path = "test/parcel_test.rb"
      FileUtils.mkdir_p(File.join(root, "test"))
      source = "Parcel.expects(:label).once.returns(nil)\nParcel.label\n"
      File.write(File.join(root, path), source)
      claims = Sigfactory::HandLines.claims("sig/parcel.rbs" => "class Parcel\n  def self.label: () -> String\nend\n")
      results = CheckHand.stub_claims(claims, {})
      assert_equal({ path => source }, CheckHand.draft_sources(root, root, nil, [path], true, results).first)
      assert_empty CheckHand.draft_sources(root, root, nil, [path], false, results).first
      inline = "Parcel.stubs(label: nil)\nParcel.label\n"
      File.write(File.join(root, path), inline)
      assert_equal({ path => inline }, CheckHand.draft_sources(root, root, nil, [path], true, results).first)
    end
  end

  def test_raising_assertions_only_follow_static_exception_arguments
    read = lambda do |source|
      required = []
      call = Prism.parse(source).value.statements.body.first
      value = CheckHand.mocha_read(call, required)
      [value&.slice, required.first&.last]
    end
    assert_equal ["item.deliver", "::ActiveSupport::Testing::Assertions#assert_raise"],
      read.call("assert_raise(ArgumentError) { item.deliver }")
    assert_equal ["item.deliver", "::ActiveSupport::Testing::Assertions#assert_raises"],
      read.call("assert_raises { item.deliver }")
    assert_equal "item.deliver", read.call("assert_raises(ArgumentError, ::TypeError) { item.deliver }").first
    assert_nil read.call("assert_raise(lookup) { item.deliver }").first
    assert_nil read.call("assert_raises(*errors) { item.deliver }").first
    assert_nil read.call("assert_raise { reset; item.deliver }").first
  end

  def test_mocha_any_instance_needs_the_same_constructor_and_a_direct_read
    source = <<~RUBY
      class ParcelTest < ActiveSupport::TestCase
        test "missing label" do
          item = Parcel.new
          Parcel.any_instance.stubs(:label).returns(nil)
          item.label
        end
      end
    RUBY
    calls = [
      [2, 2, "test", "::ActiveSupport::TestCase.test"],
      [3, 11, "new", "::BasicObject.new"],
      [4, 4, "any_instance", "::Mocha::ClassMethods#any_instance"],
      [4, 4, "stubs", "::Mocha::ObjectMethods#stubs"],
      [5, 4, "label", "::Parcel#label"]
    ].map do |line, column, name, declaration|
      { "start" => { "line" => line, "column" => column }, "method_name" => name,
        "kind" => "typed", "method_decls" => [declaration] }
    end
    hand = { "sig/parcel.rbs" => "class Parcel\n  def label: () -> String\nend\n" }
    claims = { ["::Parcel#label", "result", nil] => Sigfactory::HandLines.claims(hand).first }
    review = lambda do |text, rows = calls|
      CheckHand.stub_reviews("test/parcel_test.rb", text, rows, claims)
    end
    assert_match(/:4: Review ::Parcel#label.*nil/, review.call(source).first)
    assert_empty review.call(source.sub("Parcel.new", "Other.new"))
    assert_empty review.call(source.sub("item.label", "other.label"))
    assert_empty review.call(source.sub("Parcel.any_instance", "Other.any_instance"))
    assert_empty review.call(source.sub("returns(nil)", 'returns("paid")'))
    assert_empty review.call(source, calls.reject { _1["method_name"] == "any_instance" })
    assert_empty review.call(source, calls.map { _1 == calls[1] ? _1.merge("method_decls" => ["::Parcel.new"]) : _1 })
  end

  def test_a_mocha_stub_needs_both_declarations_and_an_immediate_read
    source = <<~RUBY
      class ParcelTest < ActiveSupport::TestCase
        test "missing label" do
          Parcel.stubs(:label).returns(nil)
          Parcel.label
        end
      end
    RUBY
    calls = [
      [2, 2, "test", "::ActiveSupport::TestCase.test"],
      [3, 4, "stubs", "::Mocha::ObjectMethods#stubs"],
      [4, 4, "label", "::Parcel.label"]
    ].map do |line, column, name, declaration|
      { "start" => { "line" => line, "column" => column }, "method_name" => name,
        "kind" => "typed", "method_decls" => [declaration] }
    end
    review = lambda do |text, rows, type = "String", &forward|
      hand = { "sig/parcel.rbs" => "class Parcel\n  def self.label: () -> #{type}\nend\n" }
      claims = { ["::Parcel.label", "result", nil] => Sigfactory::HandLines.claims(hand).first }
      CheckHand.stub_reviews("test/parcel_test.rb", text, rows, claims, &forward)
    end
    method = source.sub('test "missing label" do', "def test_missing_label")
    sends = calls.drop(1)
    assert_equal 1, review.call(method, sends).size
    assert_empty review.call(method, sends.drop(1))
    assert_empty review.call(method, sends.take(1))
    assert_empty review.call(method.sub("test_missing_label", "helper"), sends)
    assert_empty review.call(method.sub("def test_", "def self.test_"), sends)
    assert_empty review.call(method.sub("def test_", "private; def test_"), sends)
    assert_empty review.call(method.sub("ActiveSupport::TestCase", "Object"), sends)
    assert_empty review.call(method.sub("test_missing_label", "test_missing_label(arg)"), sends)
    repeated = source.sub("Parcel.stubs", "Parcel.stubs(:label).returns('paid')\n    Parcel.stubs")
    twice = calls.take(2) + calls.drop(1).map { |row| row.merge("start" => row["start"].merge("line" => row["start"]["line"] + 1)) }
    assert_match(/:4: Review ::Parcel.label.*nil/, review.call(repeated, twice).fetch(0))
    override = repeated.sub("returns(nil)", 'with("box").returns(nil)').sub("Parcel.label", 'Parcel.label("box")')
    assert_match(/:4: Review ::Parcel.label.*nil/, review.call(override, twice).first)
    assert_empty review.call(override.sub('with("box")', 'with("other")'), twice)
    assert_empty review.call(override.sub('with("box")', 'with("box".upcase)'), twice)
    assert_empty review.call(override.sub('with("box")', 'with { false }'), twice)
    assert_empty review.call(override.sub('with("box")', 'with(:box)'), twice)
    assert_empty review.call(repeated.sub("'paid'", "nil").sub("returns(nil)\n    Parcel.label", "returns('paid')\n    Parcel.label"), twice)
    assert_empty review.call(repeated.sub("'paid'", "fetch"), twice)
    assert_empty review.call(repeated, twice.values_at(0, 2, 3))
    assert_empty review.call(repeated, twice.values_at(0, 1, 3))
    asserted = lambda do |prefix, suffix = ""|
      rows = calls.take(2) + [calls.last.merge("start" => { "line" => 4, "column" => 4 + prefix.size })]
      review.call(source.sub("Parcel.label", "#{prefix}Parcel.label#{suffix}"), rows)
    end
    assert_equal 1, asserted.call("assert_nil ").size
    assert_equal 1, asserted.call("assert_empty ").size
    assert_equal 1, asserted.call("refute_empty ", ', "missing"').size
    assert_empty asserted.call('assert_empty "", ')
    assert_empty asserted.call("other.assert_empty ")
    assert_equal 1, asserted.call("assert_same nil, ").size
    assert_equal 1, asserted.call("refute_same ", ', false, "unexpected"').size
    assert_empty asserted.call("assert_same reset_stub, ")
    assert_empty asserted.call("assert_same nil, nil, ")
    assert_equal 1, asserted.call("assert_equal nil, ").size
    assert_equal 1, asserted.call("assert_nil ", ', "missing"').size
    assert_equal 1, asserted.call("assert_equal nil, ", ', "missing"').size
    assert_equal 1, asserted.call("assert_equal ", ", nil").size
    assert_equal 1, asserted.call("refute_equal ", ', "paid", "unexpected"').size
    assert_empty asserted.call("assert_equal reset_stub, ", ', "changed"')
    assert_empty asserted.call("assert_nil nil, ")
    assert_empty asserted.call("assert_equal reset_stub, ")
    assert_empty asserted.call("other.assert_nil ")
    wrapper = source.sub("Parcel.label", "Parcel.summary")
    rows = calls.take(2) + [calls.last.merge("method_name" => "summary", "method_decls" => ["::Parcel.summary"])]
    first = lambda { |owner, method, name, singleton| [owner, method, name, singleton] == ["::Parcel", :summary, "label", true] }
    assert_equal 1, review.call(wrapper, rows, &first).size
    assert_empty review.call(wrapper, rows) { false }
    assert_empty review.call(wrapper, calls, &first)
    assert_empty review.call(wrapper.sub("returns(nil)", 'returns("paid", nil)'), rows, &first)
    sequence = source.sub("returns(nil)", 'returns("paid", nil)')
    twice = sequence.sub("Parcel.label", "Parcel.label\n    Parcel.label")
    repeated = calls + [calls.last.merge("start" => { "line" => 5, "column" => 4 })]
    assert_match(/returns nil before the call on line 5/, review.call(twice, repeated).fetch(0))
    assert_empty review.call(twice, repeated, "String?")
    assert_empty review.call(sequence, calls)
    assert_empty review.call(twice, calls)
    assert_empty review.call(twice.sub("returns(\"paid\"", "returns(fetch"), repeated)
    assert_empty review.call(twice.sub("Parcel.label", "Parcel.label.to_s"), repeated)
    saved = source.sub("Parcel.stubs", "value = nil\n    Parcel.stubs").sub("returns(nil)", "returns(value)")
    shifted = calls.map.with_index { |row, i| i.zero? ? row : row.merge("start" => row["start"].merge("line" => i + 3)) }
    assert_match(/parcel_test\.rb:4: Review ::Parcel.label.*nil/, review.call(saved, shifted).fetch(0))
    assert_empty review.call(saved, shifted, "String?")
    assert_empty review.call(saved.sub("value = nil", 'value = "paid"'), shifted)
    assert_empty review.call(saved.sub("returns(value)", "returns(other)"), shifted)
    assert_empty review.call(saved.sub("value = nil", "value = fetch"), shifted)
    list = saved.sub("value = nil", "value = [{ label: nil }]")
    assert_equal 1, review.call(list, shifted, "Array[{ label: String }]").size
    assert_empty review.call(list, shifted, "Array[{ label: String? }]")
    assert_empty review.call(list.sub("label: nil", "label: fetch"), shifted)
    assert_empty review.call(list.sub("label: nil", "label: nil, **other"), shifted)
    assert_empty review.call(list.sub("returns(value)", "returns(other)"), shifted)
    keyed = source.sub(".returns", ".with('box', 0x10).returns").sub("Parcel.label", 'Parcel.label("box", 16)')
    assert_equal 1, review.call(keyed, calls).size
    assert_equal 1, review.call(keyed.sub(".with('box', 0x10)", ""), calls).size
    assert_empty review.call(keyed.sub("16", "17"), calls)
    assert_empty review.call(keyed.sub('"box"', ":box"), calls)
    assert_empty review.call(keyed.sub("16", "number"), calls)
    assert_empty review.call(keyed.sub("0x10", "number"), calls)
    assert_empty review.call(keyed.sub(".returns", " { false }.returns"), calls)
    keywords = source.sub(".returns", ".with(tag: 'box', count: 1).returns")
                     .sub("Parcel.label", 'Parcel.label(count: 1, tag: "box")')
    assert_equal 1, review.call(keywords, calls).size
    assert_empty review.call(keywords.sub('"box"', ':box'), calls)
    assert_empty review.call(keywords.sub("count: 1", "count: 2"), calls)
    assert_empty review.call(keywords.sub("count: 1", "**options"), calls)
    assert_empty review.call(keywords.gsub("count: 1", "count: lookup"), calls)
    assert_empty review.call(keywords.sub('"box"', '"box", **options'), calls)
    expectation = keyed.sub("stubs(:label)", "expects(:label).once")
    expected_calls = calls.map do |row|
      next row unless row["method_name"] == "stubs"
      row.merge("method_name" => "expects", "method_decls" => ["::Mocha::ObjectMethods#expects"])
    end
    assert_equal 1, review.call(expectation, expected_calls).size
    assert_equal 1, review.call(expectation.sub(":label", '"label"'), expected_calls).size
    inline = source.sub("stubs(:label).returns(nil)", "stubs(label: nil)")
    assert_equal 1, review.call(inline, calls).size
    assert_equal 1, review.call(inline.sub("stubs(label: nil)", 'expects({ "label" => nil })'), expected_calls).size
    assert_equal 1, review.call(inline.sub("label: nil", "label: nil, tag: nil"), calls).size
    assert_equal 1, review.call(inline.sub("label: nil", "tag: true, label: nil"), calls).size
    assert_empty review.call(inline.sub("label: nil", 'label: "paid", tag: nil'), calls)
    assert_empty review.call(inline.sub("label: nil", '"label" => nil, label: "paid"'), calls)
    assert_empty review.call(inline.sub("label: nil", "label: nil, tag: fetch"), calls)
    assert_empty review.call(inline.sub("label: nil", "label: nil, **more"), calls)
    assert_empty review.call(inline.sub("label: nil", "**values"), calls)
    assert_empty review.call(inline.sub("label: nil", "label: fetch"), calls)
    assert_empty review.call(inline, calls, "String?")
    assert_equal 1, review.call(source.sub(":label", '"label"'), calls).size
    assert_empty review.call(source.sub(":label", '"other"'), calls)
    assert_empty review.call(source.sub(":label", '"label".to_s'), calls)
    assert_empty review.call(source.sub(":label", '"label"'), calls, "String?")
    once_last = expectation.sub(".once", "").sub(".returns", ".once.returns")
    assert_equal 1, review.call(once_last, expected_calls).size
    assert_empty review.call(once_last.sub("16", "17"), expected_calls)
    assert_empty review.call(once_last.sub(".once", ".once.once"), expected_calls)
    assert_empty review.call(once_last.sub(".once", ".once(2)"), expected_calls)
    assert_empty review.call(once_last.sub(".once", ".with(16).once"), expected_calls)
    assert_empty review.call(once_last.sub("expects", "stubs"), calls)
    assert_empty review.call(expectation, calls)
    assert_empty review.call(expectation.sub(".once", ".never"), expected_calls)
    assert_empty review.call(expectation.sub("16", "17"), expected_calls)
    assert_empty review.call(expectation, expected_calls, "String?")
    messages = review.call(source, calls)
    assert_equal 1, messages.size
    assert_includes messages.first, "test/parcel_test.rb:3: Review ::Parcel.label. The stub returns nil"
    assert_empty review.call(source, calls, "String?")
    assert_empty review.call(source.sub("nil", '"paid"'), calls)
    assert_empty review.call(source.sub(":label", ":code"), calls)
    assert_empty review.call(source.sub("Parcel.label", "Parcel.stubs(:label).returns('ok'); Parcel.label"), calls)
    with_hook = ->(hook) { source.sub(/end\n\z/, "  #{hook}\nend\n") }
    reopened = source + "class ::ParcelTest; setup { skip }; end\n"
    assert_empty review.call(reopened, calls)
    assert_equal messages, review.call(reopened.sub("::ParcelTest", "OtherTest"), calls)
    assert_empty review.call(with_hook.call('setup { skip "disabled" }'), calls)
    assert_empty review.call(with_hook.call("def setup; skip; end"), calls)
    assert_equal messages, review.call(with_hook.call("setup { skip if disabled? }"), calls)
    assert_equal messages, review.call(with_hook.call("teardown { skip }"), calls)
    assert_equal messages, review.call(with_hook.call("def self.setup; skip; end"), calls)
    assert_empty review.call(source, calls.drop(1))
    assert_empty review.call(source, calls.take(2) + [calls.last.merge("method_decls" => ["::Other.label"])])
    assert_empty review.call(source.sub("Parcel.label", "Other.label"), calls)
    assert_empty review.call(source, calls.take(2))
    assert_empty review.call(source, calls + [calls[1]])
    assert_empty review.call(source, calls.map { _1 == calls[1] ? _1.merge("method_decls" => ["::Parcel.stubs"]) : _1 })
  end

  def test_no_second_overload_review_without_a_pick
    Dir.mktmpdir do |root|
      Dir.mkdir(File.join(root, "test"))
      File.write(File.join(root, "test/item.rb"), "items.first\n")
      project = Sigfactory::ScarpProject.allocate
      requests = []
      project.define_singleton_method(:returning_nil) { |_| }
      project.define_singleton_method(:checking_tests) { |_, apart:| }
      project.define_singleton_method(:added_tests) { ["test/item.rb"] }
      project.define_singleton_method(:diagnostics) { |_, every: false| requests << every; [] }
      project.define_singleton_method(:calls) { |_| [] }

      assert_empty CheckHand.test_callers(root, project, [["::Item", :instance, :label]], StringIO.new)
      assert_equal [true], requests
    end
  end

  def test_only_the_handwritten_owner_gets_an_assignment_hint_on_a_shared_line
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        generated = []
        hand = []
        source = []
        [false, true].product([false, true], ["", "'船'; "]).each_with_index do |(wrong, reverse, prefix), i|
          generated << "class Bag#{i}\n  @size: Integer\nend"
          hand << "class Cart#{i}\n  @size: Integer\nend"
          cart = "class Cart#{i}; def initialize = @size = #{wrong ? 'false' : '1'}; end"
          bag = "class Bag#{i}; def initialize = @size = 'tea'; end"
          source << prefix + (reverse ? [bag, cart] : [cart, bag]).join("; ")
        end
        File.write("sig/sigfactory/bag.rbs", generated.join("\n"))
        File.write("sig/hand/cart.rbs", hand.join("\n"))
        File.write("app/cart.rb", source.join("\n"))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal %w[5 6 7 8], out.string.scan(/app\/cart.rb:(\d+):\d+:/).flatten, out.string
      end
    end
  end

  def test_assignment_hints_include_compound_and_multiple_writes
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        forms = ["@size = false", "@size ||= false", "@size = 1; @size &&= false",
                 "@size, _ = false, 1", "_, @size = 1, false", "(_, @size), _ = [1, false], 1", "@size = 1; @size += 0.5"]
        generated = []
        hand = []
        source = []
        forms.product([:wrong, :correct, :generated]).each_with_index do |(body, kind), i|
          owner = "Cart#{i}"
          body = body.sub("false", "2").sub("0.5", "1") if kind == :correct
          generated << "class #{owner}\n  def initialize: () -> void\nend"
          (kind == :generated ? generated : hand) << "class #{owner}\n  @size: Integer\nend"
          source << "class #{owner}; def initialize; #{body}; end; end"
        end
        File.write("sig/sigfactory/cart.rbs", generated.join("\n"))
        File.write("sig/hand/cart.rbs", hand.join("\n"))
        File.write("app/cart.rb", source.join("\n"))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal [1, 4, 7, 10, 13, 16, 19], out.string.scan(/app\/cart.rb:(\d+):\d+: .*Cannot assign/).flatten.map(&:to_i), out.string
      end
    end
  end

  def test_incompatible_assignment_hints_at_handwritten_stores
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        generated = ["class Plain", "end", "class Linked", "end"]
        hand = []
        source = []
        rejected = []
        5.times do |i|
          ["Plain?", "(Plain | Linked)?", "Object?", nil].each_with_index do |type, j|
            owner = "Board#{i}Case#{j}"
            generated.concat(["class #{owner}", "  @rows: Plain?", "end"]) unless type
            hand << "class #{owner}"
            hand << "  @rows: #{type}" if type
            hand.concat(["  def rows: () -> (Plain | Linked)", "  def display: () -> void", "end"])
            source.concat(["class #{owner}", "  def rows = Linked.new", "  def display"])
            rejected << source.size + 1 if j.zero?
            source.concat(["    @rows = #{'(' * i}rows#{')' * i}", "    nil", "  end", "end"])
          end
        end
        File.write("sig/sigfactory/board.rbs", generated.join("\n"))
        File.write("sig/hand/board.rbs", hand.join("\n"))
        File.write("app/board.rb", source.join("\n"))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal rejected, out.string.scan(/app\/board.rb:(\d+):\d+:/).flatten.map(&:to_i), out.string
      end
    end
  end

  def test_reflective_test_writes_only_ask_about_matching_handwritten_stores
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app test sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def initialize: () -> void\nend\n")
        File.write("sig/hand/cart.rbs", "class Cart\n  @size: Integer\nend\n")
        File.write("app/cart.rb", "class Cart\n  def initialize = @size = 1\nend\n")
        File.write("test/cart_test.rb", <<~RUBY)
          raise "Do not run tests"
          cart.instance_variable_set(:@other, false)
          # cart.instance_variable_set(:@size, false)
          cart.instance_variable_get(:@size)
          cart.instance_variable_set(variable, false)
        RUBY
        before = StringIO.new
        assert_equal 0, CheckHand.run(root, before, StringIO.new), before.string
        File.open("test/cart_test.rb", "a") do |file|
          file.puts 'cart.instance_variable_set(:@size, false)'
          file.puts 'cart.instance_variable_set("@size", value)'
          file.puts 'cart.instance_variable_set(("@size"), false)'
          file.puts 'cart.instance_variable_set(((:@size)), false)'
          file.puts 'cart.instance_variable_set((variable), false)'
          file.puts 'cart.instance_variable_set((:@size; :@other), false)'
          file.puts 'cart.instance_variable_set("@si" "ze", false)'
          file.puts 'cart.instance_variable_set(("@s" "i" "ze"), false)'
          file.puts 'cart.instance_variable_set("@si" "#{suffix}ze", false)'
          file.puts 'cart.instance_variable_set("@si" "zes", false)'
        end
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        reviews, rest = out.string.lines.partition { _1.include?("Review instance_variable_set") }
        assert_equal before.string, rest.join
        assert_equal %w[6 7 8 9 12 13], reviews.map { _1.split(":")[1] }
        assert_includes reviews.first, "sig/hand/cart.rbs:2"
      end
    end
  end

  def test_indirect_test_writes_review_only_the_written_variable
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app test sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def initialize: () -> void\nend\n")
        File.write("sig/hand/cart.rbs", "class Cart\n  @size: Integer\nend\n")
        File.write("app/cart.rb", "class Cart\n  def initialize = @size = 1\nend\n")
        calls = %w[send __send__ public_send].map { |name| "cart.#{name}(OP, KEY, false)" }
        %w[method public_method].product(["call(KEY, false)", "[KEY, false]", "(KEY, false)", "to_proc.call(KEY, false)", "to_proc.yield(KEY, false)", "to_proc().yield(KEY, false)", "to_proc.===(KEY, false)", "to_proc[KEY, false]", "dup.to_proc.clone.yield(KEY, false)"]).each do |lookup, call|
          calls << "cart.#{lookup}(OP)#{'.' unless call.start_with?('[')}#{call}"
        end
        calls.concat(["Kernel.instance_method(OP).bind_call(cart, KEY, false)",
                      "Kernel.instance_method(OP).bind(cart).call(KEY, false)",
                      "cart.send(*[OP, KEY, false])", "cart.public_send(OP, *[KEY, false])"])
        calls.concat(["cart.send(:send, OP, KEY, false)", "cart.method(:send).call(OP, KEY, false)",
                      "cart.public_method(OP).curry.call(KEY, false)", "cart.method(OP).to_proc.dup.call(KEY, false)",
                      "Kernel.instance_method(OP).bind(cart).to_proc.yield(KEY, false)",
                      "cart.method(OP).public_send(:call, KEY, false)", "cart.public_send(:method, OP).call(KEY, false)",
                      "cart.__send__(:public_send, :send, OP, KEY, false)", "cart.method(:public_send).call(:send, OP, KEY, false)"])
        calls.concat(["cart.method(OP).curry.call.call(KEY, false)", "cart.method(OP).curry.call(KEY).call(false)",
                      "cart.method(OP).curry[].yield(KEY)[false]", "cart.method(OP).curry.call.call.call(KEY, false)",
                      "(cart.method(OP) >> :itself.to_proc).call(KEY, false)",
                      "(:itself.to_proc << cart.method(OP)).call(KEY, false)",
                      "(cart.method(OP).to_proc >> :itself.to_proc).yield(KEY, false)",
                      "(cart.method(OP).curry >> :itself.to_proc).call(KEY).call(false)"])
        %w[method public_method].product(["call(KEY, *values)", "call(KEY).call(*values)",
                                         "call.call(KEY, *values)", "yield(KEY)[*values]"]).each do |lookup, form|
          calls << "cart.#{lookup}(OP).curry.#{form}"
        end
        writes = calls.product([":instance_variable_set", '("instance_" "variable_set")'], [":@size", '("@si" "ze")']).map do |call, op, key|
          call.sub("OP", op).sub("KEY", key)
        end
        controls = writes.flat_map do |line|
          [line.gsub("size", "other").gsub('"ze"', '"de"'), line.sub("variable_set", "variable_get").sub(", false", "").sub(".call(false)", "").sub("[false]", "").sub(", *values", "").sub(".call(*values)", "").sub("[*values]", "")]
        end
        writes << "cart.instance_variable_set(:@size, *values)"
        controls << "cart.method(:instance_variable_set).curry.call(:@size)" << "cart.method(:instance_variable_set).curry.call.call(:@size)"
        controls << "cart.method(:instance_variable_set).yield(:@size, false)"
        controls << "cart.method(:instance_variable_set).curry.call(*values, :@size, false)"
        controls << "cart.send(*args, :@size, false)" << "cart.method(name).call(:@size, false)"
        File.write("test/cart_test.rb", (writes + controls).join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        reviews = out.string.lines.grep(/Review instance_variable_set/)
        assert_equal (1..writes.size).to_a, reviews.map { _1.split(":")[1].to_i }.sort
      end
    end
  end

  def test_extra_test_callers_only_add_sample_reviews
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app test sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/draw.rbs", "class Draw\nend\n")
        File.write("sig/hand/draw.rbs", "class Draw\n  def take: (Integer n) -> bool\nend\n")
        File.write("app/draw.rb", "class Draw\n  def take(n) = true\nend\nDraw.new.take(1)\n")
        original = StringIO.new
        assert_equal 0, CheckHand.run(root, original, StringIO.new), original.string
        File.write("test/draw_test.rb", <<~RUBY)
          Draw.new.take("wrong")
          Draw.new.take([1].take(0).sample)
          raise "Do not run this file"
        RUBY
        out = StringIO.new
        err = StringIO.new
        assert_equal 3, CheckHand.run(root, out, err), out.string
        reviews, other = out.string.lines.partition { _1.include?("Review Array#sample") }
        assert_equal 1, reviews.size
        assert_includes reviews.first, "test/draw_test.rb:2:"
        assert_equal original.string, other.join
        assert_includes err.string, "1 Ruby files, 0 diagnostics"

        File.write("test/draw_test.rb", "Draw.new.take([1][2])\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "Review Array#[]"

        File.write("test/draw_test.rb", "Draw.new.take({a: 1}[:b])\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "Review Hash#[]"

        # A typed call found only in a test cannot discharge a promise.
        File.write("app/draw.rb", "class Draw\n  def take(n) = true\nend\n")
        File.write("test/draw_test.rb", "Draw.new.take([1].sample)\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "the checker followed no value"
        refute_includes out.string, "Review Array#sample"
      end
    end
  end

  def test_a_scalar_id_can_reveal_a_nil_read_hidden_by_an_array_overload
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", <<~RBS)
          class Box
          end
          class User
            def self.find: (Integer | String) -> User
                         | (Array[Integer]) -> Array[User]
            def count: () -> Integer?
            def count=: (Integer) -> Integer
          end
        RBS
        ids = ["Integer", "String", "Integer | String"]
        reads = ["user.count + 1", "user.count += 1", "user.count.to_i + 1", "(user.count || 0) + 1"]
        cases = ids.product(reads, %w[id user_id])
        body = cases.map.with_index do |(_, read, key), i|
          "  def item#{i}(#{key}:); user = User.find(#{key}); #{read}; end"
        end
        draft = cases.map.with_index do |(id, _, key), i|
          "  def item#{i}: (#{key}: (#{id} | Array[Integer])) -> void"
        end
        text = ["class Box", *draft, "end"].join("\n")
        File.write("sig/hand/box.rbs", text)
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new)
        expected = cases.each_index.filter_map { |i| i + 2 if reads.take(2).include?(cases[i][1]) }
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review find/).flatten.map(&:to_i).sort, out.string
        assert_equal text, File.read("sig/hand/box.rbs")
      end
    end
  end

  def test_only_matching_members_are_removed
    generated = <<~RBS
      # café
      module Store
        class Item
          @amount: untyped
          def amount: () -> untyped
                    | (Integer) -> untyped
          def self.amount: () -> String
        end
      end
      class Other
        def amount: () -> Integer
      end
    RBS
    names = Set[["::Store::Item", :instance, :amount], ["::Store::Item", :ivar, :@amount]]
    copy = CheckHand.overlay("item.rbs", generated, names)
    assert_equal generated.lines.size, copy.lines.size
    refute_includes copy, "untyped"
    assert_includes copy, "def self.amount: () -> String"
    assert_includes copy, "def amount: () -> Integer"
    RBS::Parser.parse_signature(copy)
  end

  def test_shared_draft_replaces_both_generated_methods
    names = CheckHand.draft_names("hand.rbs" => "class A\n  def self?.f: () -> untyped\nend\n")
    generated = "class A\n  def f: () -> Integer\n  def self.f: () -> Integer\n  def keep: () -> String\nend\n"
    copy = CheckHand.overlay("a.rbs", generated, names)
    refute_includes copy, "Integer"
    assert_includes copy, "def keep"
  end

  def test_attribute_and_alias_keys_are_selective
    hand = <<~RBS
      module Shop
        class Item
          attr_reader price(@amount): Integer
          attr_writer note(): String
          attr_accessor self.code: String
          alias cost price
        end
      end
    RBS
    owner = "::Shop::Item"
    assert_equal Set[[owner, :instance, :price], [owner, :ivar, :@amount],
                     [owner, :instance, :note=], [owner, :instance, :cost],
                     [owner, :singleton, :code], [owner, :singleton, :code=]],
                 CheckHand.draft_names("item.rbs" => hand)
    assert_equal hand, CheckHand.overlay("generated.rbs", hand, Set[[owner, :instance, :price]])
  end

  def test_draft_accessor_exposes_a_bad_assignment
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("lib/item.rb", "class Item\n  attr_accessor :label\nend\n")
        File.write("lib/use.rb", "Item.new.label = 1\n")
        path = "sig/sigfactory/item.rbs"
        saved = "class Item\n  @label: untyped\n  def label: () -> untyped\n  def label=: (untyped) -> untyped\nend\n"
        File.write(path, saved)
        File.write("sig/hand/item.rbs", "class Item\n  attr_accessor label: String\nend\n")
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new)
        assert_includes out.string, "lib/use.rb:"
        assert_includes out.string, "Integer"
        assert_includes out.string, "String"
        refute_match(/duplicat/i, out.string)
        assert_equal saved, File.read(path)
      end
    end
  end

  def test_body_only_overloads_depend_on_a_generated_alias
    Dir.mktmpdir do |root|
      dir = File.join(root, "sig/sigfactory")
      FileUtils.mkdir_p(dir)
      file = File.join(dir, "_needs.rbs")
      File.write(file, "module Sigfactory\n  type for_the_body_alone = bot\nend\n")
      hand = { "sig/draft.rbs" => <<~RBS }
        module Store
          class Item
            # ::Sigfactory::for_the_body_alone
            def save: (Integer price) -> String
                    | (untyped price) { (?) -> ::Sigfactory::for_the_body_alone } -> String
            def label: () { () -> String } -> String
            def other: () { () -> ::Other::for_the_body_alone } -> String
            def another: () { () -> Sigfactory::for_the_body_alone } -> String
          end
        end
      RBS
      rows = CheckHand.body_dependencies(root, hand)
      assert_equal 2, rows.size
      assert_match(/sig\/draft.rbs:5: save depends/, rows.first)
      assert_match(/sig\/draft.rbs:8: another depends/, rows.last)
      File.write(file, "module Sigfactory\nend\n")
      assert_empty CheckHand.body_dependencies(root, hand)
    end
  end

  def test_files_the_switches_add_can_contradict_a_draft
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app db script/nested test config sig/sigfactory .sigfactory])
        File.write("Steepfile", "target :app do\n  check \"app\"\n  signature \"sig\"\nend\n")
        File.write("app/item.rb", "class Item\n  def label(name) = name\nend\n")
        File.write("app/use.rb", "Item.new.label(\"pen\")\n")
        File.write("db/seeds.rb", "Item.new.label(3)\n")
        File.write("script/example.rb", "Item.new.label(1)\n")
        File.write("script/nested/deeper.rb", "Item.new.label(2)\n")
        File.write("test/item_test.rb", "Item.new.label(:pen)\n")
        File.write("sig/sigfactory/item.rbs", "class Item\nend\n")
        File.write("sig/item.rbs", "class Item\n  def label: (String) -> String\nend\n")
        File.write(".sigfactory/facts.json", JSON.generate(check_db: true, check_scripts: true))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new)
        assert_includes out.string, "db/seeds.rb:"
        assert_includes out.string, "script/example.rb:"
        assert_includes out.string, "script/nested/deeper.rb:"
        refute_includes out.string, "test/item_test.rb:"

        File.write("config/sigfactory.rb", "Sigfactory.check_tests = true\n")
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new)
        assert_includes out.string, "test/item_test.rb:"
      end
    end
  end

  def test_standard_library_from_saved_facts
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory .sigfactory])
        File.write("Steepfile", "target :app do\n  check \"lib\"\n  signature \"sig\"\nend\n")
        File.write("lib/item.rb", "class Item\n  def label = 1\nend\n")
        File.write("sig/sigfactory/item.rbs", "class Item\n  include MonitorMixin\nend\n")
        File.write("sig/item.rbs", "class Item\n  def label: () -> String\nend\n")
        File.write(".sigfactory/facts.json", JSON.generate(libraries: { loaded: ["monitor"] }))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new)
        assert_includes out.string, "lib/item.rb:"
        refute_includes out.string, "MonitorMixin"
        refute_includes out.string, "none of it is checked"
      end
    end
  end

  def test_only_a_surviving_generic_writer_of_the_same_owner_and_kind_questions_a_reader
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[sig/sigfactory sig/hand])
        types = ["String", "Integer", "bool?", "String | Symbol"]
        cases = types.product(["generic", "bounded", "other", "class", "replaced", "typed"])
        draft = []
        generated = []
        cases.each_with_index do |(type, kind), i|
          draft << "class Box#{i}\n  def value: () -> (#{type})"
          draft << "  def value=: (#{type}) -> (#{type})" if kind == "replaced"
          draft << "end"
          signature = case kind
                      when "bounded" then "[V < String] (V) -> V"
                      when "typed" then "(Integer) -> Integer"
                      else "[Value] (Value) -> Value"
                      end
          owner = kind == "other" ? "Other" : "Box"
          generated << "class #{owner}#{i}\n  def #{'self.' if kind == 'class'}value=: #{signature}\nend"
        end
        hand = { "sig/hand/box.rbs" => draft.join("\n") }
        File.write("sig/sigfactory/box.rbs", generated.join("\n"))
        Dir.mktmpdir do |dir|
          writers = {}
          CheckHand.mirror(root, dir, hand, writers:)
          reviews = CheckHand.review_writers(writers, Sigfactory::HandLines.claims(hand))
          assert_equal %w[0 6 12 18], reviews.map { _1[/Box(\d+)#value/, 1] }, reviews.join("\n")
        end
      end
    end
  end

  def test_a_writer_and_a_store_can_meet_on_a_descendant
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/cart.rb", <<~RUBY)
          class BaseCart
            attr_writer :count
            def initialize = @count = 1
          end
          class Cart < BaseCart
            def initialize = @count = 1
          end
        RUBY
        File.write("sig/sigfactory/cart.rbs", "class BaseCart\n  def count=: [V] (V) -> V\nend\nclass Cart < BaseCart\nend\n")
        File.write("sig/hand/cart.rbs", "class Cart\n  @count: Integer\nend\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "Review @count of Cart: can count= store a value outside Integer?"
      end
    end
  end

  def test_writers_reach_descendants_and_mixin_hosts_but_not_siblings
    Dir.mktmpdir do |root|
      %w[include prepend].product(["Store", "Bridge"]).each do |mix, via|
        File.write(File.join(root, "models.rb"), <<~RUBY)
          module Shop
            module Store; end
            module Bridge; #{mix} Store; end
            class Parent; end
            class Cart < Parent; #{mix} #{via}; end
            class Child < Cart; end
            class Sibling < Parent; end
          end
          module Store; end
        RUBY
        receivers = CheckHand.writer_receivers(root, ["models.rb"])
        %w[Shop::Store Shop::Parent Shop::Cart Shop::Child Shop::Sibling Store].product(["Shop::Cart", "Shop::Child"]).each do |writer, store|
          writers = { ["::#{writer}", :instance, :count=] => "generated" }
          hand = { "cart.rbs" => "class #{store}\n  @count: Integer\n  @other: Integer\nend\n" }
          reviews = CheckHand.review_writers(writers, Sigfactory::HandLines.claims(hand), receivers)
          assert_equal %w[Shop::Sibling Store].include?(writer) ? 0 : 1, reviews.size, [mix, via, writer, store].inspect
        end
      end
    end
  end

  def test_a_writer_extended_onto_the_class_writes_its_class_instance_variable
    Dir.mktmpdir do |root|
      forms = ["class << Cart; include Store; end", "class << Cart; prepend Store; end",
               "Cart.extend Store", "Cart.singleton_class.include Store",
               "class Cart; class << self; include Store; end; end", "class Cart; extend Store; end",
               "class Cart; self.singleton_class.include Store; end", "class Cart; (self.singleton_class).include Store; end",
               "class Cart; (self).singleton_class.prepend(Store); end", "class Cart; singleton_class.include Store; end",
               "class Cart; self.singleton_class.send(:include, Store); end", "(Cart).extend Store", "Cart.send(:extend, Store)"]
      hand = { "hand.rbs" => "class Cart\n  self.@count: Integer\n  @count: Integer\nend\n" }
      writers = { ["::Store", :instance, :count=] => "generated" }
      forms.each do |form|
        File.write(File.join(root, "app.rb"), "module Store; end; class Cart; end; #{form}")
        receivers = CheckHand.writer_receivers(root, ["app.rb"])
        reviews = CheckHand.review_writers(writers, Sigfactory::HandLines.claims(hand), receivers)
        assert_equal 1, reviews.size, form
        assert_includes reviews.first, "Cart itself"
      end
      links = []
      CheckHand.overlay("sig/sigfactory/cart.rbs", "class Cart\n  extend Store\nend\n", Set.new, links:)
      receivers = CheckHand.writer_receivers(root, [], links)
      assert_equal 1, CheckHand.review_writers(writers, Sigfactory::HandLines.claims(hand), receivers).size
    end
  end

  def test_generic_store_reviews_match_the_owner_variable_and_method_kind
    types = ["String", "Integer?", "bool", "Array[String]"]
    cases = types.product(["@value", "self.@value", "@other", "@@value"], [true, false])
    hand = {}
    writers = {}
    expected = []
    cases.each_with_index do |(type, key, singleton), i|
      owner = "Item#{i}"
      path = "sig/hand/item#{i}.rbs"
      hand[path] = "class #{owner}\n  #{key}: #{type}\nend\n"
      writers[["::#{owner}", singleton ? :singleton : :instance, :value=]] = "generated"
      expected << path if key == (singleton ? "self.@value" : "@value")
    end
    reviews = CheckHand.review_writers(writers, Sigfactory::HandLines.claims(hand))
    assert_equal expected.sort, reviews.map { _1.split(":").first }.sort
  end

  def test_generic_writers_can_bypass_a_handwritten_store_type
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
        File.write("app/cart.rb", "class Cart\n  attr_writer :count\n  def initialize = @count = 1\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def count=: [Value] (Value) -> Value\nend\n")
        File.write("sig/hand/cart.rbs", "class Cart\n  @count: Integer\nend\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "Review @count of Cart: can count= store a value outside Integer?"
      end
    end
  end

  def test_lazy_draft_results_are_not_arrays
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :lib do\n  check 'lib'\n  signature 'sig'\nend\n")
        FileUtils.cp(File.join(__dir__, "probes/lazy-collections/draft.rb"), "lib/catalog.rb")
        FileUtils.cp(File.join(__dir__, "fixture/shop/sig/sigfactory/enumerable.rbs"), "sig/sigfactory")
        File.write("sig/sigfactory/catalog.rbs", "class Catalog\nend\n")
        File.write("sig/hand/catalog.rbs", <<~RBS)
          class Catalog
            def labels: (Array[String]) -> Array[String]
            def self.filtered: () -> ::Array[Integer]?
            def picked: () -> Array[Integer]
            def remaining: () -> Array[Integer]
            def materialized: () -> Array[Integer]
            def eager: () -> Array[Integer]
            def twice: () -> Array[Integer]
            def added: () -> Array[Integer]
            def discarded: () -> Array[Integer]
            def stream: () -> Enumerator::Lazy[Integer, void]
          end
        RBS
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        reviews = out.string.lines.grep(/Review .*Enumerator::Lazy/)
        assert_equal 4, reviews.size, out.string
        %w[Catalog#labels Catalog.filtered Catalog#picked Catalog#remaining].each do |subject|
          assert reviews.one? { _1.include?(subject) }, out.string
        end
      end
    end
  end

  def test_a_safe_call_on_a_literal_cannot_add_nil_to_a_boolean_result
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\n  def maybe: () -> Integer?\nend\n")
        valid = ["1&.even?", "(2)&.odd?", "'a'&.empty?", "false&.nil?", ":a&.nil?", "true&.nil?",
                 "[1]&.empty?", "{a: 1}&.empty?", "1.2&.zero?", "0&.even?"]
        invalid = ["1&.to_s", "maybe&.even?", "maybe&.odd?", "maybe&.zero?", "maybe&.positive?",
                   "'a'&.length", "1&.to_f", "1&.wrong", "[1]&.length", "{a: 1}&.size"]
        cases = valid + invalid
        body = cases.map.with_index { |call, i| "  def check#{i} = #{call}" }
        draft = cases.each_index.map { |i| "  def check#{i}: () -> bool" }
        text = ["class Box", *body, "end"].join("\n")
        File.write("lib/box.rb", text)
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        out = StringIO.new
        assert_equal 1, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal (12..21).to_a, out.string.scan(/lib\/box.rb:(\d+):\d+:/).flatten.map(&:to_i).uniq.sort, out.string
        assert_equal text, File.read("lib/box.rb")
      end
    end
  end

  def test_a_safe_call_returned_through_locals_can_still_be_nil
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :lib do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def items: () -> untyped\nend\n")
        calls = ["items&.include?(1)", "items&.empty?", "items&.any?", "items&.nil?"]
        exposed = ["y = x", "(y = x)", "x", "return x", "(x)", "y = x; y", "y = (x); return (y)"]
        protected = ["!!x", "x || false", "x = false; x", "x ||= false; x", "return false unless x; x", "!x.nil?", "x ? true : false"]
        cases = calls.product(exposed + protected)
        body = cases.map.with_index { |(call, last), i| "  def check#{i}; x = #{call}; #{last}; end" }
        draft = cases.each_index.map { |i| "  def check#{i}: () -> bool" }
        File.write("lib/cart.rb", ["class Cart", *body, "end"].join("\n"))
        File.write("sig/hand/cart.rbs", ["class Cart", *draft, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = cases.each_index.filter_map { |i| i + 2 if exposed.include?(cases[i].last) }
        assert_equal expected, out.string.lines.grep(/Review &\./).map { _1.split(":")[1].to_i }.sort
      end
    end
  end

  def test_an_untyped_safe_call_can_return_nil_instead_of_bool
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :lib do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/cart.rbs", "class Cart\n  def items: () -> untyped\nend\n")
        File.write("lib/cart.rb", <<~RUBY)
          class Cart
            def has = items&.include?(1)
            def explicit
              return (items&.include?(1))
            end
            def coerced = !!items&.include?(1)
            def fallback = items&.include?(1) || false
            def optional = items&.include?(1)
            def self.has = true
          end
        RUBY
        File.write("sig/hand/cart.rbs", <<~RBS)
          class Cart
            def has: () -> bool
            def explicit: () -> bool
            def coerced: () -> bool
            def fallback: () -> bool
            def optional: () -> bool?
            def self.has: () -> bool
          end
        RBS
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        reviews = out.string.lines.grep(/Review &\./)
        assert_equal %w[2 4], reviews.map { _1.split(":")[1] }
        assert_includes reviews.first, "nil receiver returns nil"
      end
    end
  end

  def test_one_location_for_two_methods
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("lib/item.rb", "class Item\n  def label = 'ok'\nend\n")
        File.write("sig/sigfactory/item.rbs", "class Item\nend\n")
        File.write("sig/hand/item.rbs", "class Item\n  def self?.label: () -> String\nend\n")
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_includes out.string, "no evidence collected for the result of Item.label"
        refute_includes out.string, "Item#label"
      end
    end
  end

  def test_sample_passed_to_a_draft
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/picker.rbs", "class Picker\nend\n")
        File.write("sig/hand/picker.rbs", "class Picker\n  def take: (Integer n) -> bool\n  def maybe: (Integer? n) -> void\n  def by: (num: Integer) -> void\nend\n")
        File.write("lib/picker.rb", <<~RUBY)
          class Picker
            def take(n) = true
            def maybe(n) = nil
            def by(num:) = nil
          end
          picker = Picker.new
          choices = (1..3).to_a - (1..5).to_a
          n = choices.sample
          picker.take([1, 2].sample)
          picker.maybe(n)
          picker.take(n) if n
          puts picker.take(n)
          picker.take(choices.sample)
          picker.by(num: choices.sample)
        RUBY
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal [12, 13, 14], out.string.scan(/picker\.rb:(\d+):\d+: Review Array#sample/).flatten.map(&:to_i).sort, out.string
        refute_includes out.string, "[error]"
      end
    end
  end

  def test_parentheses_around_a_choice_do_not_hide_a_nil_argument
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/item.rbs", "class Item\nend\n")
        File.write("sig/hand/item.rbs", "class Item\n  def use: (k: Integer) -> String\nend\n")
        calls = %w[first last sample min max].flat_map do |method|
          ["item.use(k: (([2].take(0)).#{method}))", "v = (([2].drop(1).#{method})); item.use(k: (v))",
           "item.use(k: (([2].#{method})))", "item.use(k: ([2].take(0).#{method} || 1))"]
        end
        File.write("lib/item.rb", ["class Item", "  def use(k:) = k.even?.to_s", "end", "item = Item.new", *calls].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = calls.each_index.select { _1 % 4 < 2 }.map { _1 + 5 }
        assert_equal expected, out.string.scan(/item\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_array_choices_at_a_draft_return
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/picker.rbs", "class Picker\nend\n")
        methods = %w[first last sample min max].product(["[1] - [1]", "[1]", "[1].select { false }", "[1].drop(1)"])
        draft = methods.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = methods.map.with_index { |(pick, list), i| "  def item#{i} = (#{list}).#{pick}" }
        File.write("sig/hand/picker.rbs", ["class Picker", *draft, "end"].join("\n"))
        File.write("lib/picker.rb", ["class Picker", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = methods.each_index.reject { |i| methods[i].last == "[1]" }.map { |i| i + 2 }
        assert_equal expected, out.string.scan(/picker\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
        refute_includes out.string, "[error]"
      end
    end
  end

  def test_a_missing_entry_can_short_circuit_a_handwritten_return
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        cases = [["Hash[Symbol, String]", "x[:title]"], ["Array[String]", "x[0]"]].flat_map do |type, read|
          expressions = ["#{read} && (#{read} = 'a')", "#{read} && 'a'", "#{read} &&= 'a'",
                         "#{read} ||= 'a'", "#{read} || 'a'", "(#{read} && 'a') || 'b'"]
          expressions.product(["String", "String?"]).map { |expr, result| [type, expr, result] }
        end
        draft = cases.map.with_index { |(type, _, result), i| "  def item#{i}: (#{type}) -> #{result}" }
        body = cases.map.with_index { |(_, expr, _), i| "  def item#{i}(x); #{expr}; end" }
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal [2, 4, 6], out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
        assert_equal [14, 16, 18], out.string.scan(/box\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_fallback_lists_can_both_be_empty
    missing = ["x.first || y.first", "x.first || y.last", "x.first || y[0]", "x.first || (y.first || x.last)",
               "v = x.first; v ||= y.first", "v = x.first; v ||= y.first; v",
               "x.empty? ? y.first : x.first", "if x.empty?; 'ok'; else; x.clear; x.last; end",
               "x.empty? ? 'ok' : y.first", "x.empty? ? 'ok' : x[2]"]
    safe = ["x.first || 'ok'", "x.first || 'ok' || y.last", "x.first || ['ok'].first",
            "v = x.first; v ||= 'ok'", "v = x.first; v ||= 'ok'; v",
            "x.first || y.first || 'ok'", "x.empty? ? 'ok' : x.first", "x.first || (y.first || 'ok')",
            "x.first || (y.empty? ? 'ok' : y.first)", "unless x.empty?; x.last; else; 'ok'; end"]
    assert_list_reviews(missing, safe)
  end

  def test_only_an_immediate_read_of_the_nonempty_list_is_protected
    guard = "return 'ok' if x.empty?; "
    missing = ["y.first", "x.clear; x.first", "x[2]", "x[-2]", "x.shift; x.last"].map { guard + _1 }
    missing += ["return x.first if x.empty?; 'ok'", "return 'ok' unless x.empty?; x.first",
               "return 'ok' if y.empty?; x.first", "if x.empty?; return 'ok'; else; x.clear; end; x.last"]
    safe = %w[first last sample shift min max at(0) slice(-1) delete_at(0) slice!(-1)].map { guard + "x.#{_1}" }
    safe += [guard + "x[0]", guard + "x[-1]", guard + "return x.first",
             "return x.first unless x.empty?; 'ok'", "x.empty? ? 'ok' : x[0]", "x.empty? ? 'ok' : x.sample"]
    assert_list_reviews(missing, safe)
  end

  def test_a_local_can_carry_a_pick_out_of_a_branch
    missing = [
      "v = 'ok'; v = x.first if y.empty?; v",
      "v = 'ok'; v = x.first unless y.empty?; v",
      "v = 'ok'; if y.empty?; v = x.first; else; v = y.last; end; v",
      "v = x.first; v = 'ok' if y.empty?; v",
      "v = 'ok'; v = x.first if x.empty?; v",
      "v = y.empty? ? x.first : 'ok'; v",
      "v = 'ok'; v = x.first if y.empty?; return v",
      "v = 'ok'; if y.empty?; return v; elsif x.empty?; v = x.last; end; v",
      "v = 'ok'; unless x.empty?; x.clear; v = x.first; end; v",
      "v = 'ok'; if y.empty?; v = x.first; end; w = v; w"
    ]
    safe = [
      "v = x.first; v = 'ok' if v.nil?; v",
      "v = 'ok'; v = x.first unless x.empty?; v",
      "v = 'ok'; if x.empty?; v = 'ok'; else; v = x.first; end; v",
      "v = 'ok'; v = x.first if y.empty?; v = 'ok'; v",
      "v = 'ok'; v = x.first if y.empty?; v || 'ok'",
      "v = x.empty? ? 'ok' : x.first; v",
      "v = 'ok'; if y.empty?; v = x.first; return 'ok'; end; v",
      "v = 'ok'; if y.empty?; v = x.first; v = 'ok'; end; v",
      "v = 'ok'; v = x.first if y.empty?; return 'ok' unless v; v",
      "v = x.first; if y.empty?; v = 'ok'; else; v = 'other'; end; v"
    ]
    assert_list_reviews(missing, safe)
  end

  def assert_list_reviews(missing, safe)
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        cases = (missing + safe).product(["String", "String?"])
        draft = cases.map.with_index { |(_, result), i| "  def item#{i}: (Array[String], Array[String]) -> #{result}" }
        body = cases.map.with_index { |(expr, _), i| "  def item#{i}(x, y); #{expr}; end" }
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = missing.each_index.map { |i| 2 + 2 * i }
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_a_hash_alias_can_remove_a_key_before_a_draft_read
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        edits = ["other.clear", "other.delete(:a)", "other.shift", "other.replace({b: 2})"]
        controls = ["other.delete(:b)", "other.replace({a: 4})", "other.clear; other[:a] = 3",
                    "other = {b: 2}; other.clear", "other.delete(:z)", "other.clear; h = {a: 3}"]
        cases = (edits + controls).product(["h", "h.dup", "h.clone", "(h)"], ["h[:a]", "return h[:a]", "h[:a] || 0", "v = h[:a]; v", "other[:a]"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        expected = []
        body = cases.map.with_index do |(edit, source, read), i|
          missing = edits.include?(edit) && !source.include?(".") && !read.include?("||")
          missing = edits.include?(edit) || edit.include?("other = ") || edit.include?("h = ") if read == "other[:a]"
          expected << i + 2 if missing
          "  def item#{i}; h = {a: 1, b: 2}; other = #{source}; #{edit}; #{read}; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_hash_aliases_with_boolean_values_and_literal_keys
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        entries = %w[true false nil 1.5 :a 1 -1 'a'].map { |key| [key, 1, "Integer"] }
        entries += [true, false].map { |value| [":a", value, "bool"] }
        cases = entries.product(["clear", "delete(KEY)", "shift", "replace({})"], ["h", "h.dup", "h.clone"])
        draft = cases.map.with_index { |((_, _, type), _, _), i| "  def item#{i}: () -> #{type}" }
        body = cases.map.with_index do |((key, value, _), edit, source), i|
          "  def item#{i}; h = {#{key} => #{value}}; other = #{source}; other.#{edit.sub('KEY', key)}; h[#{key}]; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = cases.each_index.filter_map { |i| i + 2 if cases[i].last == "h" }
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_unrelated_literals_do_not_forget_a_hash_or_keep_an_overwritten_alias
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        inserts = ["nil", "1", "true", ":ok", "'fine'", "h", "x = 1", "x = nil", "x = []", "x = [h, 1]", "x = {item: h}", "x = (1)"]
        cases = inserts.product(["h", "h.dup"], ["", "other = nil;"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(insert, source, reset), i|
          "  def item#{i}; h = {a: 1}; other = #{source}; #{insert}; #{reset} h.default_proc = ->(_,_) { 'tea' }; other&.[](:x) || 2; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new)
        expected = cases.each_index.filter_map { |i| i + 2 if cases[i][1] == "h" && cases[i].last.empty? }
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_a_captured_default_is_a_question_only_for_a_possible_mismatch
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        cases = ["[]", "[1]", "items"].product(["h", "h.dup"], [":a", ":missing"], ["'tea'", "1"])
        draft = cases.each_index.map { |i| "  def item#{i}: (Array[Integer]) -> Integer" }
        body = cases.map.with_index do |(source, copy, key, value), i|
          "  def item#{i}(items); h = {a: 1}; other = #{copy}; #{source}.each { h.default_proc = ->(_,_) { #{value} } }; other[#{key}] || 2; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new)
        assert_equal [12, 20], out.string.scan(/box\.rb:(\d+):\d+: Review Hash#default: Does each yield/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_a_filter_writes_the_default_only_if_it_yields
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        cases = %w[select filter reject].product([true, false], ["{}", "{a: 1}", "{a: 1, b: 2}"], %w[h copy])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(method, value, source, read), i|
          "  def item#{i}; h = #{source}; copy = h.#{method} { h.default_proc = ->(_,_) { 'tea' }; #{value} }; #{read}[:x] || 2; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new)
        expected = cases.each_index.filter_map { |i| i + 2 if cases[i][2] != "{}" && cases[i].last == "h" }
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_filters_make_a_new_hash_without_the_original_default
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        cases = %w[select filter reject].product([true, false], ["h[:x]", "copy[:a]", "copy[:x]", "copy[:x] || 1"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(method, value, read), i|
          "  def item#{i}; h = {a: 1}; h.default = 2; copy = h.#{method} { #{value} }; #{read}; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        File.write("lib/box.rb", ["class Box", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = cases.each_index.filter_map do |i|
          method, value, read = cases[i]
          dropped = method == "reject" ? value : !value
          i + 2 if read == "copy[:x]" || (read == "copy[:a]" && dropped)
        end
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_a_derived_hash_may_keep_the_default_of_the_original
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        copies = ["h.compact", "h.to_h", "h.to_hash", "h.merge({})", "h.merge({missing: 4})", "h.dup", "h.clone",
                  "h.merge(b: 2)", "h.merge({b: 2})", "h.merge(missing: 4)", "h.merge(**{b: 2})", "h.merge(**{missing: 4})",
                  "h.merge(**{b: 2}, c: 3)", "h.merge({**{b: 2}, c: 3})"]
        edits = ["", "h.default = 4;", "copy.default = 5;"]
        cases = copies.product(edits, ["missing", "a", "b"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(copy, edit, key), i|
          "  def item#{i}; h = {a: 1, b: nil}; h.default_proc = ->(h,k) { 'tea' }; copy = #{copy}; #{edit} copy[:#{key}] || 2; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        text = ["class Box", *body, "end"].join("\n")
        File.write("lib/box.rb", text)
        out = StringIO.new
        CheckHand.run(root, out, StringIO.new)
        expected = cases.each_index.filter_map do |i|
          copy, edit, key = cases[i]
          next if edit.start_with?("copy") || (%w[h.to_h h.to_hash].include?(copy) && !edit.empty?)

          i + 2 if (key == "missing" && !copy.include?("missing:")) || (key == "b" && copy == "h.compact")
        end
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
        assert_equal text, File.read("lib/box.rb")
      end
    end
  end

  def test_replace_copies_a_default_but_does_not_share_later_writes
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        defaults = ["", "donor.default = 7;", "donor.default_proc = ->(h,k) { 'tea' };"]
        cases = defaults.product(["h", "h.dup", "h.clone"], ["", "donor.default = 3;", "other.default = 9;", "other.clear;"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(write, source, later), i|
          "  def item#{i}; h = {a: 1}; h.default = 4; donor = {b: 2}; #{write} other = #{source}; other.replace(donor); #{later} h[:missing]; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        text = ["class Box", *body, "end"].join("\n")
        File.write("lib/box.rb", text)
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = cases.each_index.filter_map do |i|
          write, source, later = cases[i]
          i + 2 if source == "h" && !write.include?("7") && !later.start_with?("other.default")
        end
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
        assert_equal text, File.read("lib/box.rb")
      end
    end
  end

  def test_a_missing_key_uses_the_default_of_its_own_hash
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
        writes = ["default_proc = ->(h,k) { 'tea' }", "default_proc = ->(h,k) { 2 }", "default = 2"]
        cases = writes.product(["h", "h.dup", "h.clone"], ["h[:b]", "h[:b] || 0", "h.fetch(:b, 1)", "h[:a]"])
        draft = cases.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = cases.map.with_index do |(write, source, read), i|
          "  def item#{i}; h = {a: 1}; other = #{source}; other.#{write}; #{read}; end"
        end
        File.write("sig/hand/box.rbs", ["class Box", *draft, "end"].join("\n"))
        text = ["class Box", *body, "end"].join("\n")
        File.write("lib/box.rb", text)
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = cases.each_index.filter_map do |i|
          write, source, read = cases[i]
          wrong = source == "h" ? write.include?("tea") && read.start_with?("h[:b]") : read == "h[:b]"
          i + 2 if wrong
        end
        assert_equal expected, out.string.scan(/box\.rb:(\d+):\d+: Review Hash#/).flatten.map(&:to_i).sort, out.string
        assert_equal text, File.read("lib/box.rb")
      end
    end
  end

  def test_missing_keys_in_a_visible_hash
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/picker.rbs", "class Picker\nend\n")
        missing = ["{ 1 => 2 }[0]", "h = { 1 => 2 }; h[0]", "{ 1 => 2 }.freeze[0]", "{ 1 => 2 }.reject { true }[1]",
                   "{ 1 => 2 }.merge({ 2 => 3 })[0]", "[1].to_h { |v| [v, v] }[2]"]
        safe = ["{ 1 => 2 }[1]", "h = { 1 => 2 }; h[1]", "{ 1 => 2 }.freeze[1]", "{ 1 => 2 }.merge({ 2 => 3 })[2]",
                "h = { 1 => 2 }; h.key?(0) ? h[0] : 0", "Hash.new(1).merge({ 1 => 2 })[0]", "{ 1 => 2 }[0] || 0"]
        examples = missing + safe
        draft = examples.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = examples.map.with_index { |example, i| "  def item#{i}; #{example}; end" }
        File.write("sig/hand/picker.rbs", ["class Picker", *draft, "end"].join("\n"))
        File.write("lib/picker.rb", ["class Picker", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal missing.each_index.map { _1 + 2 }, out.string.scan(/picker\.rb:(\d+):\d+: Review Hash#\[\]/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_an_array_index_may_be_out_of_bounds
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/picker.rbs", "class Picker\nend\n")
        reads = %w[[INDEX] .at(INDEX) .delete_at(INDEX) .slice(INDEX) .slice!(INDEX)]
        missing = reads.product([1, -2]).map { |read, i| "[2]#{read.sub('INDEX', i.to_s)}" }
        safe = reads.product([0, -1]).map { |read, i| "[2]#{read.sub('INDEX', i.to_s)}" }
        more = [".shift", ".min { |a, b| a <=> b }", ".max { |a, b| a <=> b }", ".sample(random: Random.new)"]
        missing.concat(more.map { "[2].drop(1)#{_1}" })
        safe.concat(more.map { "[2]#{_1}" })
        %w[.dup .clone .dup.freeze .freeze.dup .clone.dup].each do |copy|
          missing.concat(["[2]#{copy}[1]", "[2].drop(1)#{copy}.first"])
          missing.concat(["[[1].pop(0).first]#{copy}[0]", "[[1].pop(0).first]#{copy}.first"])
          safe.concat(["[2]#{copy}[0]", "[2]#{copy}.first"])
        end
        missing << "label = 'caf\u00e9'; [2][1]"
        missing << "label = 'caf\u00e9'; return [2].at(-2)"
        safe << "[2][0]; { 1 => 2 }[1]"
        safe << "[2].drop(1)[0] || 0"
        %w[.first .last [0] [-1]].product(["", ".dup", ".clone"]).each do |read, outer|
          prefix = "row = [1]; rows = [row]#{outer}; item = rows#{read}"
          missing << "#{prefix}; row.clear; item#{read}"
          missing << "#{prefix}.dup; item.clear; item#{read}"
          missing << "#{prefix}.clone; item.clear; item#{read}"
          missing << "#{prefix}.dup; row.clear; item[1]"
          missing << "#{prefix}; item[1]"
          safe << "#{prefix}; item#{read}"
          safe << "#{prefix}.dup; row.clear; item#{read}"
          safe << "#{prefix}.clone; row.clear; item#{read}"
        end
        examples = missing + safe
        draft = examples.each_index.map { |i| "  def item#{i}: () -> Integer" }
        body = examples.map.with_index { |example, i| "  def item#{i}; #{example}; end" }
        File.write("sig/hand/picker.rbs", ["class Picker", *draft, "end"].join("\n"))
        File.write("lib/picker.rb", ["class Picker", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        assert_equal missing.each_index.map { _1 + 2 }, out.string.scan(/picker\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
        assert_includes out.string, "can the index be out of bounds?"
      end
    end
  end

  def test_draft_pick_returns_through_assignments_and_explicit_returns
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check 'lib'\n  signature 'sig'\nend\n")
        File.write("sig/sigfactory/picker.rbs", "class Picker\nend\n")
        examples = %w[first last sample min max].flat_map do |method|
          value = "[1].drop(1).#{method}"
          ["return #{value}", "v = #{value}; v", "v = #{value}", "v = #{value}; copy = v; return (copy)",
           "return #{value} if flag; 0", "v = #{value}; return v unless flag; 0", "if flag; #{value}; else; 0; end",
           "v = #{value}; return v if v; 0", "return [1].#{method} if flag; 0", "if flag; [1].#{method}; else; 0; end",
           "return [1].#{method}", "v = #{value}; v || 0", "v = [1].#{method}", "v = #{value}; v = 1; return v"]
        end
        draft = examples.each_index.map { |i| "  def item#{i}: (?bool) -> Integer" }
        body = examples.map.with_index { |example, i| "  def item#{i}(flag = true); #{example}; end" }
        File.write("sig/hand/picker.rbs", ["class Picker", *draft, "end"].join("\n"))
        File.write("lib/picker.rb", ["class Picker", *body, "end"].join("\n"))
        out = StringIO.new
        assert_equal 3, CheckHand.run(root, out, StringIO.new), out.string
        expected = examples.each_index.select { _1 % 14 < 7 }.map { _1 + 2 }
        assert_equal expected, out.string.scan(/picker\.rb:(\d+):\d+: Review Array#/).flatten.map(&:to_i).sort, out.string
      end
    end
  end

  def test_draft
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        FileUtils.mkdir_p(%w[lib sig/sigfactory sig/hand])
        File.write("Steepfile", "target :app do\n  check \"lib\"\n  signature \"sig\"\nend\n")
        File.write("lib/item.rb", "class Item\n  def label(n) = n.to_s\nend\n")
        File.write("lib/use.rb", "Item.new.label(1)\n")
        path = "sig/sigfactory/item.rbs"
        saved = "class Item\n  def label: (untyped) -> untyped\nend\n"
        File.write(path, saved)
        hand = "sig/hand/item.rbs"
        File.write(hand, "class Item\n  def label: (String) -> Integer\nend\n")
        out = StringIO.new
        err = StringIO.new
        assert_equal 1, CheckHand.run(root, out, err)
        assert_includes out.string, "lib/item.rb:"
        assert_includes out.string, "lib/use.rb:"
        assert_includes err.string, "Untyped and unseen calls"
        File.write(hand, "class Item\n  def label: (Integer) -> String\nend\n")
        assert_equal 0, CheckHand.run(root, StringIO.new, err)
        File.write("lib/item.rb", "class Item\n  def label(n) = n.to_s\n  alias_method :title, :label\nend\n")
        File.write(hand, "class Item\n  def label: (Integer) -> String\n  def title: (Integer) -> String\nend\n")
        out = StringIO.new
        err = StringIO.new
        assert_equal 3, CheckHand.run(root, out, err)
        assert_includes out.string, "no evidence collected for the result of Item#title"
        assert_includes err.string, "2 of 4"
        File.write(hand, "class Item\n  def label: (\n")
        assert_equal 2, CheckHand.run(root, StringIO.new, err)
        assert_equal saved, File.read(path)
        refute File.exist?(".sigfactory")
      end
    end
  end

  def test_optional_stub_parameters_leave_room_for_the_required_suffix
    hand = { "hand.rbs" => "class Parcel\n  def self.label: (?Integer, ?String, String?, Symbol, tag: String) -> String\nend\n" }
    trailing = {}
    CheckHand.draft_names(hand, trailing)
    claims = CheckHand.stub_claims(Sigfactory::HandLines.claims(hand), trailing)
    parameter = lambda do |position, args|
      call = Prism.parse("Parcel.label(#{args}, tag: 'paid')").value.statements.body.first
      CheckHand.stub_parameter(claims, "::Parcel.label", position, call)&.type
    end
    assert_nil parameter.call(0, "source")
    assert_equal "String?", parameter.call(0, "source, :box")
    assert_equal "Integer", parameter.call(0, "source, nil, :box")
    assert_equal "String?", parameter.call(1, "1, source, :box")
    assert_equal "String", parameter.call(1, "1, source, nil, :box")
    assert_equal "Symbol", parameter.call(3, "1, 'item', nil, source")
  end

  def test_first_stub_input_is_evaluated_before_later_arguments
    first = lambda do |source|
      call = Prism.parse(source).value.statements.body.first
      CheckHand.first_stub_input(call)&.slice
    end
    assert_equal "Parcel.label", first.call("Box.show(value: Parcel.label, **other)")
    assert_equal "Parcel.label", first.call("Box.show(Parcel.label, reset)")
    assert_nil first.call("Box.show(**other, value: Parcel.label)")
    assert_nil first.call("Box.show(key() => Parcel.label, **other)")
    assert_nil first.call("box.show(Parcel.label, reset)")
    assert_nil first.call("Box&.show(Parcel.label, reset)")
  end

  def test_fixed_neighbors_do_not_hide_the_only_replacement_argument
    argument = lambda do |source|
      call = Prism.parse("Parcel.render(#{source})").value.statements.body.first
      node, position = CheckHand.stub_argument(call)
      [node.slice, position] if node
    end
    assert_equal ["Parcel.label", 1], argument.call('{tags: ["sale"]}, Parcel.label')
    assert_equal ["label", "value"], argument.call('value: label, tags: ["sale"]')
    assert_equal ["Parcel.label", 0], argument.call("Parcel.label, 1.5")
    assert_nil argument.call("{tags: [reset]}, Parcel.label")
    assert_nil argument.call("value: label, tags: [*tags]")
    assert_nil argument.call("{**options}, Parcel.label")
    assert_nil argument.call("*items, Parcel.label")
    assert_nil argument.call("value: label, **options")
  end

  def test_keyword_syntax_can_supply_a_positional_hash_after_an_optional_argument
    hand = { "hand.rbs" => "class Parcel\n  def self.label: (?String?, Hash[Symbol, String]) -> String\nend\n" }
    trailing = {}
    CheckHand.draft_names(hand, trailing)
    claims = CheckHand.stub_claims(Sigfactory::HandLines.claims(hand), trailing)
    call = Prism.parse("Parcel.label(source, tag: 'paid')").value.statements.body.first
    _, position = CheckHand.stub_argument(call)
    assert_equal "String?", CheckHand.stub_parameter(claims, "::Parcel.label", position, call)&.type
    assert_equal "Hash[Symbol, String]", CheckHand.stub_parameter(claims, "::Parcel.label", 1, call)&.type
  end

  def test_test_arities_leave_the_mirrored_app_signature_intact
    Dir.mktmpdir do |root|
      Dir.mktmpdir do |dir|
        path = "sig/hand/parcel.rbs"
        draft = "class Parcel\n  def self.label: (?Integer, String) -> String\nend\n"
        FileUtils.mkdir_p(File.join(root, "sig/hand"))
        File.write(File.join(root, path), draft)
        hand = { path => draft }
        CheckHand.mirror(root, dir, hand)
        copy = File.join(dir, path)
        assert_equal draft, File.read(copy)
        CheckHand.with_test_arities(dir, hand) do |expanded|
          assert expanded
          assert_includes File.read(copy), "(String) -> String | (Integer, String) -> String"
          assert_equal draft, File.read(File.join(root, path))
        end
        assert_equal draft, File.read(copy)
      end
    end
  end

  def test_fixed_arities_keep_required_suffixes_and_keywords_in_the_copy
    draft = <<~RBS
      class Parcel
        @name: String?
        def self.label: (Integer, ?Symbol, ?bool, String, tag: String) -> String
        def self.rest: (?Integer, *String, String) -> String
        def self.simple: (String, ?Integer) -> String
      end
    RBS
    original = draft.dup
    copy = CheckHand.fixed_arities("hand.rbs", draft)
    assert_equal original, draft
    assert_equal draft.lines.drop(3), copy.lines.drop(3)
    assert_equal draft.lines[1], copy.lines[1]
    member = RBS::Parser.parse_signature(copy).last.first.members.fetch(1)
    assert_equal ["(Integer, String, tag: String) -> String",
                  "(Integer, Symbol, String, tag: String) -> String",
                  "(Integer, Symbol, bool, String, tag: String) -> String"],
                 member.overloads.map { _1.method_type.to_s }
  end
end
