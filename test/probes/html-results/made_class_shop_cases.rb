# frozen_string_literal: true

# A class that code makes from nothing, whose block mixes a helper in and
# writes a method of the name that the helper calls. No constant names the
# class, but the helper's method runs on its objects.
# [name, nil, run-time value, target]
BUFFER = "Instance[%w[ActiveSupport::SafeBuffer String Comparable Object]]"
SHOP = { "write" => {
  "app/helpers/money_helper.rb" => "module MoneyHelper\n  def amount(cents) = format(\"%d cents\", cents)\nend\n",
  **("A".."L").to_h { |n| ["app/helpers/made_#{n.downcase}_helper.rb", "module Made#{n}Helper\n  def el = content_tag(:b, \"x\")\nend\n"] },
  "app/mailers/kit_mailer.rb" => "class KitMailer < ActionMailer::Base\n  helper #{("A".."L").map { "Made#{_1}Helper" }.join(", ")}\nend\n",
  "app/models/made_kits.rb" => <<~RUBY
    module MadeKits
      def self.kit0(helper = MadeGHelper)
        kind = Class.new do
          include MadeAHelper
          def content_tag(*) = 7
        end
        kind.new
        7
      end
      def self.kit1(helper = MadeGHelper)
        kind = Class.new do
          include ActionView::Helpers, MadeBHelper
          define_method(:content_tag) { |*| 7 }
        end
        kind.new
        7
      end
      def self.kit2(helper = MadeGHelper)
        kind = Struct.new(:content_tag) do
          include MadeCHelper
        end
        kind.new
        7
      end
      def self.kit3(helper = MadeGHelper)
        kind = Struct.new(:x) do
          include MadeDHelper
          def content_tag(*) = 7
        end
        kind.new
        7
      end
      def self.kit4(helper = MadeGHelper)
        kind = Class.new do
          extend MadeEHelper
          def self.content_tag(*) = 7
        end
        kind.new
        7
      end
      def self.kit5(helper = MadeGHelper)
        kind = Class.new do
          def content_tag(*) = 7
        end.include(MadeFHelper)
        kind.new
        7
      end
      def self.kit6(helper = MadeGHelper)
        kind = Class.new do
          include helper
          def content_tag(*) = 7
        end
        kind.new
        7
      end
      def self.kit7(helper = MadeGHelper)
        kind = Class.new do
          attr_reader :content_tag
          include MadeHHelper
        end
        kind.new
        7
      end
      def self.kit8(helper = MadeGHelper)
        kind = Module.new do
          include MadeIHelper
          def content_tag(*) = 7
        end
        kind.new
        7
      end
      def self.kit9(helper = MadeGHelper)
        kind = Class.new do
          def content_tag(*) = 7
        end
        kind.include(MadeKHelper)
        kind.new
        7
      end
      def self.kit10(helper = MadeGHelper)
        kind = Class.new do
          [MadeLHelper].each { include(_1) }
          def content_tag(*) = 7
        end
        kind.new
        7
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
  ["MC a module that a local holds", nil, "7", "MadeGHelper#el"],
  ["MC an attribute reader", nil, "7", "MadeHHelper#el"],
  ["MC a module made from nothing", nil, "7", "MadeIHelper#el"],
  ["MC an include on the local", nil, "7", "MadeKHelper#el"],
  ["MC a block of the include", nil, "7", "MadeLHelper#el"],
  ["MC a helper that no made class takes, control", nil, BUFFER, "MadeJHelper#el"]
].freeze
