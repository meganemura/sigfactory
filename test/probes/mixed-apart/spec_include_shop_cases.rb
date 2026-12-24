# frozen_string_literal: true

# An `include` with no receiver in a spec. In what the spec expects it is
# RSpec's matcher, and in a class it mixes the module in, so the module
# answers ahead of the class above. In the form of bin/probe. Each form has a
# name of its own for the method, since a hold on one name would hide what
# another form does.
FORMS = {
  "the matcher (right)" => ["RSpec.describe SpecNNote do\n  it { expect([SpecNLoud]).to include(SpecNLoud) }\nend\n", "1"],
  "a spec opens the class" => ["class SpecNNote\n  include SpecNLoud\nend\n", ":odd"],
  "a spec makes a class below it" => ["RSpec.describe SpecNNote do\n  it { expect(Class.new(SpecNNote) { include SpecNLoud }.new.said).to eq(:odd) }\nend\n", "1"],
  "a spec opens it by class_eval" => ["SpecNNote.class_eval { include SpecNLoud }\n", ":odd"]
}.freeze
FILES = FORMS.each_with_index.map do |(_, (code, _)), index|
  at = ("a".ord + index).chr
  fill = ->(text) { text.gsub("SpecN", "Spec#{at.upcase}").gsub(/\bone\b/, "one_#{at}") }
  { "app/models/spec_#{at}_loud.rb" => fill.("module SpecNLoud\n  def one = :odd\nend\n"), "app/models/spec_#{at}_sheet.rb" => fill.("class SpecNSheet\n  def one = 1\nend\n"),
    "app/models/spec_#{at}_note.rb" => fill.("class SpecNNote < SpecNSheet\n  def said = one\nend\n"), "spec/models/spec_#{at}_note_spec.rb" => fill.(code) }
end.reduce({}, :merge).freeze
SHOP = { "write" => { **FILES, "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\", \"spec\"\nend\n" } }.freeze
CASES = FORMS.each_with_index.map { |(name, form), index| [name, nil, form[1], "Spec#{("a".ord + index).chr.upcase}Note#said"] }.freeze
