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
  "kspd" => ["the class above, by its classes below", "", { "app/models/kspd_use.rb" => "class KspdUse\n  def odd(name, text) = ApplicationRecord.subclasses.each { |kind| @made = kind.new(#{DATA_OF}) if kind.name == name } && @made\nend\n" }],
  "kspe" => ["a request's names, merged with data", "", { "app/controllers/kspes_controller.rb" => "class KspesController < ActionController::Base\n  def make = Kspe.new(params.permit(:quantity).merge(JSON.parse(params[:text].to_s)))\nend\n" }],
  "kspf" => ["a request's names, and a key written by a name", "", { "app/controllers/kspfs_controller.rb" => "class KspfsController < ActionController::Base\n  def make\n    given = params.permit(:quantity)\n    given[params[:text].to_s] = 1\n    Kspf.new(given)\n  end\nend\n" }],
  "kspg" => ["an object of a module of Active Model", "", { "app/models/kspg_use.rb" => "class KspgUse\n  def odd(one, text) = one.is_a?(ActiveModel::AttributeAssignment) ? one.tap { one.assign_attributes(#{DATA_OF}) } : one\nend\n" }],
  "ksph" => ["a relation of any class", "", { "app/models/ksph_use.rb" => "class KsphUse\n  def odd(rows, text) = rows.is_a?(ActiveRecord::Relation) ? rows.new(#{DATA_OF}) : nil\nend\n" }],
  "kspi" => ["a method object of merge", "  def self.odd(text) = [#{DATA_OF}.deep_symbolize_keys].map(&all.method(:merge)).first.new\n", {}]
}.freeze
PICKED = FORMS.select { |word, _| ENV["ONLY"].nil? || ENV["ONLY"].to_s.split(",").include?(word) }.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => PICKED.reduce({}) { |files, (word, (_, more, others))| files.merge({ "app/models/#{word}.rb" => RECORD.(word, more) }, others) } }.freeze
CASES = PICKED.map { |word, (name, *)| [name, nil, "1", "#{word.capitalize}##{word}"] }.freeze
