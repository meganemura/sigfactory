# frozen_string_literal: true

# A hash whose keys no text spells, given to a record that `new` or `create!`
# has made: it opens the writers of that record's class and of the ones above
# and below it, and of no other class.
# The value is the one that the hash of data gives: `{"kmab":1}` for kmab.
# [name, nil, run-time value, target]
MADE = lambda do |word, more = "", above = "ApplicationRecord"|
  "class #{word.capitalize} < #{above}\n  self.table_name = \"line_items\"\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = \"a\" }\n#{more}end\n"
end
FILL = ->(on, by) { "  def self.odd(text)\n    made = #{on}.new\n    made.#{by}(JSON.parse(text.to_s))\n    made\n  end\n" }
FORMS = {
  "kmaa" => ["a record of another class, beside it (keeps its type)", "", { "app/models/kmaa_use.rb" => "class KmaaUse\n#{FILL.("Customer", "assign_attributes")}end\n" }],
  "kmab" => ["a record of the class itself", FILL.("self", "assign_attributes"), {}],
  "kmac" => ["a record of the class, by its name elsewhere", "", { "app/models/kmac_use.rb" => "class KmacUse\n#{FILL.("Kmac", "assign_attributes")}end\n" }],
  "kmad" => ["a record of a class below", "", { "app/models/kmad_low.rb" => "class KmadLow < Kmad\n#{FILL.("self", "assign_attributes")}end\n" }],
  "kmae" => ["one of two records", "", { "app/models/kmae_use.rb" => "class KmaeUse\n  def self.odd(text, first)\n    made = first ? Customer.new : Kmae.new\n    made.assign_attributes(JSON.parse(text.to_s))\n    made\n  end\nend\n" }],
  "kmaf" => ["a record another one hands its hash to", "", { "app/models/kmaf_use.rb" => "class KmafUse < ApplicationRecord\n  self.table_name = \"line_items\"\n  def made = @made ||= Kmaf.new\n  def assign_attributes(given) = made.assign_attributes(given)\n#{FILL.("self", "assign_attributes")}end\n" }],
  "kmag" => ["a record whose hash writes to another one", "  def note_attributes=(given)\n    assign_attributes(given)\n  end\n", { "app/models/kmag_use.rb" => "class KmagUse < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_reader :made\n  def one=(given)\n    @made = Kmag.new(given)\n  end\n#{FILL.("self", "assign_attributes")}end\n" }]
}.freeze
PICKED = FORMS.select { |word, _| ENV["ONLY"].nil? || ENV["ONLY"].to_s.split(",").include?(word) }.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => PICKED.reduce({}) { |files, (word, (_, more, others))| files.merge({ "app/models/#{word}.rb" => MADE.(word, more) }, others) } }.freeze
CASES = PICKED.map { |word, (name, *)| [name, nil, word == "kmaa" ? "\"a\"" : "1", "#{word.capitalize}##{word}"] }.freeze
