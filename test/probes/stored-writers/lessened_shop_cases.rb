# frozen_string_literal: true

# A condition may choose a name for `permit`, and a method of the app's own
# may leave pairs of the parameters out. Both add no key, so the writers of
# other records keep their types. sifted_shop_cases.rb has the forms where a
# key that no text spells gets through.
# [name, nil, run-time value, target]
RECORD = lambda do |word|
  "class #{word.capitalize} < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\nend\n"
end
CONTROLLER = ->(word, body) { { "app/controllers/#{word}s_controller.rb" => "class #{word.capitalize}sController < ActionController::Base\n#{body}end\n" } }
SIFT = "params.fetch(:item, {}).permit(:quantity, :note)"
MAKE = ->(word, given) { "  def make = #{word.capitalize}.new(#{given})\n" }
FORMS = {
  "ksqa" => ["right: a condition that chooses a name", "\"a\"", ->(w) { MAKE.(w, "params.require(:item).permit(:quantity, params[:all] ? :note : nil)") }],
  "ksqb" => ["right: a method that leaves pairs out", "\"a\"", ->(w) { "  def make = #{w.capitalize}.new(item_params)\n  private\n  def item_params = only_files_b(#{SIFT}, :note)\n  def only_files_b(params, *names) = params.reject { |name, value| names.map(&:to_s).include?(name) && value.is_a?(String) }\n" }],
}.freeze
PICKED = FORMS.select { |word, _| ENV["ONLY"].nil? || ENV["ONLY"].to_s.split(",").include?(word) }.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => PICKED.reduce({}) { |files, (word, (_, _, body))| files.merge({ "app/models/#{word}.rb" => RECORD.(word) }, CONTROLLER.(word, body.(word))) } }.freeze
CASES = PICKED.map { |word, (name, value, _)| [name, nil, value, "#{word.capitalize}##{word}"] }.freeze
