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
  "ksfa" => ["the def runs", "7", "def make = Ksfa.new(only_n(params.permit(:quantity)))\n  #{ONLY}"],
  "ksfb" => ["a method with no parameters", "7", "def make = Ksfb.new(kept)\n  private def kept = params.permit(:quantity)"]
}.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FORMS.reduce({}) { |files, (word, (_, _, body))|
  files.merge("app/models/#{word}.rb" => RECORD.(word), "app/controllers/#{word}s_controller.rb" => "class #{word.capitalize}sController < ActionController::Base\n  #{body}\nend\n")
} }.freeze
CASES = FORMS.map { |word, (name, value, _)| [name, nil, value, "#{word.capitalize}##{word}"] }.freeze
