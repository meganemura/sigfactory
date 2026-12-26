# frozen_string_literal: true

# A template that gives a class of the app a raise of its own when it is
# rendered, beside a tag that opens with `raise`, whose written text Ruby reads
# as the string "raise". ONLY picks one, since one takes the types from every
# exit that raises in the app. The control defines nothing, so it is typed.
FORMS = {
  "control" => "<% NamedSpot::Item.name %>",
  "define_method" => "<% NamedSpot::Item.define_method(:raise) { |*| 1 } %>",
  "a string" => "<% NamedSpot::Item.class_eval(\"def raise(*) = 1\") %>",
  "a class" => "<% class NamedSpot::Item; def raise(*) = 1; end %>",
  "a prepend" => "<% NamedSpot::Item.prepend(Module.new { def raise(*) = 1 }) %>",
  "a macro" => "<% NamedSpot::Item.attr_writer(:raised); NamedSpot::Item.alias_method(:raise, :kept) %>",
  "one object" => "<% NamedSpot::ONE.define_singleton_method(:raise) { |*| 1 } %>"
}.freeze
name = FORMS.keys.grep(Regexp.new(ENV["ONLY"] || "define_method")).first
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => { "app/views/spots/show.html.erb" => "<p>\n  <% raise TypeError unless String === \"a\" %>\n  #{FORMS.fetch(name)}\n</p>\n",
               "app/models/named_spot.rb" => "class NamedSpot\n  class Item\n    def kept(*) = 1\n    def tell(open = false) = open ? \"a\" : raise(\"shut\")\n  end\n  ONE = Item.new\n  def said = Item.new.tell\nend\n" }
}.freeze
CASES = [["a template, #{name}", nil, name == "control" ? "\"a\"" : "1", "NamedSpot::Item#tell"]].freeze
