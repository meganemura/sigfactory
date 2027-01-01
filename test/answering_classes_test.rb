# frozen_string_literal: true

require "test_helper"

# A class with a method_missing of its own may answer a name that no
# signature holds. Each call that is reported no more has one beside it on a
# class that has none, or on its other side.
class AnsweringClassesTest < Minitest::Test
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

  # Builder's own class makes a tag of any name.
  def test_the_xml_builder_makes_a_tag_of_any_name
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/feed.rb"), <<~RUBY)
        require "builder"
        class Feed
          def self.write
            xml = Builder::XmlMarkup.new(indent: 2)
            xml.feed(id: 1) { xml.title("a") }
          end
          def self.misspelled = Builder::XmlMarkup.nwe
          def self.odd = Builder::XmlMarkup.new.instuct!
          def self.bare = Plain.new.raw!("a")
          def self.own = Loose.new.raw!("a")
          def self.below = Looser.new.raw!("a")
        end
        class Feed::Plain < Builder::XmlMarkup
        end
        class Feed::Loose < Builder::XmlMarkup
          def method_missing(name, *args, &block)
            return cdata!(args.first.to_s) if name.end_with?("!")
            super
          end
        end
        class Feed::Looser < Feed::Loose
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/feed.rb")
      assert_equal %w[7 8 9], out.lines.filter_map { _1[/feed\.rb:(\d+):/, 1] }, out + err
      assert_equal "<feed id=\"1\"/>", Builder::XmlMarkup.new.feed(id: 1).to_s if defined?(Builder::XmlMarkup)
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
