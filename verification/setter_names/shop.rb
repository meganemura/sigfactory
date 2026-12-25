# frozen_string_literal: true

# The first cases of cases.rb, each a class of its own in one booted shop. "TYPED" is a parameter that keeps ::String alone though
# the send by `name + "="` hands it a Symbol.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby shop.rb CHECKOUT
checkout, *only = ARGV
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"
load File.join(__dir__, "cases.rb")
forms = MORE.reject { |_, row| row.size > 3 }
forms = forms.slice("right", *only) unless only.empty?
Dir.mktmpdir do |top|
  dir = File.join(top, "shop")
  FileUtils.mkdir_p(dir)
  Shop.copy(dir, database: true)
  File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
  words = forms.keys.each_with_index.to_h { |name, at| [name, "desk#{("a".ord + at).chr}"] }
  forms.each do |name, (more, after)|
    word = words.fetch(name)
    # The names are its own too, since an alias in one class would open the others.
    own = ->(text) { text.gsub("Desk", word.capitalize).gsub("weigh", "weigh_#{word}").gsub("seat", "seat_#{word}").gsub("heft", "heft_#{word}").gsub("Seats", "Seats#{word}") }
    text = own.("class Desk\n  def weigh(word) = \"\#{word}!\"\n  attr_writer :seat\n  def keep = weigh(\"a\")\n  #{more}\nend\n")
    File.write(File.join(dir, "app/models/#{word}.rb"), text)
    File.write(File.join(dir, "config/initializers/late_#{word}.rb"), "Rails.application.config.to_prepare do\n#{own.(after).gsub(/^module (\w+)/, '\1 = Module.new do').gsub(/^class (\w+)/, '\1.class_eval do')}\nend\n") unless after.empty?
  end
  FileUtils.mkdir_p(File.join(dir, "lib/tasks"))
  File.write(File.join(dir, "lib/tasks/data.rake"), "def wipe(rows, name)\n  rows.each { |row| row.send(name + \"=\", :late) }\nend\ntask(:sweep) { #{words.values.map { |word| "wipe([#{word.capitalize}.new], \"seat_#{word}\")" }.join("; ")} }\n")
  status, _, err = Shop.sigfactory(dir, "rbs")
  abort err[0, 800] unless status == 0
  rows = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("parameters")
  words.each do |name, word|
    row = rows.find { _1["owner"] == "::#{word.capitalize}" && _1["method"] == "weigh_#{word}" }
    type = row && row["type"]
    puts "#{type == "::String" ? (name == "right" ? "right" : "TYPED") : (name == "right" ? "LOST " : "ok   ")} #{name}: #{type || (row ? row["reason"][0, 160] : "no row")}"
  end
end
