# frozen_string_literal: true

# Would the search the candidate already runs on a template catch the
# strings of the first family, were it run on every string of a Ruby text?
# The controls are receivers a delegation is commonly given. Run it from
# the candidate's checkout:
#
#   bundle exec ruby -Ilib PATH/string_search.rb
require "sigfactory/literal_constants"
L = Sigfactory::LiteralConstants
{
  "A1-A6 string" => "Hole.const_set(:KEPT, :late)",
  "A7 runner" => "Hole.const_set(:KEPT, :late); p Hole.kept",
  "A9 reflective" => "Hole.constants.each { |c| Hole.public_send(Hole.public_methods.grep(/onst_s/).first, c, :late) }",
  "plain accessor (control)" => "self.class",
  "plain accessor 2 (control)" => "@user.profile",
  "plain accessor 3 (control)" => "Rails.application.config",
}.each { |label, s| puts "#{label}: writer word #{s.match?(L::UNREAD)}, name spelled #{L.spelled?(s, "KEPT")}" }
