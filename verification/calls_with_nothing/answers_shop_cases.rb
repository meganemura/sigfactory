# frozen_string_literal: true

# Which method answers `helper_method` (rule G5), and a raise in the block of `class_methods` (rule
# G3), by the ways another body can answer. In the form of bin/probe. A name that starts with
# "right" is a control, which should have a type.
concern = ->(name, word, body, more = "") { "module #{name}\n  extend ActiveSupport::Concern\n  included do\n    helper_method :#{word}\n#{more}  end\n#{body}end\n" }
page = ->(name, body, above: "ActionController::Base") { "class #{name}Controller < #{above}\n#{body}end\n" }
HELPERS = {
  "right, a concern" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = \"a\"\n"), "#{w}_controller" => page.(c, "  include #{c}a\n") } },
  "two modules in one include" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = 1\n"), "concerns/#{w}b" => "module #{c}b\n  def #{w} = \"a\"\nend\n", "#{w}_controller" => page.(c, "  include #{c}a, #{c}b\n") } },
  "a def in the included block" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = \"a\"\n", "    define_method(:#{w}) { 1 }\n"), "#{w}_controller" => page.(c, "  include #{c}a\n") } },
  "a written def in the included block" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = \"a\"\n", "    def #{w} = 1\n"), "#{w}_controller" => page.(c, "  include #{c}a\n") } },
  "a reader in the included block" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = \"a\"\n", "    attr_accessor :#{w}\n"), "#{w}_controller" => page.(c, "  include #{c}a\n  def initialize = (super; self.#{w} = 1)\n") } },
  "a module prepended to the module" => ->(w, c) { { "concerns/#{w}b" => "module #{c}b\n  def #{w} = 1\nend\n", "concerns/#{w}a" => concern.("#{c}a", w, "  prepend #{c}b\n  def #{w} = \"a\"\n"), "#{w}_controller" => page.(c, "  include #{c}a\n") } },
  "a module below in a class below" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = \"a\"\n"), "concerns/#{w}b" => "module #{c}b\n  def #{w} = 1\nend\n", "#{w}_controller" => page.(c, "  include #{c}a\n"), "#{w}low_controller" => page.("#{c}low", "  include #{c}b\n", above: "#{c}Controller") } },
  "a module that a request takes on" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = \"a\"\n"), "concerns/#{w}b" => "module #{c}b\n  def #{w} = 1\nend\n", "#{w}_controller" => page.(c, "  include #{c}a\n  before_action { extend #{c}b }\n") } },
  "a method of one object" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = \"a\"\n"), "#{w}_controller" => page.(c, "  include #{c}a\n  before_action { define_singleton_method(:#{w}) { 1 } }\n") } },
  "a class below made by a call" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = \"a\"\n"), "#{w}_controller" => page.(c, "  include #{c}a\n  def self.odd = Class.new(self) { def #{w} = 1 }\n") } },
  "the class's own def" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = \"a\"\n"), "#{w}_controller" => page.(c, "  include #{c}a\n  def #{w} = 1\n") } },
  "a def written again in the module" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = \"a\"\n  def #{w} = 1\n"), "#{w}_controller" => page.(c, "  include #{c}a\n") } },
  "a def removed from the class above" => ->(w, c) { { "concerns/#{w}a" => concern.("#{c}a", w, "  def #{w} = \"a\"\n"), "#{w}_controller" => page.(c, "  include #{c}a\n"), "#{w}low_controller" => page.("#{c}low", "  def #{w} = super.size\n", above: "#{c}Controller") } }
}.freeze
raiser = ->(c, w) { "module #{c}\n  extend ActiveSupport::Concern\n  class_methods do\n    def #{w}(flag = false) = flag ? \"a\" : raise(\"x\")\n  end\nend\n" }
RAISES = {
  "right, a raise in class_methods" => ->(w, c) { ["class #{c}one\n  include #{c}\nend\n", "\"a\""] },
  "the class has a raise of its own" => ->(w, c) { ["class #{c}one\n  include #{c}\n  def self.raise(*) = 1\nend\n", "#{c}one.#{w}"] },
  "the class above has one" => ->(w, c) { ["class #{c}one\n  def self.raise(*) = 1\nend\nclass #{c}two < #{c}one\n  include #{c}\nend\n", "#{c}two.#{w}"] },
  "a module extended has one" => ->(w, c) { ["class #{c}one\n  module Soft\n    def raise(*) = 1\n  end\n  include #{c}\n  extend Soft\nend\n", "#{c}one.#{w}"] },
  "in a class << self" => ->(w, c) { ["class #{c}one\n  include #{c}\n  class << self\n    def raise(*) = 1\n  end\nend\n", "#{c}one.#{w}"] },
  "made by define_singleton_method" => ->(w, c) { ["class #{c}one\n  include #{c}\n  define_singleton_method(:raise) { |*| 1 }\nend\n", "#{c}one.#{w}"] },
  "extended by name" => ->(w, c) { ["class #{c}one\n  def raise(*) = 1\n  def odd = extend(#{c}::ClassMethods).#{w}\nend\n", "#{c}one.new.odd"] },
  "extended by a constant" => ->(w, c) { ["class #{c}one\n  KEEP = #{c}::ClassMethods\n  def raise(*) = 1\n  def odd = extend(KEEP).#{w}\nend\n", "#{c}one.new.odd"] },
  "a thread that takes the module on" => ->(w, c) { ["class #{c}one\n  def odd = Thread.new { sleep }.tap(&:kill).tap(&:join).extend(#{c}::ClassMethods).#{w}\nend\n", "#{c}one.new.odd"] },
  "another def in the same block" => ->(w, c) { ["module #{c}\n  class_methods do\n    def raise(*) = 1\n  end\nend\nclass #{c}one\n  include #{c}\nend\n", "#{c}one.#{w}"] },
  "a second concern with a raise" => ->(w, c) { ["module #{c}soft\n  extend ActiveSupport::Concern\n  class_methods do\n    def raise(*) = 1\n  end\nend\nclass #{c}one\n  include #{c}\n  include #{c}soft\nend\n", "#{c}one.#{w}"] },
  "an alias" => ->(w, c) { ["class #{c}one\n  include #{c}\n  class << self\n    def soft(*) = 1\n    alias raise soft\n  end\nend\n", "#{c}one.#{w}"] },
  "a delegate" => ->(w, c) { ["class #{c}one\n  include #{c}\n  class << self\n    delegate :raise, to: :soft\n    def soft = Struct.new(:raise).new(1).tap { |one| one.define_singleton_method(:raise) { |*| 1 } }\n  end\nend\n", "#{c}one.#{w}"] }
}.freeze
# SIDE picks the rule, and ONLY the raises that stand in the shop (names with | between, or "rest").
SIDE = ENV.fetch("SIDE", "helpers")
ONLY = ENV["ONLY"]
if SIDE == "helpers"
  words = HELPERS.keys.each_index.map { |at| "hq#{("a".ord + at).chr}z" }
  FILES = HELPERS.values.zip(words).map { |form, w| form.call(w, w.capitalize).transform_keys { "app/controllers/#{_1}.rb" } }.reduce({}, :merge)
  VALUES = HELPERS.keys.zip(words).map { |name, w| [name, w] }
  CASES = HELPERS.keys.zip(words).map { |name, w| [name, nil, name.start_with?("right") ? "\"a\"" : "1", "#{w.capitalize}Controller::HelperMethods##{w}"] }
else
  picked = RAISES.select { |name, _| ONLY.nil? || ONLY.split("|").include?(name) || (ONLY == "rest" && name != "another def in the same block") }
  words = picked.keys.map { "rq#{("a".ord + RAISES.keys.index(_1)).chr}z" }
  FILES = picked.values.zip(words).to_h { |form, w| ["app/models/#{w}.rb", raiser.(w.capitalize, w)] }.merge(picked.values.zip(words).to_h { |form, w| ["app/models/#{w}one.rb", form.call(w, w.capitalize).first] })
  CASES = picked.zip(words).map { |(name, form), w| [name, nil, form.call(w, w.capitalize).last, "#{w.capitalize}::ClassMethods##{w}"] }
end
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FILES }.freeze
