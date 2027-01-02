# frozen_string_literal: true

require "test_helper"
require "sigfactory/current_attributes"

# The rule on made-up calls: an attribute's reader gives what
# every write of it passes, with nil, and stays untyped where a write may
# come in that the checker does not show.
class CurrentAttributesTest < Minitest::Test
  C = Sigfactory::CurrentAttributes
  P = Sigfactory::Parameters

  def call(name, type, reached:, kind: "typed", receiver: "const", line: 3)
    P::Call.new(path: "app/controllers/sessions_controller.rb", line:, name:, kind:, receiver:, receiver_type: "singleton(::Current)",
                reached:, arguments: [["lvar", type]], keywords: {}, spread: nil)
  end

  def attribute(open: nil) = C::Attribute.new(owner: "::Current", name: "shopper", open:)

  def decide(calls, names = [], attribute: self.attribute) = C.decide([attribute], calls, names, {}).map { [_1.singleton, _1.type, _1.reason] }

  def test_the_reader_gives_every_write_with_nil
    calls = [call("shopper=", "::Customer", reached: ["::Current.shopper="]), call("shopper=", "::Admin", reached: ["::Current#shopper="], receiver: "self")]
    assert_equal [[false, "::Admin | ::Customer | nil", nil], [true, "::Admin | ::Customer | nil", nil]], decide(calls)
  end

  # H11b: an untyped `attributes` whose value is only read cannot hand out
  # the store; one whose value is written into, or escapes, can.
  def test_an_attributes_value_that_is_only_read_closes_the_way_in
    text = <<~RUBY
      class Shelf
        def allowed?(node, name)
          permitted = node&.attributes || []
          permitted.include?(name)
        end

        def fill(node)
          node.attributes[:shopper] = 1
        end

        def hand(node) = keep(node.attributes)
      end
    RUBY
    assert_equal [["app/models/shelf.rb", 3]], C.read_only_lines("app/models/shelf.rb", text)
    typed = call("shopper=", "::Customer", reached: ["::Current.shopper="])
    untyped = P::Call.new(path: "app/models/shelf.rb", line: 3, name: "attributes", kind: "untyped", receiver: "lvar", receiver_type: nil, reached: [], arguments: [], keywords: {}, spread: nil)
    assert_includes decide([typed, untyped]).first.last, "may write attributes by key"
    assert_equal [[false, "::Customer | nil", nil], [true, "::Customer | nil", nil]],
                 C.decide([attribute], [typed, untyped], [], {}, read_only: [["app/models/shelf.rb", 3]]).map { [_1.singleton, _1.type, _1.reason] }
    assert_includes C.decide([attribute], [typed, untyped.with(line: 8)], [], {}, read_only: [["app/models/shelf.rb", 3]]).first.reason, "by key"
  end

  def test_a_way_in_the_checker_does_not_show_keeps_it_untyped
    typed = call("shopper=", "::Customer", reached: ["::Current.shopper="])
    assert_includes decide([typed, call("shopper=", "untyped", reached: [], kind: "untyped", line: 9)]).first.last, "could not resolve the call"
    set = call("set", "::Hash[::Symbol, ::Customer]", reached: ["::Current.set"])
    assert_includes decide([typed, set]).first.last, "by its name"
    assert_equal "::Admin | ::Customer | nil", decide([typed, set.with(arguments: [], keywords: { "shopper" => "::Admin" })]).first[1]
    assert_includes decide([typed, set.with(arguments: [], keywords: { "shopper" => "untyped" })]).first.last, "is untyped"
    assert_equal "::Customer | nil", decide([typed, set.with(arguments: [], keywords: { "seller" => "untyped" })]).first[1]
    elsewhere = set.with(name: "with", receiver_type: nil, reached: [], kind: "untyped")
    assert_includes decide([typed, elsewhere]).first.last, "by its name"
    assert_includes decide([typed, elsewhere.with(arguments: [], keywords: { "shopper" => "::Admin" })]).first.last, "by its name"
    assert_equal "::Customer | nil", decide([typed, elsewhere.with(arguments: [], keywords: { "wait" => "::Integer" })]).first[1]
    assert_includes decide([typed, call("attributes=", "::Hash[::Symbol, ::Customer]", reached: ["::Current.attributes="])]).first.last, "by key"
    assert_includes decide([call("shopper=", "untyped", reached: ["::Current.shopper="])]).first.last, "is untyped"
    named = P::Name.new(path: "lib/tasks/seed.rake", line: 2, owner: nil, name: "shopper=", how: "symbol", passes: nil, around: nil)
    assert_includes decide([typed], [named]).first.last, "something may write it by that name"
    assert_includes decide([typed], attribute: attribute(open: "Current defines shopper= itself")).first.last, "defines shopper= itself"
    assert_includes decide([]).first.last, "no call the checker read writes shopper"
    # A send by a name that is a value, on any receiver, may write it only
    # with one argument: with none, the writer raises before it writes.
    sent = ->(arguments) { P::Call.new(path: "app/models/shelf.rb", line: 4, name: "send", kind: "untyped", receiver: "lvar", receiver_type: nil, reached: [], arguments:, keywords: {}, spread: nil) }
    assert_nil decide([typed, sent.([["lvar", "untyped"]])]).first.last
    assert_includes decide([typed, sent.([["lvar", "untyped"], ["lvar", "::Customer"]])]).first.last, "names its method at run time"
  end

  # A type of the rounds names a mark, and what is written next does not.
  def test_a_value_read_from_another_attribute_is_of_its_class
    marked = call("shopper=", "((::Customer & ::Sigfactory::_CurrentHeld_Current_guest) | nil)", reached: ["::Current.shopper="])
    decided = C.decide([attribute], [marked], [], {}, plain: ->(type) { Sigfactory::Workspace.current_plain(type) })
    assert_equal ["::Customer | nil"], decided.map(&:type).uniq
  end

  # A record that `create!` gives is written with the interface of a record
  # before its save, and the mark goes beside that too.
  def test_a_new_record_and_a_found_one_are_both_values_a_reader_holds
    type = "::Session | ::Session & ::Session::_Unsaved | nil"
    row = Sigfactory::Results::Decision.new(owner: "::Current", name: "session", singleton: true, type:, reason: nil, pure: false, steady: false, takes: nil)
    rows, marks = Sigfactory::Workspace.current_hidden([row])
    held = "::Sigfactory::_CurrentHeld_Current_session"
    assert_equal ["((::Session & #{held}) | (::Session & ::Session::_Unsaved & #{held}) | nil)"], rows.map(&:type)
    assert_match(/interface _CurrentHeld_Current_session/, marks)
    assert_equal "(::Session | ::Session & ::Session::_Unsaved | nil)", Sigfactory::Workspace.current_plain(rows.first.type)
    # An interface that is not the record's own is no value of a class.
    other = row.with(type: "::Session & ::Shopper::_Unsaved | nil")
    assert_equal [[], ""], Sigfactory::Workspace.current_hidden([other])
  end

  def test_what_the_texts_say_of_a_class
    said = lambda do |body|
      C.stated(["class Current < ActiveSupport::CurrentAttributes\n#{body}\nend\n"]).fetch("Current") { return [[], []] }.then { [_1.names.to_a, _1.handing.to_a] }
    end
    assert_equal [%w[shopper visit], []], said.("attribute :shopper, :visit")
    assert_equal [%w[shopper], %w[shopper]], said.("attribute :shopper\ndef shopper=(one)\n  super\n  self.visit = one\nend")
    assert_equal [[], %w[shopper]], said.("def shopper=(one) = super(one)")
    # A check that raises or does nothing may stand ahead of it.
    ["raise unless Shopper === one", "raise TypeError unless one.nil? || one.is_a?(Shopper)", "raise ArgumentError, \"no\" if !(Shopper === one)\nraise if one.nil?"].each { |line| assert_equal [[], %w[shopper]], said.("def shopper=(one)\n  #{line}\n  super\nend"), line }
    ["return unless Shopper === one", "raise(one.message) unless Shopper === one", "raise unless one.valid?", "raise unless Shopper === one\n  self.other = 1", "raise unless Shopper === (one = 1)"].each { |line| assert_empty said.("def shopper=(one)\n  #{line}\n  super\nend").last, line }
    # A default is a value too, and so is what a writer makes of its own.
    ["attribute :shopper, default: 1", "attribute(*NAMES)", "attributes :shopper"].each { |line| assert_empty said.(line).first, line }
    ["def shopper=(one)\n  super(one.to_s)\nend", "def shopper=(one)\n  one = 1\n  super\nend", "def shopper=(one)\n  super\n  super(1)\nend", "def shopper=(one)\n  super if one\nend", "def shopper=(one)\nend",
     "def shopper=(one, two = 1)\n  super(one)\nend", "def self.shopper=(one)\n  super\nend", "def shopper=(one) = super\ndef shopper=(one) = 1"].each { |line| assert_empty said.(line).last, line }
  end

  def test_what_may_reach_the_one_instance_opens_the_class
    head = "class Current < ActiveSupport::CurrentAttributes\n  attribute :shopper\n"
    loose = ->(**texts) { C.loose(texts.transform_keys(&:to_s), { "Current" => Set["shopper", "shopper=", "shop"] })["Current"] }
    ["Current.shopper", "Current.shopper = 1", "Current.set(shopper: 1) { go }", "Current.shop", "Current.reset", "Current::LIMIT", "\"Current\"", "@output_buffer.safe_append='<h2>Current</h2> (Current: '.freeze", "\"Current password\"",
     "if late\n  Current.reset\nend", "Current.after_reset { self.shopper = 1 }", "Current.resets { Time.zone = nil }", "def go\n  Current.reset\n  1\nend",
     "ActiveStorage::Current.set(url_options: {}) { go }", "ActiveSupport::CurrentAttributes.reset_all"].each { |line| assert_nil loose.(a: line), line }
    ["Current.shopper ||= 1", "Current.shopper &&= 1", "Current.shopper += 1", "Current.shopper, one = 1, 2", "Current.instance", "Current.attributes", "keep(Current)", "one = Current", "Current.reset[:shopper] = 1", "one = Current.reset", "Current.class_eval { attribute :shopper, default: 1 }", "Current.prepend(Loud)",
     "Current.define_method(\"shop\#{1}\") { 1 }", "class Low < Current\nend", "[Current].each { _1.instance }", "Current.send(:shopper)", "Current.stubs(:shopper)", "Current.set(shopper: 1, &:instance)", "Current.shopper(&Current)",
     "ActiveSupport::CurrentAttributes.descendants.each { go(_1) }", "@output_buffer.safe_append='- Current.shopper = 1'.freeze", "page.safe_append='<h2>Current</h2>'", "::Current.instance"].each { |line| assert_includes loose.(a: line).to_s, "line 1 of a", line }
    ["eval(\"Current.shopper = 1\")", "eval(\"one = Current if late\")", "eval <<~CODE\n  Current.shopper = \#{one}\nCODE", "one = (Current.reset)", "def clean\n  Current.reset\nend", "one = if late\n  Current.reset\nend",
     "go { Current.reset }", "one = begin\n  Current.reset\nrescue StandardError\n  1\nend"].each { |text| assert loose.(a: text), text }
    # A write in a page counts where the checker does not show its calls.
    # The value of a hook of the tests, which no code but the framework runs.
    test = ->(text, other = "") { C.loose({ "test/a_test.rb" => text, "app/b.rb" => other }, { "Current" => Set["shopper"] })["Current"] }
    ["def teardown\n  Current.reset\nend", "setup { Current.reset }", "def setup\n  super\n  Current.reset\nend"].each do |text|
      assert_nil test.(text), text
      assert loose.(a: text), text
    end
    ["def setup = yield", "def setup(&one) = one.call", "one = setup", "setup.store(:shopper, 1)", "def setup\n  one = super\nend", "define_method(:setup) { 1 }", "it.send(:setup)", "alias_method :kept, :setup"].each { |text| assert test.("setup { Current.reset }", text), text }
    ["Current.after_reset { @attributes[:shopper] = 1 }", "Current.resets { keep(self) }", "Current.before_reset(-> { attributes.clear })", "Current.before_reset(one)"].each { |text| assert loose.(a: text), text }
    assert_nil C.loose({ "a" => "Current.shopper" }, { "Current" => Set["shopper"] }, unread: Set["a"])["Current"]
    ["Current.shopper = 1", "Current.set(shopper: 1) { go }"].each { |text| assert C.loose({ "a" => text }, { "Current" => Set["shopper", "shopper="] }, unread: Set["a"])["Current"], text }
    # A path names another class, but where Object may stand before it.
    assert_nil loose.(a: "ActiveStorage::Current.url_options = {}\nkeep(ActiveStorage::Current)", b: "X.const_set(:Box, 1)")
    ["Object::Current.instance", "Top = Object\nTop::Current.instance", "Object.const_set(:Top, Object)\nTop::Current.instance",
     "Object.const_set(\"T\" + \"op\", Object)\nTop::Current.instance", "Top, Other = Object, 1\nTop::Current.instance"].each { |text| assert loose.(a: text), text }
    ["def shop = Account.first", "def shopper=(one)\n  super\n  self.other = one.name\nend", "resets { self.shopper = nil }", "delegate :name, to: :shopper", "private", "def self.shop = new_shop"].each { |body| assert_nil loose.(a: "#{head}#{body}\nend"), body }
    ["def shop = attributes[:shopper] = 1", "delegate :store, to: :reset", "delegate :store, to: :attributes", "delegate :store, to: \"reset.itself\"", "delegate :store, to: one", "delegate :store, **one", "def shop = instance_values[\"attributes\"]", "def shop = self", "def shop = keep(self)", "def shop = @attributes", "include Loud", "class << self\nend", "define_method(:shop) { 1 }", "def shop = send(\"shopper=\", 1)", "def shop = reset", "def shop = reset.store(:shopper, 1)",
     "resets { attributes.clear }"].each { |body| assert_includes loose.(a: "#{head}#{body}\nend").to_s, "line 3 of a may reach", body }
  end

  def test_an_untyped_call_of_attributes_that_cannot_write_them
    read = ->(line, own = Set.new) { C.read_only_lines("a", line, own).map(&:last) }
    ["one.attributes.slice(:shopper)", "one.attributes.except(:a).merge(b: 1)", "assert_equal [], one.attributes", "assert_not_includes one.attributes, 1"].each { |line| assert_equal [1], read.(line), line }
    ["one.attributes.to_h", "one.attributes.tap { _1 }", "keep one.attributes", "one.attributes", "one.attributes = {}", "[one.attributes]", "it.assert_equal 1, one.attributes", "attributes.clear", "self.attributes = {}"].each { |line| assert_empty read.(line), line }
    assert_empty read.("assert_equal [], one.attributes", Set["assert_equal"])
    ["class Shelf\n  def fill\n    self.attributes = {}\n  end\nend", "module Shelf\n  private def fill\n    attributes[:a] = 1\n  end\nend"].each { |text| assert_equal [3], read.(text), text }
    ["class Object\n  def fill\n    self.attributes = {}\n  end\nend", "class Shelf\n  def fill\n    one.instance_eval { self.attributes = {} }\n  end\nend", "class Shelf\n  def (it).fill\n    self.attributes = {}\n  end\nend",
     "class Shelf\n  one.class_eval do\n    def fill = attributes[:a] = 1\n  end\nend"].each { |text| assert_empty read.(text), text }
  end

  def test_the_signature_a_rename_tool_reads
    text = <<~RBS
      class ::Current < ::ActiveSupport::CurrentAttributes
        @seen: untyped
        def shopper: () ?{ (?) -> untyped } -> untyped
        def label: () -> untyped
                 | (untyped) -> untyped
        %a{forwards_to: ::Current#shopper} def self.shopper: () ?{ (?) -> untyped } -> untyped
      end
      class ::Desk
        def shopper: () -> untyped
      end
    RBS
    row = ->(name, singleton) { Sigfactory::Results::Held.new(owner: "::Current", name:, singleton:, type: "(::Customer | nil)") }
    wanted = text.sub("@seen: untyped", "@seen: (::Customer | nil)").sub("def shopper: () ?{ (?) -> untyped } -> untyped", "def shopper: () ?{ (?) -> untyped } -> (::Customer | nil)")
      .sub("def self.shopper: () ?{ (?) -> untyped } -> untyped", "def self.shopper: () ?{ (?) -> untyped } -> (::Customer | nil)")
    assert_equal wanted, C.signed(text, [row.("shopper", false), row.("shopper", true), row.("@seen", false), row.("label", false)])
    assert_nil C.signed(text, [row.("other", false)])
  end
end
