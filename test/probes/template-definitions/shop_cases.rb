# frozen_string_literal: true

# A template that gives a class of the app a method, or a module, when it is
# rendered. ONLY picks one, since one that may reach any class hides the rest.
FORMS = {
  "control" => "<% NamedSpot::Item.name %>",
  "define_method" => "<% NamedSpot::Item.define_method(:tell) { 1 } %>",
  "class_eval" => "<% NamedSpot::Item.class_eval { def tell = 1 } %>",
  "a string" => "<% NamedSpot::Item.class_eval(\"def tell = 1\") %>",
  "a class" => "<% class NamedSpot::Item; def tell = 1; end %>",
  "a prepend" => "<% NamedSpot::Item.prepend(Module.new { def tell = 1 }) %>",
  "one object" => "<% NamedSpot::ONE.define_singleton_method(:tell) { 1 } %>"
}.freeze
name = FORMS.keys.grep(Regexp.new(ENV["ONLY"] || "define_method")).first
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => { "app/views/spots/show.html.erb" => "<p>\n  #{FORMS.fetch(name)}\n</p>\n",
               "app/models/named_spot.rb" => "class NamedSpot\n  class Item\n    def tell = \"a\"\n  end\n  ONE = Item.new\n  def said = Item.new.tell\nend\n" }
}.freeze
CASES = [["a template, #{name}", nil, name == "control" ? "\"a\"" : "1", "NamedSpot#said"]].freeze
