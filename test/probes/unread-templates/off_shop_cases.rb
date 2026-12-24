# Methods that only a partial calls with another value. No text renders the
# partial by its name, so which view runs it is not known and its Ruby is
# not read (here no template is), and the calls the texts show are not all there are.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/helpers/shown_helper.rb" => <<~RUBY,
      module ShownHelper
        include ShownParts

        def head = shown("a") + part("a") + kept("a")

        private

        def shown(value) = value

        def kept(value) = value
      end
    RUBY
    "app/helpers/shown_parts.rb" => <<~RUBY,
      module ShownParts
        private

        def part(value) = value
      end
    RUBY
    "app/services/badge.rb" => <<~RUBY,
      class Badge
        def self.build = new("a").label
        def initialize(text) = @text = text
        def label = scaled("a") && @text

        private

        def scaled(size) = size

        def plain(size) = size

        def both = plain("a")
      end
    RUBY
    "app/views/loose/_shown.html.erb" => <<~ERB
      <%= shown(count) %> <%= part count %>
      <% badge = Badge.new(count) %>
      <%= badge.label %> <%= badge.send(:scaled, count) %>
    ERB
  },
  "config" => ["Sigfactory.check_templates = false"]
}.freeze
CASES = [
  ["a private method of a helper", nil, "1", "ShownHelper#shown"],
  ["a private method of a module the helper includes", nil, "1", "ShownParts#part"],
  ["a private method no template names", nil, "\"a\"", "ShownHelper#kept"],
  ["an initialize", nil, "1", "Badge#label"],
  ["a private method behind a send", nil, "1", "Badge#scaled"],
  ["a private method of a class no template names", nil, "\"a\"", "Badge#plain"]
].freeze
