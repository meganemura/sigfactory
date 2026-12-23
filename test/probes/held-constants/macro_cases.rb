# A method that defines by a string takes the names its calls pass, where the
# texts show every call (Redefined.macro_calls). Each case reaches such a
# method by a call that the table does not count. None needs a switch.
#
#   bundle exec bin/probe PATH/macro_cases.rb
PIC = lambda do |head, call, more = ""|
  "class Pic\n  def size = 1\n  #{head}\n    class_eval(\"def \#{name} = 'x'\")\n  end\n#{more}  #{call}\nend\n"
end
MK = PIC.("def self.mk(name)", "mk(:other)")
GO = ->(line) { "class Go\n  def self.named = (%w[si ze].join)\n  def self.go\n    #{line}\n  end\nend\n" }
CASES = [
  ["control: the literal calls alone", MK, "Pic.new.size", "Pic#size"],
  ["control: a call with a computed name", "#{MK}#{GO.("Pic.mk(named)")}", "Go.go; Pic.new.size", "Pic#size"],
  ["a packed send", "#{MK}#{GO.("Pic.public_send(*[%w[m k].join, named])")}", "Go.go; Pic.new.size", "Pic#size"],
  ["a send that sends", "#{MK}#{GO.("Pic.public_send(:public_send, %w[m k].join, named)")}", "Go.go; Pic.new.size", "Pic#size"],
  ["an index def, ||=", "#{PIC.("def self.[](name)", "self[:other]", "  def self.[]=(name, value)\n  end\n")}#{GO.("Pic[named] ||= 1")}", "Go.go; Pic.new.size", "Pic#size"],
  ["a writer def, multiple assignment", "#{PIC.("def self.made=(name)", "self.made = :other")}#{GO.("Pic.made, _rest = named, 1")}", "Go.go; Pic.new.size", "Pic#size"],
  ["a writer def, ||=", "#{PIC.("def self.made=(name)", "self.made = :other", "  def self.made = nil\n")}#{GO.("Pic.made ||= named")}", "Go.go; Pic.new.size", "Pic#size"],
  ["a writer def, for", "#{PIC.("def self.made=(name)", "self.made = :other")}#{GO.("for Pic.made in [named] do end")}", "Go.go; Pic.new.size", "Pic#size"],
  ["=== by case", "#{PIC.("def self.===(name)", "self === :other")}#{GO.("case named when Pic then 1 end")}", "Go.go; Pic.new.size", "Pic#size"],
  ["== by include?", "#{PIC.("def self.==(name)", "self == :other")}#{GO.("[Pic].include?(named)")}", "Go.go; Pic.new.size", "Pic#size"],
  ["inject by a computed name", "#{MK}#{GO.("[Pic, named].inject(%w[m k].join.to_sym)")}", "Go.go; Pic.new.size", "Pic#size"],
  ["method_missing", "#{PIC.("def self.method_missing(name)", "method_missing(:other)")}#{GO.("Pic.size")}", "Go.go; Pic.new.size", "Pic#size"],
  ["const_missing", "#{PIC.("def self.const_missing(name)", "const_missing(:other)")}class Pic\n  def Size = 1\nend\n#{GO.("Pic::Size")}", "Go.go; Pic.new.Size", "Pic#Size"],
  ["call, by >>", "#{PIC.("def self.call(name)", "call(:other)")}#{GO.("(proc { named } >> Pic).call")}", "Go.go; Pic.new.size", "Pic#size"]
]
