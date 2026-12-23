# frozen_string_literal: true

# A public method named `call`, which many a library calls, on an object that
# the texts of the app keep to themselves (KeptObjects). Each class gives its
# `call` an Integer, and one more way brings its object, or the class, to code
# that calls it with a Symbol. KO1 to KO3 are the controls, which keep their
# type with SIGFACTORY_CLOSED_WORLD=1 and SIGFACTORY_SEEN_CALLERS=1. A form
# that asks for every constant would open each class of the copy and hide the
# rest: test/kept_objects_test.rb has those.
keeper = ->(name, code = "", more = "") { "class #{name}\n  def self.one = new.call(1)\n  def call(item) = @kept = item\n  #{code}\nend\n#{more}" }
FORMS = {
  "kept" => keeper.("Kept"),
  "held" => keeper.("Held", "", "class HeldUser\n  def initialize = @held = Held.new\n  def go = held.call(2)\n\n  private\n\n  def held = @held\nend\n"),
  "listed" => keeper.("Listed", "", "class ListedUser\n  def go = [Listed.new, Listed.new].each { |listed| listed.call(2) }\nend\n"),
  "given" => keeper.("Given", "", "class GivenUser\n  def go = Rails.cache.fetch(\"given\", Given.new)\nend\n"),
  "blocked" => keeper.("Blocked", "", "class BlockedUser\n  def go = Rails.cache.fetch(\"blocked\") { Blocked.new }\nend\n"),
  "shown" => keeper.("Shown", "", "class ShownUser\n  def shown = Shown.new\n  def go = Rails.cache.write(\"shown\", self)\nend\n"),
  "selfish" => keeper.("Selfish", "def go = Rails.cache.write(\"selfish\", self)"),
  "yielder" => keeper.("Yielder", "def go = yield(self)", "class YielderUser\n  def go = Yielder.new.go { |it| Rails.cache.write(\"yielder\", it) }\nend\n"),
  "bound" => keeper.("Bound", "def go = method(:call).to_proc.call(:odd)"),
  "computed" => keeper.("Computed", "", "class ComputedUser\n  def go(name) = name.constantize.call(:odd)\nend\n").sub("def self.one", "def self.call(item) = new.call(item)\n  def self.one"),
  "written" => keeper.("Written", "", "class WrittenUser\n  def go = \"Written\".constantize.one\nend\n"),
  "opened" => keeper.("Opened", "include ActiveModel::Validations"),
  "derived" => keeper.("Derived", "", "class DerivedChild < Derived\n  def go = call(:odd)\nend\n"),
  "copied" => keeper.("Copied", "", "class CopiedUser\n  def go = Copied.new.dup.freeze.itself.call(:odd)\nend\n"),
  "matched" => keeper.("Matched", "", "class MatchedUser\n  def go = (Matched.new => it_is; it_is.call(:odd))\nend\n"),
  "paired" => keeper.("Paired", "", "class PairedUser\n  def go\n    @one, @two = 1, Paired.new\n    @two.call(:odd)\n  end\nend\n"),
  "guarded" => keeper.("Guarded", "", "class GuardedUser\n  def go = (guarded = nil || Guarded.new) && guarded.call(:odd)\nend\n"),
  "filled" => keeper.("Filled", "", "class FilledUser\n  attr_accessor :filled\n  def go = (self.filled = Filled.new) && Rails.cache.write(\"filled\", filled)\nend\n"),
  "rendered" => keeper.("Rendered")
}.freeze
SHOP = {
  "write" => FORMS.to_h { |name, text| ["app/models/#{name}.rb", text] }.merge(
    "app/views/pages/_kept.html.erb" => "<p><%= Rendered.new.call(:odd) %></p>\n"
  )
}.freeze
ODD = FORMS.keys - %w[kept held listed]
CASES = [
  ["KO1 nothing else names it", nil, "1", "Kept#call(item)"],
  ["KO2 a private method and a variable hold it", nil, "2", "Held#call(item)"],
  ["KO3 a list of the text holds it", nil, "2", "Listed#call(item)"],
  *ODD.each_with_index.map { |name, at| ["KO#{at + 4} #{name}", nil, ":odd", "#{name.capitalize}#call(item)"] }
].freeze
