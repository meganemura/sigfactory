# frozen_string_literal: true

# The contract of the methods of Active Support that make a new text or a
# new list: title.squish a String, tags.compact_blank an Array.
# README.md beside this file says what it stands on and what it leaves out.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; made_texts_conformance.rb calls them.

require_relative "../../../contract"

module Contracts
  class MadeTexts < Contract
    about "the methods of Active Support that make a text give a String, whatever they are given, and compact_blank gives a list of what the list held."

    stands_on "activesupport",
      "lib/active_support/core_ext/string/filters.rb" => [
        "String#remove: dup.remove!(*patterns)", "String#remove!: self", "String#squish: dup.squish!", "String#squish!: self",
        "String#truncate: return dup unless length > truncate_to",
        # A version cuts a SafeBuffer as a String, so that the cut is no longer safe.
        ["String#truncate: to_str[0, stop] << omission", "String#truncate: +\"\#{self[0, stop]}\#{omission}\""]
      ],
      "lib/active_support/core_ext/string/inflections.rb" => [
        "String#demodulize: ActiveSupport::Inflector.demodulize(self)", "String#underscore: ActiveSupport::Inflector.underscore(self)",
        "String#humanize: ActiveSupport::Inflector.humanize(self, capitalize: capitalize, keep_id_suffix: keep_id_suffix)",
        "ActiveSupport::Inflector.pluralize(self, locale)",
        "String#singularize: ActiveSupport::Inflector.singularize(self, locale)",
        "String#parameterize: ActiveSupport::Inflector.parameterize(self, separator: separator, preserve_case: preserve_case, locale: locale)"
      ],
      "lib/active_support/inflector/methods.rb" => [
        "ActiveSupport::Inflector#demodulize: path[(i + 2), path.length]", "ActiveSupport::Inflector#underscore: word = camel_cased_word.to_s.gsub(\"::\", \"/\")",
        "ActiveSupport::Inflector#humanize: result = lower_case_and_underscored_word.to_s.dup",
        "ActiveSupport::Inflector#pluralize: apply_inflections(word, inflections(locale).plurals, locale)",
        "ActiveSupport::Inflector#singularize: apply_inflections(word, inflections(locale).singulars, locale)", "ActiveSupport::Inflector#apply_inflections: result = word.to_s.dup"
      ],
      "lib/active_support/inflector/transliterate.rb" => [
        "ActiveSupport::Inflector#transliterate: return string.dup if string.ascii_only?", "ActiveSupport::Inflector#transliterate: transliterated = I18n.transliterate(",
        "ActiveSupport::Inflector#parameterize: parameterized_string = transliterate(string, locale: locale)"
      ],
      "lib/active_support/core_ext/array/conversions.rb" => ["Array#to_sentence: +\"\#{self[0]}\""],
      "lib/active_support/core_ext/enumerable.rb" => ["Enumerable#compact_blank: reject(&:blank?)", "Hash#compact_blank: reject { |_k, v| v.blank? }"],
      "lib/active_support/message_verifier.rb" => [
        "ActiveSupport::MessageVerifier#generate: create_message(value, **options)",
        "ActiveSupport::MessageVerifier#create_message: sign_encoded(encode(serialize_with_metadata(value, **options)))",
        "ActiveSupport::MessageVerifier#sign_encoded: encoded << SEPARATOR << digest"
      ],
      "lib/active_support/messages/codec.rb" => [
        "ActiveSupport::Messages::Codec#encode: url_safe ? ::Base64.urlsafe_encode64(data, padding: false) : ::Base64.strict_encode64(data)"
      ],
      "lib/active_support/digest.rb" => ["ActiveSupport::Digest::<<self#hexdigest: hash_digest_class.hexdigest(arg)[0...32]"],
      "lib/active_support/json/encoding.rb" => [
        "ActiveSupport::JSON::<<self#encode: Encoding.json_encoder.new(options).encode(value)",
        "ActiveSupport::JSON::Encoding::<<self#encode_without_options: @encoder_without_options.encode(value)",
        "ActiveSupport::JSON::Encoding::<<self#encode_without_escape: @encoder_without_escape.encode(value)",
        "ActiveSupport::JSON::Encoding::<<self#json_encoder=: @json_encoder = encoder",
        "ActiveSupport::JSON::Encoding::JSONGemEncoder#encode: json = stringify(jsonify(value))",
        ["ActiveSupport::JSON::Encoding::JSONGemEncoder#stringify: ::JSON.generate(jsonified)", "ActiveSupport::JSON::Encoding::JSONGemEncoder#stringify: ::JSON.generate(jsonified, quirks_mode: true, max_nesting: false)"],
        "ActiveSupport::JSON::Encoding::JSONGemCoderEncoder#encode: json = CODER.dump(value)"
      ]
    stands_on "i18n",
      "lib/i18n.rb" => ["I18n::Base#transliterate: config.backend.transliterate(locale, key, replacement)", "I18n::Base#handle_exception: handler.call(exception, locale, key, options)",
        ["I18n::Base#config: current = Fiber[:i18n_config] || self.config = I18n::Config.new", "I18n::Base#config: Thread.current.thread_variable_set(:i18n_config, I18n::Config.new)"],
        "I18n::Base#enforce_available_locales!: raise I18n::InvalidLocale.new(locale) if !locale_available?(locale)", "I18n::Base#locale_available?: I18n.config.available_locales_set.include?(locale)"],
      "lib/i18n/exceptions.rb" => ["I18n::ExceptionHandler#call: raise exception"],
      "lib/i18n/backend/transliterator.rb" => [
        "I18n::Backend::Transliterator#transliterate: @transliterators[locale].transliterate(string, replacement)", "I18n::Backend::Transliterator.get: HashTransliterator.new(rule)",
        "I18n::Backend::Transliterator::HashTransliterator#transliterate: string.gsub(/[^\\x00-\\x7f]/u) do |char|"
      ]
    # The classes below Hash with a reject of their own, and the verifier
    # with an encode of its own. An app holds the ones its gems bring.
    stands_on "activesupport", { "lib/active_support/hash_with_indifferent_access.rb" => ["ActiveSupport::HashWithIndifferentAccess#reject: dup.tap { |hash| hash.reject!(*args, &block) }"] }
    stands_on "activesupport", { "lib/active_support/ordered_hash.rb" => ["ActiveSupport::OrderedHash#reject: dup.tap { |hash| hash.reject!(*args, &block) }"] }, where_loaded: true
    stands_on "rack", { "lib/rack/headers.rb" => ["Rack::Headers#reject: hash = dup"] }, where_loaded: true
    stands_on "hashie", { "lib/hashie/mash.rb" => [["Hashie::Mash#reject: self.class.new(super)", "Hashie::Mash#reject: self.class.new(super(&blk))"]] }, part: :hashie, loaded: false, where_loaded: true
    stands_on "sinatra", { "lib/sinatra/indifferent_hash.rb" => ["Sinatra::IndifferentHash#reject: dup.tap { |hash| hash.reject!(*args, &block) }"] }, part: :sinatra, loaded: false, where_loaded: true
    stands_on "globalid", { "lib/global_id/verifier.rb" => ["GlobalID::Verifier#encode: ::Base64.urlsafe_encode64(data)"] }, where_loaded: true
    stands_on "base64", "lib/base64.rb" => ["Base64#strict_encode64: [bin].pack(\"m0\")", "Base64#urlsafe_encode64: str.tr!(\"+/\", \"-_\")"]

    at_run_time "a class below String, Array, or Hash", guarded: "the booted app says that Ruby, Active Support, or a library whose def the contract read answers dup, to_s, to_str, [], gsub, and reject on each " \
      "(the plain_strings and plain_lists gates), and the texts of the app are read on each run"
    at_run_time "the inflection rules", free: "each rule is put in the copy of the word with sub!, so the word stays the String it is"
    at_run_time "the transliteration rule of each locale", guarded: "the booted app holds a table or nothing for each locale, and I18n's own backend reads it (the transliterated_strings gate), since a rule that is a Proc gives any value"
    at_run_time "a locale that no list names, and I18n's handler of its own errors", guarded: "the booted app refuses such a locale (enforce_available_locales), the handler is I18n's own, which raises, and no text of the app writes either " \
      "(the transliterated_strings gate)"
    at_run_time "the words that support.array holds for a locale", free: "to_sentence writes them between the parts of a new String"
    at_run_time "the serializer and the digest of a verifier", free: "Base64 encodes what the serializer gives, or raises, and the digest is added to that String"
    at_run_time "the methods of Base64's own object, which module_function copies from the defs", guarded: "the booted app says that each is the copy of the def that the contract read, and no text names one to define it (the library_base64 gate)"
    at_run_time "ActiveSupport::Digest.hash_digest_class", guarded: "the booted app holds one of the digests of OpenSSL or of Ruby, and no text writes another (the library_digests gate)"
    at_run_time "ActiveSupport::JSON::Encoding.json_encoder and the generator of the json gem", guarded: "the booted app holds the library's own, the encoder gives a String for a text that it escapes, " \
      "and no text writes another (the library_json gate)"
    observed_by "made_texts_conformance"

    INFLECTOR = "ActiveSupport::Inflector"
    # The module itself answers what the bodies call on it. It extends
    # itself, or a module that holds the defs, so a def on its own object
    # stands ahead of the def that is read here: the app is asked who
    # answers each of these, and its texts are read for each.
    INFLECTS = "#{INFLECTOR}::<<self"
    TRANSLATES = %w[transliterate handle_exception config enforce_available_locales! locale_available?].freeze
    VERIFIER = "ActiveSupport::MessageVerifier"
    ENCODING = "ActiveSupport::JSON::Encoding"

    def self.text(name, type, by: [], core: [], expands: "plain_strings", **more)
      gives "String##{name}", type, by: ["String##{name}", *by], core: ["String#dup", *core], closed: true, library_value: true, expands:, **more
    end

    text "remove", "(*untyped) -> ::String", by: ["String#remove!"], calls: ["String#remove!"]
    # Each substitution's result is discarded. The final self is the
    # original receiver even when a subclass supplies gsub!.
    text "remove!", "(*untyped patterns) ?{ (untyped) -> untyped } -> self"
    text "squish", "() -> ::String", by: ["String#squish!"], calls: ["String#squish!"]
    text "demodulize", "() -> ::String", by: ["#{INFLECTOR}#demodulize"], core: ["String#to_s", "String#[]", "#{INFLECTS}#demodulize"]
    text "humanize", "(?capitalize: untyped, ?keep_id_suffix: untyped) ?{ (untyped) -> untyped } -> ::String",
      by: ["#{INFLECTOR}#humanize"], core: ["String#to_s", "#{INFLECTS}#humanize"]
    text "underscore", "() -> ::String", by: ["#{INFLECTOR}#underscore"], core: ["String#to_s", "String#gsub", "#{INFLECTS}#underscore"]
    # A count of one returns dup directly. All other paths return the
    # Inflector's copy, even when the count is a locale.
    text "pluralize", "(?untyped count, ?untyped locale) ?{ (untyped) -> untyped } -> ::String", by: ["#{INFLECTOR}#pluralize", "#{INFLECTOR}#apply_inflections"], core: ["String#to_s", "#{INFLECTS}#pluralize", "#{INFLECTS}#apply_inflections"]
    text "singularize", "(?untyped) -> ::String", by: ["#{INFLECTOR}#singularize", "#{INFLECTOR}#apply_inflections"], core: ["String#to_s", "#{INFLECTS}#singularize", "#{INFLECTS}#apply_inflections"]
    # With options, the omission may be any object that has a length and a
    # dup, and a cut shorter than it gives its copy. That overload stands
    # first, since a checker takes a hash splat, `truncate(1, **options)`,
    # for no argument where the overload has no place for it.
    text "truncate", "(untyped, untyped) -> untyped | (untyped) -> ::String", core: ["String#to_str", "String#[]", "String#<<"]
    text "parameterize", "(?separator: untyped, ?preserve_case: untyped, ?locale: untyped) -> ::String", expands: "transliterated_strings",
      core: ["String#gsub", "#{INFLECTS}#parameterize", "#{INFLECTS}#transliterate", *TRANSLATES.map { "I18n::<<self##{_1}" }],
      by: ["#{INFLECTOR}#parameterize", "#{INFLECTOR}#transliterate", *TRANSLATES.map { "I18n::Base##{_1}" }, "I18n::ExceptionHandler#call", "I18n::Backend::Transliterator#transliterate",
        "I18n::Backend::Transliterator.get", "I18n::Backend::Transliterator::HashTransliterator#transliterate"]

    gives "Array#to_sentence", "(?untyped) -> ::String", by: "Array#to_sentence", closed: true, library_value: true
    # The elements are untyped, and not what the list held: a nil among them
    # is what people call it to take out, and RBS has no way to say that it is
    # gone, so a checker would refuse the right code after it.
    gives "Hash#compact_blank", "() -> ::Hash[K, untyped]", by: ["Hash#compact_blank", "ActiveSupport::HashWithIndifferentAccess#reject", "ActiveSupport::OrderedHash#reject", "Rack::Headers#reject", "Hashie::Mash#reject", "Sinatra::IndifferentHash#reject"], core: "Hash#reject", closed: true, library_value: true, expands: "plain_lists"
    # The def is Enumerable's, which gives a lazy list
    # for a lazy one, so the type is written on Array alone.
    gives "Array#compact_blank", "() -> ::Array[untyped]", by: "Enumerable#compact_blank", answered_by: "Enumerable", core: "Array#reject", closed: true, library_value: true, expands: "plain_lists"

    gives "#{VERIFIER}#generate", "(untyped, **untyped) -> ::String",
      by: ["#{VERIFIER}#generate", "#{VERIFIER}#create_message", "#{VERIFIER}#sign_encoded", "ActiveSupport::Messages::Codec#encode", "GlobalID::Verifier#encode", "Base64#strict_encode64", "Base64#urlsafe_encode64"],
      calls: ["#{VERIFIER}#create_message", "#{VERIFIER}#sign_encoded", "ActiveSupport::Messages::Codec#encode"], core: ["Array#pack", "String#<<"], closed: true, library_value: true, expands: "library_base64"
    gives "ActiveSupport::Digest::<<self#hexdigest", "(untyped) -> ::String", by: "ActiveSupport::Digest::<<self#hexdigest", core: "String#[]", closed: true, library_value: true, expands: "library_digests"
    gives "ActiveSupport::JSON::<<self#encode", "(untyped, ?untyped) -> ::String",
      by: ["ActiveSupport::JSON::<<self#encode", *%w[encode_without_options encode_without_escape json_encoder=].map { "#{ENCODING}::<<self##{_1}" },
        "#{ENCODING}::JSONGemEncoder#encode", "#{ENCODING}::JSONGemEncoder#stringify", "#{ENCODING}::JSONGemCoderEncoder#encode"],
      closed: true, library_value: true, expands: "library_json"

    # The class each method gave in the conformance.
    CLASSES = gives.to_h { |row| [row.fetch(:method), [{ "Hash#compact_blank" => "Hash", "Array#compact_blank" => "Array" }.fetch(row.fetch(:method), "String")]] }.freeze
    # What each compact_blank kept of a list, by whether the element is
    # blank.
    KEPT = { "Array#compact_blank" => [[true, false], [false, true]], "Hash#compact_blank" => [[true, false], [false, true]] }.freeze
    SEEN = { classes: CLASSES, kept: KEPT }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # Lean reads the class of each text from its model of the bodies, and
    # says that what compact_blank keeps was in the list.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      rows = seen.fetch("classes").map { |name, classes| lean.tuple(lean.string(name), lean.list(classes.map { lean.string(_1) })) }
      lean.decide "agrees", lean.list(rows), about: "each method gave the class that the model of its body gives."
      kept = seen.fetch("kept").values.flatten(1).map { |blank, held| lean.tuple(blank.to_s, held.to_s) }
      lean.decide "keeps", lean.list(kept), about: "compact_blank kept the elements that are not blank, and no other."
    end

    def self.examples(_probe, _report) = nil
  end
end
