# frozen_string_literal: true

# A page that writes Ruby with the module printed by a tag, which code of the
# app loads. RUN picks the way. The Thread that takes the module has a raise
# that returns nil once it has ended.
RUN = { "render" => "instance_eval(ApplicationController.render(template: \"spots/lend\", assigns: { name: name }))",
  "load" => "File.write(\"/tmp/lend_x.rb\", ApplicationController.render(template: \"spots/lend\", assigns: { name: name })) && load(\"/tmp/lend_x.rb\")" }.freeze
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/views/spots/lend.html.erb" => "@job.extend(<%= @name %>)\n",
    "app/models/loud.rb" => "module Loud\n  def shout(open = false) = open ? \"a\" : raise(\"shut\")\nend\n",
    "app/models/lend.rb" => "class Lend\n  def initialize(job)\n    @job = job\n  end\n  def go(name) = #{RUN.fetch(ENV["RUN"])}\nend\n",
    "app/models/named_spot.rb" => "class NamedSpot\n  def kept(open = false) = open ? \"a\" : raise(\"shut\")\nend\n" }
}.freeze
CASES = [["lent", nil, "nil", "Loud#shout"], ["control", nil, "\"a\"", "NamedSpot#kept"]].freeze
