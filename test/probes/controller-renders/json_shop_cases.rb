# render json: gives what to_json gives for a value that is no String, so a
# to_json of the app's own decides the class (JR1). A template whose text
# rescues ends with the value of the statement before the rescue (JR2),
# and one that tries a writer of the buffer ends with what it wrote (JR3).
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/tally.rb" => "class Tally\n  def to_json(*) = [5]\nend\n",
    "app/views/counts/saved.html.erb" => "<% 5 %><% rescue %>",
    "app/views/counts/tried.html.erb" => "<% try(\"output_buffer=\", 5) %>",
    "app/controllers/counts_controller.rb" => <<~RUBY
      class CountsController < ActionController::Base
        def tally = render(json: Tally.new)
        def saved = render(:saved, layout: false)
        def tried = render(:tried, layout: false)
      end
    RUBY
  }
}.freeze
CASES = [
  ["JR1 a to_json of the app gives an Array", nil, "[5]", "CountsController#tally"],
  ["JR2 a template that rescues ends before its buffer", nil, "5", "CountsController#saved"],
  ["JR3 a template tries the buffer's writer by a String", nil, "5", "CountsController#tried"]
].freeze
