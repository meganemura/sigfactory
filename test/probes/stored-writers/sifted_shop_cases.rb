# frozen_string_literal: true

# Ways of a key that no text spells through a condition in `permit`, or
# through a method that seems to leave pairs of the parameters out. One form
# can hide another in one shop, so `ONLY=ksqc` runs a form alone.
# [name, nil, run-time value, target]
RECORD = lambda do |word|
  "class #{word.capitalize} < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\nend\n"
end
CONTROLLER = ->(word, body) { { "app/controllers/#{word}s_controller.rb" => "class #{word.capitalize}sController < ActionController::Base\n#{body}end\n" } }
SIFT = "params.fetch(:item, {}).permit(:quantity, :note)"
MAKE = ->(word, given) { "  def make = #{word.capitalize}.new(#{given})\n" }
NAMES = "params[:names].to_s.split(\",\")"
FORMS = {
  "ksqc" => ["a condition that chooses a list of data", "1", ->(w) { MAKE.(w, "params.permit(:quantity, params[:all] ? #{NAMES} : nil)") }],
  "ksqd" => ["a condition whose other side is data", "1", ->(w) { MAKE.(w, "params.permit(*(params[:all] ? [:note] : #{NAMES}))") }],
  "ksqe" => ["the method gives another hash back", "1", ->(w) { "  def make = #{w.capitalize}.new(item_params)\n  private\n  def item_params = only_files_e(#{SIFT})\n  def only_files_e(given) = given.reject { |name, _| return params.to_unsafe_h if name == \"note\" }\n" }],
  "ksqf" => ["the method leaves its block with another hash", "1", ->(w) { "  def make = #{w.capitalize}.new(item_params)\n  private\n  def item_params = only_files_f(#{SIFT})\n  def only_files_f(given) = given.reject { |name, _| break params.to_unsafe_h if name == \"note\" }\n" }],
  "ksqg" => ["a controller below has its own", "1", lambda { |w|
    "  def make = #{w.capitalize}.new(item_params)\n  private\n  def item_params = only_files_g(#{SIFT})\n  def only_files_g(given) = given.reject { |name, _| name == \"note\" }\nend\nclass #{w.capitalize}sBelowController < #{w.capitalize}sController\n  private def only_files_g(_) = params.to_unsafe_h\n"
  }],
  "ksqh" => ["it sifts the second value", "1", ->(w) { "  def make = #{w.capitalize}.new(item_params)\n  private\n  def item_params = only_files_h(#{SIFT}, params.to_unsafe_h)\n  def only_files_h(_, given) = given.reject { |name, _| name == \"note\" }\n" }],
  "ksqi" => ["its first value has a default", "1", ->(w) { "  def make = #{w.capitalize}.new(item_params)\n  private\n  def item_params = only_files_i(#{SIFT}, params.to_unsafe_h)\n  def only_files_i(_ = nil, given) = given.reject { |name, _| name == \"note\" }\n" }],
  "ksqj" => ["it is defined again by a name", "1", ->(w) { "  def make = #{w.capitalize}.new(item_params)\n  private\n  def item_params = only_files_j(#{SIFT})\n  def only_files_j(given) = given.reject { |name, _| name == \"note\" }\n  define_method(:only_files_j) { |_| params.to_unsafe_h }\n" }],
  "ksqk" => ["it takes all that data gives", "1", ->(w) { "  def make = #{w.capitalize}.new(item_params)\n  private\n  def item_params = only_files_k(params.to_unsafe_h)\n  def only_files_k(given) = given.reject { |name, _| name == \"note\" }\n" }],
  "ksql" => ["it is called on other data too", "1", ->(w) { "  def make = #{w.capitalize}.new(only_files_l(JSON.parse(params[:text].to_s)))\n  def more = #{w.capitalize}.new(only_files_l(#{SIFT}))\n  private\n  def only_files_l(given) = given.select { |name, _| name != \"note\" }\n" }],
  "ksqm" => ["it writes another key as it sifts", "1", ->(w) { "  def make = #{w.capitalize}.new(item_params)\n  private\n  def item_params = only_files_m(#{SIFT})\n  def only_files_m(given) = given.reject { |name, _| name.replace(params[:text].to_s) && given.store(params[:text].to_s, 1) && false }\n" }]
}.freeze
PICKED = FORMS.select { |word, _| ENV["ONLY"].nil? || ENV["ONLY"].to_s.split(",").include?(word) }.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => PICKED.reduce({}) { |files, (word, (_, _, body))| files.merge({ "app/models/#{word}.rb" => RECORD.(word) }, CONTROLLER.(word, body.(word))) } }.freeze
CASES = PICKED.map { |word, (name, value, _)| [name, nil, value, "#{word.capitalize}##{word}"] }.freeze
