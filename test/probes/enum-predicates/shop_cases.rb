# frozen_string_literal: true

# A concern defines a method by the name of an enum's predicate. The module of
# the enum stands in front of it, and its body ends with `==` on the value for
# the database, which a default, a type, or a writer of the app may make any
# object. No class here has an `==` of its own, so the predicate keeps the type
# that `==` has for every value. A relation's gives nil beside any other value.
models = {
  "PlainPass" => 'enum :status, { pending: "pending", paid: "paid" }',
  "KeyedPass" => 'enum :status, { pending: "pending", paid: "paid" }, default: :paid',
  "NumberPass" => "attribute :status, :integer\n  enum :status, { pending: 0, paid: 1 }, default: 1",
  "MixedPass" => 'enum :status, { pending: true, paid: "paid", refunded: 3, late: 1.5 }',
  "ProcPass" => 'enum :status, { pending: "pending", paid: "paid" }, default: -> { Order.where(id: 1) }, validate: true',
  "CheckedPass" => 'enum :status, { pending: "pending", paid: "paid" }, validate: true',
  "AffixPass" => 'enum :status, { paid: "paid" }, prefix: :now, suffix: :ok',
  "PrefixPass" => 'word = +"old"; enum :status, { paid: "paid" }, prefix: word, suffix: :ok; word.replace("now")',
  "SuffixPass" => 'word = +"old"; enum :status, { paid: "paid" }, prefix: :now, suffix: word; word.replace("ok")',
  "TypedPass" => "attribute :status, Kind.new\n  enum :status, { pending: \"pending\", paid: \"paid\" }",
  "ReaderPass" => "enum :status, { pending: \"pending\", paid: \"paid\" }\n  def status_for_database = Order.all",
  "HookedPass" => "enum :status, { pending: \"pending\", paid: \"paid\" }, validate: true\n  after_initialize { self[:status] = Order.where(id: 1) }",
  "WrittenPass" => 'enum :status, { pending: "pending", paid: "paid" }, validate: true',
  "DecoratedPass" => "enum :status, { pending: \"pending\", paid: \"paid\" }\n  decorate_attributes([:status]) { |_, _| Kind.new }",
  "SerialPass" => "serialize :note, coder: JSON\n  enum :status, { pending: \"pending\", paid: \"paid\" }",
  "AheadPass" => "enum :status, { pending: \"pending\", paid: \"paid\" }\n  prepend Ahead",
  "OwnPass" => "enum :status, { pending: \"pending\", paid: \"paid\" }\n  def paid? = \"own\"",
  "LatePass" => "enum :status, { pending: \"pending\", paid: \"paid\" }\n  def self.change = define_method(:paid?) { 7 }",
  "AfterPass" => "enum :status, { pending: \"pending\", paid: \"paid\" }\n  include Later",
  "OffPass" => 'enum :status, { pending: "pending", paid: "paid" }, instance_methods: false',
  "AbovePass" => 'enum :status, { pending: "pending", paid: "paid" }'
}
SHOP = {
  "write" => {
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    "app/models/kind.rb" => <<~RUBY,
      class Kind < ActiveModel::Type::Value
        def cast(value) = value
        def serialize(_value) = Order.all
      end
    RUBY
    "app/models/payable.rb" => <<~RUBY,
      module Payable
        # A module's own state has nothing to do with the enum of its host.
        @_enum_methods_module = :pending
        def paid? = 9
        def now_paid_ok? = 9
        def shown = paid?
      end
    RUBY
    "app/models/alias_pass.rb" => <<~RUBY,
      class AliasPass < ApplicationRecord
        self.table_name = "orders"
        enum :status, { pending: "pending", paid: "paid" }
        alias_method :pending?, :attributes
        def sample = AliasPass.new.pending?
      end
    RUBY
    "app/models/ahead.rb" => "module Ahead\n  def paid? = 8\nend\n",
    "app/models/owed.rb" => "module Owed\n  def paid? = 5\nend\n",
    "app/models/later.rb" => "module Later\n  def paid? = 6\nend\n",
    "app/models/below_pass.rb" => <<~RUBY,
      class BelowPass < AbovePass
        include Ahead
        def sample = BelowPass.new.paid?
      end
    RUBY
    **models.to_h do |name, body|
      made = name == "WrittenPass" ? "new(status: Order.where(id: 1))" : "new"
      ["app/models/#{name.sub("Pass", "_pass").downcase}.rb", <<~RUBY]
        class #{name} < ApplicationRecord
          self.table_name = "orders"
          include #{%w[Late Own Ahead After Off Above].include?(name.delete_suffix("Pass")) ? "Owed" : "Payable"}
          #{body}
          def sample = #{name}.#{made}.#{%w[AffixPass PrefixPass SuffixPass].include?(name) ? "now_paid_ok?" : "paid?"}
        end
      RUBY
    end
  }
}.freeze

CASES = [
  ["no default", nil, "false", "PlainPass#sample"],
  ["a key as the default", nil, "true", "KeyedPass#sample"],
  ["numbers", nil, "true", "NumberPass#sample"],
  ["values of several classes", nil, "false", "MixedPass#sample"],
  ["a default that a proc gives", nil, "nil", "ProcPass#sample"],
  ["a value that is only validated", nil, "false", "CheckedPass#sample"],
  ["a prefix and a suffix", nil, "false", "AffixPass#sample"],
  ["another Rails method under the predicate name", nil, '{"id"=>nil,"customer_id"=>nil,"coupon_id"=>nil,"status"=>"pending","total"=>0,"placed_at"=>nil,"note"=>nil,"created_at"=>nil,"updated_at"=>nil}', "AliasPass#sample"],
  ["a prefix changed after definition", nil, "9", "PrefixPass#sample"],
  ["a suffix changed after definition", nil, "9", "SuffixPass#sample"],
  ["a type of the app's", nil, "nil", "TypedPass#sample"],
  ["a database reader of the app's", nil, "nil", "ReaderPass#sample"],
  ["a callback that writes a relation", nil, "nil", "HookedPass#sample"],
  ["a relation handed to new", nil, "nil", "WrittenPass#sample"],
  ["a type put over the enum's", nil, "nil", "DecoratedPass#sample"],
  ["another column with a coder", nil, "false", "SerialPass#sample"],
  ["a module in front of the enum", nil, "8", "AheadPass#sample"],
  ["a predicate of the model's own", nil, '"own"', "OwnPass#sample"],
  ["a predicate that code may replace", nil, "7", "LatePass#sample"],
  ["a module included after the enum", nil, "6", "AfterPass#sample"],
  ["an enum with no predicates", nil, "5", "OffPass#sample"],
  ["a model whose child answers otherwise", nil, "false", "AbovePass#sample"],
  ["the child", nil, "8", "BelowPass#sample"],
  ["the concern's own method", nil, "9", "Payable#paid?"],
  ["a method of the concern that calls it", nil, "9", "Payable#shown"],
  ["the same on an enum", nil, "false", "Payable#shown"]
].freeze
