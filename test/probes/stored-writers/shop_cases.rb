# frozen_string_literal: true

# A writer that `attr_accessor` makes stores what the calls of it pass, and nil
# stands in the variable before the first. Active Record writes an attribute
# from a hash by the name of the key, Active Support by the label of `with`, and
# `count += 1` and a multiple write call the writer with no call to see.
# [name, nil, run-time value, target]
RECORD = "  self.table_name = \"line_items\"\n"
KEPT = lambda do |name, word, more = ""|
  "class #{name} < ApplicationRecord\n#{RECORD}  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more}end\n"
end
SHOP = { "write" => {
  "app/models/sw_box.rb" => "class SwBox\n  attr_accessor :swkept, :swcount, :swpair, :swswap, :swpage, :swinit\n  def self.fill\n    new.tap do |box|\n      box.swkept = \"a\"\n      box.swcount = 1\n      box.swpair = \"a\"\n      box.swswap = \"a\"\n      box.swpage = \"a\"\n      box.swinit = \"a\"\n    end\n  end\n  def self.more(box) = box.swcount += 1.5\n  def self.pair(box)\n    box.swpair, rest = 1, 2\n    rest\n  end\n  def self.swap(box) = box.with(swswap: 1) { box.swswap }\nend\n",
  "app/models/sw_left.rb" => "class SwLeft\n  attr_accessor :swsize\n  def initialize = @swsize = 1\nend\n",
  "app/models/sw_row.rb" => KEPT.("SwRow", "swrow"),
  "app/models/sw_label.rb" => KEPT.("SwLabel", "swlabel", "  def self.labelled = new(swlabel: 1)\n"),
  "app/models/sw_data.rb" => KEPT.("SwData", "swdata", "  def self.load_all(text) = new(JSON.parse(text))\n"),
  "app/models/sw_named.rb" => KEPT.("SwNamed", "swnamed", "  def self.named(name) = new.update_attribute(name, 1)\n"),
  "app/models/sw_scoped.rb" => KEPT.("SwScoped", "swscoped", "  def self.scoped(text) = create_with(JSON.parse(text)).new\n"),
  "app/models/sw_above.rb" => KEPT.("SwAbove", "swabove"),
  "app/models/sw_below.rb" => "class SwBelow < SwAbove\n  def self.load_all(text) = new(JSON.parse(text))\nend\n",
  "app/models/sw_held.rb" => KEPT.("SwHeld", "swheld"),
  "app/models/sw_owner.rb" => "class SwOwner < ApplicationRecord\n  self.table_name = \"orders\"\n  has_many :sw_helds, foreign_key: :order_id\n  def self.load_all(text) = new.sw_helds.build(JSON.parse(text))\nend\n",
  "app/models/sw_written.rb" => "class SwWritten\n  attr_reader :swnote\n  def swnote=(value)\n    @swnote = value\n  end\n  def self.fill = new.tap { _1.swnote = \"a\" }\nend\n",
  "app/views/customers/_sw.html.erb" => "<% SwBox.new.swpage = 1 %>\n",
  "config/initializers/sw.rb" => "Rails.application.config.after_initialize { SwBox.new.swinit = 1 }\n"
} }.freeze
CASES = [
  ["SW1 a call", nil, "\"a\"", "SwBox@swkept"],
  ["SW2 nil before the first call", nil, "nil", "SwBox@swkept"],
  ["SW3 an operator write", nil, "2.5", "SwBox@swcount"],
  ["SW4 a multiple write", nil, "1", "SwBox@swpair"],
  ["SW5 the label of with", nil, "1", "SwBox@swswap"],
  ["SW6 a template", nil, "1", "SwBox@swpage"],
  ["SW7 an initializer", nil, "1", "SwBox@swinit"],
  ["SW8 no call", nil, "1", "SwLeft@swsize"],
  ["SW9 a record", nil, "\"a\"", "SwRow@swrow"],
  ["SW10 a label of new", nil, "1", "SwLabel@swlabel"],
  ["SW11 the keys of data", nil, "1", "SwData@swdata"],
  ["SW12 a name that a value gives", nil, "1", "SwNamed@swnamed"],
  ["SW13 the keys of data in a scope", nil, "1", "SwScoped@swscoped"],
  ["SW14 the keys of data in a class below", nil, "1", "SwAbove@swabove"],
  ["SW15 the keys of data through an association", nil, "1", "SwHeld@swheld"],
  ["SW16 a writer that the app wrote", nil, "\"a\"", "SwWritten#swnote=(value)"],
  ["SW17 a reader", nil, "nil", "SwRow#swrow"]
].freeze
