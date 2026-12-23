# Defaults that are no literal, in ways that give another value than the page of the checker shows. Run in an
# empty folder: writes s/, one shop a form for bin/probe --env SIGFACTORY_CLOSED_WORLD=1, each beside a control.
require "fileutils"
FileUtils.mkdir_p("s")
def form(name, body, call, target: "StowBox#stow_item(item)", files: {}, open: "class StowBox")
  shop = { "write" => {
    "app/models/stow_box.rb" => "#{open}\n#{body.gsub(/^(?=.)/, "  ")}\nend\n",
    "app/models/keep_box.rb" => "class KeepBox\n  def keep_item(item = pick_kept) = item\n  def pick_kept = 1\nend\n",
    "app/models/box_caller.rb" => "class BoxCaller\n  def self.go\n    KeepBox.new.keep_item\n    #{call}\n  end\nend\n"
  }.merge(files) }
  File.write("s/#{name}_shop_cases.rb", "SHOP = #{shop.inspect}.freeze\nRUN = \"(BoxCaller.go)\"\nCASES = [[#{name.inspect}, nil, \":odd\", #{target.inspect}], [\"#{name} control\", nil, \"1\", \"KeepBox#keep_item(item)\"]].freeze\n")
end
NEW = "StowBox.new.stow_item"
low = ->(body, name = "LowBox < StowBox") { { "app/models/low_box.rb" => "class #{name}\n  #{body}\nend\n" } }
form("a_none", "def stow_item(item = pick_one) = item\ndef pick_one = 1", NEW)
form("a_singleton_constant", "LIMIT = 1\nclass << self\n  LIMIT = \"x\"\n  def stow_item(item = LIMIT) = item\nend", "StowBox.stow_item", target: "StowBox.self.stow_item(item)")
form("a_module_function", "def self.pick_one = \"x\"\nmodule_function\ndef stow_item(item = pick_one) = item\npublic\ndef pick_one = 1", "StowBox.stow_item", open: "module StowBox")
form("a_module_function_self", "def self.pick_one = \"x\"\nmodule_function\ndef stow_item(item = pick_one) = item\npublic\ndef pick_one = 1", "StowBox.stow_item", open: "module StowBox", target: "StowBox.self.stow_item(item)")
form("a_extend_self", "extend self\ndef self.pick_one = \"x\"\ndef stow_item(item = pick_one) = item\ndef pick_one = 1", "StowBox.stow_item", open: "module StowBox")
form("a_module_holder", "def stow_item(item = pick_one) = item\ndef pick_one = 1", "HoldBox.new.stow_item", open: "module StowBox", files: low["include StowBox\n  def pick_one = \"x\"", "HoldBox"].transform_keys { "app/models/hold_box.rb" })
form("a_module_extended", "def stow_item(item = pick_one) = item\ndef pick_one = 1", "HoldBox.stow_item", open: "module StowBox", files: { "app/models/hold_box.rb" => "class HoldBox\n  extend StowBox\n  def self.pick_one = \"x\"\nend\n" })
form("a_module_extended_object", "def stow_item(item = pick_one) = item\ndef pick_one = 1", "HoldBox.new.extend(StowBox).stow_item", open: "module StowBox", files: { "app/models/hold_box.rb" => "class HoldBox\n  def self.inherited(k) = super\nend\nclass HoldBox\n  def initialize = singleton_class.define_method(:pick_one) { \"x\" }\nend\n" })
form("b_shadowed", "def stow_item(size = \"x\", item = size.then { |size| size }) = item\ndef size = 1", NEW)
form("b_shadowed_key", "def stow_item(size: \"x\", item: [size, [2].each { |size| size }].first) = item\ndef size = 1", NEW)
form("b_shadowed_lambda", "def stow_item(size = \"x\", item = (->(size) { size }; size)) = item\ndef size = 1", NEW)
form("b_shadowed_block_local", "def stow_item(size = \"x\", item = (2.times { |n; size| n }; size)) = item\ndef size = 1", NEW)
form("c_next", "def stow_item(item = [1].map { |n| next \"x\" if n == 1; 1 }.first) = item", NEW)
form("c_break", "def stow_item(item = 3.times { |n| break \"x\" if n == 1 }) = item", NEW)
form("c_rescue", "def stow_item(item = (raise ArgumentError rescue \"x\")) = item", NEW)
form("c_begin", "def stow_item(item = begin; Integer(\"z\"); rescue ArgumentError; \"x\"; end) = item", NEW)
form("c_ensure_changes", "def stow_item(item = (@held = nil; 1)) = item", NEW)
form("c_or", "def stow_item(item = pick_none || \"x\") = item\ndef pick_none = [1, nil].last", NEW)
form("c_repeated", "attr_accessor :held\ndef stow_item(item = held ? turn_held : 1) = item\ndef turn_held = held.tap { self.held = \"x\" }", "box = StowBox.new\n    box.held = 1\n    box.stow_item\n    box.stow_item")
form("c_repeated_test", "def stow_item(item = (pick_two if pick_two)) = item\ndef pick_two\n  @turn = !@turn\n  @turn ? 1 : nil\nend", NEW)
form("d_before_write", "def initialize\n  @first = stow_item\n  @size = 1\nend\nattr_reader :first\ndef stow_item(item = @size) = item", "StowBox.new.first")
form("d_before_write_group", "def initialize\n  @first = stow_item\n  @size = 1\nend\nattr_reader :first\ndef stow_item(item = (@size)) = item", "StowBox.new.first")
form("d_before_write_then", "def initialize\n  @first = stow_item\n  @size = 1\nend\nattr_reader :first\ndef stow_item(item = @size.itself) = item", "StowBox.new.first")
form("d_allocate", "def initialize = @size = 1\ndef stow_item(item = @size) = item", "StowBox.allocate.stow_item")
form("e_class_constant", "SIZE = 1\ndef stow_item(item = self.class::SIZE) = item", "LowBox.new.stow_item", files: low["SIZE = \"x\""])
form("e_class_method", "def self.pick_one = 1\ndef stow_item(item = self.class.pick_one) = item", "LowBox.new.stow_item", files: low["def self.pick_one = \"x\""])
form("e_inherited_new", "def initialize(item = pick_one)\n  @item = item\nend\nattr_reader :item\ndef pick_one = 1", "LowBox.new.item", target: "StowBox#initialize(item)", files: low["def pick_one = \"x\""])
form("e_class_new", "def stow_item(item = pick_one) = item\ndef pick_one = 1", "Class.new(StowBox) { def pick_one = \"x\" }.new.stow_item")
form("e_struct", "def stow_item(item = pick_one) = item\ndef pick_one = 1", "StowBox.new(\"x\").stow_item", open: "class StowBox < Struct.new(:pick_other)", files: low["alias pick_one pick_other"])
form("e_alias_low", "def stow_item(item = pick_one) = item\ndef pick_one = 1", "LowBox.new.stow_item", files: low["def pick_other = \"x\"\n  alias_method :pick_one, :pick_other"])
form("e_delegate_low", "def stow_item(item = pick_one) = item\ndef pick_one = 1", "LowBox.new.stow_item", files: low["delegate :pick_one, to: :other\n  def other = HoldBox"].merge("app/models/hold_box.rb" => "class HoldBox\n  def self.pick_one = \"x\"\nend\n"))
form("e_attr_low", "def stow_item(item = pick_one) = item\ndef pick_one = 1", "LowBox.new.stow_item", files: low["attr_reader :pick_one"])
form("e_current", "def stow_item(item = NowBox.size) = item", "NowBox.size = 1\n    NowBox.set(size: \"x\") { StowBox.new.stow_item }", files: { "app/models/now_box.rb" => "class NowBox < ActiveSupport::CurrentAttributes\n  attribute :size\nend\n" })
form("e_current_reset", "def stow_item(item = NowBox.size) = item", "NowBox.size = 1\n    NowBox.reset\n    StowBox.new.stow_item", files: { "app/models/now_box.rb" => "class NowBox < ActiveSupport::CurrentAttributes\n  attribute :size\nend\n" })
form("f_twice", "if ENV[\"ODD_BOX\"].nil?\n  def stow_item(item = \"x\") = item\nelse\n  def stow_item(item = pick_one) = item\nend\ndef pick_one = 1", NEW)
form("f_low_default", "def stow_item(item = pick_one) = item\ndef pick_one = 1", "LowBox.new.stow_item", files: low["def stow_item(item = \"x\") = super"])
form("f_record", "def stow_item(item = Customer.find_by(name: \"nobody\")) = item", NEW)
form("f_column", "def stow_item(item = email) = item", "Customer.new.stow_item", open: "class Customer", target: "Customer#stow_item(item)")
form("f_missing", "def stow_item(item = pick_one) = item\ndef pick_one = 1", "LowBox.new.stow_item", files: low["undef_method :pick_one\n  def method_missing(*) = \"x\"\n  def respond_to_missing?(*) = true"])
