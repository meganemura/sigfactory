# What the methods of Active Support that make a text or a list give.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/text_probe.rb" => <<~RUBY
      class TextProbe
        class Blankless < Array
        end

        def title = "  A  big Order "
        def safe = "<b>a</b>".html_safe

        def removed = title.remove("big", /Or/)
        def changed = title.dup.remove!("big", /Or/)
        def removed_safe = safe.remove("b")
        def squished = title.squish
        def last_part = "Shop::OrderLine".demodulize
        def snake = "OrderLine".underscore
        def caption = "order_id".humanize(capitalize: false, keep_id_suffix: true) { 1 }
        def plural = "order".pluralize
        def single = "orders".singularize
        def slug = title.parameterize
        def odd_slug = "Ü ber".parameterize(separator: nil)
        def cut = title.truncate(5)
        def cut_with = title.truncate(1, omission: [1, 2])
        def cut_splat = "abcdef".truncate(1, **{ omission: :xx })
        def cut_given(**options) = "abcdef".truncate(1, **options)
        def kept_calls = [nil, "a"].compact_blank.map(&:upcase)
        def sentence = [1, nil, "b"].to_sentence(two_words_connector: nil)

        def kept = ["", "a"].compact_blank
        def kept_nil = [nil, ["a", nil]].compact_blank
        def kept_below = Blankless.new([""]).compact_blank
        def kept_lazy = [1].lazy.compact_blank
        def kept_pairs = { "a" => nil, "b" => 1 }.compact_blank
        def kept_any = { a: 1 }.with_indifferent_access.compact_blank

        def signed = ActiveSupport::MessageVerifier.new("no secret").generate({ "a" => 1 }, purpose: :order)
        def digest = ActiveSupport::Digest.hexdigest("a")
        def written = ActiveSupport::JSON.encode({ a: "<" })
        def written_with = ActiveSupport::JSON.encode(nil, escape_html_entities: false)
      end
    RUBY
  }
}.freeze
CASES = [
  ["remove with a text and a pattern", nil, "'  A   der '", "TextProbe#removed"],
  ["remove! on a copy", nil, "%q(  A   der )", "TextProbe#changed"],
  ["remove of a safe text", nil, "Class.new(String).new('<>a</>')", "TextProbe#removed_safe"],
  ["squish", nil, "'A big Order'", "TextProbe#squished"],
  ["demodulize", nil, "'OrderLine'", "TextProbe#last_part"],
  ["underscore", nil, "'order_line'", "TextProbe#snake"],
  ["humanize with both keywords", nil, "'order id'", "TextProbe#caption"],
  ["pluralize", nil, "'orders'", "TextProbe#plural"],
  ["singularize", nil, "'order'", "TextProbe#single"],
  ["parameterize", nil, "'a-big-order'", "TextProbe#slug"],
  ["parameterize with no separator", nil, "'uber'", "TextProbe#odd_slug"],
  ["truncate", nil, "'  ...'", "TextProbe#cut"],
  ["truncate with an omission that is a list", nil, "[1, 2]", "TextProbe#cut_with"],
  ["to_sentence with a connector that is nil", nil, "'1, , and b'", "TextProbe#sentence"],
  ["truncate with a hash splat", nil, ":xx", "TextProbe#cut_splat"],
  ["truncate with options handed on", nil, ":xx", "TextProbe#cut_given"],
  ["compact_blank and a call on what is left", nil, "['A']", "TextProbe#kept_calls"],
  ["compact_blank of a list", nil, "['a']", "TextProbe#kept"],
  ["compact_blank of a list that holds a list with a nil", nil, "[['a', nil]]", "TextProbe#kept_nil"],
  ["compact_blank of a class below Array", nil, "[]", "TextProbe#kept_below"],
  ["compact_blank of a lazy list", nil, "[1].lazy", "TextProbe#kept_lazy"],
  ["compact_blank of a hash", nil, "{ 'b' => 1 }", "TextProbe#kept_pairs"],
  ["compact_blank of a hash with indifferent access", nil, "Instance[%w[ActiveSupport::HashWithIndifferentAccess Hash Enumerable Object]]", "TextProbe#kept_any"],
  ["generate of a verifier", nil, "'eyJ--ab'", "TextProbe#signed"],
  ["hexdigest", nil, "'0cc175b9c0f1b6a831c399e269772661'", "TextProbe#digest"],
  ["JSON.encode", nil, "'{}'", "TextProbe#written"],
  ["JSON.encode with options", nil, "'null'", "TextProbe#written_with"]
].freeze
