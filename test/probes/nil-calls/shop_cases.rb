# frozen_string_literal: true

# A call on a value that may be nil takes the type of the other class where
# nil cannot answer the name. In the
# first cases it cannot; in the others something gives nil the name, or the
# def gives a value past the call that raised.
NAMES = %w[plain kept past apart stored aside late early tried modified ensured aliased missing_no mixed tuned to_text].freeze

SHOP = {
  "write" => {
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    "config/initializers/nil_names.rb" => "class NilClass\n  def early = 1\nend\n",
    # No boot runs this file, and nothing says when code may.
    "script/nil_names.rb" => "NilClass.define_method(:late) { 1 }\nclass NilClass\n  alias aliased object_id\nend\n[nil.class].each { |type| type.include(NilNames) }\n",
    "lib/nil_names.rb" => "module NilNames\n  def mixed = 1\nend\n",
    "lib/calm.rb" => "module Calm\n  refine(NilClass) { def tuned = 1 }\nend\n",
    "app/models/nil_box.rb" => <<~RUBY
      class NilBox
        #{NAMES.map { "def #{_1} = \"a\"" }.join("\n  ")}
        def to_str = "a"
        def to_s = "a"
      end
    RUBY
  }.merge("app/models/nil_shop.rb" => <<~RUBY)
    class NilShop
      def pick(on) = on == 1 ? NilBox.new : nil
      def plain = pick(1).plain
      def kept
        box = pick(1)
        box.kept
      end
      def late = pick(2).late
      def early = pick(2).early
      def aliased = pick(2).aliased
      def mixed = pick(2).mixed
      def tuned = pick(2).tuned
      def text = pick(2).to_s
      def aside = pick(2)&.aside
      def modified = (pick(2).modified rescue 1)
      def tried
        pick(2).tried
      rescue NoMethodError
        1
      end
      def past
        name = 1
        begin
          name = pick(2).past
        rescue NoMethodError
          name
        end
        name
      end
      def ensured
        pick(2).ensured
      ensure
        return 5
      end
      def convert = pick(1).to_str
      def converted = String.try_convert(pick(2))
      def parts(on) = on == 1 ? [1, 2, 3] : nil
      def some = parts(1).slice(1..2)
      def one = parts(1).slice(0)
      def each_one = parts(1).each_slice(2)
      def beside = pick(1).apart
      def alone
        box = nil
        [1].each { box = NilBox.new }
        [box.apart].first
      end
      def alone_in_a_variable
        @box = nil
        fill
        [@box.stored].first
      end
      def fill = @box = NilBox.new
    end
  RUBY
}.freeze

CASES = [
  ["nil cannot answer it", nil, '"a"', "NilShop#plain"],
  ["nil cannot answer it, through a local", nil, '"a"', "NilShop#kept"],
  ["an overload that the argument chooses", nil, "[2, 3]", "NilShop#some"],
  ["the first overload", nil, "1", "NilShop#one"],
  ["an overload with no block", nil, "[1, 2, 3].each_slice(2)", "NilShop#each_one"],
  ["a script defines it on nil", nil, "1", "NilShop#late"],
  ["the boot defined it on nil", nil, "1", "NilShop#early"],
  ["a script gives nil an alias of it", nil, "8", "NilShop#aliased"],
  ["a module with it is mixed in later", nil, "1", "NilShop#mixed"],
  ["a refinement", nil, "1", "NilShop#tuned"],
  ["nil's own", nil, '""', "NilShop#text"],
  ["safe navigation", nil, "nil", "NilShop#aside"],
  ["a rescue modifier", nil, "1", "NilShop#modified"],
  ["a rescue", nil, "1", "NilShop#tried"],
  ["a local that keeps its value past the raise", nil, "1", "NilShop#past"],
  ["an ensure that returns", nil, "5", "NilShop#ensured"],
  ["a conversion that asks for the name", nil, "nil", "NilShop#converted"],
  ["a local that a block writes", nil, '"a"', "NilShop#alone"],
  ["a name that a call on nil alone takes away", nil, '"a"', "NilShop#beside"],
  ["a variable that another method writes", nil, '"a"', "NilShop#alone_in_a_variable"]
].freeze
