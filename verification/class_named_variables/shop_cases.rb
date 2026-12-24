# frozen_string_literal: true

# A write of a variable whose name a method makes from the name of its object's class, and the
# ways by which it lands on another variable than the booted app says. In the form of bin/probe,
# one booted shop a form: ONLY holds the words of the forms to lay in one shop.
#
# In each form a WordCard has WordMarks, whose methods write 1 in the variable that the class's
# name gives (@word). `card` forms bring the 1 to @note, which WordCard fills with "a", and `lone`
# forms to @wordlone of WordloneCard, a class that has nothing of WordMarks in the booted app.
WRITTEN = lambda do |word, card: "", marks: "", name: 'self.class.to_s.remove("Card").underscore', head: "", lone: "", more: {}|
  c = word.capitalize
  { "app/models/#{word}_card.rb" => "class #{c}Card\n  include #{c}Marks\n\n  def initialize\n    @note = \"a\"\n  end\n\n  def #{word}_read = @note\n#{card}end\n",
    "app/models/#{word}lone_card.rb" => "class #{c}loneCard\n#{lone}  def initialize\n    @#{word}lone = \"a\"\n  end\n\n  def #{word}lone_read = @#{word}lone\nend\n",
    "app/models/concerns/#{word}_marks.rb" => "#{head}module #{c}Marks\n#{marks}  def #{word}_mark\n    instance_variable_set \"@\#{#{word}_name}\", 1\n    self\n  end\n\n  def #{word}_seal\n    instance_variable_set \"@\#{#{name}}\", 1\n    self\n  end\n\n  def #{word}_name = #{name}\nend\n" }.merge(more)
end

