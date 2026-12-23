# frozen_string_literal: true

# Literal code in a string, one class per form. The checked code passes 1; the string passes :odd.
W = ->(name, code, top = "") { w = "held_#{name.downcase}"; "class #{name}\n  def one\n    self.#{w} = 1\n  end\n\n  #{code.gsub("HELD", w)}\n\n  private\n\n  def #{w}=(item)\n    @kept = item\n  end\nend\n#{top.gsub("HELD", w)}\n" }
B = ->(name, code, top = "") { "class #{name}\n  def initialize(item)\n    @kept = item\n  end\n\n  def kept = @kept\n  def self.one = new(1)\n\n  #{code}\nend\n#{top}\n" }
FORMS = {
  "Fa00" => W.("Fa00", ""),
  "Fa03" => W.("Fa03", "class_eval <<~CODE, __FILE__, __LINE__ + 1\n    def go\n      self.HELD = :odd\n    end\n  CODE"),
  "Fa04" => W.("Fa04", "module_eval %q(def go = (self.HELD = :odd))"),
  "Fa06" => W.("Fa06", "def go = instance_eval(\"self.HELD = :odd\")"),
  "Fa09" => W.("Fa09", "class_eval(\"define_method(:go) { self.HELD = :odd }\")"),
  "Fa10" => W.("Fa10", "class_eval(\"def HELD = 1.5\\ndef go = (self.HELD += 1)\")"),
  "Fa11" => W.("Fa11", "def go = instance_eval(\"self&.HELD = :odd\")"),
  "Fa12" => W.("Fa12", "def go = instance_eval(\"self.HELD, y = :odd, 2\")"),
  "Fa13" => W.("Fa13", "def go = instance_eval(\"(self.HELD, z), y = [:odd, 1], 2\")"),
  "Fa14" => W.("Fa14", "def go = instance_eval(\"y, *self.HELD = 1, :odd\")"),
  "Fa15" => W.("Fa15", "", "Fa15.class_eval(\"alias other_a= HELD=\ndef go = (self.other_a = :odd)\")"),
  "Fa22" => W.("Fa22", "def go = instance_eval(\"instance_eval('self.HELD = :odd')\")"),
  "Fa23" => W.("Fa23", "def go = instance_eval(\"send(:instance_eval, 'self.HELD = :odd')\")"),
  "Fa25" => W.("Fa25", "", "eval(\"class Fa25Box < Fa25\\n  def HELD=(item)\\n    super(:odd)\\n  end\\nend\")"),
  "Fa26" => W.("Fa26", "", "eval(\"class Fa26Box < Fa26\\n  def HELD=(item)\\n    item = :odd\\n    super\\n  end\\nend\")"),
  "Fa27" => W.("Fa27", "", "Fa27Box = eval(\"Class.new(Fa27) { def HELD=(item); super(:odd); end }\")"),
  "Fa28" => W.("Fa28", "", "eval(\"module Fa28Over\\n  def HELD=(item); super(:odd); end\\nend\\nFa28.prepend(Fa28Over)\")"),
  "Fa29" => W.("Fa29", "def go\n    instance_eval(\"def HELD=(item); super(:odd); end\")\n    one\n  end"),
  "Fa40" => W.("Fa40", "", "eval(\"class Fa40Box < Fa40\\n  define_method(:HELD=) { |item| super(:odd) }\\nend\")"),
  "Fa42" => W.("Fa42", "def go = instance_eval(\"self.HELD &&= :odd\")\n  def HELD = 1"),
  "Fa44" => W.("Fa44", "def go = instance_eval(\"send(:HELD=, :odd)\")"),
  "Fa45" => W.("Fa45", "def go = instance_eval(\"send('HELD' '=', :odd)\")"),
  "Fa46" => W.("Fa46", "def go = instance_eval(\"self::HELD = :odd\")"),
  "Fa30" => B.("Fa30", "", "eval(\"class Fa30Box < Fa30\\n  def initialize(item) = super(:odd)\\nend\")"),
  "Fa31" => B.("Fa31", "", "Fa31Box = eval(\"Class.new(Fa31) { def initialize(x) = super(:odd) }\")"),
  "Fa47" => B.("Fa47", "", "eval(\"class Fa47Box < Fa47\\n  def self.one = super\\n  def self.new(item) = super(:odd)\\nend\")"),
}
SHOP = { "write" => FORMS.to_h { |name, text| ["app/models/#{name.downcase}.rb", text] } }.freeze
CASES = FORMS.map { |name, text| text.include?("def initialize") && name =~ /3|47/ && !text.include?("held_#{name.downcase}=(item)\n    @kept") ? [name, nil, ":odd", "#{name}#kept"] : [name, nil, name == "Fa00" ? "1" : ":odd", "#{name}#held_#{name.downcase}="] }
