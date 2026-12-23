# frozen_string_literal: true

# Ways to run a string that are not a plain eval call. One class per form.
W = ->(name, code, top = "") { w = "held_#{name.downcase}"; "class #{name}\n  def one\n    self.#{w} = 1\n  end\n\n  #{code.gsub("HELD", w)}\n\n  private\n\n  def #{w}=(item)\n    @kept = item\n  end\nend\n#{top.gsub("HELD", w)}\n" }
B = ->(name, code, top = "") { "class #{name}\n  def initialize(item)\n    @kept = item\n  end\n\n  def kept = @kept\n  def self.one = new(1)\n\n  #{code}\nend\n#{top}\n" }
FORMS = {
  "Fb00" => W.("Fb00", ""),
  "Fb01" => B.("Fb01", ""),
  "Fb17" => W.("Fb17", "send(:class_eval, \"def go = (self.HELD = :odd)\")"),
  "Fb18" => W.("Fb18", "def go = public_send(:instance_eval, \"self.HELD = :odd\")"),
  "Fb19" => W.("Fb19", "def go = method(:instance_eval).call(\"self.HELD = :odd\")"),
  "Fb20" => W.("Fb20", "def go = ERB.new(\"<% self.HELD = :odd %>\").result(binding)"),
  "Fb24" => W.("Fb24", "alias_method :run, :instance_eval\n  def go = run(\"self.HELD = :odd\")"),
  "Fb25" => W.("Fb25", "alias run instance_eval\n  def go = run(\"self.HELD = :odd\")"),
  "Fb26" => W.("Fb26", "def go = [\"self.HELD = :odd\"].each { |code| instance_eval(code) }"),
  "Fb27" => W.("Fb27", "def go = [self, \"self.HELD = :odd\"].reduce(:instance_eval)"),
  "Fb28" => W.("Fb28", "", "class Fb28Pack\n  def go(cart) = cart.instance_eval(\"self.HELD = :odd\")\nend"),
  "Fb29" => W.("Fb29", "", "class Fb29Pack\n  def go(cart) = cart.public_send(:instance_eval, \"self.HELD = :odd\")\nend"),
  "Fb30" => B.("Fb30", "", "Kernel.send(:eval, \"class Fb30Box < Fb30\\n  def initialize(item) = super(:odd)\\nend\")"),
  "Fb31" => B.("Fb31", "", "Object.public_send(:class_eval, \"class Fb31Box < Fb31\\n  def initialize(item) = super(:odd)\\nend\")"),
  "Fb34" => B.("Fb34", "", "RubyVM::InstructionSequence.compile(\"class Fb34Box < Fb34\\n  def initialize(item) = super(:odd)\\nend\").eval"),
  "Fb35" => B.("Fb35", "def self.two = RubyVM::InstructionSequence.compile(\"Fb35.new(:odd)\").eval"),
  "Fb36" => B.("Fb36", "def self.two\n    ERB.new(\"<% @box = Fb36.new(:odd) %>\").result(binding)\n    @box\n  end"),
  "Fb37" => W.("Fb37", "def go = then { _1.instance_eval(\"self.HELD = :odd\") }"),
  "Fb38" => W.("Fb38", "def go = try(:instance_eval, \"self.HELD = :odd\")"),
  "Fb39" => W.("Fb39", "def go = instance_eval(\"public_send(:instance_eval, 'self.HELD = :odd')\")"),
  "Fb40" => W.("Fb40", "def go = instance_eval(\"ERB.new('<% self.HELD = :odd %>').result(binding)\")"),
  "Fb41" => B.("Fb41", "", "eval(\"class Fb41Box < Fb41\\n  def initialize(item)\\n    item = :odd\\n    super\\n  end\\nend\")"),
  "Fb42" => W.("Fb42", "", "eval(\"class Fb42Box < Fb42\\n  def HELD=(item)\\n    super(:odd)\\n  end\\nend\")"),
  "Fb43" => W.("Fb43", "", "eval(\"Fb43Box = Class.new(Fb43) do\\n  def HELD=(item)\\n    super(:odd)\\n  end\\nend\")"),
  "Fb44" => W.("Fb44", "", "eval(\"class Fb44Box < Fb44\\n  def HELD=(item)\\n    super :odd\\n  end\\n  def go = one\\nend\")"),
}
SHOP = { "write" => FORMS.to_h { |name, text| ["app/models/#{name.downcase}.rb", text] } }.freeze
CASES = FORMS.map { |name, text| [name, nil, %w[Fb00 Fb01].include?(name) ? "1" : ":odd", text.include?("def self.one") ? "#{name}#kept" : "#{name}#held_#{name.downcase}="] }
