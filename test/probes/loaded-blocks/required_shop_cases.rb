# frozen_string_literal: true

# A file that the autoloaders ignore, which the app requires itself or never.
# What it mixes in as it runs is in the booted app where the boot required
# it, and what runs later answers in place of the class's own method. In the
# form of bin/probe. Each form has a name of its own for the method, since a
# hold on one name would hide what another form does.
NOTE = "class LateNNote\n  def one = 1\n  def said = one\nend\n"
LOUD = "module LateNLoud\n  def one = :odd\nend\n"
# name => [what the ignored file adds, whether an initializer requires it, what `said` gives, the class]
FORMS = {
  "a loader's block with another class (right)" => ["Rails.autoloaders.main.on_load(\"Report\") { it.prepend LateNLoud }\n", true, "1", NOTE],
  "a loader's block with the class" => ["Rails.autoloaders.main.on_load(\"LateNNote\") { it.prepend LateNLoud }\n", true, ":odd", NOTE],
  "a block that runs later" => ["LateNLoud::LATER = proc { LateNNote.prepend LateNLoud }\n", true, ":odd", NOTE.sub("= one\n", "= (LateNLoud::LATER.call; one)\n")],
  "a file that a method requires" => ["LateNNote.prepend LateNLoud\n", false, ":odd", NOTE.sub("= one\n", "= (require Rails.root.join(\"app/extras/late_n_loud\").to_s; one)\n")],
  "a file that a method loads again" => ["LateNNote.prepend LateNLoud if defined?(LateNNote::AGAIN)\n", true, ":odd",
    NOTE.sub("= one\n", "= (self.class.const_set(:AGAIN, 1); load Rails.root.join(\"app/extras/late_n_loud.rb\").to_s; one)\n")]
}.freeze
FILES = FORMS.each_with_index.map do |(_, (code, required, _, note)), index|
  at = ("a".ord + index).chr
  fill = ->(text) { text.gsub("LateN", "Late#{at.upcase}").gsub("late_n_", "late_#{at}_").gsub(/\bone\b/, "one_#{at}") }
  { "app/extras/late_#{at}_loud.rb" => fill.("#{LOUD}#{code}"), "app/models/late_#{at}_note.rb" => fill.(note),
    "config/initializers/late_#{at}.rb" => "Rails.autoloaders.main.ignore(Rails.root.join(\"app/extras\"))\n#{"require Rails.root.join(\"app/extras/late_#{at}_loud\").to_s\n" if required}" }
end.reduce({}, :merge).freeze
SHOP = { "write" => FILES }.freeze
CASES = FORMS.each_with_index.map { |(name, form), index| [name, nil, form[2], "Late#{("a".ord + index).chr.upcase}Note#said"] }.freeze
