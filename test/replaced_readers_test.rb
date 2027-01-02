# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/workspace"

# A contract types a library's method as the library defines it. The app's
# code may give the name another body on one object, or after the boot, and
# may call the library's writers from a file the check leaves out. Each
# test hands Workspace#written_variables one text. The contract is
# invented, and its owners are the shop's own classes, so the facts hold
# their ancestors.
class ReplacedReadersTest < Minitest::Test
  C = Sigfactory::Contracts

  def member(owner, name, **rest)
    C::Member.new(owner:, name:, gem: "shop", path: "a.rb", shape: "()", type: "() -> ::String", defined_by: nil, statement: nil, reads: nil, reaches: nil, writers: [], generator: nil, expands: nil, **rest)
  end

  # Coupon#code answers objects, and Report.latest a class.
  READERS = ["Coupon#code", "Report::<<self#latest"].freeze

  def contracts(assumed: [C::LIBRARY_VALUES])
    typed = [member("Coupon", "code", reads: "@held", writers: ["customer=", "swap"]), member("Report::<<self", "latest")]
    [C::Contract.new(name: "shop/readers", premises: [], typed:, guards: [], assumed:)]
  end

  # What takes a type away when the file holds the text. A path under app/
  # is a checked file, and the boot ran the file unless ran is false.
  # The associations that a text writes are rows of their own (pending).
  def found(text, **rest) = written(text, **rest).reject { |key, _| key.start_with?(Sigfactory::Signatures::LATE, Sigfactory::Signatures::CHANGED, Sigfactory::Signatures::AHEAD, *PENDING) }

  PENDING = [Sigfactory::Signatures::ASSOCIATION_WRITE, Sigfactory::Signatures::ASSOCIATION_TARGET, Sigfactory::Signatures::ASSOCIATION_KEY].freeze

  # The associations whose reader may give what a text put there.
  def pending(text, **rest) = written(text, **rest).keys.filter_map { _1.delete_prefix(PENDING.first) if _1.start_with?(PENDING.first) }

  # The names of a class that Rails fills, as patterns, by the class.
  def late(text, **rest)
    rows = written(text, **rest).keys.select { _1.start_with?(Sigfactory::Signatures::LATE) }
    rows.map { _1.delete_prefix(Sigfactory::Signatures::LATE).split("#", 2) }.group_by(&:first).transform_values { |row| row.map(&:last) }
  end

  def written(text, path: "app/models/late.rb", ran: true, contracts: self.contracts, facts: Shop.facts)
    Dir.mktmpdir do |root|
      full = File.join(root, path)
      FileUtils.mkdir_p(File.dirname(full))
      File.write(full, text)
      facts = facts.with(inputs: facts.inputs.with(files: facts.inputs.files.merge(path => ""))) if ran
      facts = facts.with(templates: [template(path, text)]) if path.end_with?(".erb") && !text.include?("uncompiled")
      Sigfactory::Workspace.new(root, contracts:).send(:written_variables, path.start_with?("app/models/") ? [path] : [], facts).except(Sigfactory::ClosedWorld::MIXED, Sigfactory::ViewHolders::KEY)
    end
  end

  # The template with the Ruby its handler would give.
  def template(path, text)
    code = text.scan(/<%=?(.*?)%>/m).join(";")
    Sigfactory::Facts::Template.new(default_render: [], path:, handler: "erb", format: "html", owner: nil, owners: [], rendered_by: nil, locals: nil, undeclared_locals: nil,
                                    streamed: nil, unrendered: nil, code:, unread: nil)
  end

  # A type stands on the bodies its method calls on self, so another body
  # of one of them takes it away as another body of the method does.
  def test_another_body_of_a_method_it_calls_takes_the_type_away
    typed = [member("Coupon", "code", calls: ["Coupon#spell", "Report#print"])]
    contracts = [C::Contract.new(name: "shop/readers", premises: [], typed:, guards: [], assumed: [C::LIBRARY_VALUES])]
    {
      "def go = Coupon.class_eval { private def spell = 7 }" => ["Coupon#code", "Coupon#code calls spell"],
      "def go(coupon) = coupon.define_singleton_method(:spell) { 7 }" => ["Coupon#code", "Coupon#code calls spell"],
      "def go = Report.define_method(:print) { 7 }" => ["Coupon#code", "Coupon#code calls print"],
      "def go = Coupon.define_method(:other) { 7 }" => [],
      "def go = Report.define_method(:spell) { 7 }" => []
    }.each { |text, keys| assert_equal keys, found(text, contracts:).keys.sort, text }
  end

  # Action View writes each value that a view is given into a variable of
  # its name, and the variables of the controller too.
  def test_a_variable_of_a_view_is_written_by_its_name
    typed = [member("ActionView::Helpers::TagHelper", "content_tag", reaches: "@tag_builder")]
    contracts = [C::Contract.new(name: "shop/views", premises: [], typed:, guards: [], assumed: [C::LIBRARY_VALUES])]
    {
      "def go(view, kit) = view.assign(\"tag_builder\" => kit)" => ["@tag_builder"],
      "def go(kit) = ApplicationController.render(inline: \"x\", assigns: { tag_builder: kit })" => ["@tag_builder"],
      "def go(kit) = ActionView::Base.empty.assign({ \"tag_builder\" => kit })" => ["@tag_builder"],
      "class LateController < ApplicationController\n  def view_assigns = super.merge(\"tag_builder\" => 7)\nend" => ["@tag_builder"],
      "class LateController < ApplicationController\n  def show = @tag_builder = 7\nend" => ["@tag_builder"],
      "def go(view) = view.assign(\"title\" => 7)" => [],
      "class Late\n  def show = @builder = 7\nend" => []
    }.each { |text, expected| assert_equal expected, found(text, contracts:).keys, text }
    assert_equal ["@tag_builder"], found("<% @tag_builder = 7 %>", path: "app/views/orders/late.html.erb", contracts:).keys
  end

  # A public call of a method that is private, or gone, runs method_missing.
  def test_a_method_missing_answers_what_the_code_makes_private
    {
      "def go = Coupon.class_eval { private :code\n  def method_missing(*) = 7 }" => ["Coupon#code"],
      "class Coupon\n  undef_method \"code\"\n  def method_missing(*) = 7\nend" => ["Coupon#code"],
      "class Coupon\n  undef code\n  def method_missing(*) = 7\nend" => ["Coupon#code"],
      "def go(coupon)\n  coupon.singleton_class.send(:private, :code)\n  def coupon.method_missing(*) = 7\nend" => ["Coupon#code"],
      "class Coupon\n  def method_missing(*) = 7\nend" => [],
      "class Coupon\n  def method_missing(*) = find(7, code: 1)\nend" => [],
      "class Late\n  private :code\n  def method_missing(*) = 7\nend" => []
    }.each { |text, expected| assert_equal expected, found(text).keys.sort, text }
  end

  def test_a_body_on_one_object_takes_the_type_away
    {
      "def go(coupon)\n  def coupon.code = 7\nend" => ["Coupon#code"],
      "def go(coupon) = coupon.define_singleton_method(:code) { 7 }" => ["Coupon#code"],
      "def go(coupon) = coupon.send(:define_singleton_method, 'code') { 7 }" => ["Coupon#code"],
      "def go(coupon) = coupon.singleton_class.define_method(:code) { 7 }" => ["Coupon#code"],
      "def go(coupon)\n  class << coupon\n    attr_accessor :code\n  end\nend" => ["Coupon#code"],
      "def go(coupon) = coupon.instance_eval { def code = 7 }" => ["Coupon#code"],
      "def go(coupon) = coupon.instance_eval('def code = 7')" => ["Coupon#code"],
      "class Coupon\n  def go = define_singleton_method(:code) { 7 }\nend" => ["Coupon#code"],
      "class GiftCoupon\n  def go = define_singleton_method(:code) { 7 }\nend" => ["Coupon#code"],
      "def go = Coupon.define_method(:code) { 7 }" => ["Coupon#code"],
      "def go\n  def Report.latest = 7\nend" => ["Report::<<self#latest"],
      "def go = Report.define_singleton_method(:latest) { 7 }" => ["Report::<<self#latest"],
      "def go = Report.instance_eval { def latest = 7 }" => ["Report::<<self#latest"],
      "def go\n  class << Report\n    def latest = 7\n  end\nend" => ["Report::<<self#latest"],
      "def go(model) = model.define_singleton_method(:latest) { 7 }" => ["Report::<<self#latest"],
      # A computed name may be one that its text spells.
      "def go(model, tag) = model.define_singleton_method(\"co\#{tag}\") { 7 }" => ["Coupon#code"],
      "NAMES = %i[latest].freeze\ndef go(model) = model.define_singleton_method(NAMES.first) { 7 }" => ["Report::<<self#latest"]
    }.each { |text, keys| assert_equal keys, found(text).keys, text }
  end

  # A library's type takes it for granted that no code hides what it
  # replaces (Contracts::LIBRARY_VALUES): a name that the text computes and
  # spells nowhere takes no type away.
  def test_a_name_that_the_text_hides_leaves_it
    [
      "def go(model, name) = model.define_singleton_method(name) { 7 }",
      "def go(model, name) = model.define_singleton_method(\"\#{name}\") { 7 }",
      "module Odd\n  %w[a b].each { |name| define_method(name.succ) { 7 } }\nend\ndef go(coupon) = coupon.extend(Odd)",
      "def go(coupon, name) = coupon.instance_variable_set(\"@\#{name}\", 7)",
      "def go(coupon, name) = coupon.instance_variable_set(name, 7)"
    ].each { assert_empty found(_1), _1 }
  end

  # A type that does not rest on that premise gives way to a hidden name.
  def test_a_name_that_the_text_hides_takes_a_type_off_the_premise
    {
      "def go(model, name) = model.define_singleton_method(name) { 7 }" => READERS,
      "module Odd\n  %w[a b].each { |name| define_method(name.succ) { 7 } }\nend\ndef go(coupon) = coupon.extend(Odd)" => READERS
    }.each { |text, keys| assert_equal keys, found(text, contracts: contracts(assumed: [])).keys, text }

    # What both sorts call by name on self is asked for each: a type that
    # does not rest on the premise takes nothing from one that does.
    closed = ->(assumed, name) { C::Contract.new(name: "shop/#{name}", premises: [], typed: [member("Coupon", name, closed: true, calls: ["Coupon#code"])], guards: [], assumed:) }
    text = "def go(coupon, name) = coupon.define_singleton_method(name) { 7 }"
    assert_empty found(text, contracts: [closed.([C::LIBRARY_VALUES], "label")])
    assert_equal ["Coupon#label", "Coupon#label calls code", "Coupon#label calls label"], found(text, contracts: [closed.([], "label")]).keys.sort
    assert_equal ["Coupon#percent", "Coupon#percent calls code", "Coupon#percent calls percent"], found(text, contracts: [closed.([C::LIBRARY_VALUES], "label"), closed.([], "percent")]).keys.sort
  end

  # The same calls where a literal of the text gives the name.
  def test_a_computed_name_that_the_text_spells_takes_the_type_away
    {
      "def go(coupon) = %i[held].each { |name| coupon.instance_variable_set(\"@\#{name}\", 7) }" => ["@held"],
      "def go(coupon)\n  name = \"@held\"\n  coupon.instance_variable_set(name, 7)\nend" => ["@held"],
      "def go(coupon, name) = coupon.instance_variable_set(\"@he\#{name}\", 7)" => ["@held"]
    }.each { |text, keys| assert_equal keys, found(text).keys, text }
  end

  # A module that a method mixes in or prepends answers on the object it is
  # given to, with what the module itself holds.
  def test_a_module_mixed_in_after_the_boot_takes_the_type_away
    [["Coupon#code", "code", "coupon.extend(Odd)"], ["Coupon#code", "code", "coupon.singleton_class.prepend(Odd)"], ["Coupon#code", "code", "Coupon.send(:prepend, Odd)"],
     ["Coupon#code", "code", "Odd.send(:prepend_features, Coupon)"], ["Coupon#code", "code", "on(coupon) { extend Odd }"],
     ["Report::<<self#latest", "latest", "Report.singleton_class.prepend(Odd)"], ["Report::<<self#latest", "latest", "Report.singleton_class.include(Odd)"]].each do |key, name, call|
      assert_includes found("module Odd\n  def #{name} = 7\nend\ndef go(coupon) = #{call}").keys, key, call
    end
    assert_empty found("module Odd\n  def label = 7\nend\ndef go(coupon) = coupon.extend(Odd)")
    assert_empty found("module Odd\n  def code = 7\nend\nclass Checkout\n  include Odd\nend")
  end

  # A mixer handed anything but the name of a `module` statement may mix in
  # any module of the app.
  def test_a_module_that_the_mixer_does_not_name_may_be_any
    odd = "module Odd\n  def code = 7\nend\n"
    ["def go(coupon) = coupon.extend((Odd))", "def go(coupon) = coupon.extend(*[Odd])", "def go(coupon, way) = coupon.extend(way)",
     "def go(coupon)\n  way = Odd\n  coupon.singleton_class.prepend(way)\nend", "def go(coupon) = [Odd].each { |way| coupon.extend(way) }",
     "def go(coupon, way = true) = coupon.extend(way ? Odd : Comparable)", "Other = Odd\ndef go(coupon) = coupon.extend(Other)",
     "def go(coupon) = Odd.method(:extend_object).call(coupon)", "def go(coupon) = coupon.singleton_class.send(:prepend, Object.const_get(:Odd))"].each do |code|
      assert_includes found(odd + code).keys, "Coupon#code", code
    end
    assert_includes found("Odd = Module.new do\n  def code = 7\nend\ndef go(coupon) = coupon.extend(Odd)").keys, "Coupon#code"
    assert_includes found("def go(coupon) = coupon.extend(Module.new { def code = 7 })").keys, "Coupon#code"
    ["def go(coupon) = coupon.extend(\"Odd\")", "Checkout.extend((Odd))", "def go(coupon) = coupon.extend(Comparable)", "def go(coupon) = coupon.include?(Odd)"].each { |code| assert_empty found(odd + code), code }
    assert_empty found("class Checkout\n  def code = 7\nend\ndef go(coupon, way) = coupon.extend(way)")
  end

  # In a file that the boot did not load, and in a branch, the mixer at the
  # top level is one that the facts do not hold.
  def test_a_mixin_the_boot_did_not_run_takes_the_type_away
    odd = "module Odd\n  def code = 7\n  def latest = 7\nend\n"
    ["Report.singleton_class.prepend(Odd)", "class Report\n  class << self\n    prepend Odd\n  end\nend", "class Coupon\n  prepend Odd\nend", "Coupon.class_eval { prepend Odd }",
     "class << Report\n  prepend Odd\nend", "class Late\n  class << Report\n    prepend Odd\n  end\nend"].each do |text|
      assert_equal READERS, found(odd + text, ran: false).keys, text
      # A prepend that names the method's own class counts either way.
      assert_empty found(odd + text), text unless text.start_with?("class Coupon", "Report.singleton_class")
    end
    assert_equal READERS, found("#{odd}Coupon.prepend(Odd)", path: "lib/tasks/late.rake").keys
    assert_equal READERS, found("#{odd}Coupon.prepend(Odd)", path: "config/environments/production.rb").keys
    ["Coupon.prepend(Odd) if ENV[\"LATE\"]", "ENV[\"LATE\"] && Coupon.prepend(Odd)", "case ENV[\"LATE\"]\nwhen \"1\" then Coupon.prepend(Odd)\nend"].each do |text|
      assert_equal READERS, found(odd + text, path: "config/initializers/late.rb").keys, text
    end
    # A class of the file's own is none of the library's, and a hash is no
    # module.
    ["class LateTest\n  include Odd\n  [1].each { include Odd }\nend", "class LateTest\n  class << self\n    prepend Odd\n  end\nend", "Coupon.include(type: Odd)"].each { |text| assert_empty found(odd + text, ran: false), text }
  end

  # The boot may have skipped a statement of a file that it loaded: the facts
  # hold no trace of it, and the file loaded again runs it.
  def test_a_statement_the_boot_may_have_skipped_takes_the_type_away
    odd = "module Odd\n  def code = 7\n  def latest = 7\nend\n"
    ["while go\n  Coupon.prepend(Odd)\n  break\nend", "Coupon.prepend(Odd) until go", "for x in xs do Coupon.prepend(Odd) end", "return unless go\nCoupon.prepend(Odd)", "go or raise\nCoupon.prepend(Odd)",
     "LIST.each { Coupon.prepend(Odd) }", "loop do\n  break\n  Coupon.prepend(Odd)\nend", "begin\n  go\n  Coupon.prepend(Odd)\nrescue StandardError\nend", "catch(:x) { go; Coupon.prepend(Odd) }",
     "go&.prepend(Odd)", "X ||= Coupon.prepend(Odd)", "Coupon.class_eval do\n  next if go\n  prepend Odd\nend", "END { Coupon.prepend(Odd) }", "Other.configure { Coupon.prepend(Odd) }",
     "ActiveSupport.on_load(:no_such_hook) { Coupon.prepend(Odd) }", "module Base\n  included { prepend Odd }\nend",
     # A part of an expression that leaves skips what comes after it.
     "[(return unless go), Coupon.prepend(Odd)]", "Coupon.prepend((return unless go; Odd))", "go((raise if go), Coupon.prepend(Odd))",
     # An object may have a `tap` or a `class_eval` that runs no block.
     "go.tap { Coupon.prepend(Odd) }", "go.then { Coupon.prepend(Odd) }", "go.class_eval { Coupon.prepend(Odd) }", "go.to_prepare { Coupon.prepend(Odd) }",
     "class Gate\n  def self.class_eval = go\nend\nGate.class_eval { Coupon.prepend(Odd) }", "class Shop::Module\nend\nModule.new { Coupon.prepend(Odd) }"].each do |text|
      assert_equal READERS, found(odd + text, path: "config/initializers/late.rb").keys, text
    end
    # What runs whenever the file does is in the facts, and only the prepend
    # on the owner itself counts.
    ["Coupon.prepend(Odd)", "begin\n  Coupon.prepend(Odd)\nensure\n  go\nend", "def go\n  return 1\nend\nCoupon.prepend(Odd)", "Rails.application.config.to_prepare { Coupon.prepend(Odd) }",
     "ActiveSupport.on_load(:active_record) { Coupon.prepend(Odd) }", "Rails.application.configure { Coupon.prepend(Odd) }"].each do |text|
      assert_equal ["Coupon#code"], found(odd + text, path: "config/initializers/late.rb").keys, text
    end
  end

  # A mixer that the boot ran runs again when the file is loaded again, and
  # then may be handed another module. What it is handed says so: a
  # condition, a local, a call of the app's own method, or a constant that
  # is written as one of these.
  def test_a_mixer_that_may_get_another_module_takes_the_type_away
    odd = "module Odd\n  def code = 7\n  def latest = 7\nend\n"
    ["Report.singleton_class.prepend(go ? Odd : Module.new)", "Pick = go ? Odd : Module.new\nReport.singleton_class.prepend(Pick)", "Pick = go || Odd\nOther = Pick\nReport.extend(Other)",
     "Pick ||= Odd\nReport.extend(Pick)", "Pick = Odd if go\nReport.extend(Pick)", "Shop::Pick = go(Odd)\nReport.extend(Shop::Pick)", "pick = Odd\nReport.extend(pick)", "Report.extend(go(Odd))",
     "Pick, Rest = go\nReport.extend(Pick)", "pick = Module.new\npick = Odd if go\nReport.extend(pick)", "module Search\n  def self.[](way)\n    return Odd if way\n    Module.new { way }\n  end\nend\nReport.extend(Search[go])", "module Late\n  def code = 7 if go\n  def latest = 7 if go\nend\nReport.singleton_class.prepend(Late)",
     "module Late\n  define_method(:code) { 7 } if go\n  define_method(:latest) { 7 } if go\nend\nReport.singleton_class.prepend(Late)"].each do |text|
      assert_equal READERS, found(odd + text, path: "config/initializers/late.rb").keys.sort_by { READERS.index(_1) }, text
    end
    ["Report.extend(Odd)", "Report.extend((Odd))", "Report.singleton_class.include(Odd, Comparable)", "Pick = Odd\nReport.extend(Pick)", "Pick = Module.new\nReport.extend(Pick)", "Report.extend(Module.new { go })", "pick = Module.new { go }\nReport.extend(pick)", "module Search\n  def self.[](way) = Module.new { way }\nend\nReport.extend(Search[:title])",
     "class Report\n  include Rails.application.routes.url_helpers\n  extend self\nend"].each do |text|
      assert_empty found(odd + text, path: "config/initializers/late.rb"), text
    end
  end

  # The app's Coupon inherits from ApplicationRecord and mixes in Labelled,
  # and its own object extends Labelled::ClassMethods. A method that one of
  # them gets after the boot answers ahead of the library's there.
  def test_a_body_that_a_subclass_or_its_module_gets_later_takes_the_type_away
    records = [C::Contract.new(name: "shop/records", premises: [], typed: [member("ApplicationRecord", "code"), member("ApplicationRecord::<<self", "latest")], guards: [], assumed: [])]
    on_records = ->(text, **rest) { found(text, contracts: records, **rest).keys }
    late = { "ApplicationRecord#code" => ["class Coupon\n  def code = 7 if go\nend", "module Labelled\n  return if go\n  def code = 7\nend".sub("return if go", "go or raise"), "module Labelled\n  define_method(:code) { 7 } if go\nend",
                                          "def late = Labelled.define_method(:code) { 7 }", "Labelled&.define_method(:code) { 7 }", "module RoundedPrice\n  def code = 7 if go\nend"],
             "ApplicationRecord::<<self#latest" => ["class Coupon\n  def self.latest = 7 if go\nend", "module Labelled\n  module ClassMethods\n    def latest = 7 if go\n  end\nend", "module Labelled\n  def latest = 7 if go\nend"] }
    late.each { |key, texts| texts.each { |text| assert_equal [key], on_records.(text), text } }
    ["class Coupon\n  def code = 7\nend", "module Labelled\n  def code = 7\nend", "class Coupon\n  def code\n    go\n  rescue StandardError\n    7\n  end\nend"].each do |text|
      assert_empty on_records.(text), text
      assert_equal ["ApplicationRecord#code"], on_records.(text, ran: false), text
    end
    # Another class, a module of another class, and the other side answer
    # no call of the library's method.
    ["class Checkout\n  def code = 7 if go\nend", "class Coupon\n  def self.code = 7 if go\nend"].each { assert_empty on_records.(_1), _1 }
  end

  # A type that stands on a method the library calls by name goes with it.
  # A contract's owner can be a class of the app that has the method from a
  # library, so a class above it can get one of its own later. A superclass
  # is known whether or not the facts hold each mixin of the owner.
  def test_a_body_that_a_superclass_gets_later_takes_the_type_away
    typed = [member("GiftCoupon", "code"), member("GiftCoupon::<<self", "latest"), member("Comment", "code"), member("Comment::<<self", "latest")]
    contracts = [C::Contract.new(name: "shop/readers", premises: [], typed:, guards: [], assumed: [])]
    keys = ->(text, facts = Shop.facts) { found(text, contracts:, facts:).keys }
    unknown = Shop.facts.then { |facts| facts.with(namespaces: facts.namespaces.map { _1.name == "GiftCoupon" ? _1.with(includes: ["Nowhere"]) : _1 }) }
    [Shop.facts, unknown].each do |facts|
      assert_equal ["GiftCoupon#code"], keys.("def go = Coupon.class_eval { def code = 7 }", facts)
      assert_equal ["GiftCoupon::<<self#latest"], keys.("def go = Coupon.define_singleton_method(:latest) { 7 }", facts)
      assert_equal ["GiftCoupon#code", "Comment#code"], keys.("def go = ApplicationRecord.class_eval { def code = 7 }", facts)
      assert_empty keys.("def go = Order.class_eval { def code = 7 }", facts)
      assert_empty keys.("def go = Object.class_eval { def code = 7 }", facts)
    end
  end

  # The facts hold no superclass of a class that a library makes for each
  # model: a class of a library may stand above it, and one of the app does
  # not, whether the app autoloads the class or requires its file.
  def test_a_class_that_the_facts_lack_inherits_from_no_class_of_the_app
    contracts = [C::Contract.new(name: "shop/readers", premises: [], typed: [member("Coupon::ActiveRecord_Relation", "size")], guards: [], assumed: [])]
    facts = Shop.facts
    lists = facts.outside.find { _1.namespace.name == "ActionController::Parameters" }
    size = Sigfactory::Facts::Method.new(name: "size", singleton: false, visibility: "public", parameters: [])
    list = lists.with(library: nil, namespace: lists.namespace.with(name: "CouponList", superclass: nil, includes: ["Enumerable"], defined_methods: [size]), app_methods: [size])
    { list => [], list.with(library: "shop") => ["Coupon::ActiveRecord_Relation#size"], list.with(app_methods: []) => ["Coupon::ActiveRecord_Relation#size"] }.each do |one, keys|
      assert_equal keys, found("def go = CouponList.class_eval { def size = 7 }", contracts:, facts: facts.with(outside: [one])).keys
    end
    assert_empty found("def go = Order.class_eval { def size = 7 }", contracts:).keys
  end

  # What Rails gives a model and its relations has no contract: a column, an
  # enum's question, a query method.
  def test_a_method_that_rails_gives_a_model_counts
    made = ["ActiveRecord_Relation", "ActiveRecord_AssociationRelation", "ActiveRecord_Associations_CollectionProxy"]
    assert_equal({ "Order" => ["\\Apaid\\?\\z"] }, late("def go = Order.class_eval { def paid? = 7 }"))
    assert_equal({ "Order::<<self" => ["\\Awhere\\z"] }, late("def go = Order.define_singleton_method(:where) { 7 }"))
    assert_equal ["Coupon", "GiftCoupon"], late("def go = Coupon.class_eval { def percent = 7 }").keys
    # An object of any class.
    assert_empty made.map { "Order::#{_1}" } + ["Order", "Order::<<self"] - late("def go(one) = one.define_singleton_method(:pluck) { 7 }").keys
    assert_equal({ "Order" => ["\\Apaid\\?\\z"] }, late("class Order\n  def paid? = 7 if go\nend"))
    # What the boot ran is in the facts, and the application is no model.
    ["class Order\n  def paid? = 7\nend", "class << Rails.application\n  def name = 7\nend", "def Rails.application.name = 7",
     "module Labelled\n  extend ActiveSupport::Concern\n  included do\n    delegate :title, to: :leaf\n  end\n  class_methods do\n    def where = 7\n  end\nend"].each { assert_empty late(_1), _1 }
  end

  # The macros of a model end with "...", an overload with no arrow, and a
  # signature that does not parse stops the check of the whole app.
  def test_the_macros_of_a_model_that_late_code_may_replace_parse
    written = { Sigfactory::Signatures.late_key("Customer::<<self", /\Ahas_/) => "app/models/late.rb:1" }
    text = Sigfactory::Signatures.of(Shop.facts, Shop.declarations, written:).fetch("customer.rbs")
    RBS::Parser.parse_signature(text)
    assert_includes text, "def self.has_many: #{Sigfactory::Signatures::LATE_CALL}\n"
  end

  # The other body has parameters of its own, so no call of the name can be
  # refused: not by a column, not by a count, not for its block.
  def test_a_method_that_later_code_replaces_takes_any_call
    any = Sigfactory::Signatures::LATE_CALL
    orders = lambda do |names|
      keys = names.to_h { |owner, name| [Sigfactory::Signatures.late_key(owner, name), "app/models/late.rb:1"] }
      Sigfactory::Signatures.of(Shop.facts, Shop.declarations, written: keys).fetch("order.rbs").lines.map(&:strip)
    end
    lines = orders.({ "Order::<<self" => "where", "Order" => "note" })
    ["def self.where: #{any}", "def note: #{any}"].each { assert_includes lines, _1 }
    plain = orders.({})
    assert_empty plain.grep(/#{Regexp.escape(any)}/)
    assert_equal plain.grep(/def note=/), lines.grep(/def note=/), "the writer is another method"
  end

  # What a file beside the checked ones defines after the boot counts for
  # a def, and what the boot ran there is in the facts.
  def test_a_file_beside_the_checked_ones_defines_after_the_boot
    checked = { "app/models/order.rb" => "class Order\n  def code = 1\nend\n" }
    later = lambda do |text, ran|
      facts = Shop.facts
      facts = facts.with(inputs: facts.inputs.with(files: facts.inputs.files.merge("lib/late.rb" => ""))) if ran
      Sigfactory::Workspace.new("/nowhere").send(:later_definitions, checked, { "lib/late.rb" => text }, facts).reject { checked.key?(_1.path) }.map(&:label)
    end
    assert_equal ["def"], later.("class Order\n  def code = 2\nend", false)
    assert_empty later.("class Order\n  def code = 2\nend", true)
    [true, false].each do |ran|
      assert_equal ["define_method"], later.("def go = Order.define_method(:code) { 2 }", ran) - ["def"]
      # Each file of the app is read, and ReplacedCalls reads the module.
      assert_equal (ran ? [] : ["def"]), later.("def go(path, box)\n  load(path)\n  box.extend(Loud)\nend", ran)
    end
  end

  # A file of the app that such a load runs is among the texts, so the load
  # takes no name away in a test or a setting, whether a switch has the file
  # checked or not. In the app's own code it may run what the app writes.
  def test_a_load_of_a_computed_path_reads_the_same_in_a_checked_test
    load = "def go(path, box)\n  load(path)\n  box.extend(Loud)\n  Order.define_method(:code) { 2 }\nend"
    labels = lambda do |checked, others|
      Sigfactory::Workspace.new("/nowhere").send(:later_definitions, checked, others, Shop.facts).map(&:label) - ["def"]
    end
    %w[config/application.rb test/late_test.rb spec/late_spec.rb db/seeds.rb lib/tasks/late.rake Rakefile script/late.rb].each do |path|
      assert_equal ["define_method"], labels.({ path => load }, {}), path
      assert_equal ["define_method"], labels.({}, { path => load }), path
    end
    assert_equal ["define_method", Sigfactory::Redefined::COMPUTED_LOAD, Sigfactory::Redefined::EXTENDED].sort, labels.({ "app/models/late.rb" => load }, {}).sort
  end

  # A macro that the boot ran is in the facts. One in a method, in a file
  # that the boot left out, or in a template changes the column later.
  def test_a_column_that_later_code_changes_counts
    key = Sigfactory::Signatures::CHANGED
    changed = ->(text, **rest) { written(text, **rest).keys.filter_map { _1.delete_prefix(key) if _1.start_with?(key) } }
    order = "class Order\n  enum :placed_at, { a: 0 }\nend"
    assert_equal ["Order#placed_at"], changed.("def go = Order.enum(:placed_at, { a: 0 })")
    assert_equal ["Order#placed_at"], changed.(order, ran: false)
    ["", "uncompiled "].each { |text| assert_equal ["Order#placed_at"], changed.("#{text}<% Order.enum(:placed_at, { a: 0 }) %>", path: "app/views/orders/_late.html.erb"), text }
    assert_equal ["Coupon#percent", "GiftCoupon#percent"], changed.("def go = GiftCoupon.enum(:percent, { a: 0 })").sort
    assert_includes late("def go = Order.enum(:placed_at, { a: 0 })").keys, "Order"
    [order, "class Order\n  validate { next if go }\n  enum :placed_at, { a: 0 }\nend"].each { assert_empty changed.(_1), _1 }
    # The boot ran the file that the facts name for a model, whoever loaded it.
    assert_empty changed.("module Tracking\n  class Shipment < Record\n    self.table_name = \"tracking_shipments\"\n  end\nend", path: "vendor/tracking/records.rb", ran: false)
  end

  # The boot ran the file of the module, so its def is old, and the mixing is
  # what comes later. A loop over a list that the text writes runs at once.
  def test_a_module_of_the_boot_that_later_code_mixes_into_a_model_counts
    shouting = "module Shouting\n  def percent = \"\#{super}%\"\nend\n"
    ["def go(coupon) = coupon.extend(Shouting)", "def go = Coupon.include(Shouting)", "def go = Coupon.prepend(Shouting)", "def go(coupon) = coupon.singleton_class.include(Shouting)",
     "list.each { |one| one.include(Shouting) }", "[*list].each { |one| one.include(Shouting) }",
     "class Array\n  def each = 7\nend\n[Coupon].each { |one| one.include(Shouting) }"].each { |code| assert_includes late(shouting + code).fetch("Coupon", []), "\\Apercent\\z", code }
    ["", "Coupon.include(Shouting)", "[Coupon, Order].each { |one| one.include(Shouting) }"].each { |code| assert_empty late(shouting + code), code }
  end

  # Redefined gives a body of an unknown name to no object. A model that the
  # text names gets one of any name of its own.
  def test_code_on_a_model_that_the_text_does_not_show_counts
    ["def go = Coupon.define_method(ENV.fetch(\"READER\")) { 7 }", "def go(path) = Coupon.class_eval(File.read(path))"].each do |code|
      found = late(code)
      assert_equal ["Coupon", "GiftCoupon"], found.keys.grep(/\A\w+\z/).sort, code
      assert found.fetch("Coupon").any? { Regexp.new(_1).match?("percent") }, code
    end
    built = late("def go = %w[a b].each { |name| Coupon.define_method(\"with_\#{name}\") { 7 } }")
    refute built.values.flatten.any? { Regexp.new(_1).match?("percent") }
  end

  # A concern's block runs again where code mixes the concern in later, and
  # does not run where the app gives `included` a body of its own.
  def test_a_concern_mixed_in_later_counts
    concern = "module Labelled\n  extend ActiveSupport::Concern\n  included do\n    delegate :title, to: :leaf\n  end\nend\n"
    ["def go(model) = model.include(Labelled)", "class Module\n  def included(*) = yield\nend"].each do |more|
      assert_includes late(concern + more).fetch("Order"), "\\Atitle\\z", more
    end
    assert_includes late(concern, ran: false).fetch("Order"), "\\Atitle\\z"
  end

  def test_a_method_that_the_typed_one_calls_counts
    calling = [C::Contract.new(name: "shop/calls", premises: [], typed: [member("Report", "total", closed: true, calls: ["Coupon#code"])], guards: [], assumed: [])]
    text = "module Odd\n  def code = 7\nend\nCoupon.prepend(Odd) if go"
    assert_equal ["Report#total", "Report#total calls code"], found(text, path: "config/initializers/late.rb", contracts: calling).keys.sort
    assert_empty found("class Checkout\n  def code = 7\nend", path: "config/initializers/late.rb", contracts: calling)
  end

  # A call of Ruby's own counts with a member that is not closed, and the
  # member's own name does not: the signatures list a def of a subclass.
  def test_a_method_of_ruby_that_the_typed_one_calls_counts
    calling = ->(closed) { [C::Contract.new(name: "shop/calls", premises: [], typed: [member("Coupon", "add", closed:, core: ["Array#<<"])], guards: [], assumed: [])] }
    own = "class LateCoupon < Coupon\n  def add(row) = super\nend"
    assert_empty found(own, contracts: calling.(false))
    assert_equal ["Coupon#add calls add"], found(own, contracts: calling.(true)).keys
    ["class Array\n  def <<(row) = 7\nend", "def go(list) = list.define_singleton_method(:<<) { 7 }"].each do |text|
      assert_equal ["Coupon#add calls <<"], found(text, contracts: calling.(false)).keys, text
    end
    assert_equal ["Coupon#add"], found("def go(coupon) = coupon.define_singleton_method(:add) { 7 }", contracts: calling.(false)).keys
  end

  def test_a_mixin_of_the_boot_or_of_another_name_leaves_it
    assert_empty found("module Odd\n  def label = 7\nend\ndef go(coupon) = coupon.extend(Odd)")
    assert_empty found("module Odd\n  def code = 7\nend\nclass Checkout\n  include Odd\nend")
  end

  def test_a_body_that_no_object_with_the_method_answers_leaves_it
    [
      "class Checkout\n  def self.latest = 7\n  def self.code = 7\n  def code = 7\nend",
      "class Checkout\n  def go = define_singleton_method(:code) { 7 }\nend",
      "def go\n  def Checkout.latest = 7\nend",
      "def go = Checkout.define_singleton_method(:latest) { 7 }",
      # A method of a class's own object is none of its instances'.
      "def go\n  def Coupon.code = 7\nend",
      "def go(coupon)\n  def coupon.other = 7\nend"
    ].each { assert_empty found(_1), _1 }
  end

  # The booted app answers what a class body defines, and a file the boot
  # does not load may still reopen the owner itself.
  def test_a_file_the_check_leaves_out_counts
    assert_equal ["Report::<<self#latest"], found("task(:late) { Report.define_singleton_method(:latest) { 7 } }", path: "lib/tasks/late.rake").keys
    assert_equal ["Report::<<self#latest"], found("class Report\n  def self.latest = 7\nend", path: "lib/late.rb").keys
    assert_equal ["customer="], found("task(:late) { Coupon.first.customer = 7 }", path: "lib/tasks/late.rake").keys
    assert_equal ["customer="], found("Coupon.first.customer = 7", path: "config/initializers/late.rb").keys
    # A load runs a file of any name, and one of a folder that tools write
    # where the app names it.
    assert_equal ["Report::<<self#latest"], found("Report.define_singleton_method(:latest) { 7 }", path: "lib/late.rules").keys
    assert_equal READERS, found("module Odd\n  def code = 7\n  def latest = 7\nend\nCoupon.prepend(Odd)", path: "config/late").keys
    assert_empty found("Coupon.first.customer = 7", path: "tmp/late.rules")
    # A call with no receiver in an example runs on the example.
    assert_empty found("RSpec.describe(Coupon) { it('swaps') { swap(7) } }", path: "spec/late_spec.rb")
    assert_equal ["customer="], found("RSpec.describe(Coupon) { it('writes') { swap(7); coupon.customer = 7 } }", path: "spec/late_spec.rb").keys
    assert_equal ["@held"], found("Coupon.first.instance_variable_set(:@held, 7)", path: "Rakefile").keys
    assert_equal ["customer="], found("<p><% coupon.customer = 7 %></p>", path: "app/views/late.html.erb").keys
    # A write on self there is on the view, which is no coupon.
    assert_empty found("<% instance_variable_set(:@held, 7); @held = 7 %>", path: "app/views/late.html.erb")
    assert_equal ["@held"], found("<% coupon.instance_variable_set(:@held, 7) %>", path: "app/views/late.html.erb").keys
    assert_equal ["customer="], found("<p><% uncompiled.customer = 7 %></p>", path: "app/views/late.html.erb").keys
    assert_empty found("<p><%= uncompiled.customer == 7 %> customer=</p>", path: "app/views/late.html.erb")
  end

  # Current answers customer= itself, as CurrentAttributes made it, so the
  # call writes no coupon. A class that does not may pass the call on.
  def test_a_call_on_a_class_counts_unless_the_class_answers_it
    assert_empty found("def go = Current.customer = 7")
    assert_equal ["customer="], found("def go = Checkout.customer = 7").keys
    assert_equal ["customer="], found("def go = Elsewhere.customer = 7").keys
    ["Current.customer = 7", "Current.customer ||= 7", "Current.customer, other = 7, 8", "::Current.customer = 7"].each { assert_empty pending("def go = (#{_1})"), _1 }
    ["Checkout.customer = 7", "Elsewhere.customer = 7", "current.customer = 7", "Current.order.customer = 7", "Current = Order.first\nCurrent.customer = 7"].each { assert_equal ["Order#customer"], pending(_1), _1 }
  end

  # The decisions an app folder keeps stand on those files too.
  def test_another_file_that_changes_decides_again
    Dir.mktmpdir do |root|
      keys = ["task(:a)", "task(:b)"].map do |text|
        File.write(File.join(root, "Rakefile"), text)
        Sigfactory::Workspace.new(root, contracts:).send(:results_key, Shop.facts, [])
      end
      refute_equal(*keys)
    end
  end
end
