# frozen_string_literal: true

# Code that runs, over lists and tables of classes, and more ways to another class. For shop_groups.rb.
small = { "app/models/zlid.rb" => "class Zlid\n  def initialize(size) = @size = size\n  def zname = \"lid\"\n  def zlid = 1\nend\n", "app/models/zpeg.rb" => "class Zpeg\n  def zname = \"peg\"\n  def zpeg = 1\nend\n" }
page = ->(body) { { "app/services/zpage.rb" => "class Zpage\n#{body}end\n" } }
kid = ->(text) { { "app/models/zkid.rb" => text } }
one = ->(name, body, more = {}) { [name, small.merge(page[body]).merge(more), "Zpage"] }
[
  one["right code over a table", <<~R],
    ZA = { "lid" => Zlid, "peg" => Zpeg }.freeze
    ZB = [Zlid, Zpeg].freeze
    ZC = [Zpeg.new, Zlid.new(1)].freeze
    ZD = [Zlid, Zpeg].freeze
    ZE = { "lid" => Zlid, "peg" => Zpeg }.freeze
    ZF = [Timeout::Error, ActiveRecord::RecordInvalid].freeze
    def za = ZA["lid"].new(1).zlid
    def zb = ZB.last.new.zpeg
    def zc = ZC.first.zpeg
    def zd = ZD.include?("a".class)
    def ze
      kind = "lid"
      made = ZE.fetch(kind)
      kind == "lid" ? made.new(1).zname : made.new.zname
    end
    def zf
      raise ActiveRecord::RecordInvalid
    rescue *ZF => error
      error.is_a?(ActiveRecord::RecordInvalid) ? error.record : 1
    end
  R
  one["right code one class", <<~R],
    ZA = { "lid" => Zlid }.freeze
    ZB = { "peg" => Zpeg, "none" => nil }.freeze
    ZC = [Zlid].freeze
    def za = ZA["lid"].new(1).zlid
    def zb = ZB["peg"].new.zpeg
    def zb2 = ZB.fetch("peg").new.zpeg
    def zc = ZC.first.new(1).zlid
    def zc2 = ZC.map { |each| each.new(1) }.first.zlid
  R
  one["class with extended concern", "  ZA = [Zkid].freeze\n  def za = ZA.first.zmade\n  def zb = ZA.map(&:zmade)\n", kid["module Zmaker\n  extend ActiveSupport::Concern\n  class_methods do\n    def zmade = 1\n  end\nend\nclass Zkid\n  include Zmaker\nend\n"]],
  one["mailer and job", "  ZA = { \"a\" => ReceiptMailer }.freeze\n  ZB = [Zjob].freeze\n  def za = ZA[\"a\"].respond_to?(:receipt)\n  def zb = ZB.first.perform_later.class\n", { "app/jobs/zjob.rb" => "class Zjob < ActiveJob::Base\n  def perform = 1\nend\n" }],
  one["enum-like objects", "  ZA = [Zkid.new(1), Zkid.new(2)].freeze\n  def za = ZA.find { |each| each.size == 2 }.size\n  def zb = ZA.map(&:size)\n  def zc = ZA.index_by(&:size)\n", kid["class Zkid\n  attr_reader :size\n  def initialize(size) = @size = size\nend\n"]],
  one["Struct with a name", "  ZA = [Zkid.new(1)].freeze\n  def za = ZA.first\n", kid["Zkid = Struct.new(:size)\n"]],
  one["Struct below a class", "  ZA = [Zkid.new(1)].freeze\n  def za = ZA.first\n  def zb = ZA.first.size\n", kid["class Zkid < Struct.new(:size)\nend\n"]],
  one["Data below a class", "  ZA = [Zkid.new(1)].freeze\n  def za = ZA.first\n", kid["class Zkid < Data.define(:size)\nend\n"]],
  one["new that a gem's module changes at the boot", "  ZA = [Zkid.new].freeze\n  def za = ZA.first\n", { "app/models/zkid.rb" => "class Zkid\n  prepend Zmore\n  extend Znew\nend\n", "app/models/zmore.rb" => "module Zmore\nend\n", "app/models/znew.rb" => "module Znew\n  def new(*) = :odd\nend\n" }],
  one["singleton new made by a macro", "  ZA = [Zkid.new].freeze\n  def za = ZA.first\n", kid["class Zkid\n  define_singleton_method(:new) { |*| ENV[\"ZNONE\"] ? super() : :odd }\nend\n"]],
  one["new changed only in the tests", "  ZA = [Zkid.new].freeze\n  def za = ZA.first\n", kid["class Zkid\nend\n"].merge("config/initializers/zz.rb" => "Rails.application.config.to_prepare { Zkid.singleton_class.send(:define_method, :new) { |*| :odd } if Rails.env.test? }\n")],
  one["class exists only by the tests' environment", "  ZA = [Zkid].freeze\n  def za = ZA.first\n", { "app/models/zkid.rb" => "class Zkid\nend\n", "config/environments/test.rb" => "Rails.application.configure do\n  config.eager_load = false\n  config.autoload_paths << Rails.root.join(\"ztest\")\nend\n", "ztest/zpage/zkid.rb" => "class Zpage::Zkid\nend\n" }],
  one["class of another root folder, computed", "  ZA = [Zkid].freeze\n  def za = ZA.first\n", kid["class Zkid\nend\n"].merge("config/initializers/zz.rb" => "Rails.application.config.to_prepare { Zpage.const_set(:Zkid, Zlid) if Rails.env.test? }\n")],
  one["autoload to a gem's name", "  ZA = [Zkid].freeze\n  autoload :Zkid, \"timeout\" if ENV[\"ZNONE\"]\n  def za = ZA.first\n", kid["class Zkid\nend\n"]],
  one["constant from an included gem module", "  include Zgem if defined?(Zgem)\n  ZA = [Error].freeze\n  def za = ZA.first\n", { "app/models/error.rb" => "class Error\nend\n", "config/initializers/zz.rb" => "module Zgem\n  Error = ::Timeout::Error\nend\n" }],
  one["base from a library with a constant", "  class Zin < Net::HTTP\n    ZA = [Error].freeze\n    def self.zfirst = ZA.first\n  end\n  def za = Zin.zfirst\n", { "app/models/error.rb" => "class Error\nend\n", "config/initializers/zz.rb" => "require \"net/http\"\n" }],
  one["list in a class body of a class made later", "  ZA = [Zlid].freeze\n  def za = ZA.first\n  def zb = Class.new(Zpage) { const_set(:ZA, [1]) }.new.za\n"],
  one["values handed on", "  ZA = { \"a\" => [Zlid], \"b\" => [Zpeg] }.freeze\n  ZB = { \"a\" => { x: Zlid } }.freeze\n  def za = ZA[\"a\"].first\n  def zb = ZB.dig(\"a\", :x)\n  def zc = ZA.values.flatten\n"],
  one["parens and conditional", "  ZA = [(Zlid)].freeze\n  ZB = [(true && Zlid)].freeze\n  ZC = [Zlid || 1].freeze\n  def za = ZA.first\n  def zb = ZB.first\n  def zc = ZC.first\n"],
  one["constant named by a second constant", "  ZALIAS = Zlid\n  ZA = [ZALIAS].freeze\n  ZB = [Zlid, ZALIAS].freeze\n  def za = ZA.first\n  def zb = ZB.first\n"],
  one["pushed through a value of the class", "  ZA = [Zlid]\n  ZB = { \"a\" => Zlid }\n  def zgo = ZB.store(\"b\", 1)\n  def za = ZA.first\n  def zb = ZB.values\n"],
]
