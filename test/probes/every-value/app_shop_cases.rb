# frozen_string_literal: true

# A call that every value answers alike has a type on a value with none. The
# names that something gives another body stay untyped: here `present?` is
# stubbed in a script, `blank?` has a body of the app's own that gives a
# string, and `instance_of?` one that a script defines on one object.
SHOP = {
  "write" => {
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    "script/stub.rb" => "allow(order).to receive(:present?).and_return(1)\ndef ORDER.instance_of?(type) = type.name\n",
    "app/models/every_blank.rb" => "class EveryBlank\n  def blank? = \"blank\"\nend\n",
    "app/models/every_shop.rb" => <<~RUBY
      class EveryShop
        def denied(x) = !x
        def absent(x) = x.nil?
        def one_of(x) = x.is_a?(Integer)
        def kind(x) = x.kind_of?(Integer)
        def identical(x, y) = x.equal?(y)
        def unlike(x, y) = x != y
        def either(x, y) = x.nil? || y.nil?
        def both(x, y) = !x && !y
        def caller_of(x) = absent(x)
        def full(x) = x.present?
        def empty(x) = x.blank?
        def exactly(x) = x.instance_of?(Integer)
        def safe(x) = x&.nil?
        def equal(x) = x == 1
        def alike(x, y) = x.eql?(y)
        def text(x) = x.to_s
        def record(x) = Order.new == x
        def relation(x) = Order.all == x
        def given(x) = x.nil? { 1 }
        def handed(x) = x.nil? || x
      end
    RUBY
  }
}.freeze

CASES = [
  ["a denial", nil, "true", "EveryShop#denied"],
  ["a question of nil", nil, "true", "EveryShop#absent"],
  ["a question of the class", nil, "true", "EveryShop#one_of"],
  ["its other name", nil, "true", "EveryShop#kind"],
  ["identity", nil, "false", "EveryShop#identical"],
  ["a denied equality", nil, "false", "EveryShop#unlike"],
  ["one or the other", nil, "true", "EveryShop#either"],
  ["one and the other", nil, "false", "EveryShop#both"],
  ["a caller of one", nil, "true", "EveryShop#caller_of"],
  ["a name that a script stubs", nil, "1", "EveryShop#full"],
  ["a name with a body of the app's", nil, '"blank"', "EveryShop#empty"],
  ["a name that a script gives one object", nil, '"Integer"', "EveryShop#exactly"],
  ["safe navigation", nil, "nil", "EveryShop#safe"],
  ["an equality, which a relation answers with nil", nil, "nil", "EveryShop#equal"],
  ["the equality of a hash's keys", nil, "true", "EveryShop#alike"],
  ["a text", nil, '""', "EveryShop#text"],
  ["a block", nil, "true", "EveryShop#given"],
  ["the value itself", nil, '"a"', "EveryShop#handed"],
  ["a record and any value", nil, "false", "EveryShop#record"],
  ["a relation and any value", nil, "nil", "EveryShop#relation"]
].freeze
