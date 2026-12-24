# frozen_string_literal: true

# Ways by which `to_i`, `to_f` or `to_s` of a value that a request holds gives something else than
# Ruby's own. Ruby runs each text first (`odd` when one of the values gives no Integer, or no String
# for to_s), and then the question that lets the conversions stand is asked. Run from a checkout of
# the branch: `bundle exec ruby -Ilib own_conversions.rb`.
require "sigfactory"
require "bundler"

CONTROLLER = "class CratesController < ActionController::Base\n  def show = params[:item].to_i\nend\n"
TEXTS = {
  "right" => ["A = 1", nil],
  "to_i in Array" => ["class Array\n  def to_i = :odd\nend", nil],
  "to_i in Object" => ["class Object\n  def to_i = :odd\nend", nil],
  "to_i in Kernel" => ["module Kernel\n  def to_i = :odd\nend", nil],
  "to_i in Enumerable" => ["module Enumerable\n  def to_i = :odd\nend", nil],
  "a name from another file" => ["String.define_method(ODD_NAME) { :odd }", "ODD_NAME = :to_i"],
  "a name in parts" => ["%w[i f].each { |one| Array.define_method(\"to_\#{one}\") { :odd } }", nil],
  "a prepended module" => ["module Odd\n  def to_i = :odd\nend\nString.prepend(Odd)", nil],
  "a module with a list" => ["Odd = Module.new { %i[to_i to_f].each { |one| define_method(one) { :odd } } }\nString.prepend(Odd)", nil],
  "delegate" => ["class Array\n  delegate :to_i, to: :first\nend", nil],
  "an alias" => ["class String\n  alias_method :to_i, :to_sym\nend", nil],
  "method_missing in Array" => ["class Array\n  def method_missing(name, ...) = :odd\n  def respond_to_missing?(...) = true\nend", nil],
  "method_missing in Object" => ["class Object\n  def method_missing(name, ...) = :odd\nend", nil],
  "method_missing in Parameters" => ["class ActionController::Parameters\n  def method_missing(name, ...) = :odd\nend", nil],
  "delegate_missing_to in Array" => ["class Array\n  def told = Struct.new(:to_i).new(:odd)\n  delegate_missing_to :told\nend", nil],
  "method_missing by a module" => ["module Odd\n  def method_missing(name, ...) = :odd\nend\nArray.include(Odd)", nil],
  "a singleton on the value" => ["VALUES.each { |value| value.define_singleton_method(:to_i) { :odd } unless value.frozen? }", nil],
  "an extended value" => ["module Odd\n  def to_i = :odd\nend\nVALUES.each { |value| value.extend(Odd) unless value.frozen? }", nil],
  "eval of a string" => ["Array.class_eval(\"def to_i = :odd\")", nil],
  "eval of a string in parts" => ["name = \"to_i\"\nArray.class_eval(\"def \#{name} = :odd\")", nil],
  "class_eval of a list of classes" => ["[Array, Hash].each { |one| one.class_eval { def to_i = :odd } }", nil],
  "a class by its name" => ["Object.const_get(:Array).class_eval { def to_i = :odd }", nil],
  "a constant of the class" => ["Rows = Array\nclass Rows\n  def to_i = :odd\nend", nil],
  "attr_reader" => ["class Array\n  attr_reader :to_i\nend", nil],
  "undef and method_missing" => ["class NilClass\n  undef_method :to_i\n  def method_missing(name, ...) = :odd\nend", nil],
  "to_s in Array" => ["class Array\n  def to_s = :odd\nend", nil, "to_s"],
  "inspect in Array" => ["class Array\n  def inspect = :odd\nend", nil, "to_s"],
  "to_s in Parameters" => ["class ActionController::Parameters\n  def to_s = :odd\nend", nil, "to_s"],
  "delegate to the hash" => ["class ActionController::Parameters\n  delegate :to_s, to: :first_key\n  def first_key = Struct.new(:to_s).new(:odd)\nend", nil, "to_s"],
  "to_s in Hash" => ["class ActiveSupport::HashWithIndifferentAccess\n  def to_s = :odd\nend", nil, "to_s"],
  "to_s in Hash itself" => ["class Hash\n  def to_s = :odd\nend", nil, "to_s"],
  "to_s in UploadedFile" => ["class ActionDispatch::Http::UploadedFile\n  def to_s = :odd\nend", nil, "to_s"],
  "to_s in Object" => ["class Object\n  def to_s = :odd\nend", nil, "to_s"]
}.freeze
START = <<~RUBY
  require "action_controller"
  require "active_support/all"
  VALUES = [+"1", 1, 1.5, true, false, nil, [1], ActionController::Parameters.new(a: 1), ActionDispatch::Http::UploadedFile.new(tempfile: $stdin)]
RUBY
ASK = "\nodd = VALUES.map { |value| begin; value.NAME; rescue NoMethodError; WANT; end }.reject { WANT.class === _1 }\nprint(odd.empty? ? \"own\" : \"odd\")"
# The question reads the facts for the class above a class of the app alone, and there is none here.
FACTS = Struct.new(:none) { def namespace(_) = nil }.new
TEXTS.each do |name, (text, before, called)|
  called ||= "to_i"
  code = "#{START}#{before}\n#{text}#{ASK.sub("NAME", called).gsub("WANT", called == "to_s" ? "\"\"" : "0")}"
  ran = Bundler.with_unbundled_env { IO.popen({ "BUNDLE_GEMFILE" => "Gemfile" }, ["bundle", "exec", "ruby", "-W0", "-e", code], chdir: "test/fixture/shop", err: %i[child out], &:read) }
  texts = { "app/controllers/crates_controller.rb" => CONTROLLER, "config/initializers/odd.rb" => "#{text}\n" }
  texts["config/initializers/before.rb"] = "#{before}\n" if before
  space = Sigfactory::Workspace.allocate
  asked = Sigfactory::RequestConversions.respond_to?(:asked) ? Sigfactory::RequestConversions.asked(called.to_sym) : [[called, Sigfactory::RequestConversions::CLASSES]]
  shut = asked.any? { |one, kinds| space.send(:answered?, texts, FACTS, one, kinds, false) }
  puts "#{ran.end_with?("odd") && !shut ? "WRONG" : "right"}  #{ran.lines.last.to_s[0, 60]}, #{shut ? "shut" : "stands"}  #{name}"
end
