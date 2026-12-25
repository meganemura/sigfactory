# frozen_string_literal: true

# A hash of unknown keys given to a record that `new` or `create!` made of another model, and a way by which it still fills a Box, whose
# writer has the name of the form. "right" keeps ::String, and every other one is wrong where it lacks ::Integer.
# [name, nil, run-time value, target]
BOX = ->(word, more = "") { "class #{word.capitalize} < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more}end\n" }
USE = ->(line) { "  def self.odd(text)\n    made = #{line}\n    made\n  end\n" }
ROW = "JSON.parse(text.to_s)"
OTHER = ->(word, body, up = "ApplicationRecord") { { "app/models/#{word}_use.rb" => "class #{word.capitalize}Use < #{up}\n#{"  self.table_name = \"customers\"\n" if up == "ApplicationRecord"}#{body}end\n" } }
FORMS = {
  "kna" => ["right", "", OTHER.("kna", USE.("Customer.create!(name: \"a\")\n    made.update(#{ROW})"))],
  "knb" => ["accepts_nested_attributes_for", "", OTHER.("knb", "  has_one :knb, class_name: \"Knb\", foreign_key: :order_id\n  accepts_nested_attributes_for :knb\n#{USE.("KnbUse.create!(name: \"a\")\n    made.update(#{ROW})")}")],
  "knc" => ["accepts_nested_attributes_for, a list", "", OTHER.("knc", "  has_many :kncs, class_name: \"Knc\", foreign_key: :order_id\n  accepts_nested_attributes_for :kncs\n#{USE.("KncUse.new(name: \"a\")\n    made.assign_attributes(#{ROW})")}")],
  "knd" => ["delegate of the writer", "", OTHER.("knd", "  has_one :knd, class_name: \"Knd\", foreign_key: :order_id\n  delegate :knd=, to: :knd, prefix: false\n#{USE.("KndUse.create!(name: \"a\")\n    made.update(#{ROW})")}")],
  "kne" => ["new gives another class", "", OTHER.("kne", "  def self.new(*all, **more, &) = Kne.new(*all, **more, &)\n#{USE.("KneUse.create!\n    made.update(#{ROW})")}")],
  "knf" => ["becomes", "", OTHER.("knf", USE.("Customer.create!(name: \"a\").becomes(Knf)\n    made.assign_attributes(#{ROW})"))],
  "kng" => ["a class below, by its type", "", OTHER.("kng", "  self.inheritance_column = :name\n#{USE.("KngUse.create!(name: \"KngLow\")\n    made.update(#{ROW})")}").merge("app/models/kng_low.rb" => "class KngLow < KngUse\n  attr_accessor :kng\nend\n")],
  "knh" => ["a class below by discriminate_class_for_record", "", OTHER.("knh", "  def self.subclass_from_attributes(_) = Knh\n  def self._has_attribute?(_) = true\n#{USE.("KnhUse.new({ name: \"a\" })\n    made.assign_attributes(#{ROW})")}")],
  "kni" => ["a class held by a second name", "", { "app/models/kni_use.rb" => "KniUse = Kni\n", "app/models/kni_job.rb" => "class KniJob\n#{USE.("KniUse.create!\n    made.update(#{ROW})")}end\n" }],
  "knj" => ["the block of create! writes the local", "", OTHER.("knj", USE.("nil\n    made = KnjUse.create!(name: \"a\") { made = Knj.new }\n    made.update(#{ROW})"))],
  "knk" => ["a writer by method_missing", "", OTHER.("knk", "  def method_missing(name, *all) = Knk.new.public_send(name, *all)\n  def respond_to_missing?(*) = true\n#{USE.("KnkUse.create!(name: \"a\")\n    made.assign_attributes(#{ROW})")}")],
  "knl" => ["assign_attributes hands it on", "", OTHER.("knl", "  def assign_attributes(given) = Knl.new.assign_attributes(given)\n#{USE.("KnlUse.create!\n    made.update(#{ROW})")}")],
  "knm" => ["a callback hands on what was given", "", OTHER.("knm", "  attr_accessor :given\n  after_save { Knm.new(given) if given }\n#{USE.("KnmUse.create!(name: \"a\")\n    made.update(#{ROW})")}")],
  "knn" => ["a module of the writer, in both", "  include KnnBox\n", OTHER.("knn", "  include KnnBox\n#{USE.("KnnUse.create!(name: \"a\")\n    made.update(#{ROW})")}").merge("app/models/concerns/knn_box.rb" => "module KnnBox\n  def knn_more=(one)\n    @knn = one\n  end\nend\n")],
  "kno" => ["delegate_missing_to", "", OTHER.("kno", "  has_one :kno, class_name: \"Kno\", foreign_key: :order_id\n  delegate_missing_to :kno\n#{USE.("KnoUse.create!(name: \"a\")\n    made.update(#{ROW})")}")],
  "knp" => ["a class above gives the writer", "", OTHER.("knp", USE.("KnpLow.create!\n    made.update(#{ROW})")).merge("app/models/knp_low.rb" => "class KnpLow < Knp\nend\n")]
}.freeze
PICKED = FORMS.select { |word, _| ENV["ONLY"].nil? || word == "kna" || ENV["ONLY"].to_s.split(",").include?(word) }.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => PICKED.reduce({}) { |files, (word, (_, more, others))| files.merge({ "app/models/#{word}.rb" => BOX.(word, more) }, others) } }.freeze
CASES = PICKED.map { |word, (name, *)| [name, nil, word == "kna" ? "\"a\"" : "1", "#{word.capitalize}##{word}"] }.freeze
