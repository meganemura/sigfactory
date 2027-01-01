# frozen_string_literal: true

require "test_helper"

# A class with a method_missing of its own may answer a name that no
# signature holds. Each call that is reported no more has one beside it on a
# class that has none, or on its other side.
class AnsweringClassesTest < Minitest::Test
  def test_xml_tags_with_attributes_or_a_block
    text = <<~RUBY
      xml.feed(lang: "en") do
        attrs = { id: 1 }
        xml.entry attrs
      end
      xml.items { xml.item({ id: 1 }) }
    RUBY
    %w[feed entry items item].each do |name|
      assert xml_answer(text, name), name
    end
  end

  def test_xml_keeps_object_methods_non_tags_and_text_with_a_block
    %w[to_s inspect class raise format puts instruct target].each do |name|
      refute xml_answer("xml.#{name}(id: 1)", name), name
    end
    [
      'xml.entry("text") { child }',
      'xml.entry("text", id: 1) { child }',
      'xml.entry(id: 1, &block)',
      'xml.entry',
      'xml.entry { |key, value| key }',
      'xml.entry { |x,| x }',
      'xml.entry { |(x, y)| x }',
      'xml.entry { |x, *rest| x }',
      'xml.entry { _2 }',
      'xml.entry { |id:| id }',
      'xml.entry(lang: "en") { |key, value| value }',
      'entry(id: 1)',
      "attrs = { id: 1 }\nattrs = 3\nxml.entry attrs",
      "attrs = { id: 1 }\nxml.entry attrs do end",
      "attrs = { id: 1 }\nxml.entry other"
    ].each { |text| refute xml_answer(text, "entry"), text }
    refute xml_answer("xml.instuct!(id: 1)", "instuct!")
    refute xml_answer("xml.entry(id: 1)", "entry", "singleton(::Builder::XmlMarkup)")
    refute xml_answer("xml.entry(id: 1)", "entry", "(::Builder::XmlMarkup | nil)")
    refute xml_answer("xml.entry(id: 1)", "entry", "::Object")
  end

  def xml_answer(text, name, type = "::Builder::XmlMarkup")
    answers = Sigfactory::AnsweringClasses.new(Shop.facts, ->(_) { text }, declared: -> { Set.new }) { [] }
    line = text.lines.index { _1.match?(/\b#{Regexp.escape(name)}(?!\w)/) }
    column = text.lines.fetch(line).index(/\b#{Regexp.escape(name)}(?!\w)/)
    message = "Type `#{type}` does not have method `#{name}`"
    answers.answers?(Sigfactory::Diagnostic.new("feed.rb", line + 1, column, "error", "Ruby::NoMethod", message, nil, nil, nil, nil, nil))
  end

  ROWS = <<~RUBY
    class DelegatingRow
      delegate_missing_to :order
      attr_reader :order
      def note(text) = text
      def initialize(order) = @order = order
    end
    class LowerRow < DelegatingRow
    end
    class WrittenRow
      def method_missing(name, *given) = name == :total ? 5 : super
      def respond_to_missing?(name, all = false) = name == :total || super
    end
    module Answering
      def method_missing(name, *given) = 5
    end
    class MixedRow
      include Answering
    end
    class ClassRow
      class << self
        def method_missing(name, *given) = 5
      end
    end
    class ExtendedRow
      extend Answering
    end
    class HashRow
      include ActiveModel::AttributeMethods
      def initialize(data) = @data = data
      def attributes = @data
      private def attribute(name) = @data[name]
    end
    class DeclaredRow
      include ActiveModel::Model
      include ActiveModel::Attributes
      attribute :total
    end
    class DirtyRow
      include ActiveModel::Dirty
      attr_reader :name
      define_attribute_methods :name
    end
    class WrappedRow < SimpleDelegator
    end
    class OptionRow < ActiveSupport::OrderedOptions
    end
    module OpenRow
      extend self
      def method_missing(name, *given) = 5
    end
    module Inner
      module Answering
      end
      class ClosedRow
        include Answering
      end
      class OpenRow
        include ::Answering
      end
    end
    # Which of two modules of one name a mixin means, where the superclass
    # holds one of them.
    class HeldParent
      module Answering
      end
    end
    class HeldRow < HeldParent
      include Answering
    end
    class LoudParent
      module Loud
        def method_missing(name, *given) = 5
      end
    end
    class LoudRow < LoudParent
      include Loud
    end
    # A module that is included first holds the one the extend means.
    module Twice
      def method_missing(name, *given) = 5
      module Twice
      end
    end
    class TwiceRow
      include Twice
      extend Twice
    end
    class Scope
      class NestedWrappedRow < SimpleDelegator
      end
    end
    class ShownRow
      def total = 5
    end
    class PlainRow
    end
    class AddColour < ActiveRecord::Migration[8.0]
    end
    class AddColourAgain < AddColour
    end
    class Rows
    end
  RUBY

  # Each call, with whether it stays refused.
  CALLS = {
    "DelegatingRow.new(Order.first!).total" => false,
    "LowerRow.new(Order.first!).total" => false,
    "WrittenRow.new.total" => false,
    "MixedRow.new.total" => false,
    "ClassRow.total" => false,
    "ExtendedRow.total" => false,
    "HashRow.new(\"total\" => 5).total" => false,
    "WrappedRow.new(Order.first!).total" => false,
    "(text ? WrittenRow.new : MixedRow.new).total" => false,
    "Comment.first!.total" => false,
    "[DelegatingRow.new(Order.first!)].map(&:total)" => false,
    "[WrittenRow.new].sum(&:total)" => false,
    "(text ? WrittenRow.new : ShownRow.new).total" => false,
    "(text ? WrittenRow.new : Order.first!).total" => false,
    "OptionRow.new.total" => false,
    "ActiveSupport::OrderedOptions.new.total" => false,
    "(Rails.configuration.planned = 3)" => false,
    "OpenRow.total" => false,
    "Inner::OpenRow.new.total" => false,
    "AddColour.change_table(:orders) { 1 }" => false,
    "AddColourAgain.add_column(:orders, :colour, :string)" => false,
    "AddColour.chagne_table(:orders) { 1 }" => true,
    "PlainRow.change_table(:orders) { 1 }" => true,
    "Inner::ClosedRow.new.total" => true,
    "LoudRow.new.total" => false,
    "TwiceRow.new.total" => false,
    "Scope::NestedWrappedRow.new(Order.first!).total" => false,
    "HeldRow.new.total" => true,
    "TwiceRow.total" => true,
    "DirtyRow.new.nmae" => true,
    "[PlainRow.new].map(&:total)" => true,
    "[DelegatingRow.new(Order.first!)].map(&:note)" => true,
    "[WrittenRow.new, PlainRow.new].map(&:total)" => true,
    "PlainRow.new.total" => true,
    "WrittenRow.total" => true,
    "ClassRow.new.total" => true,
    "ExtendedRow.new.total" => true,
    "DeclaredRow.new.totl" => true,
    "Order.first!.totl" => true,
    "LineItem.first!.totl" => true,
    "(text ? WrittenRow.new : PlainRow.new).total" => true,
    "(text ? WrittenRow.new : nil).total" => true
  }.freeze

  def refused(dir, rows:, holder:)
    write = lambda do |path, text|
      FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
      File.write(File.join(dir, path), text)
    end
    write.(rows, ROWS)
    body = CALLS.keys.map { "  def self.call(text) = #{_1}\n" }.join
    write.(holder, "class Holder\n#{body}end\n")
    _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", holder)
    lines = out.lines.filter_map { Integer($1) if _1 =~ /\A#{Regexp.escape(holder)}:(\d+):/ }.uniq
    [CALLS.keys.each_with_index.to_h { |call, index| [call, lines.include?(index + 2)] }, out + err]
  end

  def test_a_name_on_a_class_that_takes_any_is_refused_nowhere
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      found, said = refused(dir, rows: "app/models/rows.rb", holder: "app/models/holder.rb")
      assert_equal CALLS, found, said
    end
  end

  # The autoloaders do not load these files, so their text alone says it.
  def test_a_class_of_a_test_is_read_from_its_text
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      found, said = refused(dir, rows: "test/rows.rb", holder: "test/holder.rb")
      assert_equal CALLS, found, said
    end
  end
end
