# frozen_string_literal: true

# Calls each method of the contract with the arguments that take each way
# through its body, on a plain String and on a SafeBuffer.

require_relative "../../../conformance"

Contracts::Conformance.run("made_texts", plan: :required) do |check|
  require "active_support/all"
  require "rack/headers"
  require "global_id/verifier"

  name = ->(value) { Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(value)) }
  # SafeBuffer is a String, and the methods that copy the receiver keep it.
  text = ->(value) { name.(value) == "ActiveSupport::SafeBuffer" ? "String" : name.(value) }
  classes = Hash.new { |all, method| all[method] = [] }
  kept = Hash.new { |all, method| all[method] = [] }
  words = ["", " a  b\n", "Shop::OrderLine", "orders", "Café au  lait", "::", "x" * 40]
  arguments = { "remove" => [[], ["a"], [/b/, "S"]], "squish" => [[]], "demodulize" => [[]], "underscore" => [[]], "singularize" => [[], [:en]], "truncate" => [[1], [5], [80]] }
  arguments["pluralize"] = [[], [1], [2], [:en], [nil, :en], [1.0]]
  options = [{}, { separator: "_" }, { separator: "--" }, { separator: nil }, { preserve_case: true }, { locale: :en }]
  check.observing do
    check.holds("pluralize accepts a block without yielding") do
      "order".pluralize(2) { raise "unexpected yield" }.is_a?(String)
    end
    (words + words.map(&:html_safe)).each do |word|
      [[], ["a"], [/b/, "S"]].each do |patterns|
        receiver = word.dup
        result = receiver.remove!(*patterns) { raise "unexpected yield" }
        check.holds("remove! returns its receiver") { result.equal?(receiver) }
        classes["String#remove!"] |= [text.(result)]
      end
      arguments.each { |method, calls| calls.each { classes["String##{method}"] |= [text.(word.public_send(method, *_1))] } }
      [true, false].product([true, false]).each do |capitalize, keep|
        result = word.humanize(capitalize:, keep_id_suffix: keep) { raise "unexpected yield" }
        classes["String#humanize"] |= [text.(result)]
      end
      options.each { classes["String#parameterize"] |= [text.(word.parameterize(**_1))] }
    end
    [[], [nil], [1, "b"], %w[a b c]].each do |list|
      [{}, { locale: false }, { two_words_connector: nil, last_word_connector: 1, words_connector: "; " }].each { classes["Array#to_sentence"] |= [text.(list.to_sentence(_1))] }
    end

    values = [nil, false, "", " ", [], {}, 0, "a", :a, true, [nil]]
    { "Array#compact_blank" => [values, ->(list, value) { list.any? { _1.equal?(value) } }],
      "Hash#compact_blank" => [values.each_with_index.to_h { |value, at| [at, value] }, ->(list, value) { list.each_value.any? { _1.equal?(value) } }] }.each do |method, (list, held)|
      given = list.compact_blank
      classes[method] |= [name.(given)]
      kept[method] |= values.map { [_1.blank?, held.(given, _1)] }
    end
    check.holds("a hash with indifferent access gives one, which is a Hash") { ActiveSupport::HashWithIndifferentAccess === { a: 1, b: nil }.with_indifferent_access.compact_blank }
    # The other hashes with a reject of their own, the ones that
    # the application holds.
    %w[ActiveSupport::OrderedHash Rack::Headers Hashie::Mash Sinatra::IndifferentHash].select { Object.const_defined?(_1) }.each do |other|
      hash = Object.const_get(other)
      check.holds("#{other} gives one of its own, without the blank value") { hash[{ "a" => "1", "b" => "" }].compact_blank.then { |given| hash === given && given.keys == ["a"] } }
    end
    # Why the type is written on Array and not on Enumerable.
    check.holds("compact_blank of a lazy list is lazy") { Enumerator::Lazy === [1].lazy.compact_blank }

    [{}, { url_safe: true }, { digest: "SHA256" }, { serializer: JSON }, { serializer: Marshal }].each do |given|
      verifier = ActiveSupport::MessageVerifier.new("not a secret of anyone", **given)
      [nil, 1, "text", { "a" => [1] }].each { |value| [{}, { purpose: :order }, { expires_in: 60 }].each { classes["ActiveSupport::MessageVerifier#generate"] |= [text.(verifier.generate(value, **_1))] } }
    end
    classes["ActiveSupport::MessageVerifier#generate"] |= [text.(GlobalID::Verifier.new("not a secret of anyone").generate("text"))]
    classes["ActiveSupport::Digest::<<self#hexdigest"] |= ["", "a"].map { text.(ActiveSupport::Digest.hexdigest(_1)) }
    [nil, 1, 1.5, "<\u2028>", :a, [1, nil], { a: Time.at(0).utc }].each do |value|
      [nil, {}, { escape: false }, { escape: true }, { escape_html_entities: false }, { only: [:a] }].each { classes["ActiveSupport::JSON::<<self#encode"] |= [text.(ActiveSupport::JSON.encode(value, _1))] }
    end
  end
  check.saw(classes:, kept: kept.transform_values { |pairs| pairs.sort_by { _1.first ? 0 : 1 } })
end
