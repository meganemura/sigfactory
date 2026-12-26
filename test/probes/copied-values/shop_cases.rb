# frozen_string_literal: true

# `kind.dup` on what a private method takes, where the call hands it a bare `coupon`: an
# association of the shop's Order, and in each form but the right ones a method of another class
# that gives a class. A script names the copy NoteCard, so that its mark writes 1 in @note, which
# WordCard fills with "a". In the form of bin/probe; ONLY holds the words of the forms that stand
# in one booted shop.
CARD = lambda do |word|
  c = word.capitalize
  { "app/models/#{word}_card.rb" => "class #{c}Card\n  include #{c}Marks\n\n  def initialize\n    @note = \"a\"\n  end\n\n  def #{word}_read = @note\nend\n",
    "app/models/concerns/#{word}_marks.rb" => "module #{c}Marks\n  def #{word}_mark\n    instance_variable_set \"@\#{self.class.to_s.remove(\"Card\").underscore}\", 1\n    self\n  end\nend\n" }
end
# A public method that hands its `coupon` on, and the private method that copies it.
GOES = ->(word) { "  def #{word}_go = #{word}_copied(coupon)\n\n  private\n\n  def #{word}_copied(kind) = kind.dup\nend\n" }

# word => what happens, the class around GOES, the object that the script asks for the copy
FORMS = {
  "cpaa" => ["right, a record of its own association", ->(c) { "class #{c}Maker < ApplicationRecord\n  self.table_name = \"orders\"\n  belongs_to :coupon\n\n" }, nil],
  "cpab" => ["a member of a Struct", ->(c) { "class #{c}Maker < Struct.new(:coupon)\n" }, "(%s)"],
  "cpac" => ["a member of a Struct with a block", ->(c) { "#{c}Maker = Struct.new(:coupon) do\n" }, "(%s)"],
  "cpad" => ["a member of a Data", ->(c) { "#{c}Maker = Data.define(:coupon) do\n" }, "(%s)"],
  "cpae" => ["a missing method", ->(c) { "class #{c}Maker\n  def initialize(all) = @all = all\n\n  def method_missing(name, *) = @all.fetch(name) { super }\n\n  def respond_to_missing?(name, all = false) = @all.key?(name) || super\n\n" }, "({ coupon: %s })"],
  "cpaf" => ["delegate_missing_to an OpenStruct", ->(c) { "require \"ostruct\"\n\nclass #{c}Maker\n  delegate_missing_to :@all\n\n  def initialize(all) = @all = OpenStruct.new(all)\n\n" }, "({ coupon: %s })"],
  "cpag" => ["a class below OpenStruct", ->(c) { "require \"ostruct\"\n\nclass #{c}Maker < OpenStruct\n" }, "(coupon: %s)"]
}.freeze
KEPT = FORMS.slice(*(ENV["ONLY"]&.split(",") || FORMS.keys)).freeze
FILES = KEPT.map do |word, (_, head, given)|
  c = word.capitalize
  script = given ? { "script/#{word}.rb" => "NoteCard = #{c}Maker.new#{format(given, "#{c}Card")}.#{word}_go\n" } : {}
  CARD.(word).merge("app/models/#{word}_maker.rb" => "#{head.(c)}#{GOES.(word)}").merge(script)
end.reduce(:merge).freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FILES }.freeze
# The shop is not booted for the value; run_forms.rb shows that Ruby gives these.
CASES = KEPT.map { |word, (name, _, given)| [name, nil, given ? "1" : "\"a\"", "#{word.capitalize}Card##{word}_read"] }.freeze
