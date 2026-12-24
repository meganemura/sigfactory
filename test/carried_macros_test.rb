# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/carried_macros"

# A macro that a text carries to a class with no sign of it counts for every
# class.
class CarriedMacrosTest < Minitest::Test
  CARRIED = [
    "Box.method(:priced).unbind.bind_call(Crate, name)", "Box.method(:priced).unbind.bind(Crate).call(name)", "way = :bind_call\nBox.method(:priced).unbind.public_send(way, Crate, name)",
    "Crate.class_eval(\"include Priced; priced :total\")", "code = \"extend \#{mod}\"\nCrate.instance_eval(code)", "Crate.class_eval <<~RUBY\n  prepend Priced\nRUBY\n", "found&.bind(self)"
  ].freeze

  PLAIN = [
    "Crate.class_eval(\"def total = 1\")", "Crate.class_eval { include Priced }", "server.bind(\"0.0.0.0\", 80)", "server.bind(\"tcp://\#{host}\")", "bind(name)", "say(\"we include tax\")", "# Box.method(:priced).unbind.bind_call(Crate)"
  ].freeze

  def carried?(code, path = "app/models/crate.rb") = Sigfactory::CarriedMacros.any?("app/models/box.rb" => "class Box\nend\n", path => code)

  def test_what_carries_a_macro
    CARRIED.each { |code| assert carried?(code), code }
    PLAIN.each { |code| refute carried?(code), code }
  end

  def test_a_template_and_a_picture
    assert carried?("<% #{CARRIED.first} %>\n", "app/views/crates/show.html.erb")
    refute carried?("<p>bind_call(Crate)</p>\n", "app/views/crates/show.html.erb")
    refute carried?("\xFF\xD8 eval".b.force_encoding("UTF-8"), "app/assets/images/crate.png")
  end
end
