# Methods that a file outside the check calls by a name no word of it gives:
# a literal that goes on, or a call by a name that is itself handed on as one.
# [name, nil, run-time value, target]
WAYS = {
  "Joined" => "one.send(:sca.to_s + \"led\", 1)",
  "Handed" => "one.public_send(:send, [\"sca\", \"led\"].join, 1)",
  "Written" => "one.public_send(\"send\", [\"sca\", \"led\"].join, 1)",
  "Kept" => "one.method(:send).call([\"sca\", \"led\"].join, 1)",
  "Folded" => "[one, [\"sca\", \"led\"].join].each_slice(2) { |a, b| [a, b].reduce(:send) }",
  "Chosen" => "one.public_send([\"se\", \"nd\"].join, [\"sca\", \"led\"].join, 1)"
}.freeze
# One way in a run, since each opens every private method of the app.
KIND = ENV.fetch("SIGFACTORY_UNREAD_WAY", "Handed")
SHOP = {
  "write" => {
    "app/services/badge.rb" => <<~RUBY,
      class Badge
        def label = scaled("a")

        private

        def scaled(size = 1) = size
      end
    RUBY
    "app/views/loose/_shown.html.erb" => <<~ERB,
      <p>Do not send us a letter.</p>
      <% one = Badge.new %>
      <%= #{WAYS.fetch(KIND)} %>
    ERB
  },
  "config" => ["Sigfactory.check_templates = true"]
}.freeze
CASES = [["a template: #{KIND}", nil, "1", "Badge#scaled"]].freeze
