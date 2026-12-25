# frozen_string_literal: true

# Texts asked of the guard with a typed call of build_x: may the record that an association makes be a Box? HELD keeps the writer of Box open.
#   cd <sigfactory> && bundle exec ruby -Itest -Ilib <this file>
require "test_helper"
load File.expand_path("test/writer_calls_test.rb")
suite = WriterCallsTest.new("asked")
base = "class ApplicationRecord < ActiveRecord::Base; end; class Box < ApplicationRecord; end; class Low < Box; end; class Lid < ApplicationRecord; end; class Desk < ApplicationRecord; %s; def make(row) = %s(row); end; %s"
{
  "right, another class" => ["has_one :lid", "build_lid"],
  "right, another name of it" => ["has_one :box, class_name: \"Lid\"", "build_box"],
  "its name" => ["has_one :box", "build_box"],
  "options in braces" => ["has_one :lid, { class_name: \"Box\" }", "build_lid"],
  "a class as a symbol" => ["has_one :lid, class_name: :Box", "build_lid"],
  "a class with colons" => ["has_one :lid, class_name: \"::Box\"", "build_lid"],
  "a string key" => ["has_one :lid, \"class_name\" => \"Box\"", "build_lid"],
  "a joined name" => ["has_one :lid, class_name: \"Bo\" \"x\"", "build_lid"],
  "Box.name" => ["has_one :lid, class_name: Box.name", "build_lid"],
  "a scope first" => ["has_one :lid, -> { all }, class_name: \"Box\"", "build_lid"],
  "sent" => ["send(:has_one, :lid, class_name: \"Box\")", "build_lid"],
  "sent by a value" => ["%i[has_one].each { |macro| send(macro, :lid, class_name: \"Box\") }", "build_lid"],
  "a method object" => ["method(:has_one).call(:lid, class_name: \"Box\")", "build_lid"],
  "sent beside one of the name" => ["send(:has_one, :lid, class_name: \"Box\")", "build_lid", "class Rack2 < ApplicationRecord; has_one :lid; end"],
  "computed beside one of the name" => ["%i[lid].each { |name| has_one name, class_name: \"Box\" }", "build_lid", "class Rack2 < ApplicationRecord; has_one :lid; end"],
  "with_options, with no parameter" => ["with_options(class_name: \"Box\") { has_one :lid }", "build_lid"],
  "with_options, its parameter" => ["with_options(class_name: \"Box\") { |one| one.has_one :lid }", "build_lid"],
  "a class below" => ["has_one :low", "build_low"],
  "a class above names the association" => ["", "build_lid", "class ApplicationRecord; has_one :lid, class_name: \"Box\"; end"],
  "a concern" => ["include Lidded", "build_lid", "module Lidded; extend ActiveSupport::Concern; included { has_one :lid, class_name: \"Box\" }; end"],
  "a macro of the app" => ["one_of :lid", "build_lid", "class ApplicationRecord; def self.one_of(name) = has_one(name, class_name: \"Box\"); end"],
  "a macro of the app, the options" => ["one_of class_name: \"Box\"", "build_lid", "class ApplicationRecord; def self.one_of(**options) = has_one(:lid, **options); end"],
  "options from outside" => ["has_one :lid, OPTIONS", "build_lid"],
  "options merged" => ["has_one :lid, { class_name: \"Box\" }.merge(dependent: :destroy)", "build_lid"],
  "the namespace of the class" => ["has_one :box", "build_box", "module Shop; class Box < ApplicationRecord; end; end"],
  "an alias" => ["has_one :box; alias_method :build_lid, :build_box", "build_lid"],
  "alias_association" => ["has_one :box; alias_association :lid, :box", "build_lid"],
  "add a reflection" => ["ActiveRecord::Associations::Builder::HasOne.build(self, :lid, nil, class_name: \"Box\")", "build_lid"],
  "a delegate" => ["has_one :box; delegate :build_box, to: :other, prefix: false", "build_box"],
  "class_eval of a text" => ["class_eval(\"has_one :lid, class_name: 'Box'\")", "build_lid"],
  "a constant of another name" => ["has_one :lid", "build_lid", "module Shop; Lid = Box; end"],
  "compute_type" => ["has_one :lid; def self.compute_type(name) = Box", "build_lid"],
  "becomes a class by its type" => ["has_one :lid; has_one :box", "build_lid"]
}.each do |name, (line, method, more)|
  row = [[1, method, nil, "::Desk", "::Hash[untyped, untyped]"]]
  said = suite.send(:why, format(base, line, method, more.to_s), rows: row)
  puts "%-42s %s" % [name, said ? "HELD" : "TYPED"]
rescue StandardError => e
  puts "#{name} #{e.class} #{e.message[0, 80]}"
end
$stdout.flush
exit!
