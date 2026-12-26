# frozen_string_literal: true

require "test_helper"

# Raises reads texts: whose def a call of raise stands in, and whether a
# text gives the name to anything.
class RaisesTest < Minitest::Test
  # A word of a list counts wherever the list goes: what splits a sentence
  # again, or takes a part of it, gives the word to a method that writes one.
  def test_a_word_of_a_list_that_goes_into_sentences_may_name_a_method
    words = "words = %w[tip raise fill]\n"
    ["", "puts \"a \#{words.join(\" \")}\"\n", "Order.infect_an_assertion(:taken, \" \#{words[1]}\".strip)\n"].each do |more|
      refute_includes Sigfactory::Raises.free({ "a.rb" => "#{words}#{more}" }), "raise", more
    end
  end

  # A page may write Ruby that names its module, or its superclass, by a tag.
  # Its text and the Ruby it compiles to show a cut call alone.
  def test_a_module_that_a_tag_prints_has_no_name
    ["@job.extend(<%= @name %>)", "@job.extend(Loud, <%= @name %>)", "@job.extend(Lo<%= @name %>ud)", "@job.extend(\n  <%= @name %>\n)", "@job.extend(pick(1), <%= @name %>)",
     "  extend <%= @name %>\n", "class Thread; include <%= @name %>; end", "@job&.extend <%= @name %> if @loud", "if @loud then extend <%= @name %> end",
     "<% if @loud %>include <%= @name %><% end %>"].each do |page|
      assert_nil Sigfactory::Raises.lent({ "a.erb" => Sigfactory::Raises.printed(page) }, Set["Thread"]), page
      assert_equal %w[raise fail], Sigfactory::Raises.free({ "a.erb" => Sigfactory::Raises.printed(page) }), page
    end
    ["We extend <%= @plan %> to you", "<p>Please include <%= @note %></p>", "<p>include <%= @count %> items</p>", "extended <%= @plan %>", "We extend (not) your plan, <%= @name %>.",
     "<% @job.extend(Loud) %> and <%= @name %>", "<% @job.extend Loud %> and <%= @name %>", "class << <%= @name %>"].each do |page|
      assert_empty Sigfactory::Raises.printed(page), page
    end
    ["class Shop::Order < <%= @base %>\nend", "class Order < Par<%= @part %>\nend"].each do |page|
      assert_equal({ "Order" => Set[""] }, Sigfactory::Raises.lines({ "a.erb" => Sigfactory::Raises.printed(page) }).parents, page)
    end
  end

  # A module that a text gives to an object may end on a Thread, whose raise
  # returns. One in the body of a class the facts hold does not count: they
  # say what its superclasses are.
  def test_a_module_is_lent_where_the_facts_cannot_say_to_whom
    held = Set["Order", "Order::Line", "Marked"]
    lent = ->(text) { Sigfactory::Raises.lent({ "a.rb" => text }, held) }
    {
      "class Order\n  include Loud\n  extend Quiet\n  class << self\n    include Named\n  end\n  class Line\n    prepend Priced\n  end\nend" => [],
      "module Marked\n  extend ActiveSupport::Concern\n  included { include Loud }\nend" => [],
      "class Thread\n  include Loud\nend" => ["Loud"],
      "class Order\n  class Thread\n    include Loud\n  end\nend" => ["Loud"],
      "def go(job) = job.extend(Other::Loud)" => ["Loud"],
      "class Order\n  def go = extend(Loud)\nend" => ["Loud"],
      "class Order\n  class << other\n    include Loud\n  end\nend" => ["Loud"],
      "Thread.include(Loud)" => ["Loud"],
      "Thread.class_eval { include Loud }" => ["Loud"],
      "Thread.class_eval \"include Loud\"" => ["Loud"],
      "include Loud" => ["Loud"],
      "Marked.class_eval \"class Order\n  include Loud\nend\"" => ["Loud"],
      "append_features(Thread)" => nil,
      "Loud.send(:append_features, Thread)" => nil,
      "Loud.append_features(Thread)" => ["Loud"],
      "refine(Thread) { import_methods Loud }" => ["Loud"],
      "translate(:\"import_\#{reason}\")" => [],
      "Loud.refinements.each { |made| made.send(:\"import_\#{word}\", Loud) }" => nil,
      "it(\"sorts 2 orders and does include them\") { 1 }" => [],
      "it(\"sorts 2 orders and does include them\") { eval(code) }" => nil,
      "File.write(\"a.rb\", \"sorts 2 orders and does so\\nThread.include(Loud)\".lines.last)" => ["Loud"],
      "ERB.new(\"sorts 2 orders here <% Thread.include(Loud) %>\").result" => ["Loud"],
      "File.write(\"a.rb\", \"sorts 2 orders and Thread.include(Loud)\".split(\" and \").last)" => ["Loud"],
      "File.write(\"a.rb\", \"sorts 2 orders and include Loud\".split(\" and \").last)" => ["Loud"],
      "File.write(\"a.rb\", \"sorts 2 orders and Thread.send(:include, Loud)\".split(\" and \").last)" => nil,
      "it(\"does include order\") { 1 }" => nil,
      "raise Invalid, \"The order's lines must include sku\"" => [],
      "job.instance_eval \"eval'include loud\" + \"'\"" => nil,
      "Thread.include(Module.new { include Loud })" => ["Loud"],
      "made = Module.new { include Loud }\nThread.include(made)" => ["Loud"],
      "made = Loud\nThread.include(made)" => nil,
      "def go(made) = Thread.include(made)\nmade = Module.new" => nil,
      "Thread.include(*mods)" => nil,
      "job.send(:extend, Loud)" => nil,
      "job.send(\"ext\#{x}\", Loud)" => nil,
      "Loud.instance_method(:go).bind_call(job)" => nil,
      "Loud.public_send(:instance_method, :go)" => nil,
      "Copy = Loud\njob.extend(Copy)" => nil,
      "class Thread\n  include(*MODULES)\nend" => nil,
      "class Thread\n  [Loud].each { |mod| include mod }\nend" => nil,
      "class Thread\n  include Loud.itself\nend" => nil,
      "class Thread\n  def self.take(mod) = include(mod)\n  take Loud\nend" => nil,
      "class Thread\n  include Marked\nend\nmodule Marked\n  included { include(*[Loud]) }\nend" => nil,
      "class Thread\n  include Marked\nend\nmodule Marked\n  included { include Loud }\nend" => %w[Marked Loud],
      "module Marked\n  included { include(*[Loud]) }\nend" => [],
      "it { expect(rows).to include(order) }" => [],
      "it { expect(rows).not_to match(a: include(order)) }" => [],
      "it { include(\"text\", 1, /a/) }" => [],
      "has_many :orders, extend: Loud" => ["Loud"],
      "has_many :orders, extend: loud" => nil,
      "after_action :log, prepend: true" => [],
      "\"https://\".prepend(\"a\")\nexpect(list).to include(1, 2)" => [],
      "RSpec.configure { |c| c.include Loud, type: :model }" => ["Loud"],
      "module Marked\n  extend self\nend" => []
    }.each { |text, names| names.nil? ? assert_nil(lent.(text), text) : assert_equal(names, lent.(text)&.to_a, text) }
  end

  def test_a_call_is_its_classs_only_in_a_def_of_the_body
    text = <<~'RUBY'
      module Shop
        class Order
          def close = raise("closed")
          def self.find(id) = id || raise(ArgumentError)
          class << self
            def last = [1].each { fail "none" }
          end
          included { def late = raise }
          def outer
            def inner = raise
            other.raise
            self.raise "x"
          end
          raise "in the body"
        end
        class Order::Line
          def total = raise
        end
      end
      def top = raise
      class ::Cart
        def pay = raise
      end
    RUBY
    calls = Sigfactory::Raises.calls(text).map { [_1.line, _1.column, _1.name, _1.owner, _1.own] }
    assert_equal [
      [3, 16, "raise", "Shop::Order", false],
      [4, 30, "raise", "Shop::Order", true],
      [6, 28, "fail", "Shop::Order", true],
      [12, 11, "raise", "Shop::Order", false],
      [22, 12, "raise", "Cart", false]
    ], calls
  end

  # Active Support runs the block of `class_methods` in the module
  # ClassMethods of the concern.
  def test_a_def_of_class_methods_is_of_the_concerns_module
    owners = ->(text, concerns: true) { Sigfactory::Raises.calls(text, concerns: concerns).map { [_1.owner, _1.own] } }
    text = "module Scoped\n  class_methods do\n    def one = raise\n  end\nend"
    assert_equal [["Scoped::ClassMethods", false]], owners.(text)
    assert_empty owners.(text, concerns: false)
    ["class_methods { def one = raise }", "module Scoped\n  class << self\n    class_methods { def one = raise }\n  end\nend", "module Scoped\n  other.class_methods { def one = raise }\nend",
     "module Scoped\n  class_methods(1) { def one = raise }\nend", "module Scoped\n  included { def one = raise }\nend"].each { |other| assert_empty owners.(other), other }
  end

  def test_the_column_counts_characters
    assert_equal [[2, 18]], Sigfactory::Raises.calls("class Q\n  def get = \"é\" || raise\nend\n").map { [_1.line, _1.column - 1] }
  end

  def test_a_name_is_free_where_no_text_defines_or_spells_it
    {
      "Rails.application.configure do\n  config.active_support.disallowed_deprecation = :raise\nend" => %w[raise fail],
      "module Shop\n  class Application < Rails::Application\n    config.action_controller.action_on_unpermitted_parameters = :raise if Rails.env.test?\n  end\nend" => %w[raise fail],
      "kept = Rails.application.configure do\n  config.active_support.disallowed_deprecation = :raise\nend" => %w[fail],
      "Rails.application.configure do\n  config_accessor(config.active_support.disallowed_deprecation = :raise)\nend" => %w[fail],
      "Rails.application.configure do\n  config.active_support.disallowed_deprecation = :raise.tap { config_accessor _1 }\nend" => %w[fail],
      "Rails.application.configure do\n  config.active_support.disallowed_deprecation = :raise\nend\nconfig_accessor Rails.application.config.active_support.disallowed_deprecation" => %w[fail],
      "Rails.application.configure do\n  config.active_support.disallowed_deprecation = :raise\nend\nmodule Quiet\n  def config = self\nend" => %w[fail],
      "Rails.application.configure do\n  config.active_support.disallowed_deprecation = :raise\nend\nmodule Rails\n  module Quiet\n  end\nend" => %w[raise fail],
      "module Shop\n  module Rails\n  end\n  Rails.application.configure do\n    config.active_support.disallowed_deprecation = :raise\n  end\nend" => %w[fail],
      "Rails = Quiet\nRails.application.configure do\n  config.active_support.disallowed_deprecation = :raise\nend" => %w[fail],
      "config.active_support.disallowed_deprecation = :raise" => %w[fail],
      "Quiet.reader = :raise" => %w[fail],
      "config_accessor(Struct.new(:x).new.x = :raise)" => %w[fail],
      "config_accessor :raise" => %w[fail],
      "Rails.application.configure do\n  config.active_support.disallowed_deprecation = :raise\nend\neval \"Rails = Quiet\"" => %w[fail],
      "Rails.application.configure do\n  config.active_support.disallowed_deprecation = :raise\nend\nTag.create!(tag: \"\#{word}_\#{i}\")" => %w[raise fail],
      "config_accessor :\"ra\\x69se\"" => %w[fail],
      "config_accessor \"ra\" \"ise\"" => %w[fail],
      "config_accessor \"\#{\"ra\"}ise\"" => %w[fail],
      "%w[ra fa].each { config_accessor :\"\#{_1}i\#{_1}\" }" => [],
      "%w[ra na].each { config_accessor \"\#{_1}ise\" }" => %w[fail],
      "puts \"\#{name}\", \"\#{name} raises\"" => %w[raise fail],
      "Rails.application.configure do\n  config.active_support.disallowed_deprecation = :raise\nend\nconfig_accessor Rails.application.config.active_support.public_send(:\"disallowed\\x5fdeprecation\")" => %w[fail],
      "Rails.application.configure do\n  config.active_support.disallowed_deprecation = :raise\nend\nObject.const_set(name, Quiet)" => %w[fail],
      "config_accessor(\"ra\" + \"ise\")" => %w[fail],
      "op = +\"ra\"\nop << \"ise\"\nconfig_accessor op" => %w[fail],
      "op = \"ra\"\nop += \"ise\"\nconfig_accessor op" => %w[fail],
      "config_accessor %w[ra ise].join" => %w[fail],
      "puts name + \"s\", name + \"e\", \"l\" + name" => %w[raise fail],
      "class_eval \"config_accessor :raise\"" => %w[fail],
      "code = \"config_accessor :raise\"\nclass_eval code" => %w[fail],
      "class_eval \"def raise = :kept\"" => %w[fail],
      "code = \"def raise = :kept\"\nrun code" => %w[fail],
      "class_eval \"class_eval 'config_accessor :raise'\"" => %w[fail],
      "class_eval 'config_accessor :\"ra\\x69se\"'" => %w[fail],
      "class_eval \"config_accessor :ra\#{rest}\"" => %w[fail],
      "class_eval \"def \#{kind}ise = 1\"" => %w[fail],
      "class_eval \"def \#{kind} = 1; \" + \"alias raise \#{kind}\"" => %w[fail],
      "class_eval <<~RUBY\n  def \#{kind}\n    raise \"\#{kind} is missing\"\n  end\nRUBY" => %w[raise fail],
      "puts \"Please raise an issue: \#{url}\", \"it will fail, or raise\", \"caf\\xFF raise\"" => %w[raise fail],
      "Rails.application.configure do\n  config.active_support.disallowed_deprecation = :raise\nend\neval \"Object.const_set(:Rails, Quiet)\"" => %w[fail],
      "enum :state, { pass: 0, fail: 1 }" => %w[raise],
      "%w[raise other].each { define_method(_1) { 5 } }" => %w[fail],
      "self.kept = :raise" => %w[fail],
      "module Quiet\n  def fail(*) = nil\nend" => %w[raise],
      "raise ArgumentError, \"we raise\"" => %w[raise fail]
    }.each do |text, free|
      assert_equal free, Sigfactory::Raises.free({ "app/a.rb" => text }), text
    end
  end

  def test_the_lines_of_superclasses_are_read_by_the_last_name
    lines = Sigfactory::Raises.lines(
      "a.rb" => "Worker = Thread\nclass Jobs::Q < Shop::Base\nend\nclass Q < Struct.new(:id)\nend\nclass R < (Thread)\nend\nclass S\nend",
      "b.rb" => "eval \"Late = Thread\"\nputs \"Not code\", \"class: Neither\""
    )
    assert_equal({ "Q" => Set["Base", "Struct"], "R" => Set[""] }, lines.parents)
    assert_equal %w[Late Thread Worker], lines.loose.sort
    refute lines.open
  end

  def test_code_that_no_literal_gives_may_write_any_constant
    ["eval(code)", "Shop.module_eval \"\#{name} = Thread\"", "Shop.send(:module_eval, code)", "Shop.class_eval(*lines)", "%w[a].each(&method(:eval))"].each do |text|
      assert Sigfactory::Raises.lines("a.rb" => text).open, text
    end
    assert Sigfactory::Raises.lines("a.rb" => "Shop.module_eval \"const_set(:Late, Thread)\"").open
    assert Sigfactory::Raises.lines("a.rb" => "code = \"eval(rest)\"").open
    ["Shop.module_eval \"Late = Thread\"", "Shop.class_eval { attr_reader :code }", "Shop.class_eval(&block)"].each do |text|
      refute Sigfactory::Raises.lines("a.rb" => text).open, text
    end
  end

  def test_a_constant_set_by_name_may_be_any
    ["Object.const_set(:Late, Thread)", "Object.send(:const_set, name, Thread)", "Object.send(\"const_\\x73et\", name, Thread)"].each do |text|
      assert Sigfactory::Raises.lines("a.rb" => text).open, text
    end
    refute Sigfactory::Raises.lines("a.rb" => "Object.const_get(:Late)").open
    refute Sigfactory::Raises.lines("a.rb" => "Tag.create!(tag: \"\#{word}_\#{i}\")").open
    assert Sigfactory::Raises.lines("a.rb" => "Object.send(\"const_\#{verb}\", :Q, Thread)").open
  end

  def test_a_name_of_a_library_is_free_where_no_text_gives_it
    names = %w[reject_unauthorized_connection]
    assert_equal names, Sigfactory::Raises.free({ "a.rb" => "class Gate\n  def known = @guest || reject_unauthorized_connection\nend\n" }, names)
    ["def reject_unauthorized_connection = :refused", "define_method(:reject_unauthorized_connection) { :refused }", "gate.stub(\"reject_unauthorized_connection\")"].each do |text|
      assert_empty Sigfactory::Raises.free({ "a.rb" => "class Gate\n  #{text}\nend\n" }, names), text
    end
  end

  def test_a_bare_call_of_a_name_counts_in_a_block_too
    text = "def known\n  é = 1; reject\n  each { reject }\n  gate.reject\n  :reject\nend\n"
    assert_equal [[2, 9], [3, 9]], Sigfactory::Raises.bare(text, ["reject"]).sort
    assert_empty Sigfactory::Raises.bare("def known = 1\n", ["reject"])
  end
end
