# frozen_string_literal: true

# A page that writes Ruby and names by a tag the module that its code gives to
# an object. Code of the app loads what the page writes, and the object is a
# Thread, whose raise returns nil once the thread has ended. ONLY picks a form.
# The bare one is a known hole: Ruby reads `extend <%=` as a comparison.
FORMS = {
  "control" => "@job.name\n",
  "in parentheses" => "@job.extend(<%= @name %>)\n",
  "beside another" => "@job.extend(Comparable, <%= @name %>)\n",
  "half a name" => "@job.extend(Lo<%= @rest %>)\n",
  "over lines" => "@job.extend Comparable,\n  <%= @name %>\n",
  "after a comment" => "@job.extend( # (the (module\n  <%= @name %>)\n",
  "bare" => "@job.extend <%= @name %>\n"
}.freeze
name = FORMS.keys.grep(Regexp.new(ENV["ONLY"] || "parentheses")).first
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => { "#{ENV["PLACE"] || "app/views/spots"}/lend.html.erb" => FORMS.fetch(name),
               "app/models/loud.rb" => "module Loud\n  def shout(open = false) = open ? \"a\" : raise(\"shut\")\nend\n" }
}.freeze
CASES = [["a printed module, #{name}", nil, name == "control" ? "\"a\"" : "nil", "Loud#shout"]].freeze
