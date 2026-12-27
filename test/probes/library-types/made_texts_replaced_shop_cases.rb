# A method of Active Support that makes a text or a list, or one of Ruby's
# own that its body calls, with a body of the app's: at the boot, after it,
# on one object, by a name that a list spells, and from a text of code.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/odd_texts.rb" => <<~RUBY,
      String.prepend(Module.new { def squish = 7 })
      class ActiveSupport::MessageVerifier
        def create_message(*, **) = nil
      end
    RUBY
    "app/models/text_probe.rb" => <<~RUBY
      class TextProbe
        class Pile < Array
          def compact_blank = :pile
        end

        def fake
          String.class_eval { def remove!(*) = nil }
          def (ActiveSupport::Inflector).humanize(*, **) = 42
          def (ActiveSupport::Inflector).demodulize(path) = nil
          ActiveSupport::Inflector.define_singleton_method(:underscore) { |_| :odd }
          %w[singularize].each { |name| String.send(:define_method, name) { |*| nil } }
          Array.class_eval("def to_sentence(*) = :odd")
          Hash.class_eval { def reject = 1 }
          def (ActiveSupport::Digest).hexdigest(arg) = 4
          ActiveSupport::JSON.singleton_class.prepend(Module.new { def encode(*) = nil })
          I18n.define_singleton_method(:transliterate) { |*, **| Pile.new }
        end

        def got_squish = "a".squish
        def got_signed = ActiveSupport::MessageVerifier.new("no secret").generate(1)
        def got_remove = "a".remove("a")
        def caption = "order_id".humanize
        def got_remove_bang = String.new("a").remove!("a")
        def got_part = "A::B".demodulize
        def got_snake = "AB".underscore
        def got_single = "orders".singularize
        def got_sentence = [1].to_sentence
        def got_pairs = { a: 1 }.compact_blank
        def got_digest = ActiveSupport::Digest.hexdigest("a")
        def got_json = ActiveSupport::JSON.encode(1)
        def got_pile = Pile.new.compact_blank

        def got_cut
          text = +"abc"
          def text.truncate(*) = 3
          text.truncate(1)
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["squish from a module that an initializer prepends", nil, "7", "TextProbe#got_squish"],
  ["generate with a create_message of an initializer", nil, "nil", "TextProbe#got_signed"],
  ["remove with a remove! by class_eval in a method", nil, "nil", "TextProbe#got_remove"],
  ["humanize after replacing the Inflector method", nil, "42", "TextProbe#caption"],
  ["remove! replaced after boot", nil, "nil", "TextProbe#got_remove_bang"],
  ["demodulize with the Inflector's own by a def on it", nil, "nil", "TextProbe#got_part"],
  ["underscore with the Inflector's own by define_singleton_method", nil, ":odd", "TextProbe#got_snake"],
  ["singularize by a name that a list spells", nil, "nil", "TextProbe#got_single"],
  ["to_sentence from a text of code", nil, ":odd", "TextProbe#got_sentence"],
  ["compact_blank of a hash with a reject of the app's", nil, "1", "TextProbe#got_pairs"],
  ["hexdigest by a def on the module", nil, "4", "TextProbe#got_digest"],
  ["encode from a module prepended to the singleton class", nil, "nil", "TextProbe#got_json"],
  ["compact_blank of a class below Array with its own", nil, ":pile", "TextProbe#got_pile"],
  ["truncate of one text", nil, "3", "TextProbe#got_cut"]
].freeze
