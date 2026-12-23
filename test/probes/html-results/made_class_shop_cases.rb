# frozen_string_literal: true

# A class that code makes from nothing, whose block mixes a helper in and
# writes a method of the name that the helper calls. No constant names the
# class, but the helper's method runs on its objects.
# [name, nil, run-time value, target]
BUFFER = "Instance[%w[ActiveSupport::SafeBuffer String Comparable Object]]"
helper = ->(name) { "module #{name}\n  def el = content_tag(:b, \"x\")\nend\n" }
SHOP = { "write" => {
  "app/helpers/money_helper.rb" => "module MoneyHelper\n  def amount(cents) = format(\"%d cents\", cents)\nend\n",
  **%w[A B C D E F G H I J].to_h { |n| ["app/helpers/made_#{n.downcase}_helper.rb", helper.("Made#{n}Helper")] },
  "app/models/made_kits.rb" => <<~RUBY
    module MadeKits
      def self.a = Class.new do
        include MadeAHelper
        def content_tag(*) = 7
      end
      def self.b = Class.new do
        include ActionView::Helpers, MadeBHelper
        define_method(:content_tag) { |*| 7 }
      end
      def self.c = Struct.new(:content_tag) do
        include MadeCHelper
      end
      def self.d = Struct.new(:x) do
        include MadeDHelper
        def content_tag(*) = 7
      end
      def self.e = Class.new do
        extend MadeEHelper
        def self.content_tag(*) = 7
      end
      def self.f = Class.new do
        def content_tag(*) = 7
      end.include(MadeFHelper)
      def self.g(helper = MadeGHelper) = Class.new do
        include helper
        def content_tag(*) = 7
      end
      def self.h = Class.new do
        attr_reader :content_tag
        include MadeHHelper
      end
      def self.i = Module.new do
        include MadeIHelper
        def content_tag(*) = 7
      end
    end
  RUBY
} }.freeze
CASES = [
  ["MC a def beside the include", nil, "7", "MadeAHelper#el"],
  ["MC a define_method beside an include of two", nil, "7", "MadeBHelper#el"],
  ["MC a member of a Struct", nil, "7", "MadeCHelper#el"],
  ["MC a def in a Struct", nil, "7", "MadeDHelper#el"],
  ["MC a def of the class beside an extend", nil, "7", "MadeEHelper#el"],
  ["MC an include after the block", nil, "7", "MadeFHelper#el"],
  ["MC a module that a parameter holds", nil, "7", "MadeGHelper#el"],
  ["MC an attribute reader", nil, "nil", "MadeHHelper#el"],
  ["MC a module made from nothing", nil, "7", "MadeIHelper#el"],
  ["MC a helper that no made class takes, control", nil, BUFFER, "MadeJHelper#el"]
].freeze