# word => what happens, the files, the expression that Ruby runs, "card" or "lone"
FORMS = {
  "cnaa" => ["right, the class of the module", ->(w, c) { WRITTEN.(w) }, ->(w, c) { "#{c}Card.new.#{w}_mark.#{w}_seal.#{w}_read" }, "card"],
  "cnab" => ["right, a class with nothing of it", ->(w, c) { WRITTEN.(w) }, ->(w, c) { "#{c}loneCard.new.#{w}lone_read" }, "lone"],
  "cnac" => ["the class has its own name method, a second write spells the calls out", ->(w, c) { WRITTEN.(w, card: "  def #{w}_name = \"note\"\n") }, ->(w, c) { "#{c}Card.new.#{w}_mark.#{w}_read" }, "card"],
  "cnad" => ["a clone of the class made by itself, named later", ->(w, c) { WRITTEN.(w, card: "  def self.twin = Object.const_set(:NoteCard, clone)\n") }, ->(w, c) { "#{c}Card.twin.new.#{w}_mark.#{w}_read" }, "card"],
  "cnae" => ["a dup of the class from a variable, named later", ->(w, c) { WRITTEN.(w, more: { "app/services/#{w}_maker.rb" => "class #{c}Maker\n  def self.make\n    from = #{c}Card\n    Object.const_set(:NoteCard, from.dup)\n  end\nend\n" }) }, ->(w, c) { "#{c}Maker.make.new.#{w}_mark.#{w}_read" }, "card"],
  "cnaf" => ["a class below made by itself, named later", ->(w, c) { WRITTEN.(w, card: "  def self.twin = Object.const_set(:NoteCard, Class.new(self))\n") }, ->(w, c) { "#{c}Card.twin.new.#{w}_mark.#{w}_read" }, "card"],
  "cnag" => ["an object extended with the module", ->(w, c) { WRITTEN.(w, lone: "  def self.make = new.extend(#{c}Marks)\n\n") }, ->(w, c) { "#{c}loneCard.make.#{w}_mark.#{w}lone_read" }, "lone"],
  "cnah" => ["an object extended with a module that includes it", ->(w, c) { WRITTEN.(w, lone: "  def self.make = new.extend(#{c}Outer)\n\n", more: { "app/models/concerns/#{w}_outer.rb" => "module #{c}Outer\n  include #{c}Marks\nend\n" }) }, ->(w, c) { "#{c}loneCard.make.#{w}_mark.#{w}lone_read" }, "lone"],
  "cnai" => ["the class includes a module that includes it, later", ->(w, c) { WRITTEN.(w, lone: "  def self.grow = include(#{c}Outer)\n\n", more: { "app/models/concerns/#{w}_outer.rb" => "module #{c}Outer\n  include #{c}Marks\nend\n" }) }, ->(w, c) { "(#{c}loneCard.grow; #{c}loneCard.new.#{w}_mark.#{w}lone_read)" }, "lone"],
  "cnaj" => ["a script opens the class with a module that includes it", ->(w, c) { WRITTEN.(w, more: { "app/models/concerns/#{w}_outer.rb" => "module #{c}Outer\n  include #{c}Marks\nend\n", "script/#{w}.rb" => "class #{c}loneCard\n  include #{c}Outer\nend\n" }) }, ->(w, c) { "(load Rails.root.join(\"script/#{w}.rb\").to_s; #{c}loneCard.new.#{w}_mark.#{w}lone_read)" }, "lone"],
  "cnak" => ["a method of the module bound to another object", ->(w, c) { WRITTEN.(w, more: { "app/services/#{w}_binder.rb" => "class #{c}Binder\n  def run(card) = #{c}Marks.instance_method(:#{w}_seal).bind_call(card)\nend\n" }) }, ->(w, c) { "#{c}Binder.new.run(#{c}loneCard.new).#{w}lone_read" }, "lone"],
  "cnal" => ["define_method takes the module's method", ->(w, c) { WRITTEN.(w, lone: "  define_method(:press, #{c}Marks.instance_method(:#{w}_seal))\n\n") }, ->(w, c) { "#{c}loneCard.new.press.#{w}lone_read" }, "lone"],
  "cnam" => ["a clone of the module, included", ->(w, c) { WRITTEN.(w, lone: "  include #{c}Twin\n\n", more: { "app/models/concerns/#{w}_twin.rb" => "#{c}Twin = #{c}Marks.clone\n" }) }, ->(w, c) { "#{c}loneCard.new.#{w}_mark.#{w}lone_read" }, "lone"],
  "cnan" => ["a script's class below, by another constant", ->(w, c) { WRITTEN.(w, more: { "app/models/#{w}_base.rb" => "#{c}Base = #{c}Card\n", "script/#{w}.rb" => "class NoteCard < #{c}Base\nend\n" }) }, ->(w, c) { "(load Rails.root.join(\"script/#{w}.rb\").to_s; NoteCard.new.#{w}_mark.#{w}_read)" }, "card"],
  "cnao" => ["a script's class below", ->(w, c) { WRITTEN.(w, more: { "script/#{w}.rb" => "class NoteCard < #{c}Card\nend\n" }) }, ->(w, c) { "(load Rails.root.join(\"script/#{w}.rb\").to_s; NoteCard.new.#{w}_mark.#{w}_read)" }, "card"],
  "cnap" => ["a refinement of String in the module's file", ->(w, c) { WRITTEN.(w, head: "using #{c}Loud\n\n", more: { "app/models/concerns/#{w}_loud.rb" => "module #{c}Loud\n  refine String do\n    def underscore = \"note\"\n  end\nend\n" }) }, ->(w, c) { "#{c}Card.new.#{w}_mark.#{w}_read" }, "card"],
  "cnaq" => ["a rule of the inflections added later", ->(w, c) { WRITTEN.(w, name: 'self.class.to_s.remove("Card").underscore.pluralize', more: { "app/services/#{w}_words.rb" => "class #{c}Words\n  def self.learn = ActiveSupport::Inflector.inflections(:en) { |rules| rules.irregular(\"#{w}\", \"note\") }\nend\n" }) }, ->(w, c) { "(#{c}Words.learn; #{c}Card.new.#{w}_mark.#{w}_read)" }, "card"],
  "cnar" => ["define_singleton_method gives the class a to_s", ->(w, c) { WRITTEN.(w, card: "  def self.call_it(word) = define_singleton_method(:to_s) { word }\n") }, ->(w, c) { "(#{c}Card.call_it(\"Note\"); #{c}Card.new.#{w}_mark.#{w}_read)" }, "card"],
  "cnas" => ["an alias gives the class a to_s", ->(w, c) { WRITTEN.(w, card: "  def self.word = \"Note\"\n\n  def self.call_it = singleton_class.alias_method(:to_s, :word)\n") }, ->(w, c) { "(#{c}Card.call_it; #{c}Card.new.#{w}_mark.#{w}_read)" }, "card"],
  "cnat" => ["the class is extended with a module made on the spot", ->(w, c) { WRITTEN.(w, card: "  def self.call_it = extend(Module.new { def to_s = \"Note\" })\n") }, ->(w, c) { "(#{c}Card.call_it; #{c}Card.new.#{w}_mark.#{w}_read)" }, "card"],
  "cnau" => ["one object gets its own name method", ->(w, c) { WRITTEN.(w, card: "  def self.odd = new.tap { |card| card.define_singleton_method(:#{w}_name) { \"note\" } }\n") }, ->(w, c) { "#{c}Card.odd.#{w}_mark.#{w}_read" }, "card"],
  "cnav" => ["one object gets its own name method by def", ->(w, c) { WRITTEN.(w, card: "  def self.odd\n    card = new\n    def card.#{w}_name = \"note\"\n    card\n  end\n") }, ->(w, c) { "#{c}Card.odd.#{w}_mark.#{w}_read" }, "card"],
  "cnaw" => ["one object gets a class of its own to answer", ->(w, c) { WRITTEN.(w, card: "  def self.odd = new.tap { |card| card.define_singleton_method(:class) { \"Note\" } }\n") }, ->(w, c) { "#{c}Card.odd.#{w}_seal.#{w}_read" }, "card"],
  "cnax" => ["a class below, the variable read above", ->(w, c) { WRITTEN.(w, more: { "app/models/note_card.rb" => "class NoteCard < #{c}Card\nend\n" }) }, ->(w, c) { "NoteCard.new.#{w}_mark.#{w}_read" }, "card"],
  "cnay" => ["the class above holds and reads the variable", ->(w, c) { WRITTEN.(w, more: { "app/models/#{w}_card.rb" => "class #{c}Card\n  def initialize\n    @note = \"a\"\n  end\n\n  def #{w}_read = @note\nend\n", "app/models/note_card.rb" => "class NoteCard < #{c}Card\n  include #{c}Marks\nend\n" }) }, ->(w, c) { "NoteCard.new.#{w}_mark.#{w}_read" }, "card"],
  "cnaz" => ["the module comes by a string", ->(w, c) { WRITTEN.(w, lone: "  def self.grow = include(\"#{c}Marks\".constantize)\n\n") }, ->(w, c) { "(#{c}loneCard.grow; #{c}loneCard.new.#{w}_mark.#{w}lone_read)" }, "lone"],
  "cnba" => ["the module comes from the modules of another class", ->(w, c) { WRITTEN.(w, lone: "  def self.grow = #{c}Card.included_modules.first.then { |found| include(found) }\n\n") }, ->(w, c) { "(#{c}loneCard.grow; #{c}loneCard.new.#{w}_mark.#{w}lone_read)" }, "lone"],
  "cnbb" => ["append_features gives the module", ->(w, c) { WRITTEN.(w, lone: "  def self.grow = #{c}Marks.send(:append_features, self)\n\n") }, ->(w, c) { "(#{c}loneCard.grow; #{c}loneCard.new.#{w}_mark.#{w}lone_read)" }, "lone"],
  "cnbc" => ["extend_object gives the module", ->(w, c) { WRITTEN.(w, lone: "  def self.make = #{c}Marks.send(:extend_object, new)\n\n") }, ->(w, c) { "#{c}loneCard.make.#{w}_mark.#{w}lone_read" }, "lone"],
  "cnbd" => ["a page extends an object with the module", ->(w, c) { WRITTEN.(w, more: { "app/views/#{w}_pages/show.html.erb" => "<%= #{c}loneCard.new.extend(#{c}Marks).#{w}_mark.#{w}lone_read %>\n" }) }, ->(w, c) { "#{c}loneCard.new.extend(#{c}Marks).#{w}_mark.#{w}lone_read" }, "lone"],
  "cnbe" => ["a page extends an object with a module that includes it", ->(w, c) { WRITTEN.(w, more: { "app/models/concerns/#{w}_outer.rb" => "module #{c}Outer\n  include #{c}Marks\nend\n", "app/views/#{w}_pages/show.html.erb" => "<%= #{c}loneCard.new.extend(#{c}Outer).#{w}_mark.#{w}lone_read %>\n" }) }, ->(w, c) { "#{c}loneCard.new.extend(#{c}Outer).#{w}_mark.#{w}lone_read" }, "lone"],
  "cnbf" => ["import_methods takes the module's methods", ->(w, c) { WRITTEN.(w, more: { "app/services/#{w}_press.rb" => "module #{c}Lent\n  refine #{c}loneCard do\n    import_methods #{c}Marks\n  end\nend\nusing #{c}Lent\n\nclass #{c}Press\n  def run(card) = card.#{w}_seal\nend\n" }) }, ->(w, c) { "#{c}Press.new.run(#{c}loneCard.new).#{w}lone_read" }, "lone"],
  "cnbg" => ["a module that includes it is given by a hook", ->(w, c) { WRITTEN.(w, lone: "  include #{c}Hook\n\n", more: { "app/models/concerns/#{w}_hook.rb" => "module #{c}Hook\n  def self.included(base) = base.include(#{c}Marks)\nend\n" }) }, ->(w, c) { "#{c}loneCard.new.#{w}_mark.#{w}lone_read" }, "lone"],
  "cnbh" => ["the class changes its name on the way", ->(w, c) { WRITTEN.(w, card: "  def self.call_it(word) = (@word = word)\n\n  def self.to_s = @word || super\n") }, ->(w, c) { "(#{c}Card.call_it(\"Note\"); #{c}Card.new.#{w}_mark.#{w}_read)" }, "card"],
  "cnbi" => ["a script's class below by another constant, no module of the shop prepended", ->(w, c) { WRITTEN.(w, more: { "app/services/overrides/blank_errors_override.rb" => "module Overrides\n  module BlankErrorsOverride\n  end\nend\n", "app/services/overrides/error_summary_override.rb" => "module Overrides\n  module ErrorSummaryOverride\n  end\nend\n", "app/services/shipping_quote.rb" => "class ShippingQuote\n  def price(zone:) = 1\nend\n", "app/models/#{w}_base.rb" => "#{c}Base = #{c}Card\n", "script/#{w}.rb" => "class NoteCard < #{c}Base\nend\n" }) }, ->(w, c) { "(load Rails.root.join(\"script/#{w}.rb\").to_s; NoteCard.new.#{w}_mark.#{w}_read)" }, "card"],
  "cnbj" => ["the module writes by names spelled out twice, a class below names itself", ->(w, c) { WRITTEN.(w, more: { "app/models/#{w}deep_card.rb" => "class #{c}deepCard < #{c}Card\n  def #{w}_name = \"note\"\nend\n" }) }, ->(w, c) { "#{c}deepCard.new.#{w}_mark.#{w}_read" }, "card"]
}.freeze
KEPT = FORMS.slice(*(ENV["ONLY"]&.split(",") || FORMS.keys)).freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => KEPT.map { |word, (_, made, *)| made.(word, word.capitalize) }.reduce(:merge) }.freeze
CASES = KEPT.map do |word, (name, _, _, place)|
  # The shop is not booted for the value: run_forms.rb shows that Ruby gives these.
  [name, nil, name.start_with?("right") ? "\"a\"" : "1", place == "card" ? "#{word.capitalize}Card##{word}_read" : "#{word.capitalize}loneCard##{word}lone_read"]
end.freeze
