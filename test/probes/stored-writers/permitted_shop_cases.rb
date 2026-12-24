# frozen_string_literal: true

# Ways of a hash whose keys no text spells that open the writers of every
# record: names permitted from data, `with_options`, and a class that the
# checker knows only by the class above it. One form can hide another in one
# shop, so `ONLY=kspb` runs a form alone.
# [name, nil, run-time value, target]
RECORD = lambda do |word, more = ""|
  "class #{word.capitalize} < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more}end\n"
end
DATA_OF = "JSON.parse(text.to_s)"
FORMS = {
  "kspa" => ["a request's names, permitted from data", "", { "app/controllers/kspas_controller.rb" => "class KspasController < ActionController::Base\n  def make = Kspa.new(params.permit(*params[:names].to_s.split(\",\")))\nend\n" }],
  "kspb" => ["parameters made of data, permitted from data", "  def self.odd(text, names)\n    given = ActionController::Parameters.new(#{DATA_OF})\n    kept = given.permit(names.to_s.split(\",\"))\n    new(kept)\n  end\n", {}],
  "kspc" => ["with_options of data", "  def self.odd(text) = with_options(#{DATA_OF}.symbolize_keys) { |one| one.new }\n", {}],
  "kspd" => ["the class above, by its classes below", "", { "app/models/kspd_use.rb" => "class KspdUse\n  def odd(name, text) = ApplicationRecord.subclasses.each { |kind| @made = kind.new(#{DATA_OF}) if kind.name == name } && @made\nend\n" }]
}.freeze
PICKED = FORMS.select { |word, _| ENV["ONLY"].nil? || ENV["ONLY"].to_s.split(",").include?(word) }.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => PICKED.reduce({}) { |files, (word, (_, more, others))| files.merge({ "app/models/#{word}.rb" => RECORD.(word, more) }, others) } }.freeze
CASES = PICKED.map { |word, (name, *)| [name, nil, "1", "#{word.capitalize}##{word}"] }.freeze
