# frozen_string_literal: true

# A method of a controller may leave out keys of the parameters it is handed,
# and then the hash still spells its keys. Another method in its place may
# give any key, so its def must be the one that runs.
# [name, nil, run-time value, target]
RECORD = lambda do |word|
  "class #{word.capitalize} < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = 7 }\nend\n"
end
ONLY = "private def only_n(permitted, *names) = permitted.reject { |key, _| names.include?(key) }"
FORMS = {
  "ksga" => ["another method takes the place of the one that sifts", "\"1\"", "before_action { define_singleton_method([\"only\", \"n\"].join(\"_\")) { |_| params.to_unsafe_h } }\n  def make = Ksga.new(only_n(params.permit(:quantity)))\n  #{ONLY}"],
  "ksgb" => ["another method takes the place of one with no parameters", "\"1\"", "before_action { define_singleton_method([\"ke\", \"pt\"].join) { params.to_unsafe_h } }\n  def make = Ksgb.new(kept)\n  private def kept = params.permit(:quantity)"]
}.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FORMS.reduce({}) { |files, (word, (_, _, body))|
  files.merge("app/models/#{word}.rb" => RECORD.(word), "app/controllers/#{word}s_controller.rb" => "class #{word.capitalize}sController < ActionController::Base\n  #{body}\nend\n")
} }.freeze
CASES = FORMS.map { |word, (name, value, _)| [name, nil, value, "#{word.capitalize}##{word}"] }.freeze
