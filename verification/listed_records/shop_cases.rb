# frozen_string_literal: true

# More ways by which a list of rows reaches a call that makes records, so
# that it gives a list, beside those of
# test/probes/create-unsaved/array_shop_cases.rb. In the form of bin/probe,
# all in one booted shop. CLOSING=1 runs the forms that take the types of all.
FORMS = {
  "a list of a known type" => "create([{ code: \"a\" }])",
  "a list in a local" => "rows = [{ code: \"a\" }]\ncreate(rows)",
  "a mapped list" => "create(attrs.map { |one| { code: one } })",
  "a typed map" => "create([\"a\"].map { |one| { code: one } })",
  "JSON" => "create(JSON.parse(attrs.to_s))",
  "a list or a hash" => "create(attrs ? [{ code: \"a\" }] : { code: \"b\" })",
  "an or" => "create(attrs || {})",
  "a class of lists" => "create(ZzRows.new)",
  "a list's own class, given back" => "create(ZzRows.make(attrs))",
  "sent" => "public_send(:create, attrs)",
  "sent by a name" => "public_send(attrs.nil? ? :create : :build, attrs)",
  "a method object" => "method(:create).call(attrs)",
  "a method object over a list" => "[attrs].map(&method(:create)).first",
  "then with it" => "attrs.then { create(it) }",
  "then by the method" => "attrs.then(&method(:create))",
  "create_or_find_by of a list" => "create_with(code: \"a\").create(attrs)",
  "create under scoping" => "where(code: \"a\").scoping { create(attrs) }",
  "a class in a local" => "Coupon.then { |kind| kind.create(attrs) }",
  "a class by a name" => "\"Coupon\".constantize.create(attrs)",
  "a class in a list" => "[Coupon].first.create!(attrs)",
  "its superclass" => "all.create(attrs)",
  "none" => "none.build(attrs)",
  "a proxy" => "Order.new.line_items.create!(attrs)",
  "a proxy's new" => "Order.new.line_items.new(attrs)",
  "a proxy's scope" => "Order.new.line_items.where(quantity: 1).build(attrs)",
  "a proxy in a local" => "items = Order.new.line_items\nitems.build(attrs)",
  "a proxy by a safe call" => "Order.first&.line_items&.build(attrs)",
  "a tap" => "create(attrs).tap { |made| made }",
  "a then" => "create(attrs).then { |made| made }",
  "itself" => "create(attrs).itself",
  "a local in an if" => "if (made = create(attrs)) then made else new end",
  "an or of two" => "find_by(code: \"q\") || create(attrs)",
  "find_or_create_by, then" => "where(code: \"a\").first || create!(attrs)",
  "a rescue" => "begin\n  create!(attrs)\nrescue ActiveRecord::RecordInvalid\n  new\nend",
  "a return" => "return create(attrs) if attrs\nnew",
  "a transaction" => "transaction { create(attrs) }",
  "a private method" => "zz_make(attrs)",
  "a splat of two" => "create(*[attrs])",
  "find of a list" => "find(attrs)",
  "update of lists" => "update(attrs, attrs)",
  "destroy of a list" => "destroy(attrs)",
  "a memo" => "@zz_made ||= create(attrs)"
}.freeze
CLOSING = ["sent by a name"].freeze
WORD = ->(at) { "zl#{("aa".."zz").to_a[at]}" }
RIGHT = "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object Kernel BasicObject]]"
RIGHTS = {
  "right, a hash" => "create({ code: \"a\" })",
  "right, a merged hash" => "create({ code: \"a\" }.merge(code: \"b\"))",
  "right, keywords" => "create(code: \"a\")",
  "right, permitted parameters" => "create(ActionController::Parameters.new(code: \"a\").permit(:code))",
  "right, no arguments" => "create",
  "right, a block" => "create { |made| made.code = \"a\" }",
  "right, new" => "new(code: \"a\")"
}.freeze
all = FORMS.reject { |name, _| CLOSING.include?(name) != ENV.key?("CLOSING") }.map { |name, body| [name, body, "[]"] } + RIGHTS.map { |name, body| [name, body, RIGHT] }
SHOP = {
  "write" => { "app/models/zz_rows.rb" => "class ZzRows < Array\n  def self.make(rows) = new(rows)\nend\n" },
  "insert" => [["app/models/coupon.rb", "  # A class-level switch",
    all.map.with_index { |(_, body), at| "  def self.#{WORD.(at)}(attrs)\n#{body.gsub(/^/, "    ")}\n  end\n" }.join +
      "  def self.zz_make(rows) = create(rows)\n  private_class_method :zz_make\n\n"]]
}.freeze
CASES = all.map.with_index { |(name, _, value), at| [name, nil, value, "Coupon.#{WORD.(at)}"] }.freeze
