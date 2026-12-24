T = "  self.table_name = \"line_items\"\n"
BOX = "class Bin < ApplicationRecord\n#{T}  attr_accessor :kwsize\n  def self.kept = new.tap { _1.kwsize = \"a\" }\nend\n"

# name => [files, what runs, giving the object]
def f(files, run, box: BOX) = [{ "app/models/bin.rb" => box }.merge(files), run]
desk = ->(body, above = "") { { "app/models/desk.rb" => "class Desk#{above}\n#{body}end\n" } }
FORMS = {
  "right" => f(desk.("  def go = Bin.new(quantity: 1)\n"), "Desk.new.go"),
  "right, a permit" => f(desk.("  attr_reader :params\n  def initialize(params) = @params = params\n  def go = Bin.new(params.permit(:quantity))\n"), "Desk.new(ActionController::Parameters.new(quantity: 1)).go"),
  "multiparameter" => f(desk.("  attr_reader :params\n  def initialize(params) = @params = params\n  def go = Bin.new(params.permit(\"kwsize(1i)\"))\n"), "Desk.new(ActionController::Parameters.new(\"kwsize(1i)\" => \"1\")).go"),
  "new that adds a key" => f(desk.("  def go(name)\n    row = { quantity: 1 }\n    Fill.new(row, name)\n    Bin.new(row)\n  end\n").merge("app/models/fill.rb" => "class Fill\n  def initialize(row, name) = row[name] = 1\nend\n"), "Desk.new.go(\"kw\" + \"size\")"),
  "create_x that adds a key" => f(desk.("  def go(name)\n    row = { quantity: 1 }\n    create_row(row, name)\n    Bin.new(row)\n  end\n  def create_row(row, name) = row[name] = 1\n"), "Desk.new.go(\"kw\" + \"size\")"),
  "to_h of a library's" => f(desk.("  def go = Bin.new(to_h)\n", " < Hash").merge("app/models/lid.rb" => "class Lid\n  def to_h = { quantity: 1 }\nend\n"), "Desk[DATA].go"),
  "attributes of a library's" => f(desk.("  include ActiveModel::Attributes\n  def go = Bin.new(attributes)\n").merge("app/models/lid.rb" => "class Lid\n  def attributes = { quantity: 1 }\nend\n"), "Desk.attribute(\"kw\" + \"size\"); one = Desk.new; one.public_send(\"kw\" + \"size=\", 1); one.go"),
  "a reader and a factory" => f(desk.("  attr_accessor :opts\n  def go = Bin.new(opts)\n").merge("test/factories.rb" => "FactoryBot.define { factory(:lid) { transient { opts { { quantity: 1 } } } } }\n"), "one = Desk.new; one.opts = DATA; one.go"),
  "a reader elsewhere and a factory" => f({ "app/models/desk.rb" => "class Desk\n  attr_accessor :opts\nend\nclass Go\n  def go(desk) = Bin.new(desk.opts)\nend\n", "test/factories.rb" => "FactoryBot.define { factory(:lid) }\nFactoryBot.build(:lid, opts: { quantity: 1 })\n" }, "one = Desk.new; one.opts = DATA; Go.new.go(one)"),
  "pragma" => f(desk.("  def go = Bin.new(Bin.connection.exec_query(\"pragma table_info(orders)\").first)\n"), "Desk.new.go", box: BOX.sub("attr_accessor :kwsize", "attr_accessor :kwsize, :cid, :name, :type, :notnull, :dflt_value, :pk\n  def self.other = new.tap { _1.cid = \"a\" }")),
  "nested from another class" => f({ "app/models/lid.rb" => "class Lid < ApplicationRecord\n  self.table_name = \"orders\"\n  has_many :bins, foreign_key: :order_id\nend\n" }.merge(desk.("  Lid.accepts_nested_attributes_for(:bins)\n  def go(text) = Lid.new(JSON.parse(text)).bins.first\n")), "Desk.new.go({ bins_attributes: [DATA] }.to_json)"),
  "nested by send" => f({ "app/models/lid.rb" => "class Lid < ApplicationRecord\n  self.table_name = \"orders\"\n  has_many :bins, foreign_key: :order_id\n  send(:accepts_nested_attributes_for, :bins)\nend\n" }.merge(desk.("  def go(text) = Lid.new(JSON.parse(text)).bins.first\n")), "Desk.new.go({ bins_attributes: [DATA] }.to_json)"),
  "a delegated new" => f({ "app/models/lid.rb" => "class Lid\n  class << self\n    delegate :new, to: :Bin\n  end\nend\n" }.merge(desk.("  def go(text) = Lid.new(JSON.parse(text))\n")), "Desk.new.go(DATA.to_json)"),
  "a new through method_missing" => f({ "app/models/lid.rb" => "module Lid\n  def self.method_missing(name, *given) = Bin.public_send(name, *given)\n  def self.respond_to_missing?(*) = true\nend\n" }.merge(desk.("  def go(text) = Lid.new(JSON.parse(text))\n")), "Desk.new.go(DATA.to_json)"),
  "a class above by its type" => f({ "app/models/lid.rb" => "class Lid < ApplicationRecord\n#{T}  self.inheritance_column = \"sku\"\nend\n" }.merge(desk.("  def go(text) = Lid.new(JSON.parse(text))\n")), "Desk.new.go(DATA.merge(sku: \"Bin\").to_json)", box: BOX.sub("< ApplicationRecord\n#{T}", "< Lid\n")),
  "a relation of a class above by its type" => f({ "app/models/lid.rb" => "class Lid < ApplicationRecord\n#{T}  self.inheritance_column = \"sku\"\nend\n" }.merge(desk.("  def go(text) = Lid.all.new(JSON.parse(text))\n")), "Desk.new.go(DATA.merge(sku: \"Bin\").to_json)", box: BOX.sub("< ApplicationRecord\n#{T}", "< Lid\n")),
}
