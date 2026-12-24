# frozen_string_literal: true

# `module_function` and what it names (rule G2): the copy that the module itself gets hands on the
# module, never an object that includes it. In the form of bin/probe. ONLY names the letters of the
# forms that stand in the shop, since one untyped cause in a module can hide another.
R = ->(n) { "class #{n}\n  def initialize(item) = @item = item\n  def told = @item.to_s\n  def item = @item\nend\n" }
H = ->(n, body) { "module #{n}\n#{body}end\n" }
FORMS = {
  "right" => ["", ""],
  "alias" => ["", "  alias far_%s handed_%s\n  module_function :far_%s\n"],
  "alias_method" => ["", "  alias_method :far_%s, :handed_%s\n  module_function :far_%s\n"],
  "bare then alias" => ["", "  module_function\n  alias far_%s handed_%s\n"],
  "bare then define_method" => ["", "  module_function\n  define_method(:far_%s, instance_method(:handed_%s))\n"],
  "extend self" => ["", "  extend self\n"],
  "alias, called" => ["", "  alias far_%s handed_%s\n  module_function :far_%s\n  def self.odd = far_%s\n"],
  "alias, called from elsewhere" => ["", "  alias far_%s handed_%s\n  module_function :far_%s\n"],
  "from another module" => ["", "  def self.included(base) = base.send(:module_function, :handed_%s)\n"],
}
W = ("a".."z").first(FORMS.size)
FILES = FORMS.values.zip(W).flat_map { |(b, a), w| [["app/models/mreader#{w}.rb", R.("Mreader#{w}")], ["app/helpers/mhelp#{w}_helper.rb", H.("Mhelp#{w}Helper", "  def handed_#{w} = Mreader#{w}.new(self)\n#{a.gsub("%s", w)}")]] }.to_h
O = ENV["ONLY"]&.split(",")
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FILES.select { |k, _| O.nil? || O.any? { |w| k.end_with?("mreader#{w}.rb", "mhelp#{w}_helper.rb") } } }
SHOP["write"]["app/models/mcall.rb"] = "class Mcall\n  def odd = MhelphHelper.far_h.item\nend\n" if O.nil? || O.include?("h")
CASES = FORMS.keys.zip(W).select { O.nil? || O.include?(_2) }.map { |n, w| [n, nil, n == "right" ? "module Mhelp#{w}Helper; end; Object.new.extend(Mhelp#{w}Helper)" : "Module.new", "Mreader#{w}#item"] }
