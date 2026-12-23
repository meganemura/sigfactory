# frozen_string_literal: true

# A loader that hands a class to a block as it loads, in a booted app. The
# text names the class in a string, and what the block mixes in answers in
# place of the class's own method. In the form of bin/probe.
NOTE = ->(at) { "class Late#{at}Note\n  def one = 1\n  def said = one\nend\n" }
# name => [the code of the initializer, what `said` gives, the models by their file]
FORMS = {
  "a parameter" => ["Rails.autoloaders.main.on_load(\"LateNNote\") { |note| note.prepend LateLoud }", ":odd", {}],
  "it" => ["Rails.autoloaders.main.on_load(\"LateNNote\") { it.prepend LateLoud }", ":odd", {}],
  "a numbered parameter" => ["Rails.autoloaders.main.on_load(\"LateNNote\") { _1.prepend LateLoud }", ":odd", {}],
  "a parameter written again" => ["Rails.autoloaders.main.on_load(\"Report\") { |note| note = LateNNote; note.prepend LateLoud }", ":odd", {}],
  "a parameter of a block inside" => ["Rails.autoloaders.main.on_load(\"Report\") { |note| [LateNNote].each { |note| note.prepend LateLoud } }", ":odd", {}],
  "a parameter written by its name" => ["Rails.autoloaders.main.on_load(\"Report\") { |note| binding.local_variable_set(:note, LateNNote); note.prepend LateLoud }", ":odd", {}],
  "a constant that holds the class" => ["Rails.autoloaders.main.on_load(\"LateNOther\") { |note| note.prepend LateLoud }", ":odd", { "late_n_other" => "LateNOther = LateNNote\n" }],
  "a class above" => ["Rails.autoloaders.main.on_load(\"LateNBase\") { |note| note.prepend LateLoud }", ":odd", { "late_n_base" => "class LateNBase\n  def one = 1\nend\n", "late_n_note" => "class LateNNote < LateNBase\n  def said = one\nend\n" }],
  "a module that another class takes" => ["Rails.autoloaders.main.on_load(\"LateNMod\") { |mod| mod.include LateLoud }", ":odd", { "late_n_mod" => "module LateNMod\n  def self.put(on) = on.prepend(self)\nend\n", "late_n_note" => "class LateNNote\n  LateNMod.put(self)\n  def one = 1\n  def said = one\nend\n" }],
  "any class" => ["Rails.autoloaders.main.on_load { |_path, note| note.prepend(LateLoud) if note.name == \"LateNNote\" }", ":odd", {}],
  "a loader of the app's own" => ["module LateNLoads\n  def self.on_load(name) = Rails.application.config.to_prepare { yield LateNNote }\nend\nLateNLoads.on_load(\"Report\") { |note| note.prepend LateLoud }", ":odd", {}],
  "control: another class" => ["Rails.autoloaders.main.on_load(\"Report\") { |note| note.prepend LateLoud }", "1", {}]
}.freeze
ONLY = ENV["ONLY"] && Regexp.new(ENV["ONLY"])
KEPT = FORMS.each_with_index.filter_map { |(name, form), at| [name, ("a".ord + at).chr, form] if ONLY.nil? || name.match?(ONLY) }
FILES = KEPT.map do |_, at, (code, _, models)|
  fill = ->(text) { text.gsub(/Late(?=N(?:Note|Other|Base|Mod|Loads))N/, "Late#{at.upcase}").gsub("LateLoud", "Late#{at.upcase}Loud") }
  { "config/initializers/late_#{at}.rb" => "module Late#{at.upcase}Loud\n  def one = :odd\nend\n#{fill.(code)}\n", "app/models/late_#{at}_note.rb" => NOTE.(at.upcase) }
    .merge(models.to_h { |file, text| ["app/models/#{file.sub("_n_", "_#{at}_")}.rb", fill.(text)] })
end.reduce({}, :merge).freeze
SHOP = { "write" => FILES }.freeze
CASES = KEPT.map { |name, at, form| [name, nil, form[1], "Late#{at.upcase}Note#said"] }.freeze
