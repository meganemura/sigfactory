# Lists and tables of classes and of objects under a constant. Each class has
# a constant of its own, and go runs before the read, so a type of the
# literal's elements does not hold what the read gives where go changes it.
# Lid, Peg, Ring, and Hoop are classes of the app, and Hoop has a `new` of its own.
FORMS = {
  "ClassNote" => ["[Lid, Peg]", "nil", "Peg", "NAME.last"],
  "ClassTableNote" => ["{ \"a\" => Lid }.freeze", "nil", "Lid", "NAME[\"a\"]"],
  "ClassMissNote" => ["{ \"a\" => Lid }.freeze", "nil", "nil", "NAME[\"b\"]"],
  "MadeFromNote" => ["[Lid]", "nil", "Lid.new", "NAME.first.new"],
  "ObjectNote" => ["[Lid.new, Lid.new].freeze", "nil", "Lid.new", "NAME.first"],
  "AroundNote" => ["[new].freeze", "nil", "AroundNote.new", "NAME.first"],
  "KeyedNote" => ["[Lid.new].index_by(&:hash).freeze", "nil", "Lid.new", "NAME.values.first"],
  "LibraryNote" => ["[KeyError, KeyError].freeze", "nil", "KeyError", "NAME.last"],
  "MixedClassNote" => ["[Lid, \"a\", nil]", "nil", "\"a\"", "NAME[1]"],
  "OwnNewNote" => ["[Hoop.new]", "nil", ":hoop", "NAME.first"],
  "OwnNewClassNote" => ["[Hoop]", "nil", ":hoop", "NAME.first.new"],
  "PushedClassNote" => ["[Lid]", "NAME << :odd", ":odd", "NAME.last"],
  "BuiltNote" => ["[Lid.build]", "nil", ":built", "NAME.first"],
  "PickedNote" => ["[(ENV[\"NONE\"] ? Lid : :odd)]", "nil", ":odd", "NAME.first"],
  "ModuleNote" => ["[Knob]", "nil", "Knob", "NAME.first"],
  "MadeClassNote" => ["[Made]", "nil", "Made", "NAME.first"],
  "InnerNote" => ["[Ring]\n\n  class Ring\n  end", "nil", "::Ring", "NAME.first"]
}.freeze
write = FORMS.to_h do |owner, (value, go, _, read)|
  name = "#{owner.delete_suffix("Note").upcase}_LIST"
  text = "class #{owner}\n  NAME = #{value}\n\n  def go\n    #{go}\n  end\n\n  def pick\n    #{read}\n  end\nend\n".gsub(/\bNAME\b/, name)
  ["app/models/#{owner.gsub(/(?<!^)([A-Z])/, '_\1').downcase}.rb", text]
end
write["app/models/lid.rb"] = "class Lid\n  def self.build = :built\nend\n"
write["app/models/peg.rb"] = "class Peg\nend\n"
write["app/models/ring.rb"] = "class Ring\nend\n"
write["app/models/hoop.rb"] = "class Hoop\n  def self.new = :hoop\nend\n"
write["app/models/knob.rb"] = "module Knob\nend\n"
write["app/models/made.rb"] = "Made = ENV[\"NONE\"] ? Lid : Class.new\n"
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => write }.freeze
# The value is made with no app, so a class of the app is made first.
CASES = FORMS.map do |owner, (_, _, value, _)|
  made = value[/\A(?:Lid|Peg|AroundNote)/]
  [owner, nil, made ? "Object.const_set(:#{made}, Class.new)\n#{value}" : value.sub("Knob", "Object.const_set(:Knob, Module.new)"), "#{owner}#pick"]
end.freeze
