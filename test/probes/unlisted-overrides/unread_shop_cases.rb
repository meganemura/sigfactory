# frozen_string_literal: true

# A booted app: a file that the check leaves out and that the boot does not
# load holds the class below. [name, nil, run-time value, target]
BASE = ->(n) { "class Base#{n}\n  def title#{n} = \"t\"\n  def label = title#{n}\nend\n" }
SHOP = { "write" => {
  **(0..14).to_h { |n| ["app/models/base#{n}.rb", BASE.(n)] },
  "app/models/base5.rb" => "class Base5\n  def initialize\n    @title = \"t\"\n  end\n\n  def label = @title\nend\n",
  "app/models/base10.rb" => "class Base10\n  def initialize\n    @title = \"t\"\n  end\n\n  def label = @title\nend\n",
  "app/models/base11.rb" => "class Base11\n  def initialize\n    @title11 = \"t\"\n  end\n\n  def label = @title11\nend\n",
  "app/models/base13.rb" => "class Base13\n  def initialize\n    @title13 = \"t\"\n  end\n\n  def label = @title13\nend\n",
  "app/models/loud11.rb" => "module Loud11\n  def set = @title11 = 1\nend\n",
  "app/models/loud12.rb" => "module Loud12\n  def title12 = 1\nend\n",
  "app/models/base7.rb" => "class Base7\n  def self.title7 = \"t\"\n  def self.label = title7\nend\n",
  "app/models/loud6.rb" => "module Loud6\n  def title6 = 1\nend\n",
  "app/models/installer.rb" => "class Installer\n  def self.run = require_relative(\"../../tmp/late/all\")\nend\n",
  "tmp/late/all.rb" => <<~RUBY
    class Apart0
      def title0 = 1
    end

    class Sub1 < Base1
      def title1 = 1
    end

    class Sub2 < Base2
    end

    class SubSub2 < Sub2
      def title2 = 1
    end

    class Base3
      def title3 = 1
    end

    module Loud4
      def title4 = 1
    end

    class Sub4 < Base4
      include Loud4
      def title4 = super
    end

    class Sub5 < Base5
      def initialize
        @title = 1
      end
    end

    class Mid6 < Base6
      undef_method :title6 if false
    end

    class Sub6 < Mid6
      prepend Loud6
    end

    module Loud7
      def title7 = 1
    end

    class Sub7 < Base7
      extend Loud7
    end

    class Sub7
      singleton_class.prepend(Loud7)
    end

    module Deep
      class Sub8 < ::Base8
        def title8 = 1
      end
    end

    class Sub9 < [Base9][0]
      def title9 = 1
    end

    class Sub10 < Base10
      def initialize = nil
    end

    class Sub11 < Base11
      include Loud11
    end

    Base12.prepend(Loud12)

    Base13.class_eval do
      def set = @title13 = 1
    end

    class Sub14 < ApplicationRecord
      def title14 = 1
    end
  RUBY
} }.freeze
CASES = [
  ["control: a class apart", nil, "\"t\"", "Base0#label"],
  ["a subclass", nil, "1", "Base1#label"],
  ["a subclass of a subclass", nil, "1", "Base2#label"],
  ["the class opened again", nil, "1", "Base3#label"],
  ["a module of the file in a subclass", nil, "1", "Base4#label"],
  ["a variable that a subclass writes", nil, "1", "Base5#label"],
  ["a module of the app in a subclass", nil, "1", "Base6#label"],
  ["a module that a subclass extends", nil, "1", "Base7.label"],
  ["a subclass in a module", nil, "1", "Base8#label"],
  ["a subclass whose parent is a value", nil, "1", "Base9#label"],
  ["a subclass whose initialize writes nothing", nil, "nil", "Base10#label"],
  ["a variable that a module of a subclass writes", nil, "1", "Base11#label"],
  ["a module that the file mixes in", nil, "1", "Base12#label"],
  ["a variable written in a block on the class", nil, "1", "Base13#label"],
  ["control: a subclass of another class", nil, "\"t\"", "Base14#label"]
].freeze
