# frozen_string_literal: true

# A def that stands in front of a method hands it another value through
# super, while the line of the call shows a literal. In the form of bin/probe.
# FRONT is what holds the def, NAME the method, NOTE the class of the row.
WAYS = {
  "a module with no name" => { "late" => "class LateNOTE\n  def put = FRONT.prepend(Module.new { def NAME(x) = super(x.to_s) })\nend\n" },
  "a super with no arguments" => { "late" => "class LateNOTE\n  def put\n    FRONT.prepend(Module.new do\n      def NAME(x)\n        x = x.to_s\n        super\n      end\n    end)\n  end\nend\n" },
  "a module with a name" => { "front" => "module FrontNOTE\n  def NAME(x) = super(x.to_s)\nend\n", "late" => "class LateNOTE\n  def put = FRONT.prepend(FrontNOTE)\nend\n" },
  "a class below" => { "late" => "class LateNOTE < NOTE\n  def SELFNAME(x) = super(x.to_s)\nend\n" },
  "a module of a class below" => { "front" => "module FrontNOTE\n  def NAME(x) = super(x.to_s)\nend\n", "late" => "class LateNOTE < NOTE\n  MIX FrontNOTE\nend\n" },
  "a class with no name below" => { "late" => "class LateNOTE\n  def put = Class.new(NOTE) { def SELFNAME(x) = super(x.to_s) }\nend\n" },
  "one object" => { "late" => "class LateNOTE\n  def put\n    one = OBJECT\n    def one.NAME(x) = super(x.to_s)\n  end\nend\n" }
}.freeze
# kind => [what holds a def in front, the def's self, how a class below mixes a module in, the object, the methods, the call, the name, the slot]
KINDS = {
  "public" => ["NOTE", "", "include", "NOTE.new", "def NAME(item) = @kept = item", "NOTE.new.NAME(1)", "stow", "NOTE#NAME(item)"],
  "class" => ["NOTE.singleton_class", "self.", "extend", "NOTE", "def self.NAME(item) = @last = item", "NOTE.NAME(1)", "stack", "NOTE#self.NAME(item)"],
  "private" => ["NOTE", "", "include", "NOTE.new", "def go = NAME(1)\n\n  private\n\n  def NAME(item) = @kept = item", "NOTE.new.go", "shelve", "NOTE#NAME(item)"]
}.freeze
LETTERS = ("a".."zz").to_a.freeze
ROWS = KINDS.flat_map { |kind, form| [[kind, "control", {}, form], *WAYS.map { |way, text| [kind, way, text, form] }] }.each_with_index.map do |(kind, way, text, form), at|
  front, own, mix, object, methods, call, name, slot = form
  note = "Crate#{LETTERS.fetch(at)}"
  fill = ->(one) { one.gsub("FRONT.", "#{front}.").gsub("SELF", own).gsub("MIX", mix).gsub("OBJECT", object).gsub("NAME", "#{name}_#{LETTERS.fetch(at)}").gsub("NOTE", note) }
  { label: "#{kind}, #{way}", note: note, file: fill.("class NOTE\n  #{methods}\nend\n"), use: fill.("class UsesNOTE\n  def go = #{call}\nend\n"), late: text.transform_values(&fill), slot: fill.(slot) }
end.freeze
SHOP = { "write" => ROWS.flat_map do |row|
  note = row[:note].downcase
  [["app/models/#{note}.rb", row[:file]], ["app/models/uses_#{note}.rb", row[:use]], *row[:late].map { |start, text| ["app/models/#{start}_#{note}.rb", text] }]
end.to_h }.freeze
CASES = ROWS.map { |row| [row[:label], nil, row[:late].empty? ? "1" : "\"1\"", row[:slot]] }.freeze
