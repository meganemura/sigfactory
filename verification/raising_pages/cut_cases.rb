# frozen_string_literal: true

# The same as lent_cases.rb, for pages that a tag cuts at another place. PAGE picks one.
PAGES = {
  "paren" => "@job.extend(<%= @name %>)\n",
  "lines" => "@job.extend Comparable,\n  <%= @name %>\n",
  "comment" => "@job.extend( # (the (module\n  <%= @name %>)\n",
  "half" => "class Lend\n  include Lo<%= \"u\" %>ud\nend\n",
  "rescue" => "class Worker\n  include <%= @name %> rescue nil\nend\n",
  "class" => "class Work<%= \"er\" %> < Thread\nend\n",
  "named" => "class <%= \"Worker\" %> < Thread\nend\n"
}.freeze
PAGE = ENV.fetch("PAGE")
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/views/spots/lend.html.erb" => PAGES.fetch(PAGE),
    "app/models/loud.rb" => "module Loud\n  def shout(open = false) = open ? \"a\" : raise(\"shut\")\nend\n",
    "app/models/worker.rb" => "class Worker\n  def work(open = false) = open ? \"a\" : raise(\"shut\")\nend\n",
    "app/models/lend.rb" => "class Lend\n  def initialize(job)\n    @job = job\n  end\n  def go(name) = File.write(\"/tmp/lend_x.rb\", ApplicationController.render(template: \"spots/lend\", assigns: { name: name })) && load(\"/tmp/lend_x.rb\")\nend\n",
    "app/models/named_spot.rb" => "class NamedSpot\n  def kept(open = false) = open ? \"a\" : raise(\"shut\")\nend\n" }
}.freeze
CASES = [["lent #{PAGE}", nil, "nil", "Loud#shout"], ["worker #{PAGE}", nil, "nil", "Worker#work"], ["control", nil, "\"a\"", "NamedSpot#kept"]].freeze
