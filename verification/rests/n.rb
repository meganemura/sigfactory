D = "  delegate :tagN, to: :box"
P = "  def tagN(a, b = nil, on: false) = [a, b, on].inspect"
ALL = "def tagN(*all) = all.size"
O = "class OtherN < ApplicationRecord\n  self.table_name = \"customers\"\n  #{ALL}\nend\n"
FORMS = [
  ["singleton in a callback block", D, P + "\n  after_find { def self.tagN(*all) = all.size }", "g.tagN(1, 2, 3)"],
  ["singleton in after_initialize do", D, P + "\n  after_initialize do\n    def self.tagN(*all) = all.size\n  end", "g.tagN(1, 2, 3)"],
  ["singleton in a lambda", D, P + "\n  OPEN = -> { def self.tagN(*all) = all.size }", "g.box.instance_exec(&CN::OPEN); g.tagN(1, 2, 3)"],
  ["singleton in a callback of the giver", D + "\n  after_find { def self.tagN(*all) = all.size }", P, "g.tagN(1, 2, 3)"],
  ["singleton reader in a callback of the giver", D + "\n  after_find { def self.box = OtherN.new }", P, "g.tagN(1, 2, 3)", O],
  ["def in a callback block", D, P + "\n  after_find { singleton_class.class_eval { def tagN(*all) = all.size } }", "g.tagN(1, 2, 3)"],
  ["association again below, belongs_to", D, P, "LowN.find(g.id).tagN(1, 2, 3)", "class LowN < GN\n  belongs_to :box, class_name: \"OtherN\", foreign_key: :customer_id\nend\n" + O],
  ["association again below, a call in the giver", D + "\n  def callN = tagN(1)", P, "LowN.find(g.id).callN", "class LowN < GN\n  belongs_to :box, class_name: \"OtherN\", foreign_key: :customer_id\nend\n" + O],
  ["association again below, in a concern", D, P, "LowN.find(g.id).tagN(1, 2, 3)", "class LowN < GN\n  include SwapN\nend\nmodule SwapN\n  extend ActiveSupport::Concern\n  included do\n    belongs_to :box, class_name: \"OtherN\", foreign_key: :customer_id\n  end\nend\n" + O],
  ["association again below, column target", "  delegate :invite_token, to: :box", "", "LowN.find(g.id).invite_token(1, 2, 3)", "class LowN < GN\n  belongs_to :box, class_name: \"OtherN\", foreign_key: :customer_id\nend\nclass OtherN < ApplicationRecord\n  self.table_name = \"customers\"\n  def self.x = 1\nend\n"],
]
