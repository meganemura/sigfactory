D = "  delegate :tagN, to: :box"
P = "  def tagN(a, b = nil, on: false) = [a, b, on].inspect"
ALL = "def tagN(*all) = all.size"
HM = "  has_many :box, class_name: \"CN\", foreign_key: :id, primary_key: :customer_id\n"
S = "  def self.tagN(a) = a.to_s"
SET = "Object.new.then { |b| g.association(:box).target = LowN.new; g.tagN(1, 2, 3) }"
O = "class OtherN < ApplicationRecord\n  self.table_name = \"customers\"\n  #{ALL}\nend\n"
FORMS = [
  ["control", D, P, "g.tagN(1)"],
  ["below the giver, own def", D, P, "LowN.find(g.id).tagN(1, 2, 3)", "class LowN < GN\n  #{ALL}\nend\n"],
  ["below the giver, another delegate", D, P, "LowN.find(g.id).tagN(1, 2, 3)", "class LowN < GN\n  belongs_to :sackN, class_name: \"OtherN\", foreign_key: :customer_id\n  delegate :tagN, to: :sackN\nend\n" + O],
  ["below the giver, has_one", D, P, "LowN.find(g.id).tagN(1, 2, 3)", "class LowN < GN\n  has_one :box, class_name: \"OtherN\", foreign_key: :id, primary_key: :customer_id\nend\n" + O],
  ["below the giver, define_method reader", D, P, "LowN.find(g.id).tagN(1, 2, 3)", "class LowN < GN\n  define_method(:box) { OtherN.new }\nend\n" + O],
  ["below the giver, attr_accessor reader", D, P, "l = LowN.find(g.id); l.box = OtherN.new; l.tagN(1, 2, 3)", "class LowN < GN\n  attr_accessor :box\nend\n" + O],
  ["below the giver, reader by a delegate", D, P, "l = LowN.find(g.id); l.tagN(1, 2, 3)", "class LowN < GN\n  belongs_to :sackN, class_name: \"OtherN\", foreign_key: :customer_id\n  delegate :box, to: :sackN\nend\nclass OtherN < ApplicationRecord\n  self.table_name = \"customers\"\n  def box = self\n  #{ALL}\nend\n"],
  ["singleton def in a method", D, P + "\n  def openN\n    def self.tagN(*all) = all.size\n    self\n  end", "g.box.openN; g.tagN(1, 2, 3)"],
  ["class << self in a method", D, P + "\n  def openN\n    class << self\n      def tagN(*all) = all.size\n    end\n    self\n  end", "g.box.openN; g.tagN(1, 2, 3)"],
  ["a def in a def", D, P + "\n  def openN\n    def tagN(*all) = all.size\n    self\n  end", "g.box.openN; g.tagN(1, 2, 3)"],
  ["define_singleton_method", D, P + "\n  def openN = define_singleton_method(:tagN) { |*all| all.size }", "g.box.openN; g.tagN(1, 2, 3)"],
  ["singleton def on a local", D, P + "\n  def self.openN(o)\n    def o.tagN(*all) = all.size\n  end", "CN.openN(g.box); g.tagN(1, 2, 3)"],
  ["singleton def on the giver", D + "\n  def openN\n    def self.tagN(*all) = all.size\n    self\n  end", P, "g.openN; g.tagN(1, 2, 3)"],
  ["singleton def of the reader", D + "\n  def openN\n    def self.box = OtherN.new\n    self\n  end", P, "g.openN; g.tagN(1, 2, 3)", O],
  ["singleton def for a column", "  delegate :invite_token, to: :box", "  def openN\n    def self.invite_token(*all) = all.size\n    self\n  end", "g.box.openN; g.invite_token(1, 2, 3)"],
  ["a class made below the target", D, P + "\n  def self.lowN = Class.new(self) { def tagN(*all) = all.size }", "g.association(:box).target = CN.lowN.new; g.tagN(1, 2, 3)"],
  ["target in another file with undef", D, P + "\n  undef_method :tagN\n  def method_missing(n, *all) = n == :tagN ? all.size : super\n  def respond_to_missing?(*) = true", "g.tagN(1, 2, 3)"],
  ["target replaced by redefine_method", D, P + "\n  redefine_method(:tagN) { |*all| all.size }", "g.tagN(1, 2, 3)"],
  ["target replaced by a scope of the same name", HM + D, S + "\n  singleton_class.define_method(:tagN) { |*all| all.size }", "g.tagN(1, 2, 3)"],
  ["collection control", HM + D, S, "g.tagN(1)"],
  ["collection, extended by its scope", "  has_many :box, -> { extending(MoreN) }, class_name: \"CN\", foreign_key: :id, primary_key: :customer_id\n" + D, S, "g.tagN(1, 2, 3)", "module MoreN\n  #{ALL}\nend\n"],
  ["collection, extended by the target's default", HM + D, S + "\n  default_scope { extending(MoreN) }", "g.tagN(1, 2, 3)", "module MoreN\n  #{ALL}\nend\n"],
  ["collection, a name of the proxy", HM + "  delegate :last, to: :box", "  def self.last(a, b, c) = 1", "g.last(1).size"],
  ["collection, a name of the relation", HM + "  delegate :pick, to: :box", "  def self.pick(a, b, c) = 1", "g.pick(:id).class"],
  ["collection, a name of Array", HM + "  delegate :sample, to: :box", "  def self.sample(a, b, c) = 1", "g.sample.class"],
  ["collection, singleton prepend", HM + D, S + "\n  singleton_class.prepend(MoreN)", "g.tagN(1, 2, 3)", "module MoreN\n  #{ALL}\nend\n"],
  ["collection, extended class", HM + D, "  extend MoreN", "g.tagN(1)", "module MoreN\n  def tagN(a) = a\nend\n"],
  ["collection, below the giver", HM + D, S, "LowN.find(g.id).tagN(1, 2, 3)", "class LowN < GN\n  has_many :box, class_name: \"OtherN\", foreign_key: :id, primary_key: :customer_id\nend\nclass OtherN < ApplicationRecord\n  self.table_name = \"customers\"\n  def self.tagN(*all) = all.size\nend\n"],
  ["collection, a block at the has_many", "  has_many :box, class_name: \"CN\", foreign_key: :id, primary_key: :customer_id do\n    #{ALL}\n  end\n" + D, S, "g.tagN(1, 2, 3)"],
  ["association declared twice", "  belongs_to :box, class_name: \"CN\", foreign_key: :customer_id\n  belongs_to :box, class_name: \"OtherN\", foreign_key: :customer_id, optional: true\n" + D, P, "g.tagN(1, 2, 3)", O],
  ["an interface of the target", D, "  def tagN(a) = a.name", "g.tagN(Customer.new(name: \"z\"))"],
  ["an interface, never reached", D, "  def tagN(a) = a.name", "g.association(:box).target = CN.lowN.new; g.tagN(1)", ""].then { |n, d, p, r, _| [n, d, p + "\n  def self.lowN = Class.new(self) { def tagN(a) = 1 }", r] },
  ["nil answers with more", "  delegate :to_param, to: :box", "  def to_param(one) = one.to_s", "g.box = nil; g.to_param"],
  ["nil answers try", "  delegate :instance_of?, to: :box", "  def instance_of?(a, b) = 1", "g.box = nil; g.instance_of?(NilClass)"],
]
