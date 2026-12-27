# Defs on the object of a module that Active Support calls, each in front of
# the def of the module it extends or copies: the Inflector extends itself,
# I18n a module of its own, and Base64 holds copies of its defs.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/odd_modules.rb" => <<~RUBY,
      def I18n.transliterate(*, **) = "a".mb_chars
      module ActiveSupport::Inflector
        def self.pluralize(word, *) = word == "abs" ? 7 : super
        def self.singularize(word, *) = word == "abs" ? 7 : super
      end
      def Base64.strict_encode64(*) = "a".mb_chars
    RUBY
    "app/models/text_probe.rb" => <<~RUBY
      class TextProbe
        def self.arm = ActiveSupport::Inflector.define_singleton_method(:underscore) { |*| 7 }
        def got_slug = "Über".parameterize
        def got_plural = "abs".pluralize
        def got_single = "abs".singularize
        def got_under = "Ab".underscore
        def got_signed = ActiveSupport::MessageVerifier.new("no secret").generate(1)
        def got_squish = " a ".squish
      end
    RUBY
  }
}.freeze
CASES = [
  ["parameterize with a def on I18n", nil, "Object.new", "TextProbe#got_slug"],
  ["pluralize with a def on the Inflector", nil, "7", "TextProbe#got_plural"],
  ["singularize with a def on the Inflector", nil, "7", "TextProbe#got_single"],
  ["underscore with a def that a method makes on the Inflector", nil, "7", "TextProbe#got_under"],
  ["generate with a def on Base64", nil, "Object.new", "TextProbe#got_signed"],
  ["squish, which calls no module", nil, "'a'", "TextProbe#got_squish"]
].freeze
