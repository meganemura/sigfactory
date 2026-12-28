# frozen_string_literal: true

require "test_helper"

# The reads of a test that follow the write of its class's `setup`: the rule
# on texts alone, and the check of a booted shop.
class SetUpTest < Minitest::Test
  def written(body, known: ["@order"], **more)
    Sigfactory::SetUp.new("class OrderTest < ActiveSupport::TestCase\n#{body}end\n", ->(owner, name) { owner == "OrderTest" && known.include?(name) }, **more).written
  end

  def in_class(body) = "class OrderTest < ActiveSupport::TestCase\n#{body}end\n"

  WRITE = "  def setup\n    @order = Order.new\n  end\n"

  def test_a_shared_setup_can_replace_the_constructor_or_the_helper
    stubbed = ->(text, rspec = false) { Sigfactory::SetUp.helper_stubbed?([text], "meter", "Parcel::Meter", rspec:) }
    assert stubbed.call("setup { Meter.stubs(:new) }")
    assert stubbed.call("def setup; stub(:meter, nil); end")
    assert stubbed.call("Meter.define_singleton_method(:allocate) { nil }")
    assert stubbed.call("stub_const(Parcel, :Meter, replacement)")
    assert stubbed.call('stub_const("Parcel::Meter", replacement)')
    assert stubbed.call("Meter.stub(name, nil)")
    assert stubbed.call("allow(Meter).to receive(:new)", true)
    refute stubbed.call("receive(data)")
    refute stubbed.call("<%= receive(data) %>")
    assert stubbed.call("<%= receive(data) %>", true)
    refute stubbed.call("Meter.stubs(:default)")
    refute stubbed.call("stub_const(Parcel, :Other, replacement)")
  end

  def test_erb_prose_does_not_replace_a_helper_but_a_tag_can
    stubbed = lambda do |text|
      sources = Sigfactory::SetUp.helper_sources("app/views/show.html.erb" => text)
      Sigfactory::SetUp.helper_stubbed?(sources, "status", "Group", rspec: true)
    end
    refute stubbed.call("<p>Did you receive it?</p><%= 'yes' %>")
    refute stubbed.call("<%= 'receive' %>")
    assert stubbed.call("<% allow(self).to receive(:status) %>")
    assert stubbed.call("<%= receive(name) %>")
    assert stubbed.call("<% receive(name)")
  end

  def test_a_literal_helper_has_no_constructor_to_replace
    stubbed = ->(text) { Sigfactory::SetUp.helper_stubbed?([text], "status", "Group", rspec: true, constructor: false) }
    refute stubbed.call("allow(Meter).to receive(:new)")
    refute stubbed.call("Meter.stubs(:allocate)")
    assert stubbed.call("allow(self).to receive(:status)")
    assert stubbed.call("allow(self).to receive(name)")
  end

  def test_the_constructor_must_be_ordinary_on_the_parent_as_well
    method = Struct.new(:name, :singleton)
    space = Struct.new(:kind, :superclass, :extends, :defined_methods)
    child = space.new("class", "Parent", [], [])
    parent = space.new("class", nil, [], [])
    facts = { "Child" => child, "Parent" => parent }
    def facts.namespace(name) = self[name]

    assert Sigfactory::SetUp.ordinary_new?(facts, "Child")
    refute Sigfactory::SetUp.ordinary_new?(facts, "Absent")
    refute Sigfactory::SetUp.ordinary_new?(facts, "Child", job: true)
    parent.superclass = "ActiveJob::Base"
    assert Sigfactory::SetUp.ordinary_new?(facts, "Child", job: true)
    refute Sigfactory::SetUp.ordinary_new?(facts, "Child")
    parent.defined_methods << method.new("new", true)
    refute Sigfactory::SetUp.ordinary_new?(facts, "Child", job: true)
    parent.defined_methods.clear
    parent.superclass = nil
    parent.defined_methods << method.new("new", true)
    refute Sigfactory::SetUp.ordinary_new?(facts, "Child")
    parent.defined_methods.clear
    parent.extends << "Factory"
    refute Sigfactory::SetUp.ordinary_new?(facts, "Child")
    parent.extends.clear
    parent.superclass = "Child"
    refute Sigfactory::SetUp.ordinary_new?(facts, "Child")
  end

  def test_an_integration_test_only_supplies_literal_helpers
    text = in_class("def state = 'paid'\ndef order = Order.new\n").sub("ActiveSupport::TestCase", "ActionDispatch::IntegrationTest")
    assert_equal ["state"], Sigfactory::SetUp.helper_values(text).map { _1[1] }
    assert_empty Sigfactory::SetUp.helper_values(text.sub("ActionDispatch::IntegrationTest", "ApplicationSystemTestCase"))
    assert_empty Sigfactory::SetUp.helper_values(text.sub("def state", "attr_reader :state\ndef state"))
  end

  def test_only_plain_quoted_helper_strings_are_copied
    read = ->(expr) { Sigfactory::SetUp.helper_values(in_class("def state = #{expr}\n")) }
    [%q{'paid'}, %q{'paid!'}, %q{"not paid?"}, %q{""}].each { |expr| assert_equal [expr], read.call(expr).map { _1.last.slice } }
    [%q{"#{other}"}, %q{"a\nb"}, "%q[paid]", "'paid'.dup"].each { |expr| assert_empty read.call(expr), expr }
    assert_empty Sigfactory::SetUp.helper_values(in_class("def state(value) = 'paid'\n"))
  end

  def test_only_fixed_collection_helpers_keep_their_shape
    shape = lambda do |body|
      rows = Sigfactory::SetUp.helper_values(in_class("def options = #{body}\n"))
      Sigfactory::SetUp.collection_shape(rows.first.last) if rows.one?
    end
    assert_equal "[untyped, untyped]", shape.call("[first, second]")
    assert_equal '{ :label => untyped, "code" => untyped }', shape.call('{ label: name, "code" => 1 }')
    ["[]", "{}", "[*names]", "{ **options }", "{ name => 1 }", "{ a: 1, a: 2 }", "[items.map { break 1 }]"].each do |body|
      assert_nil shape.call(body), body
    end
  end

  def test_only_decimal_integer_literals_can_be_copied_to_a_signature
    read = ->(expr) { Sigfactory::SetUp.helper_values(in_class("def count = #{expr}\n")) }
    %w[0 12 -3].each { |expr| assert_equal [expr], read.call(expr).map { _1.last.slice } }
    %w[012 0x10 1_000 1+2].each { |expr| assert_empty read.call(expr) }
    assert_empty Sigfactory::SetUp.helper_values(in_class("def count(value) = 12\n"))
    assert_empty Sigfactory::SetUp.helper_values(in_class("def self.count = 12\n"))
  end

  def test_only_a_single_nil_in_an_unreplaced_argumentless_helper
    read = ->(source) { Sigfactory::SetUp.helper_values(in_class(source + "\n")) }
    assert_equal [["OrderTest", "missing"]], read.call("def missing = nil").map { |owner, name, _| [owner, name] }
    ["def missing(value) = nil", "def missing = value || nil", "def missing; work; nil; end",
     "def missing = nil; def missing = 'paid'", "def missing = nil; alias missing other",
     "def missing = nil; test('status') { stub(:missing, 'paid') }"].each do |source|
      assert_empty read.call(source), source
    end
  end

  def test_only_a_delegate_replacing_a_zero_argument_helper_needs_both_shapes
    read = ->(body) { Sigfactory::SetUp.replaced_helpers(in_class(body + "\n")) }
    helper = "def strip = Object.new"
    forward = "delegate :strip, to: :source"
    assert_equal [["OrderTest", "strip"]], read.call("#{helper}; #{forward}")
    assert_empty read.call("#{forward}; #{helper}")
    assert_empty read.call("#{helper}; #{forward}, prefix: true")
    assert_empty read.call("def strip(...) = Object.new; #{forward}")
    assert_empty read.call("def self.strip = Object.new; #{forward}")
    assert_empty read.call("#{helper}; delegate :other, to: :source")
    assert_empty Sigfactory::SetUp.replaced_helpers("class OrderTest; #{helper}; #{forward}; end")
  end

  def test_a_setup_value_can_reach_the_first_singleton_definition
    body = <<~RUBY
      def setup
        @order = Order.new
      end
      test "status" do
        def @order.status = 1
      end
    RUBY
    read = ->(text) { Sigfactory::SetUp.helper_values(in_class(text), setup: ->(name, block) { !block && name == "@order" }) }
    assert_equal ["@order"], read.call(body).map { _1[1] }
    assert_empty Sigfactory::SetUp.helper_values(in_class(body))
    again = body + "test 'read' do\n  @order.status\nend\n"
    assert_equal ["@order"], read.call(again).map { _1[1] }
    assert_empty read.call(again.sub("@order.status\n", "@order = other\n"))
    assert_empty read.call(again.sub("@order.status\n", "other.instance_eval { @order.status }\n"))
    assert_empty read.call(again.sub("@order.status\n", "@order ||= other\n"))
    callback = body.sub("def setup", "setup do")
    assert_empty read.call(callback)
    job = in_class(body).sub("ActiveSupport", "ActiveJob")
    assert_equal ["@order"], Sigfactory::SetUp.helper_values(job, setup: ->(_, _) { true }).map { _1[1] }
    assert_empty Sigfactory::SetUp.helper_values(job.sub("ActiveJob", "Custom"), setup: ->(_, _) { true })
    assert_empty Sigfactory::SetUp.helper_values(in_class("def order = Order.new\n").sub("ActiveSupport", "ActiveJob"))
    allowed = ->(text) { Sigfactory::SetUp.helper_values(in_class(text), setup: ->(name, block) { block && name == "@order" }) }
    assert_equal ["@order"], allowed.call(callback).map { _1[1] }
    assert_empty allowed.call(callback.sub("setup do", "setup if: :ready? do"))
    assert_empty allowed.call(callback.sub("setup do", "setup do |test|"))
    [body.sub("Order.new", "Order.new if ready"), body.sub("def @", "reload; def @"),
     body.sub("Order.new", "Order.new; reset"), body + "setup { reset }\n",
     body + "def after_setup = reset\n", body + "test('other') { @order = nil }\n",
     body + "def setup = nil\n", body.sub("def @order", "def @other")].each do |text|
      assert_empty read.call(text), text
    end
  end

  def test_setup_assignments_match_only_the_leading_singleton_definitions
    body = <<~RUBY
      def setup
        @order = Order.new
        @job = Job.new
      end
      test "status" do
        def @order.status = 1
        def @job.label = 2
      end
    RUBY
    read = ->(text) { Sigfactory::SetUp.helper_values(in_class(text), setup: ->(_, _) { true }).map { _1[1] } }
    assert_equal %w[@order @job], read.call(body)
    assert_equal ["@order"], read.call(body.sub("def @job", "reset; def @job"))
    assert_empty read.call(body.sub("Order.new", "Order.new if ready"))
    assert_empty read.call(body.sub("Order.new", "Order.new { break other }"))
    assert_empty read.call(body.sub("def @order", "def @other"))
    lookup = body.sub("Order.new", "Order.first")
    assert_equal ["@job"], read.call(lookup)
    job_only = Sigfactory::SetUp.helper_values(in_class(lookup), setup: ->(name, _) { name == "@job" })
    assert_equal ["@job"], job_only.map { _1[1] }
    assert_empty Sigfactory::SetUp.helper_values(in_class(lookup), setup: ->(name, _) { name == "@order" })
    assert_equal ["@job"], read.call(lookup + "private\ndef label = 'ok'\n")
    assert_empty read.call(lookup + "private\ndef after_setup = reset\n")
    assert_empty read.call(lookup + "private\ndef setup = reset\n")
    assert_empty read.call(lookup + "test 'again' do\n  @job = nil\nend\n")
  end

  def test_only_a_fresh_singleton_receiver_keeps_the_constructor_result
    read = ->(body) { Sigfactory::SetUp.helper_values(in_class("test 'result' do\n#{body}\nend\n")) }
    pair = "@parcel = Parcel.new\ndef @parcel.label = 12"
    assert_equal ["@parcel"], read.call(pair).map { _1[1] }
    [pair.sub("Parcel.new", "Parcel.new(1)"), pair.sub("Parcel.new", "Parcel.new { break other }"),
     pair.sub("def @parcel", "def @other"), pair.sub("def", "change; def"), pair + "\n@parcel = other",
     pair + "\nread(@parcel)", pair.sub("Parcel.new", "Parcel&.new")].each do |body|
      assert_empty read.call(body), body
    end
    assert_empty Sigfactory::SetUp.helper_values(in_class("test('a') { #{pair} }\ntest('b') { @parcel = other }\n"))
  end

  def test_constructor_helpers_exclude_replacements_and_early_exits
    helper = "def meter = Parcel::Meter.new"
    rows = Sigfactory::SetUp.helper_values(in_class(helper + "\n"))
    assert_equal [["OrderTest", "meter"]], rows.map { |owner, name, _| [owner, name] }
    ["def meter = Parcel.new { break 1 }", "def meter = Parcel.new if true",
     "def meter; return 1 if flag; Parcel.new; end", "def meter = Parcel&.new",
     helper + "; attr_reader :meter", helper + "; attr_accessor :other, 'meter'",
     helper + "; delegate :meter, to: :source", helper + "; class_attribute :meter",
     helper + "; attr :meter", helper + "; attr_reader computed_name",
     helper + "; alias meter other", helper + "; define_method(:meter) { nil }",
     helper + "; def meter = nil", helper + "; test('x') { stub(:meter, nil) }",
     helper + "; test('x') { Parcel::Meter.stubs(:new) }"].each do |source|
      assert_empty Sigfactory::SetUp.helper_values(in_class(source + "\n")), source
    end
    assert_equal 1, Sigfactory::SetUp.helper_values(in_class(helper + "; attr_reader :other; attr_writer :meter\n")).size
    text = "class Parcel::OrderTest < ActiveSupport::TestCase; end"
    assert Sigfactory::SetUp.single_helper_owner?([text, in_class("")], "Parcel::OrderTest")
    refute Sigfactory::SetUp.single_helper_owner?([text, text], "Parcel::OrderTest")
    refute Sigfactory::SetUp.single_helper_owner?([text, "class Mine < Parcel::OrderTest; end"], "Parcel::OrderTest")
  end

  def test_only_a_single_created_record_can_supply_the_helper_class
    read = ->(body) { Sigfactory::SetUp.helper_values(in_class("def buyer = #{body}\n")) }
    assert_equal 1, read.call("Customer.create!(name: 'Aki')").size
    assert_empty read.call("Customer.create!([{ name: 'Aki' }])")
    assert_empty read.call("Customer.create!(*records)")
    assert_empty read.call("Customer.create!(name: 'Aki') { break nil }")
    assert_empty read.call("Customer&.create!(name: 'Aki')")
    assert_empty read.call("group.customers.create!(name: 'Aki')")
  end

  def test_qualified_test_classes_can_share_a_last_name_without_sharing_helpers
    owner = "Parcel::OrderTest"
    first = "class Parcel::OrderTest < ActionDispatch::IntegrationTest; def options = { key: 1 }; end"
    second = <<~RUBY
      class Parcel::Admin::OrderTest < ActionDispatch::IntegrationTest
        setup { sign_in }
        test("show") { get order_path }
      end
    RUBY
    unique = ->(text) { Sigfactory::SetUp.single_helper_owner?([first, text], owner, helper: "options") }
    assert unique.call(second)
    refute unique.call(second.sub("Admin::", ""))
    refute unique.call(second.sub("order_path", "options"))
    refute unique.call(second.sub("setup { sign_in }", "attr_reader :options"))
    refute unique.call(second.sub("setup { sign_in }", "include AdminHelpers"))
    refute unique.call(second.sub("sign_in", "define_singleton_method(key) { nil }"))
    refute unique.call(second.sub("ActionDispatch::IntegrationTest", "Parcel::OrderTest"))
    refute unique.call(second.sub("Parcel::Admin::OrderTest", "::Parcel::OrderTest"))
  end

  def test_a_helper_returning_one_constructor_call
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\nSigfactory.infer_types = false\n", mode: "a")
      File.write(File.join(dir, "app/services/parcel_meter.rb"), <<~RUBY)
        class ParcelMeter
          def weight = 1
        end
      RUBY
      File.write(File.join(dir, "app/models/draft_contact.rb"), <<~RUBY)
        class DraftContact < ApplicationRecord
          self.table_name = "customers"
        end
      RUBY
      File.write(File.join(dir, "test/parcel_meter_test.rb"), <<~RUBY)
        require "test_helper"
        class ParcelMeterTest < ActiveSupport::TestCase
          def meter = ParcelMeter.new
          def other
            return "text" if rand > 0.5
            ParcelMeter.new
          end
          test "weight" do
            copy = meter
            copy.weight
            copy.weigth
            other.upcase
          end
          def unsaved_contact = DraftContact.new
          test "a new record" do
            draft = unsaved_contact
            draft.nme
          end
          def extended_customer = Customer.new
          test "an extended class" do
            extended_customer.nme
          end
          def reading = ParcelMeter.new
          attr_reader :reading
          def setting = ParcelMeter.new
          attr_accessor :setting
          test "attribute methods replace the constructors" do
            @reading = "text"
            copy = reading
            copy.upcase
            self.setting = "text"
            setting.upcase
          end
        end
        class ReplacementTest < ActiveSupport::TestCase
          def strip = ParcelMeter.new
          def source = "text"
          delegate :strip, to: :source
          def caption = ParcelMeter.new
          class_attribute :caption, default: "text"
          test "Rails methods replace the constructors" do
            strip.upcase
            caption.upcase
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/parcel_meter_test.rb")
      assert_match(/parcel_meter_test\.rb:11:.*ParcelMeter.*weigth/, out, err)
      refute_match(/parcel_meter_test\.rb:(10|12):/, out, err)
      assert_match(/parcel_meter_test\.rb:17:.*DraftContact.*_Unsaved.*nme/, out, err)
      signature = File.read(File.join(dir, "sig/sigfactory/parcel_meter_test.rbs"))
      refute_match(/parcel_meter_test\.rb:(21|30|32|36|42|43):/, out, err)
      assert_match(/def unsaved_contact: .* -> untyped$/, signature)
    end
  end

  def test_a_second_write_rules_out_a_fixture_lookup
    set = "@order = orders(:paid)\n"
    assert_equal ["@order"], Sigfactory::SetUp.lookups(set + "@orders = []").keys
    ["@order = nil", "@order ||= other", "@order &&= nil", "@order += 1", "@order, value = pair",
     "attr_writer :order", "instance_variable_set(key, value)"].each do |change|
      assert_empty Sigfactory::SetUp.lookups(set + change), change
    end
    ["orders(key)", "orders(:first, :second)", "other.orders(:paid)", "orders(:paid) { 1 }"].each do |other|
      assert_empty Sigfactory::SetUp.lookups("@order = #{other}"), other
    end
    inside = in_class("test 'one' do\n  #{set}  @order.save\nend\n")
    assert_nil Sigfactory::SetUp.new(inside, ->(_, _) { true }).narrowed({ ["OrderTest", "@order"] => "::Order" })
  end

  def test_a_replaced_setup_cannot_guarantee_a_fixture
    setup = "def setup; @order = orders(:paid); end\n"
    assert_equal ["@order"], Sigfactory::SetUp.lookups(in_class(setup)).keys
    assert_empty Sigfactory::SetUp.lookups(in_class(setup + "def setup; end\n"))
    ["class << self; def setup(&block); end; end", "module Helpers; def setup; end; end",
     "def before_setup; end", "def run_callbacks(*); end", "reset_callbacks(:setup)"].each do |other|
      refute Sigfactory::SetUp.fixture_callbacks?([in_class(setup), other]), other
    end
    assert Sigfactory::SetUp.fixture_callbacks?([in_class(setup), "class Other; def setup; end; end"])
    ["attr_writer(\n :order\n)", "attr_accessor(*fields)", "attr_writer name"].each do |other|
      assert Sigfactory::SetUp.open_write?(["module Helper; #{other}; end"], "@order", Set.new), other
    end
  end

  def test_setup_blocks_can_be_skipped_by_an_earlier_callback
    [":abort", ":'abort'", ':"abort"', ':"ab\\x6frt"', "%s[abort]", "tag", ':"#{tag}"'].each do |tag|
      before = "set_callback(:setup, :before, prepend: true) { throw #{tag} }"
      refute Sigfactory::SetUp.blocks_run?("test/callback.rb" => in_class(before)), before
      refute Sigfactory::SetUp.blocks_run?("lib/helper.rb" => "def cancel; Kernel.throw(#{tag}); end"), tag
    end
    ["send(:throw, :abort)", 'send(:"thr\\x6fw", tag)', 'method("thr" "ow").call(tag)',
     "set_callback(:setup, :before, :cancel)", "set_callback(event, :before, :cancel)",
     "setup { stop(:'abort') }"].each do |code|
      refute Sigfactory::SetUp.blocks_run?("test/callback.rb" => code), code
    end
    assert Sigfactory::SetUp.blocks_run?("test/models/order_test.rb" => in_class("setup { @order = orders(:paid) }"))
    assert Sigfactory::SetUp.blocks_run?("lib/tool.rb" => 'abort "failed"', "test/script.rb" => '"throw new Error()"', "lib/note.rb" => "# throw :abort")
    assert Sigfactory::SetUp.blocks_run?("app/order.rb" => "set_callback(:save, :before, :cancel)")
    assert Sigfactory::SetUp.blocks_run?("test/fixtures/orders.yml" => 'paid: { title: "a\nb" }', "app/view.erb" => "<%= abort %>")
    refute Sigfactory::SetUp.blocks_run?("test/broken.rb" => "throw(")
  end

  def test_indirect_replacement_of_a_setup_callback
    ["define_method(\n :setup) {}", 'alias_method("set" "up", :nothing)',
     "attr_reader :setup", "define_method(name) {}", "def  self.setup(&block); end",
     "undef_method(\n :before_setup)", "remove_method(callback)",
     'send(:define_method, :before_setup) {}', "alias run_callbacks nothing"].each do |code|
      refute Sigfactory::SetUp.fixture_callbacks?([in_class(WRITE), in_class(code)]), code
    end
    assert Sigfactory::SetUp.fixture_callbacks?([in_class(WRITE), "define_singleton_method(:read) {}; remove_method(:read)"])
  end

  def test_only_attribute_macros_on_a_known_unrelated_class_are_harmless
    source = "class Shipping; attr_accessor *fields; end"
    outside = Set["Shipping"]
    refute Sigfactory::SetUp.fixture_callbacks?([source])
    assert Sigfactory::SetUp.fixture_callbacks?([source], outside:)
    refute Sigfactory::SetUp.fixture_callbacks?([source.sub("class", "module")], outside:)
    refute Sigfactory::SetUp.fixture_callbacks?([source.sub("attr_", "other.attr_")], outside:)
    refute Sigfactory::SetUp.fixture_callbacks?([source + "; define_method(name) {}"], outside:)
    assert Sigfactory::SetUp.fixture_callbacks?([source.sub("*fields", ":setup")], outside:)
    assert Sigfactory::SetUp.fixture_callbacks?(["class Tool; attr_reader :options, :setup; end"])
    refute Sigfactory::SetUp.fixture_callbacks?(["module Tool; attr_reader :setup; end"])
    refute Sigfactory::SetUp.fixture_callbacks?(["class Tool; attr_reader :before_setup; end"])
    assert_empty Sigfactory::SetUp.lookups(in_class("def setup; @order = orders(:paid); end\nattr_reader :setup\n"))
  end

  def test_a_parent_can_replace_a_fixture_through_an_attribute_writer
    cli = Sigfactory::CLI.allocate
    above = ["ActiveSupport::TestCase", "BaseTest"]
    writers = ["attr_writer :user,\n :customer", "attr_accessor :user,\n :customer",
               "attr_writer(\n 'customer'\n)", 'attr_writer "cus" "tomer"', 'attr_accessor :"cust\x6fmer"',
               "attr_writer(*fields)", "attr_writer field", "attr :customer, true"]
    others = ["attr_writer(:other)", "attr_reader :customer", "attr_accessor :user,\n :customers",
              "attr_writer :customer_code", "attr_reader(*fields)", "attr :customer", "attr :customer, false"]
    (above + ["Other"]).product(writers + others).each do |owner, macro|
      text = "class BaseTest; end\nclass #{owner}\n  #{macro}\nend"
      expected = above.include?(owner) && writers.include?(macro)
      assert_equal expected, cli.send(:written_above?, { "test/base.rb" => text }, above, "@customer"), text
    end
  end

  def test_parent_writes_follow_the_parsed_class_name
    cli = Sigfactory::CLI.allocate
    ["", " ", "\n", " # base\n", "\n  # base\n  "].each do |gap|
      ["attr_writer :user,\n :customer", "attr_accessor :customer", "def reset = @customer = nil",
       "attr_reader :customer", "attr_writer :another"].each_with_index do |body, i|
        src = "class ActiveSupport::#{gap}TestCase\n  #{body}\nend"
        assert_equal i < 3, cli.send(:written_above?, { "test/base.rb" => src }, ["ActiveSupport::TestCase"], "@customer"), src
      end
    end
  end

  def test_a_writer_mixed_into_a_controller_must_stay_on_that_controller
    concern = "module Paid; def changes = @order = 1; end"
    owner = "class OrdersController; include Paid; end"
    known = Set["OrdersController"]
    refute Sigfactory::SetUp.open_write?([concern, owner], "@order", known)
    refute Sigfactory::SetUp.open_write?(["instance_variable_set(:@other, 1)"], "@order", known)
    assert Sigfactory::SetUp.open_write?(["instance_variable_set(:@order, 1)"], "@order", known)
    assert Sigfactory::SetUp.open_write?(["send(:instance_variable_set, name, 1)"], "@order", known)
    assert Sigfactory::SetUp.open_write?([concern, owner], "@order", Set.new)
    ["class OtherTest; include Paid; end", "other.extend(Paid)", "Other = Paid", "instance_variable_set(name, 1)",
     "module Helper; attr_writer :order; end", "module Support; def reset = @order = nil; end"].each do |extra|
      assert Sigfactory::SetUp.open_write?([concern, owner, extra], "@order", known), extra
    end
  end

  def test_a_fixture_guard_keeps_call_positions_and_leaves_other_blocks_alone
    body = <<~RUBY
      setup { @order = orders(:paid) }
      test "paid" do
        @order.total
        other { @order.total }
      end
      def test_a
        @order.save
      end
    RUBY
    setup = Sigfactory::SetUp.new(in_class(body), ->(_, _) { true })
    key = ["OrderTest", "@order"]
    assert_nil setup.narrowed({ ["AnotherTest", "@order"] => "::Order" })
    assert_nil setup.narrowed({ key => "::Order | nil" })
    narrowed = setup.narrowed({ key => "::Order" })
    assert Prism.parse(narrowed.text).success?
    assert_equal in_class(body).lines.size, narrowed.text.lines.size
    assert_includes narrowed.text, "when ::Order; else; next; end"
    assert_includes narrowed.text, "when ::Order; else; return; end"
    assert_includes narrowed.text, "  _order.total\n  other { @order.total }"
    assert_includes narrowed.text, "  _order.save"
    refute narrowed.added?(3, 0)
    assert narrowed.added?(3, 32)
    refute narrowed.added?(4, 32)
  end

  def test_a_test_reads_what_setup_wrote
    opened = " _order = (@order || raise)"
    {
      "  test \"a\" do\n    @order.total\n  end\n" => "  test \"a\" do#{opened}\n    _order.total\n  end\n",
      "  def test_a\n    assert_equal \"注文\", @order.total\n  end\n" => "  def test_a#{opened}\n    assert_equal \"注文\", _order.total\n  end\n",
      "  test \"a\" do\n    assert_difference(\"Order.count\") { @order.save }\n    other { @order.save }\n    other.travel_to(1) { @order.save }\n    other.stub(:a, 1) { @order.save }\n    Time.stub(:now, 1) { @order.save }\n  end\n" =>
        "  test \"a\" do#{opened}\n    assert_difference(\"Order.count\") { _order.save }\n    other { @order.save }\n    other.travel_to(1) { @order.save }\n    other.stub(:a, 1) { @order.save }\n    Time.stub(:now, 1) { _order.save }\n  end\n"
    }.each do |body, expected|
      [WRITE, "  def setup\n    super\n    @order = Order.new\n  end\n", "  setup { @order = Order.new }\n", "  setup do\n    sign_in\n    @order = Order.new\n  end\n"].each { assert_equal in_class(_1 + expected), written(_1 + body) }
    end
  end

  # A variable that no write gives nil holds a value from the first one on.
  def test_a_read_behind_a_write_or_a_test_of_the_variable
    opened = " _order = (@order || raise)"
    {
      "  setup do\n    @order = Order.new\n    @order.save\n  end\n" => "  setup do#{opened}\n    @order = Order.new\n    _order.save\n  end\n",
      "  def setup\n    super\n    @order = Order.new\n    @order.save\n  end\n" => "  def setup#{opened}\n    super\n    @order = Order.new\n    _order.save\n  end\n",
      "#{WRITE}  teardown do\n    @order.destroy\n  end\n" => "#{WRITE}  teardown do#{opened}\n    _order.destroy\n  end\n",
      "  test \"a\" do\n    go { @order = Order.new }\n    @order.save\n  ensure\n    if @order\n      @order.destroy\n    else\n      @order.save\n    end\n    @order.save if (ok && @order)\n    @order && @order.save\n  end\n" =>
        "  test \"a\" do#{opened}\n    go { @order = Order.new }\n    @order.save\n  ensure\n    if @order\n      _order.destroy\n    else\n      @order.save\n    end\n    _order.save if (ok && @order)\n    @order && _order.save\n  end\n"
    }.each { |body, expected| assert_equal in_class(expected), written(body) }
    [
      "  setup do\n    @order.save\n    @order = Order.new\n  end\n", "  setup do\n    @order = Order.new if ENV[\"A\"]\n    @order.save\n  end\n",
      "  setup do\n    begin\n      @order = Order.new\n    rescue\n      retry\n    end\n    @order.save\n  end\n", "  teardown do\n    @order.save\n  end\n",
      "  test \"a\" do\n    @order.save if ok || @order\n    @order.save unless @order\n  end\n"
    ].each { |body| assert_nil written(body), body }
  end

  # The write may not have run, or the read is not the test's own.
  def test_other_reads_stay
    reads = "  test \"a\" do\n    @order.total\n  end\n"
    [
      "", "  def setup\n    @order = Order.new if ENV[\"A\"]\n  end\n", "  def setup\n    throw :a if ENV[\"A\"]\n    @order = Order.new\n  end\n",
      "  def setup\n    return if ENV[\"A\"]\n    @order = Order.new\n  end\n", "  def prepare\n    @order = Order.new\n  end\n", "  def self.setup\n    @order = Order.new\n  end\n",
      "  setup(if: :odd?) { @order = Order.new }\n", "  setup { |test| @order = Order.new }\n", "  setup do\n    next if ENV[\"A\"]\n    @order = Order.new\n  end\n", "  Order.setup { @order = Order.new }\n", "  def teardown\n    @order = Order.new\n  end\n", "  prepend Late\n#{WRITE}"
    ].each { assert_nil written(_1 + reads), _1 }
    assert_nil written(WRITE + reads, known: [])
    assert_nil Sigfactory::SetUp.new(in_class("  setup { @order = Order.new }\n#{reads}"), ->(*) { true }, blocks: false).written
    [
      "  test(\"a\") { @order.total }\n", "  def go\n    @order.total\n  end\n", "  test \"a\" do\n    def @order.total = 1\n    other { @order }\n  end\n",
      "  test \"a\" do\n    _order = 1\n    @order.total\n  end\n", "  test \"a\" do\n    \"\#@order\"\n  end\n", "  it \"a\" do\n    @order.total\n  end\n"
    ].each { |body| body.include?("def @order") ? assert(!written(WRITE + body)&.include?("other { _order")) : assert_nil(written(WRITE + body), body) }
  end

  # A method that only the tests call runs after `setup`, too.
  def test_a_method_that_the_tests_call
    called = ->(owner, method) { owner != "OrderTest" || !%w[paid owed].include?(method) }
    opened = " _order = (@order || raise)"
    use = "  test \"a\" do\n    paid(1)\n  end\n"
    paid = ->(note, name) { "  private\n    def paid(sum)#{note}\n      #{name}.pay(sum)\n    end\n" }
    before = paid.("", "@order")
    after = paid.(opened, "_order")
    [
      WRITE + use, "  setup { @order = Order.new }\n#{use}", "#{WRITE}  def test_a = paid(1)\n", "#{WRITE}  teardown do\n    paid(1)\n  end\n",
      "#{WRITE}  test \"a\" do\n    go { paid(1) }\n    send(:paid, 1)\n  end\n", "#{WRITE}#{use}  setup { note(:unpaid, repaid, paid?) }\n",
      "  setup do\n    @order = Order.new\n    paid(1)\n  end\n", "  setup { @order = Order.new }\n  setup :paid\n", "  setup { @order = Order.new }\n  def setup\n    paid(1)\n  end\n"
    ].each { |rest| assert_equal in_class(rest + after), written(rest + before, called:)&.sub(/^  setup do#{Regexp.escape(opened)}/, "  setup do"), rest }

    inner = "    def owed\n      paid(1)\n    end\n"
    assert_equal in_class("#{WRITE}  test \"a\" do\n    owed\n  end\n#{after}#{inner}"), written("#{WRITE}  test \"a\" do\n    owed\n  end\n#{before}#{inner}", called:)
    assert_equal in_class("#{WRITE}#{use}  private def paid#{opened}\n    _order.pay\n  end\n"), written("#{WRITE}#{use}  private def paid\n    @order.pay\n  end\n", called:)
    [
      WRITE, "#{WRITE}#{use}  let(:a) { paid(1) }\n", "#{WRITE}#{use}  # paid\n", "  setup do\n    paid(1)\n    @order = Order.new\n  end\n#{use}", "  setup do\n    @order = paid(1)\n  end\n#{use}",
      "  setup :paid\n  setup { @order = Order.new }\n", "  setup { @order = Order.new }\n  setup :paid, prepend: true\n", "#{WRITE}  setup { paid(1) }\n", "  setup { paid(1) }\n#{WRITE}",
      "  setup do\n    send(\"pa\#{1}\")\n    @order = Order.new\n  end\n#{use}", "  setup do\n    owed\n    @order = Order.new\n  end\n  def owed\n    paid(1)\n  end\n#{use}",
      "#{WRITE}#{use}  def paid = 1\n", "#{WRITE}#{use}  def before_setup\n    paid(1)\n  end\n"
    ].each { |rest| assert_nil written(rest + before, called:)&.then { _1 if _1.include?("_order.pay") }, rest }
    assert_nil written(WRITE + use + before)
  end

  # Ruby runs the block on the object that wrote it.
  def test_a_lambda_and_a_block_that_the_test_runs
    body = ->(name) { "    assert_difference -> { #{name}.size }, 1 do\n      #{name}.pay\n    end\n" }
    others = "    other = -> { @order.pay }\n    go -> { @order.pay }\n"
    assert_equal in_class("#{WRITE}  test \"a\" do _order = (@order || raise)\n#{body.("_order")}#{others}  end\n"), written("#{WRITE}  test \"a\" do\n#{body.("@order")}#{others}  end\n")
    use = ->(note, name) { "#{WRITE}  test \"a\" do#{note}\n    twice(1) { #{name}.pay }\n  end\n" }
    after = use.(" _order = (@order || raise)", "_order")
    ["def twice(sum)\n    yield\n    yield sum\n  end\n", "def twice(sum, &block)\n    2.times { block.call(sum) }\n    note(sum) if block_given?\n  end\n", "private def twice(_) = yield\n"].each do |own|
      assert_equal in_class("#{after}  #{own}"), written("#{use.("", "@order")}  #{own}"), own
    end
    ["", "def twice(sum, &block) = other.instance_exec(&block)\n", "def twice(sum, &) = other.go(&)\n", "def twice(...) = other.go(...)\n", "def twice(sum) = super\n", "def twice(sum) = super(1)\n",
     "def twice(sum, &block) = go(block)\n", "def self.twice(sum) = yield\n", "def twice(sum) = yield\n  def twice(sum, &block) = go(&block)\n"].each { |own| assert_nil written("#{use.("", "@order")}  #{own}"), own }
  end

  def test_a_block_that_ruby_runs_itself
    body = ->(name) { "    2.times { #{name}.pay }\n    Thread.new { #{name}.pay }\n    lines.each do |line|\n      #{name}.add(line)\n    end\n" }
    others = "    other.new { @order.pay }\n    each { @order.pay }\n    lines.instance_exec { @order.pay }\n"
    assert_equal in_class("#{WRITE}  test \"a\" do _order = (@order || raise)\n#{body.("_order")}#{others}  end\n"), written("#{WRITE}  test \"a\" do\n#{body.("@order")}#{others}  end\n", yields: true)
    assert_nil written("#{WRITE}  test \"a\" do\n    2.times { @order.pay }\n  end\n")
    assert Sigfactory::SetUp.yields?(["def each = @rows.each { yield _1 }", "def run = instance_eval { 1 }"])
    refute Sigfactory::SetUp.yields?(["def each(&block) = instance_exec(&block)"])
  end

  def test_what_a_text_may_do_to_the_order_of_setup_and_tests
    assert Sigfactory::SetUp.settled?([in_class(WRITE), "def test_a = 1\ndef setup_order = 2\ndefine_method(:setup_one) { 1 }\n"])
    ["def test(name) = 1", "def self.test(name) = 1", "def self.setup = 1", "skip_callback(:setup, :before)", "remove_instance_variable(:@order)", "def assert_difference(*) = 1", "def stub(*) = 1",
     "def self.travel_to(*) = 1", "alias_method :setup, :old", "undef_method :setup", "define_singleton_method(:test) { |name| name }"].each do |line|
      refute Sigfactory::SetUp.settled?([in_class(WRITE), line]), line
    end
  end

  def test_the_check_reads_a_fixture_in_setup_without_inferring_application_types
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\nSigfactory.infer_types = false\n", mode: "a")
      FileUtils.mkdir_p(File.join(dir, "test/fixtures"))
      File.write(File.join(dir, "test/fixtures/customers.yml"), "aki:\n  name: Aki\n")
      File.write(File.join(dir, "test/test_helper.rb"), "\nclass ActiveSupport::TestCase\n  fixtures :all\nend\n", mode: "a")
      example = <<~RUBY
        require "test_helper"

        class FixtureReadsTest < ActiveSupport::TestCase
          setup do
            @customer = customers(:aki)
            @other = customers(:aki)
            @other = replace(@other)
          end

          test "reads" do
            @customer.name
            @other.nmae
            @customer.nmae
          end

          def test_also_reads
            @customer.nmae
          end

          def replace(value) = value
          def helper = @customer.nmae
          def teardown = @customer.nmae
        end
      RUBY
      [":'abort'", ":abort", nil].each do |tag|
        before = tag ? "set_callback(:setup, :before, prepend: true) { throw #{tag} }\n  " : ""
        File.write(File.join(dir, "test/fixture_reads_test.rb"), example.sub("setup do", "#{before}setup do"))
        _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
        lines = out.lines.filter_map { _1[%r{\Atest/fixture_reads_test\.rb:(\d+):}, 1] }
        assert_equal(tag ? [] : %w[13 17], lines, "#{tag.inspect}\n#{out}#{err}")
      end

      # A writer in a separate test base runs after the fixture lookup.
      File.write(File.join(dir, "test/base.rb"), <<~RUBY)
        class ActiveSupport:: TestCase
          attr_writer :user,
                      :customer

          def after_setup
            super
            self.customer = "ready"
          end
        end
      RUBY
      File.write(File.join(dir, "test/test_helper.rb"), "\nrequire_relative 'base'\n", mode: "a")
      File.write(File.join(dir, "test/fixture_reads_test.rb"), example.gsub(/@customer\.(name|nmae)/, "@customer.upcase"))
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_empty out.lines.grep(%r{^test/fixture_reads_test\.rb:}), out + err
    end
  end

  # What a block of `setup` writes is a variable of the test, so its type
  # stands, and a read in a test has no nil.
  def test_the_check_reads_what_a_setup_block_wrote
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\nSigfactory.infer_types = true\n", mode: "a")
      File.write(File.join(dir, "test/set_up_blocks_test.rb"), <<~RUBY)
        require "test_helper"

        class SetUpBlocksTest < ActiveSupport::TestCase
          setup do
            @bought = 2
            [1].each { @kept = 2 }
            tap { @paid = 2 if ENV["PAID"] }
            [1, 2].first(@bought)
          end

          teardown do
            [1, 2].first(@bought)
          end

          test "a right call" do
            [1, 2].first(@bought)
          end

          test "a misspelled call" do
            @bought.succ.sucd
          end

          test "a write that may not run" do
            [1, 2].first(@paid)
          end

          def bought = @bought
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/set_up_blocks_test.rb")
      found = out.lines.filter_map { _1[/_test\.rb:(\d+):/, 1] }.uniq
      assert_equal %w[20 24], found, out + err
      rbs = File.read(File.join(dir, "sig/sigfactory/set_up_blocks_test.rbs"))
      assert_match(/@bought: \(?::Integer/, rbs)
    end
  end

  # The refusals of a nil go, and each mistake stays.
  def test_the_check_reads_the_shops_tests
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\nSigfactory.infer_types = true\n", mode: "a")
      File.write(File.join(dir, "test/set_up_orders_test.rb"), <<~RUBY)
        require "test_helper"

        class SetUpOrdersTest < ActiveSupport::TestCase
          def setup
            @bought = 2
            @paid = 2 if ENV["PAID"]
            @gone = 2
            @late = 2
          end

          def teardown
            @gone = nil
          end

          test("on one line") { [1, 2].first(@bought) }

          test "a right call" do
            [1, 2].first(@bought)
            assert_no_difference("Order.count") { [1, 2].first(@bought) }
          end

          test "a misspelled call" do
            [1, 2].frist(@bought)
          end

          test "a write that may not run" do
            [1, 2].first(@paid)
          end

          test "a write of nil" do
            [1, 2].first(@gone)
          end

          test "a write by the class above" do
            [1, 2].first(@late)
          end
        end
      RUBY
      File.write(File.join(dir, "test/support/late.rb"), "class ActiveSupport::TestCase\n  def late = @late = nil\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/set_up_orders_test.rb")
      found = out.lines.filter_map { _1[/_test\.rb:(\d+):/, 1] }.uniq
      # Line 35 reads what Rails' own test class writes when it is opened again,
      # which has no type, so the check says nothing there.
      assert_equal %w[15 23 27 31], found, out + err
    end
  end
end
