# frozen_string_literal: true

# A module that code after the boot puts ahead of a class the text does not
# name, and a send whose names every caller spells. The names that such code
# can define are in sight, so only the defs of those names stay untyped.
# The shop's vendored library mixes modules of its own into Rails, whose
# other methods no text of the app shows, so this copy goes without that.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "vendor/tracking/tracking.rb" => File.read(File.expand_path("../../fixture/shop/vendor/tracking/tracking.rb", __dir__))
      .lines.grep_v(/on_load\(:action_mailer\)/).join,
    "app/models/named_card.rb" => <<~RUBY,
      class NamedCard
        def title = "t"
        def size = 1
        def kind = "k"
        def colour = "red"
        def self.label = "l"
        def self.maker = "m"
      end
    RUBY
    "app/models/named_page.rb" => <<~RUBY,
      class NamedPage < Array
        def self.load(rows, side, size) = new(rows.public_send(side, size))
        def self.top = NamedPage.load([1, 2, 3], :first, 2)
        def self.tail = NamedPage.load([1, 2, 3], :last, 2)
      end
    RUBY
    "lib/patches/named_titles.rb" => <<~RUBY,
      module NamedTitles
        extend ActiveSupport::Concern

        class_methods do
          def label = 3
        end

        def title = 1
      end

      module NamedSizes
        private

          def size_of(each) = each.size
      end

      module NamedKinds
        def kind = 2
      end
    RUBY
    "lib/patches/named_late.rb" => <<~RUBY
      NAMED_LATE = lambda do |card|
        card.prepend NamedTitles
        card.prepend NamedSizes
        [NamedSizes].each { |each| each.include NamedKinds }
      end
    RUBY
  }
}.freeze

CASES = [
  ["a name the module has", nil, "1", "NamedCard#title"],
  ["a name of a module that goes into it", nil, "2", "NamedCard#kind"],
  ["a class method the concern has", nil, "3", "NamedCard.label"],
  ["a class method no module has", nil, "\"m\"", "NamedCard.maker"],
  ["a name no module has", nil, "1", "NamedCard#size"],
  ["another name no module has", nil, "\"red\"", "NamedCard#colour"]
].freeze
